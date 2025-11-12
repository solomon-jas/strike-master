# StrikeMaster: Decentralized Options Protocol

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Stacks](https://img.shields.io/badge/Stacks-Clarity-purple.svg)](https://clarity-lang.org/)
[![Version](https://img.shields.io/badge/Version-1.0.0-blue.svg)]()

A sophisticated financial derivatives platform enabling trustless options trading with automated collateral management, premium calculations, and exercise mechanics on the Stacks blockchain.

## 🚀 Overview

StrikeMaster is an institutional-grade decentralized options protocol that facilitates the creation, trading, and settlement of European-style options contracts. The protocol features integrated price oracle feeds, multi-token support, and comprehensive risk management systems.

### Key Features

- **European-Style Options**: Support for both CALL and PUT options
- **Automated Collateral Management**: Smart contract-enforced collateral requirements
- **Price Oracle Integration**: Real-time price feeds for accurate settlements
- **Multi-Token Support**: SIP-010 compliant token compatibility
- **Risk Management**: Comprehensive validation and safety checks
- **Trustless Settlement**: Automated exercise and payout mechanisms

## 📋 Table of Contents

- [Architecture](#architecture)
- [Contract Interface](#contract-interface)
- [Getting Started](#getting-started)
- [Usage Examples](#usage-examples)
- [Testing](#testing)
- [Security](#security)
- [API Reference](#api-reference)
- [Contributing](#contributing)
- [License](#license)

## 🏗️ Architecture

### Core Components

1. **Options Registry**: Central mapping of all option contracts
2. **User Positions**: Portfolio tracking for writers and holders
3. **Price Oracle**: Market data feeds for underlying assets
4. **Token Whitelist**: Approved collateral asset management
5. **Collateral Management**: Automated escrow and settlement system

### Option Lifecycle

```
1. Write Option → 2. Buy Option → 3. Exercise Option → 4. Settlement
     ↓               ↓               ↓                ↓
  Lock Collateral  Pay Premium   Calculate Payout  Distribute Funds
```

## 📄 Contract Interface

### Core Functions

#### `write-option`

Creates a new options contract with specified parameters.

```clarity
(define-public (write-option
  (token <sip-010-trait>)
  (collateral-amount uint)
  (strike-price uint)
  (premium uint)
  (expiry uint)
  (option-type (string-ascii 4)) ;; "CALL" or "PUT"
))
```

#### `buy-option`

Purchases an existing options contract by paying the premium.

```clarity
(define-public (buy-option
  (token <sip-010-trait>)
  (option-id uint)
))
```

#### `exercise-option`

Executes an options contract at current market price.

```clarity
(define-public (exercise-option
  (token <sip-010-trait>)
  (option-id uint)
))
```

### Administrative Functions

#### `update-price-feed`

Updates oracle price feeds (owner-only).

```clarity
(define-public (update-price-feed
  (symbol (string-ascii 10))
  (price uint)
  (timestamp uint)
))
```

#### `set-approved-token`

Manages token whitelist for approved collateral assets.

```clarity
(define-public (set-approved-token
  (token principal)
  (approved bool)
))
```

### Read-Only Functions

#### `get-option`

Retrieves complete option contract details.

```clarity
(define-read-only (get-option (option-id uint)))
```

#### `get-user-position`

Fetches user's complete trading position.

```clarity
(define-read-only (get-user-position (user principal)))
```

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) CLI tool
- Node.js (v16 or higher)
- Basic understanding of Stacks and Clarity

### Installation

1. Clone the repository:

```bash
git clone https://github.com/perebo-sp/strike-master.git
cd strike-master
```

2. Install dependencies:

```bash
npm install
```

3. Check contract syntax:

```bash
clarinet check
```

4. Run tests:

```bash
npm test
```

### Development Setup

```bash
# Format code
clarinet fmt

# Check contracts
clarinet check

# Run tests
clarinet test

# Start local devnet
clarinet integrate
```

## 💡 Usage Examples

### Writing a Call Option

```clarity
;; Write a BTC call option with $50,000 strike price
(contract-call? .strike-master write-option
  .wrapped-btc        ;; Collateral token
  u5000000000        ;; Collateral amount (50,000 with 6 decimals)
  u5000000000        ;; Strike price ($50,000)
  u100000000         ;; Premium (1,000 tokens)
  u144000            ;; Expiry (1000 blocks from now)
  "CALL"             ;; Option type
)
```

### Buying an Option

```clarity
;; Buy option with ID 1
(contract-call? .strike-master buy-option
  .wrapped-btc       ;; Payment token
  u1                 ;; Option ID
)
```

### Exercising an Option

```clarity
;; Exercise option with ID 1
(contract-call? .strike-master exercise-option
  .wrapped-btc       ;; Settlement token
  u1                 ;; Option ID
)
```

## 🧪 Testing

The protocol includes comprehensive test coverage:

```bash
# Run all tests
npm test

# Run specific test file
npx vitest tests/strike-master.test.ts

# Run tests in watch mode
npx vitest --watch
```

### Test Coverage Areas

- ✅ Option creation and validation
- ✅ Premium payment and ownership transfer
- ✅ Exercise mechanics for calls and puts
- ✅ Collateral management and settlement
- ✅ Oracle price feed integration
- ✅ Administrative functions
- ✅ Error handling and edge cases

## 🔒 Security

### Security Features

1. **Comprehensive Validation**: All inputs are thoroughly validated
2. **Collateral Requirements**: Enforced minimum collateral based on option type
3. **Access Control**: Owner-only administrative functions
4. **Oracle Protection**: Timestamp and price validation
5. **Critical Asset Protection**: Prevents removal of essential tokens/symbols

### Error Codes

| Code | Description |
|------|-------------|
| 1000 | Not Authorized |
| 1001 | Insufficient Balance |
| 1002 | Invalid Expiry |
| 1003 | Invalid Strike Price |
| 1004 | Option Not Found |
| 1005 | Option Expired |
| 1006 | Insufficient Collateral |
| 1007 | Already Exercised |
| 1008 | Invalid Premium |
| 1009 | Invalid Token |
| 1010 | Invalid Symbol |
| 1011 | Invalid Timestamp |
| 1012 | Invalid Address |
| 1013 | Zero Address |
| 1014 | Empty Symbol |

### Security Best Practices

- Always validate token contracts before trading
- Check option expiry before exercise
- Verify collateral requirements before writing options
- Use appropriate slippage protection for exercise operations

## 📚 API Reference

### Data Structures

#### Option Contract

```clarity
{
  writer: principal,
  holder: (optional principal),
  collateral-amount: uint,
  strike-price: uint,
  premium: uint,
  expiry: uint,
  is-exercised: bool,
  option-type: (string-ascii 4),
  state: (string-ascii 9)
}
```

#### User Position

```clarity
{
  written-options: (list 10 uint),
  held-options: (list 10 uint),
  total-collateral-locked: uint
}
```

#### Price Feed

```clarity
{
  price: uint,
  timestamp: uint,
  source: principal
}
```

### Constants

- **Protocol Fee Cap**: 10% (1000 basis points)
- **Maximum Positions**: 10 options per user
- **Supported Option Types**: "CALL", "PUT"
- **Option States**: "ACTIVE", "EXPIRED", "EXERCISED"

## 🤝 Contributing

We welcome contributions to the StrikeMaster protocol! Please follow these guidelines:

### Development Process

1. Fork the repository
2. Create a feature branch: `git checkout -b feature/your-feature`
3. Write tests for your changes
4. Ensure all tests pass: `npm test`
5. Format your code: `clarinet fmt`
6. Submit a pull request

### Code Standards

- Follow Clarity best practices
- Include comprehensive test coverage
- Document all public functions
- Use descriptive variable names
- Add inline comments for complex logic

### Reporting Issues

Please report bugs and feature requests through GitHub Issues with:

- Clear description of the problem
- Steps to reproduce
- Expected vs actual behavior
- Environment details (Clarinet version, OS)

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
