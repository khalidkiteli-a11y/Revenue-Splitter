;; Streaming Revenue Split Smart Contract
;; A comprehensive contract for managing revenue splits in streaming platforms

;; =============================================================================
;; CONSTANTS & ERRORS
;; =============================================================================

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INVALID_PERCENTAGE (err u101))
(define-constant ERR_STREAM_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_INVALID_RECIPIENT (err u105))
(define-constant ERR_PERCENTAGE_OVERFLOW (err u106))
(define-constant ERR_EMPTY_RECIPIENTS (err u107))
(define-constant ERR_STREAM_INACTIVE (err u108))
(define-constant ERR_WITHDRAWAL_FAILED (err u109))
(define-constant ERR_INVALID_AMOUNT (err u110))
(define-constant ERR_INVALID_TITLE (err u111))
(define-constant ERR_INVALID_PAYOUT (err u112))
(define-constant ERR_INVALID_FREQUENCY (err u113))

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_PERCENTAGE u10000) ;; 100% = 10000 (basis points)
(define-constant MIN_PERCENTAGE u1) ;; 0.01% minimum
(define-constant MAX_RECIPIENTS u50) ;; Maximum recipients per stream
(define-constant MAX_TITLE_LENGTH u256)
(define-constant MIN_PAYOUT u1) ;; Minimum payout amount
(define-constant MAX_PAYOUT u1000000000) ;; Maximum payout amount (10k STX)
(define-constant MIN_FREQUENCY u1) ;; Minimum distribution frequency
(define-constant MAX_FREQUENCY u52560) ;; Maximum frequency (~1 year in blocks)

;; =============================================================================
;; DATA STRUCTURES
;; =============================================================================

;; Revenue recipient structure
(define-map revenue-recipients
  {stream-id: uint, recipient: principal}
  {
    percentage: uint,
    total-earned: uint,
    withdrawn: uint,
    active: bool
  }
)

;; Stream metadata
(define-map streams
  uint
  {
    creator: principal,
    title: (string-ascii 256),
    total-revenue: uint,
    total-distributed: uint,
    recipient-count: uint,
    active: bool,
    created-at: uint
  }
)

;; Stream-level settings
(define-map stream-settings
  uint
  {
    auto-distribute: bool,
    minimum-payout: uint,
    distribution-frequency: uint,
    last-distribution: uint
  }
)

;; Pending withdrawals for better tracking
(define-map pending-withdrawals
  {stream-id: uint, recipient: principal}
  uint
)

;; Global contract data
(define-data-var next-stream-id uint u1)
(define-data-var total-streams uint u0)
(define-data-var contract-fee-percentage uint u250) ;; 2.5% default fee
(define-data-var contract-fees-collected uint u0)

;; =============================================================================
;; VALIDATION FUNCTIONS
;; =============================================================================

;; Validate title
(define-private (is-valid-title (title (string-ascii 256)))
  (and (> (len title) u0)
       (<= (len title) MAX_TITLE_LENGTH))
)

;; Validate percentage is within bounds
(define-private (is-valid-percentage (percentage uint))
  (and (>= percentage MIN_PERCENTAGE)
       (<= percentage MAX_PERCENTAGE))
)

;; Validate payout amount
(define-private (is-valid-payout (amount uint))
  (and (>= amount MIN_PAYOUT)
       (<= amount MAX_PAYOUT))
)

;; Validate distribution frequency
(define-private (is-valid-frequency (frequency uint))
  (and (>= frequency MIN_FREQUENCY)
       (<= frequency MAX_FREQUENCY))
)

;; Validate boolean parameter (always true for bool type)
(define-private (is-valid-bool (value bool))
  true
)

;; Validate stream ID exists and is valid
(define-private (is-valid-stream-id (stream-id uint))
  (is-some (map-get? streams stream-id))
)

;; Validate recipient principal
(define-private (is-valid-recipient-principal (recipient principal))
  (not (is-eq recipient 'SP000000000000000000002Q6VF78))
)

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

;; Check if caller is stream creator
(define-private (is-stream-creator (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data (is-eq tx-sender (get creator stream-data))
    false
  )
)

;; Calculate contract fee
(define-private (calculate-contract-fee (amount uint))
  (/ (* amount (var-get contract-fee-percentage)) MAX_PERCENTAGE)
)

;; Calculate recipient share
(define-private (calculate-share (amount uint) (percentage uint))
  (/ (* amount percentage) MAX_PERCENTAGE)
)

;; Validate recipients list totals 100%
(define-private (validate-recipients-total (recipients (list 50 {recipient: principal, percentage: uint})))
  (let ((total-percentage (fold + (map get-percentage recipients) u0)))
    (is-eq total-percentage MAX_PERCENTAGE)
  )
)

;; Helper function to get percentage from recipient
(define-private (get-percentage (recipient-data {recipient: principal, percentage: uint}))
  (get percentage recipient-data)
)

;; Update recipient earnings
(define-private (update-recipient-earnings 
  (stream-id uint) 
  (recipient principal) 
  (amount uint)
)
  (let (
    (current-data (default-to 
      {percentage: u0, total-earned: u0, withdrawn: u0, active: false}
      (map-get? revenue-recipients {stream-id: stream-id, recipient: recipient})
    ))
  )
    (map-set revenue-recipients 
      {stream-id: stream-id, recipient: recipient}
      (merge current-data {total-earned: (+ (get total-earned current-data) amount)})
    )
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - STREAM MANAGEMENT
;; =============================================================================

;; Create a new revenue stream
(define-public (create-stream 
  (title (string-ascii 256))
  (recipients (list 50 {recipient: principal, percentage: uint}))
  (auto-distribute bool)
  (minimum-payout uint)
)
  (let (
    (stream-id (var-get next-stream-id))
    (recipient-count (len recipients))
  )
    ;; Input validation
    (asserts! (is-valid-title title) ERR_INVALID_TITLE)
    (asserts! (is-valid-payout minimum-payout) ERR_INVALID_PAYOUT)
    (asserts! (> recipient-count u0) ERR_EMPTY_RECIPIENTS)
    (asserts! (<= recipient-count MAX_RECIPIENTS) ERR_INVALID_RECIPIENT)
    (asserts! (validate-recipients-total recipients) ERR_PERCENTAGE_OVERFLOW)
    (asserts! (validate-all-recipients recipients) ERR_INVALID_RECIPIENT)
    
    ;; Create stream
    (map-set streams stream-id {
      creator: tx-sender,
      title: title,
      total-revenue: u0,
      total-distributed: u0,
      recipient-count: recipient-count,
      active: true,
      created-at: stacks-block-height
    })
    
    ;; Set stream settings
    (map-set stream-settings stream-id {
      auto-distribute: auto-distribute,
      minimum-payout: minimum-payout,
      distribution-frequency: u144, ;; ~1 day in blocks
      last-distribution: stacks-block-height
    })
    
    ;; Add recipients
    (fold add-recipient-to-stream recipients stream-id)
    
    ;; Update counters
    (var-set next-stream-id (+ stream-id u1))
    (var-set total-streams (+ (var-get total-streams) u1))
    
    (ok stream-id)
  )
)

;; Helper function to add recipients during stream creation
(define-private (add-recipient-to-stream 
  (recipient-data {recipient: principal, percentage: uint})
  (stream-id uint)
)
  (if (and (is-valid-percentage (get percentage recipient-data))
           (is-valid-recipient-principal (get recipient recipient-data)))
    (begin
      (map-set revenue-recipients 
        {stream-id: stream-id, recipient: (get recipient recipient-data)}
        {
          percentage: (get percentage recipient-data),
          total-earned: u0,
          withdrawn: u0,
          active: true
        }
      )
      stream-id
    )
    stream-id ;; Return stream-id even if validation fails for fold compatibility
  )
)

;; Validate all recipients before adding them
(define-private (validate-all-recipients (recipients (list 50 {recipient: principal, percentage: uint})))
  (let ((invalid-recipients (filter is-invalid-recipient recipients)))
    (is-eq (len invalid-recipients) u0)
  )
)

;; Helper to check if recipient data is invalid
(define-private (is-invalid-recipient (recipient-data {recipient: principal, percentage: uint}))
  (or (not (is-valid-percentage (get percentage recipient-data)))
      (not (is-valid-recipient-principal (get recipient recipient-data))))
)

;; Update stream settings
(define-public (update-stream-settings
  (stream-id uint)
  (auto-distribute (optional bool))
  (minimum-payout (optional uint))
  (distribution-frequency (optional uint))
)
  (let (
    (current-settings (unwrap! (map-get? stream-settings stream-id) ERR_STREAM_NOT_FOUND))
    (validated-auto-distribute (match auto-distribute
      some-bool (if (is-valid-bool some-bool) some-bool (get auto-distribute current-settings))
      (get auto-distribute current-settings)))
    (validated-payout (match minimum-payout
      some-payout (if (is-valid-payout some-payout) some-payout (get minimum-payout current-settings))
      (get minimum-payout current-settings)))
    (validated-frequency (match distribution-frequency
      some-freq (if (is-valid-frequency some-freq) some-freq (get distribution-frequency current-settings))
      (get distribution-frequency current-settings)))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (is-stream-creator stream-id) ERR_NOT_AUTHORIZED)
    
    ;; Validate optional inputs
    (asserts! (match auto-distribute
      some-bool (is-valid-bool some-bool)
      true) ERR_NOT_AUTHORIZED)
    (asserts! (match minimum-payout
      some-payout (is-valid-payout some-payout)
      true) ERR_INVALID_PAYOUT)
    (asserts! (match distribution-frequency
      some-freq (is-valid-frequency some-freq)
      true) ERR_INVALID_FREQUENCY)
    
    (map-set stream-settings stream-id {
      auto-distribute: validated-auto-distribute,
      minimum-payout: validated-payout,
      distribution-frequency: validated-frequency,
      last-distribution: (get last-distribution current-settings)
    })
    
    (ok true)
  )
)

;; Deactivate a stream
(define-public (deactivate-stream (stream-id uint))
  (let (
    (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (is-stream-creator stream-id) ERR_NOT_AUTHORIZED)
    
    (map-set streams stream-id 
      (merge stream-data {active: false})
    )
    
    (ok true)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - REVENUE MANAGEMENT
;; =============================================================================

;; Add revenue to a stream
(define-public (add-revenue (stream-id uint) (amount uint))
  (let (
    (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
    (settings (unwrap! (map-get? stream-settings stream-id) ERR_STREAM_NOT_FOUND))
    (contract-fee (calculate-contract-fee amount))
    (distributable-amount (- amount contract-fee))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (get active stream-data) ERR_STREAM_INACTIVE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update stream revenue
    (map-set streams stream-id 
      (merge stream-data {
        total-revenue: (+ (get total-revenue stream-data) distributable-amount)
      })
    )
    
    ;; Update contract fees
    (var-set contract-fees-collected (+ (var-get contract-fees-collected) contract-fee))
    
    ;; Auto-distribute if enabled
    (if (get auto-distribute settings)
      (begin
        (try! (distribute-revenue stream-id distributable-amount))
        (ok distributable-amount)
      )
      (ok distributable-amount)
    )
  )
)

;; Distribute revenue to recipients
(define-public (distribute-revenue (stream-id uint) (amount uint))
  (let (
    (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (is-stream-creator stream-id) ERR_NOT_AUTHORIZED)
    (asserts! (get active stream-data) ERR_STREAM_INACTIVE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount (- (get total-revenue stream-data) (get total-distributed stream-data))) 
              ERR_INSUFFICIENT_BALANCE)
    
    ;; Update total distributed
    (map-set streams stream-id 
      (merge stream-data {
        total-distributed: (+ (get total-distributed stream-data) amount)
      })
    )
    
    ;; Update last distribution time
    (match (map-get? stream-settings stream-id)
      settings (map-set stream-settings stream-id 
                 (merge settings {last-distribution: stacks-block-height}))
      false
    )
    
    (ok amount)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - WITHDRAWALS
;; =============================================================================

;; Withdraw earnings for a recipient
(define-public (withdraw-earnings (stream-id uint))
  (let (
    (recipient-data (unwrap! 
      (map-get? revenue-recipients {stream-id: stream-id, recipient: tx-sender}) 
      ERR_INVALID_RECIPIENT))
    (available-amount (- (get total-earned recipient-data) (get withdrawn recipient-data)))
    (settings (unwrap! (map-get? stream-settings stream-id) ERR_STREAM_NOT_FOUND))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (get active recipient-data) ERR_INVALID_RECIPIENT)
    (asserts! (>= available-amount (get minimum-payout settings)) ERR_INSUFFICIENT_BALANCE)
    
    ;; Update withdrawal record
    (map-set revenue-recipients 
      {stream-id: stream-id, recipient: tx-sender}
      (merge recipient-data {withdrawn: (+ (get withdrawn recipient-data) available-amount)})
    )
    
    ;; Transfer STX to recipient
    (match (as-contract (stx-transfer? available-amount tx-sender tx-sender))
      success (ok available-amount)
      error ERR_WITHDRAWAL_FAILED
    )
  )
)

;; Batch withdraw from multiple streams
(define-public (batch-withdraw (stream-ids (list 20 uint)))
  (let (
    (results (map withdraw-earnings stream-ids))
    (successful-amounts (fold extract-and-sum results u0))
  )
    (ok successful-amounts)
  )
)

;; Helper function to extract ok values and sum them
(define-private (extract-and-sum (result (response uint uint)) (acc uint))
  (match result
    success (+ acc success)
    error acc
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - RECIPIENT MANAGEMENT
;; =============================================================================

;; Add new recipient to existing stream
(define-public (add-recipient 
  (stream-id uint) 
  (recipient principal) 
  (percentage uint)
)
  (let (
    (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (is-stream-creator stream-id) ERR_NOT_AUTHORIZED)
    (asserts! (get active stream-data) ERR_STREAM_INACTIVE)
    (asserts! (is-valid-percentage percentage) ERR_INVALID_PERCENTAGE)
    (asserts! (is-valid-recipient-principal recipient) ERR_INVALID_RECIPIENT)
    (asserts! (is-none (map-get? revenue-recipients {stream-id: stream-id, recipient: recipient}))
              ERR_ALREADY_EXISTS)
    
    ;; Add recipient
    (map-set revenue-recipients 
      {stream-id: stream-id, recipient: recipient}
      {
        percentage: percentage,
        total-earned: u0,
        withdrawn: u0,
        active: true
      }
    )
    
    ;; Update recipient count
    (map-set streams stream-id 
      (merge stream-data {recipient-count: (+ (get recipient-count stream-data) u1)})
    )
    
    (ok true)
  )
)

;; Update recipient percentage
(define-public (update-recipient-percentage 
  (stream-id uint) 
  (recipient principal) 
  (new-percentage uint)
)
  (let (
    (recipient-data (unwrap! 
      (map-get? revenue-recipients {stream-id: stream-id, recipient: recipient})
      ERR_INVALID_RECIPIENT))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (is-stream-creator stream-id) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-percentage new-percentage) ERR_INVALID_PERCENTAGE)
    (asserts! (is-valid-recipient-principal recipient) ERR_INVALID_RECIPIENT)
    
    (map-set revenue-recipients 
      {stream-id: stream-id, recipient: recipient}
      (merge recipient-data {percentage: new-percentage})
    )
    
    (ok true)
  )
)

;; Remove recipient from stream
(define-public (remove-recipient (stream-id uint) (recipient principal))
  (let (
    (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
    (recipient-data (unwrap! 
      (map-get? revenue-recipients {stream-id: stream-id, recipient: recipient})
      ERR_INVALID_RECIPIENT))
  )
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    (asserts! (is-stream-creator stream-id) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-recipient-principal recipient) ERR_INVALID_RECIPIENT)
    
    ;; Deactivate recipient
    (map-set revenue-recipients 
      {stream-id: stream-id, recipient: recipient}
      (merge recipient-data {active: false})
    )
    
    ;; Update recipient count
    (map-set streams stream-id 
      (merge stream-data {recipient-count: (- (get recipient-count stream-data) u1)})
    )
    
    (ok true)
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

;; Get stream information
(define-read-only (get-stream (stream-id uint))
  (map-get? streams stream-id)
)

;; Get stream settings
(define-read-only (get-stream-settings (stream-id uint))
  (map-get? stream-settings stream-id)
)

;; Get recipient information
(define-read-only (get-recipient (stream-id uint) (recipient principal))
  (map-get? revenue-recipients {stream-id: stream-id, recipient: recipient})
)

;; Get available balance for recipient
(define-read-only (get-available-balance (stream-id uint) (recipient principal))
  (match (map-get? revenue-recipients {stream-id: stream-id, recipient: recipient})
    recipient-data (ok (- (get total-earned recipient-data) (get withdrawn recipient-data)))
    ERR_INVALID_RECIPIENT
  )
)

;; Get stream's undistributed balance
(define-read-only (get-undistributed-balance (stream-id uint))
  (match (map-get? streams stream-id)
    stream-data (ok (- (get total-revenue stream-data) (get total-distributed stream-data)))
    ERR_STREAM_NOT_FOUND
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-streams: (var-get total-streams),
    next-stream-id: (var-get next-stream-id),
    contract-fee-percentage: (var-get contract-fee-percentage),
    contract-fees-collected: (var-get contract-fees-collected)
  }
)

;; Check if address is authorized for stream
(define-read-only (is-authorized (stream-id uint) (address principal))
  (or 
    (is-eq address CONTRACT_OWNER)
    (is-stream-creator stream-id)
  )
)

;; =============================================================================
;; ADMIN FUNCTIONS
;; =============================================================================

;; Update contract fee percentage (only owner)
(define-public (set-contract-fee-percentage (new-percentage uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-percentage u1000) ERR_INVALID_PERCENTAGE) ;; Max 10%
    
    (var-set contract-fee-percentage new-percentage)
    (ok true)
  )
)

;; Withdraw contract fees (only owner)
(define-public (withdraw-contract-fees)
  (let (
    (fees-amount (var-get contract-fees-collected))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (> fees-amount u0) ERR_INSUFFICIENT_BALANCE)
    
    (var-set contract-fees-collected u0)
    
    (match (as-contract (stx-transfer? fees-amount tx-sender CONTRACT_OWNER))
      success (ok fees-amount)
      error ERR_WITHDRAWAL_FAILED
    )
  )
)

;; Emergency pause (only owner)
(define-public (emergency-pause-stream (stream-id uint))
  (let (
    (stream-data (unwrap! (map-get? streams stream-id) ERR_STREAM_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-stream-id stream-id) ERR_STREAM_NOT_FOUND)
    
    (map-set streams stream-id 
      (merge stream-data {active: false})
    )
    
    (ok true)
  )
)