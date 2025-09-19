# Streaming Revenue Split Smart Contract

## Overview

This Clarity smart contract provides a comprehensive solution for managing revenue splits in streaming platforms. It allows creators to set up revenue streams with multiple recipients, automatically distribute earnings based on predefined percentages, and manage withdrawals securely.

## Features

### Core Functionality
- Create revenue streams with multiple recipients
- Automatic revenue distribution based on percentage allocations
- Secure withdrawal system with minimum payout thresholds
- Stream management and settings configuration
- Recipient management (add, update, remove)
- Contract fee collection system

### Security Features
- Authorization checks for stream creators
- Input validation for all parameters
- Safe arithmetic operations with overflow protection
- Emergency pause functionality for administrators
- Comprehensive error handling

## Contract Constants

### Error Codes
- `ERR_NOT_AUTHORIZED (100)` - Unauthorized access attempt
- `ERR_INVALID_PERCENTAGE (101)` - Invalid percentage value
- `ERR_STREAM_NOT_FOUND (102)` - Stream does not exist
- `ERR_ALREADY_EXISTS (103)` - Resource already exists
- `ERR_INSUFFICIENT_BALANCE (104)` - Insufficient balance for operation
- `ERR_INVALID_RECIPIENT (105)` - Invalid recipient address
- `ERR_PERCENTAGE_OVERFLOW (106)` - Percentage total exceeds 100%
- `ERR_EMPTY_RECIPIENTS (107)` - No recipients provided
- `ERR_STREAM_INACTIVE (108)` - Stream is not active
- `ERR_WITHDRAWAL_FAILED (109)` - Withdrawal transaction failed
- `ERR_INVALID_AMOUNT (110)` - Invalid amount specified
- `ERR_INVALID_TITLE (111)` - Invalid stream title
- `ERR_INVALID_PAYOUT (112)` - Invalid payout amount
- `ERR_INVALID_FREQUENCY (113)` - Invalid distribution frequency

### Limits and Constraints
- Maximum percentage: 10,000 basis points (100%)
- Minimum percentage: 1 basis point (0.01%)
- Maximum recipients per stream: 50
- Maximum title length: 256 characters
- Minimum payout: 1 micro-STX
- Maximum payout: 1,000,000,000 micro-STX (10,000 STX)
- Distribution frequency range: 1-52,560 blocks

## Data Structures

### Stream
```clarity
{
  creator: principal,
  title: string-ascii,
  total-revenue: uint,
  total-distributed: uint,
  recipient-count: uint,
  active: bool,
  created-at: uint
}
```

### Revenue Recipient
```clarity
{
  percentage: uint,
  total-earned: uint,
  withdrawn: uint,
  active: bool
}
```

### Stream Settings
```clarity
{
  auto-distribute: bool,
  minimum-payout: uint,
  distribution-frequency: uint,
  last-distribution: uint
}
```

## Public Functions

### Stream Management

#### `create-stream`
Creates a new revenue stream with specified recipients and settings.

**Parameters:**
- `title` (string-ascii 256): Stream title
- `recipients` (list): List of recipient data with percentages
- `auto-distribute` (bool): Enable automatic distribution
- `minimum-payout` (uint): Minimum withdrawal amount

**Returns:** Stream ID on success

#### `update-stream-settings`
Updates settings for an existing stream (creator only).

**Parameters:**
- `stream-id` (uint): Target stream ID
- `auto-distribute` (optional bool): Auto-distribution setting
- `minimum-payout` (optional uint): Minimum payout amount
- `distribution-frequency` (optional uint): Distribution frequency in blocks

#### `deactivate-stream`
Deactivates a stream (creator only).

**Parameters:**
- `stream-id` (uint): Target stream ID

### Revenue Management

#### `add-revenue`
Adds revenue to a stream and optionally auto-distributes.

**Parameters:**
- `stream-id` (uint): Target stream ID
- `amount` (uint): Revenue amount in micro-STX

#### `distribute-revenue`
Manually distributes revenue to recipients (creator only).

**Parameters:**
- `stream-id` (uint): Target stream ID
- `amount` (uint): Amount to distribute

### Withdrawals

#### `withdraw-earnings`
Withdraws available earnings for the calling recipient.

**Parameters:**
- `stream-id` (uint): Target stream ID

#### `batch-withdraw`
Withdraws earnings from multiple streams in a single transaction.

**Parameters:**
- `stream-ids` (list): List of stream IDs

### Recipient Management

#### `add-recipient`
Adds a new recipient to an existing stream (creator only).

**Parameters:**
- `stream-id` (uint): Target stream ID
- `recipient` (principal): Recipient address
- `percentage` (uint): Allocation percentage

#### `update-recipient-percentage`
Updates a recipient's percentage allocation (creator only).

**Parameters:**
- `stream-id` (uint): Target stream ID
- `recipient` (principal): Recipient address
- `new-percentage` (uint): New percentage allocation

#### `remove-recipient`
Removes a recipient from a stream (creator only).

**Parameters:**
- `stream-id` (uint): Target stream ID
- `recipient` (principal): Recipient address

## Read-Only Functions

### `get-stream`
Returns stream information for a given stream ID.

### `get-stream-settings`
Returns settings for a specific stream.

### `get-recipient`
Returns recipient information for a stream and address.

### `get-available-balance`
Returns available withdrawal balance for a recipient.

### `get-undistributed-balance`
Returns undistributed revenue balance for a stream.

### `get-contract-stats`
Returns global contract statistics.

### `is-authorized`
Checks if an address is authorized to manage a stream.

## Admin Functions

### `set-contract-fee-percentage`
Updates the contract fee percentage (owner only).

**Parameters:**
- `new-percentage` (uint): New fee percentage (max 10%)

### `withdraw-contract-fees`
Withdraws collected contract fees (owner only).

### `emergency-pause-stream`
Emergency pause for a specific stream (owner only).

**Parameters:**
- `stream-id` (uint): Target stream ID