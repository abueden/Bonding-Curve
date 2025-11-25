# Bonding Curve Token Protocol

A Clarity smart contract implementing an automated market maker (AMM) with continuous pricing through a bonding curve mechanism.

## Overview

This protocol creates a fungible token with dynamic pricing based on token supply. As more tokens are minted, the price increases linearly according to a configurable slope parameter. This creates an automated market maker that doesn't require external liquidity providers.

## Features

- **Automated Pricing**: Token price automatically adjusts based on supply using a linear bonding curve
- **Buy/Sell Mechanism**: Users can mint tokens by paying into the reserve or burn tokens to receive payouts
- **Order Tracking**: Complete order history with unique hashes for both buy and sell transactions
- **Curator System**: Admin can designate trusted curators for additional functionality
- **Market Controls**: Admin can pause/resume trading and adjust curve parameters
- **SIP-010 Compatible**: Implements standard fungible token trait for interoperability

## Token Information

- **Name**: BondingCurve (configurable)
- **Symbol**: BCT (configurable)
- **Decimals**: 6
- **Initial Supply**: 5,000,000,000,000 tokens (minted to admin)

## Key Functions

### Read-Only Functions

- `get-name()`: Returns token name
- `get-symbol()`: Returns token ticker symbol
- `get-decimals()`: Returns decimal places
- `get-balance(principal)`: Returns balance for an address
- `get-total-supply()`: Returns current token supply
- `get-reserve()`: Returns current reserve balance
- `calculate-price(supply)`: Calculate token price at given supply level
- `is-market-open()`: Check if trading is enabled
- `check-curator(principal)`: Verify if address is a curator

### Public Functions

#### Trading Functions

**`buy-tokens(payment, market-type, payment-ref)`**
- Mint new tokens by paying into the reserve
- Parameters:
  - `payment`: Amount paid (in base units)
  - `market-type`: Market identifier (must be > 0)
  - `payment-ref`: Payment reference hash (64 bytes)
- Returns: Order hash (buff 32)

**`sell-tokens(tokens, market-type)`**
- Burn tokens and receive payout from reserve
- Parameters:
  - `tokens`: Number of tokens to sell
  - `market-type`: Market identifier
- Returns: Success boolean

**`transfer(tokens, from, to, note)`**
- Transfer tokens between addresses
- Includes optional memo field for transaction notes

#### Admin Functions

**`designate-curator(curator)`**
- Grant curator status to an address

**`revoke-curator(curator)`**
- Remove curator status from an address

**`toggle-market()`**
- Enable or disable trading

**`update-metadata(new-uri)`**
- Update token metadata URI

**`adjust-curve(new-slope)`**
- Modify the bonding curve slope parameter

## Bonding Curve Mechanics

The protocol uses a simple linear bonding curve:

```
Price = Supply × Slope
```

- **Default Slope**: 1,000,000
- When buying tokens: New tokens are minted and payment goes to reserve
- When selling tokens: Tokens are burned and payout comes from reserve
- Current implementation: 1:1 token-to-payment ratio (simplified for demonstration)

## Order System

Each buy/sell transaction creates a unique order with:
- **Order Hash**: SHA256 hash of (sender + amount + sequence)
- **Duplicate Prevention**: Each order hash can only be used once per market type
- **Order History**: Complete record stored on-chain including:
  - Buyer/seller address
  - Token amounts
  - Payment details
  - Block height timestamp
  - Settlement status

## Error Codes

- `u300`: Not authorized
- `u301`: Below minimum (insufficient reserve)
- `u302`: Invalid input
- `u303`: Market closed
- `u304`: Already a curator
- `u305`: Not a curator
- `u306`: Bad address (cannot use contract address)
- `u307`: Duplicate transaction

## Security Features

- **Admin Controls**: Key functions restricted to contract deployer
- **Address Validation**: Prevents transfers to contract address
- **Duplicate Prevention**: Order hashes ensure transaction uniqueness
- **Reserve Protection**: Sells cannot exceed available reserve balance

## Deployment

The contract initializes with:
1. 5 trillion tokens minted to admin address
2. Matching reserve balance set to 5 trillion
3. Trading enabled by default
4. Default curve slope of 1,000,000

## Usage Example

```clarity
;; Buy tokens
(contract-call? .bonding-curve buy-tokens u1000000 u1 0x1234...)

;; Sell tokens
(contract-call? .bonding-curve sell-tokens u500000 u1)

;; Transfer tokens
(contract-call? .bonding-curve transfer u100 tx-sender 'SP2C2YFP12AJZB4MABJBAJ55XECVS7E4PMMZ89YZR none)

;; Check price
(contract-call? .bonding-curve calculate-price u1000000000)
```

## Development Notes

- The current pricing model uses a simplified 1:1 ratio for demonstration
- Production implementations should implement more sophisticated bonding curve math
- Consider adding slippage protection for larger trades
- Market type parameter allows for multiple market configurations