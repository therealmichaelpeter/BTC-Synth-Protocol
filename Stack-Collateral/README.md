# SynthStack: Collateralized Synthetic Asset Protocol

## Overview

SynthStack is a decentralized protocol built on the Stacks blockchain that enables users to mint synthetic assets by locking STX as collateral. The protocol tracks real-world asset prices through oracle feeds while maintaining overcollateralization to ensure system solvency and liquidation safety.

## Core Features

- Mint synthetic assets backed by STX collateral
- Overcollateralized positions (150% minimum collateralization ratio)
- Oracle-based price feeds for accurate asset valuation
- Governance system for protocol parameter management
- Fee structure for minting, redemption, and liquidations
- Emergency pause mechanism for critical situations
- Position management with cooldown periods to prevent flash loan attacks

## Key Constants

### Collateralization
- Minimum collateral ratio: 150% (1.5x overcollateralization)

### Position Limits
- Minimum synthetic mint amount: 100,000,000 microSTX (100 STX)
- Maximum synthetic mint amount: 10,000,000,000,000 microSTX (10,000,000 STX)

### Time Parameters
- Maximum price age: 144 blocks (approximately 24 hours)
- Maximum cooldown period: 1,008 blocks (approximately 1 week)

### Default Fee Rates (in basis points)
- Minting fee: 50 basis points (0.5%)
- Redemption fee: 25 basis points (0.25%)
- Liquidation penalty: 500 basis points (5%)

## Error Codes

- `ERR-OWNER-RESTRICTED (u100)`: Operation restricted to contract owner
- `ERR-COLLATERAL-INSUFFICIENT (u101)`: Insufficient collateral provided
- `ERR-MINT-BELOW-MINIMUM (u102)`: Mint amount below minimum threshold
- `ERR-MINT-ABOVE-MAXIMUM (u103)`: Mint amount exceeds maximum threshold
- `ERR-ASSET-NOT-SUPPORTED (u104)`: Asset not registered in protocol
- `ERR-COLLATERAL-RATIO-UNSAFE (u105)`: Collateral ratio below minimum
- `ERR-POSITION-NOT-FOUND (u106)`: Position does not exist
- `ERR-UNAUTHORIZED-ACCESS (u107)`: Caller lacks required permissions
- `ERR-PRICE-DATA-STALE (u108)`: Price data exceeds freshness requirement
- `ERR-TRANSFER-OPERATION-FAILED (u109)`: STX transfer failed
- `ERR-POSITION-STILL-ACTIVE (u110)`: Position must be closed first
- `ERR-FEE-RATE-INVALID (u111)`: Fee rate outside acceptable range
- `ERR-GOVERNOR-RESTRICTED (u112)`: Operation requires governance authorization
- `ERR-ORACLE-RESTRICTED (u113)`: Operation requires oracle authorization
- `ERR-CONTRACT-PAUSED (u114)`: Protocol is currently paused
- `ERR-COOLDOWN-NOT-ELAPSED (u115)`: Required time delay not met
- `ERR-INVALID-PARAMETER (u116)`: Invalid parameter provided

## Core Functions

### Administrative Functions

#### authorize-governance-address
Grants governance privileges to an address for modifying protocol parameters.

**Parameters:**
- `governor-address`: Principal to authorize

**Access:** Contract owner only

#### revoke-governance-authorization
Removes governance privileges from an address.

**Parameters:**
- `governor-address`: Principal to revoke

**Access:** Contract owner only

#### authorize-oracle-address
Grants price update authority to an oracle address.

**Parameters:**
- `oracle-address`: Principal to authorize

**Access:** Contract owner only

#### revoke-oracle-authorization
Removes oracle authorization from an address.

**Parameters:**
- `oracle-address`: Principal to revoke

**Access:** Contract owner only

#### modify-pause-state
Enables or disables all protocol operations for emergency situations.

**Parameters:**
- `should-pause`: Boolean indicating pause state

**Access:** Governance authorized addresses

#### adjust-fee-parameters
Modifies protocol fee rates within acceptable ranges.

**Parameters:**
- `updated-minting-fee`: New minting fee (max 500 basis points)
- `updated-redemption-fee`: New redemption fee (max 500 basis points)
- `updated-liquidation-penalty`: New liquidation penalty (max 1000 basis points)

**Access:** Governance authorized addresses

#### adjust-cooldown-parameters
Modifies time delay requirements for position operations.

**Parameters:**
- `updated-redemption-cooldown`: New cooldown period in blocks

**Access:** Governance authorized addresses

#### transfer-accumulated-fees
Transfers accumulated protocol fees to a specified recipient.

**Parameters:**
- `recipient-address`: Principal to receive fees

**Access:** Contract owner only

#### register-synthetic-asset
Registers a new synthetic asset type in the protocol.

**Parameters:**
- `asset-identifier`: String identifier for the asset (max 10 characters)
- `decimal-precision`: Decimal precision (6-18)

**Access:** Contract owner only

### Oracle Functions

#### submit-price-update
Updates the price feed data for a synthetic asset.

**Parameters:**
- `asset-identifier`: String identifier for the asset
- `new-price-value`: New price value

**Access:** Oracle authorized addresses

**Requirements:**
- Asset must be enabled
- Price must be greater than 0
- Price must be less than 1,000,000,000,000,000,000

### Position Management Functions

#### create-synthetic-position
Creates or expands a collateralized synthetic position.

**Parameters:**
- `asset-identifier`: String identifier for the asset
- `collateral-deposit-amount`: Amount of STX to deposit as collateral
- `synthetic-mint-amount`: Amount of synthetic assets to mint

**Requirements:**
- Protocol must not be paused
- Collateral amount must be greater than 0
- Synthetic amount must be between minimum and maximum limits
- Resulting collateral ratio must be at least 150%
- Asset must be enabled

#### deposit-additional-collateral
Increases collateral in an existing position.

**Parameters:**
- `asset-identifier`: String identifier for the asset
- `additional-amount`: Amount of STX to add as collateral

**Requirements:**
- Protocol must not be paused
- Position must exist
- Additional amount must be greater than 0

#### burn-synthetic-assets
Burns synthetic assets and withdraws proportional collateral.

**Parameters:**
- `asset-identifier`: String identifier for the asset
- `synthetic-burn-amount`: Amount of synthetic assets to burn

**Requirements:**
- Protocol must not be paused
- Cooldown period must have elapsed since last modification
- Burn amount must not exceed minted amount
- Position must exist

**Returns:**
- `synthetic-amount-burned`: Amount of synthetics burned
- `collateral-amount-returned`: Net collateral returned after fees
- `redemption-fee-charged`: Fee charged for redemption

### Read-Only Functions

#### fetch-current-asset-price
Retrieves current price ensuring data freshness.

**Parameters:**
- `asset-identifier`: String identifier for the asset

**Returns:**
- `current-price-value`: Current price
- `block-height-updated`: Block height of last update

#### compute-fee-amount
Calculates fee amount from principal using basis points.

**Parameters:**
- `principal-amount`: Base amount
- `fee-basis-points`: Fee rate in basis points

#### compute-position-health-ratio
Calculates the collateralization health ratio of a position.

**Parameters:**
- `collateral-locked`: Amount of locked collateral
- `synthetic-minted`: Amount of minted synthetics
- `asset-current-price`: Current asset price

#### check-governance-authorization
Verifies if caller has governance privileges.

#### check-oracle-authorization
Verifies if caller has oracle privileges.

#### fetch-user-position
Retrieves position data for a specific user and asset.

**Parameters:**
- `user-address`: Principal of the position owner
- `asset-identifier`: String identifier for the asset

#### fetch-position-details
Gets detailed position information including timestamps.

**Parameters:**
- `user-address`: Principal of the position owner
- `asset-identifier`: String identifier for the asset

#### evaluate-position-health
Calculates and returns current collateralization ratio for a position.

**Parameters:**
- `user-address`: Principal of the position owner
- `asset-identifier`: String identifier for the asset

#### retrieve-asset-configuration
Retrieves synthetic asset configuration.

**Parameters:**
- `asset-identifier`: String identifier for the asset

#### retrieve-asset-statistics
Retrieves aggregate statistics for an asset.

**Parameters:**
- `asset-identifier`: String identifier for the asset

#### retrieve-current-price-data
Retrieves current price data for an asset.

**Parameters:**
- `asset-identifier`: String identifier for the asset

#### fetch-total-protocol-revenue
Returns total accumulated protocol fees.

#### fetch-fee-rate-configuration
Returns all current fee rate configurations.

#### fetch-protocol-configuration
Returns all protocol configuration parameters.

## Data Structures

### Collateralized Position
```
{
  locked-collateral-amount: uint,
  minted-synthetic-amount: uint,
  position-opened-at-block: uint,
  position-modified-at-block: uint
}
```

### Asset Configuration
```
{
  currently-enabled: bool,
  decimal-precision: uint
}
```

### Price Feed Data
```
{
  current-price-value: uint,
  block-height-updated: uint,
  oracle-provider-address: principal
}
```

### Aggregate Statistics
```
{
  sum-of-locked-collateral: uint,
  sum-of-minted-synthetics: uint
}
```

## Security Features

1. **Overcollateralization**: All positions must maintain at least 150% collateral ratio
2. **Price Freshness**: Oracle prices expire after 144 blocks to prevent stale data usage
3. **Cooldown Periods**: Redemptions require waiting period to prevent flash loan attacks
4. **Emergency Pause**: Protocol can be paused in critical situations
5. **Authorization Controls**: Separate authorization for governance and oracle operations
6. **Fee Collection**: Protocol collects fees on minting and redemption operations

## Usage Example

### Creating a Position

1. Register a synthetic asset (owner only)
2. Authorize oracle addresses to submit price updates
3. Oracle submits current price for the asset
4. User calls `create-synthetic-position` with desired collateral and synthetic amount
5. System validates collateral ratio and processes the transaction

### Burning Synthetics

1. User waits for cooldown period to elapse
2. User calls `burn-synthetic-assets` with amount to burn
3. System calculates proportional collateral return
4. Collateral is returned minus redemption fees.