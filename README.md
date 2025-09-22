# CrossChainStable

A cross-chain automated market maker (AMM) liquidity pool for Bitcoin-backed stablecoins on the Stacks blockchain. CrossChainStable enables efficient trading between different Bitcoin-backed stablecoins using a constant product formula (x * y = k) for price discovery and decentralized liquidity provision.

## Overview

CrossChainStable is designed to facilitate seamless trading between Bitcoin-backed stablecoins on Stacks while providing liquidity providers with yield opportunities through trading fees. The protocol implements a battle-tested AMM model with additional security features tailored for the Stacks ecosystem.

## Features

### Core AMM Functionality
- **Constant Product AMM**: Uses the proven x * y = k formula for automated price discovery
- **Dual Token Pool**: Supports trading pairs of Bitcoin-backed stablecoins
- **Liquidity Provision**: Users can provide liquidity and earn LP tokens representing their pool share
- **Trading Fees**: 0.3% trading fee collected from each swap operation

### Security Features
- **Slippage Protection**: Configurable minimum output amounts to protect against frontrunning
- **Emergency Controls**: Owner can pause contract operations during emergencies
- **Minimum Liquidity**: Prevents pool drainage with minimum liquidity requirements
- **Input Validation**: Comprehensive checks for zero amounts and invalid operations

### Advanced Features
- **Fee Collection**: Accumulated trading fees can be collected by the contract owner
- **LP Token Management**: Full fungible token implementation for liquidity provider shares
- **Pool Initialization**: Secure pool setup with initial liquidity requirements
- **Quote Functions**: Read-only functions for calculating swap outputs and LP token amounts

## Technical Specifications

### Smart Contract Details
- **Language**: Clarity
- **Blockchain**: Stacks
- **Standard**: SIP-010 (Fungible Token Standard)
- **Version**: 1.0.0

### Key Parameters
- **Trading Fee**: 30 basis points (0.3%)
- **Fee Denominator**: 10,000
- **Minimum Liquidity**: 1,000 units (locked permanently)

### Error Codes
- `401`: Unauthorized operation
- `402`: Insufficient balance
- `403`: Insufficient liquidity
- `404`: Slippage too high
- `405`: Zero amount provided
- `406`: Invalid token
- `407`: Pool not initialized
- `408`: Pool already initialized
- `409`: Below minimum liquidity requirement

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) v1.0+
- Node.js v18+
- npm or yarn

### Setup
1. Clone the repository:
```bash
git clone <repository-url>
cd CrossChainStable
```

2. Install dependencies:
```bash
cd CrossChainStable_contract
npm install
```

3. Verify installation:
```bash
clarinet check
```

## Usage Examples

### Initializing a Pool
```clarity
;; Initialize pool with initial liquidity
(contract-call? .CrossChainStable initialize-pool
  .token-a-contract
  .token-b-contract
  u1000000  ;; 1M token A
  u1000000) ;; 1M token B
```

### Adding Liquidity
```clarity
;; Add liquidity to existing pool
(contract-call? .CrossChainStable add-liquidity
  .token-a-contract
  .token-b-contract
  u100000   ;; desired amount A
  u100000   ;; desired amount B
  u95000    ;; minimum amount A (5% slippage)
  u95000)   ;; minimum amount B (5% slippage)
```

### Swapping Tokens
```clarity
;; Swap token A for token B
(contract-call? .CrossChainStable swap-a-for-b
  .token-a-contract
  .token-b-contract
  u10000    ;; amount A to swap
  u9500)    ;; minimum amount B out (5% slippage)
```

### Removing Liquidity
```clarity
;; Remove liquidity from pool
(contract-call? .CrossChainStable remove-liquidity
  .token-a-contract
  .token-b-contract
  u50000    ;; LP tokens to burn
  u45000    ;; minimum token A out
  u45000)   ;; minimum token B out
```

## Contract Functions

### Public Functions

#### Pool Management
- `initialize-pool`: Initialize the liquidity pool with two tokens (owner only)
- `add-liquidity`: Add liquidity to the pool and receive LP tokens
- `remove-liquidity`: Remove liquidity by burning LP tokens

#### Trading
- `swap-a-for-b`: Swap token A for token B
- `swap-b-for-a`: Swap token B for token A

#### Administrative
- `set-contract-enabled`: Enable/disable contract operations (owner only)
- `collect-fees`: Collect accumulated trading fees (owner only)

### Read-Only Functions

#### Pool Information
- `get-reserves`: Get current pool reserves for both tokens
- `get-pool-info`: Get comprehensive pool status and metrics
- `get-total-lp-supply`: Get total supply of LP tokens

#### User Information
- `get-lp-balance`: Get LP token balance for a specific user

#### Price Calculation
- `get-amount-out`: Calculate output amount for a given input
- `quote-lp-tokens`: Calculate LP tokens to receive for given token amounts

## Deployment Guide

### Local Development
1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy contracts:
```clarity
::deploy_contracts
```

3. Initialize your pool:
```clarity
(contract-call? .CrossChainStable initialize-pool ...)
```

### Testnet Deployment
1. Configure testnet settings in `settings/Testnet.toml`
2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment
1. Review all contract code and configurations
2. Configure mainnet settings in `settings/Mainnet.toml`
3. Deploy with proper security reviews:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

## Testing

Run the test suite:
```bash
npm test
```

Run tests with coverage:
```bash
npm run test:report
```

Watch mode for development:
```bash
npm run test:watch
```

## Security Considerations

### Auditing
- Ensure comprehensive security audit before mainnet deployment
- Review all mathematical calculations for overflow/underflow protection
- Validate slippage protection mechanisms

### Risk Factors
- **Impermanent Loss**: Liquidity providers face impermanent loss risk
- **Smart Contract Risk**: Standard smart contract security considerations apply
- **Oracle Dependencies**: Price discovery relies on trading activity
- **Centralization**: Contract owner has emergency controls

### Best Practices
- Always use slippage protection in frontend implementations
- Implement appropriate timeouts for transactions
- Monitor for unusual trading patterns
- Regularly update to latest security standards

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes with appropriate tests
4. Submit a pull request with detailed description

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions, issues, or contributions:
- Create an issue on GitHub
- Join our community discussions
- Review the documentation and examples

## Disclaimer

This software is provided "as is" without warranty. Users should conduct their own research and due diligence before using this protocol. Cryptocurrency trading involves substantial risk of loss.