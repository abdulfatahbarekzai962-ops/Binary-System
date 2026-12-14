# Binary-System

## Tron Smart Contract Deployment

A binary referral reward system built on the TRON blockchain using Solidity and USDT TRC20.

## Project Structure

```text
Binary-System/
│
├── contracts/
│   └── Binary.sol
│
├── keeper.js
├── package.json
├── .env.example
├── .gitignore
└── README.md
```

## Smart Contract Information

- Contract Name: BinaryTreeReward
- Blockchain: TRON
- Token: USDT TRC20
- Token Decimals: 6
- Registration Fee: 10 USDT
- Owner Share: 4 USDT
- Reward Reserve: 6 USDT
- Maximum Members: 50,000
- Maximum Tree Depth: 64

## Binary Tree Structure

Each member has:
- One direct parent
- One left child
- One right child

The contract tracks all descendants on the left and right sides.

## Reward Levels

| Level | Required Members | Reward |
|---|---:|---:|
| 1 | 2 | 4 USDT |
| 2 | 6 | 8 USDT |
| 3 | 14 | 16 USDT |
| 4 | 30 | 32 USDT |
| 5 | 62 | 64 USDT |
| 6 | 126 | 128 USDT |
| 7 | 254 | 256 USDT |
| 8 | 510 | 512 USDT |
| 9 | 1022 | 1024 USDT |
| 10 | 2046 | 2048 USDT |
| 11 | 4094 | 4096 USDT |
| 12 | 8190 | 8192 USDT |
| 13 | 16382 | 16384 USDT |
| 14 | 32766 | 32768 USDT |

Each reward level is payable only once per member.

## Keeper System

The Keeper is responsible for automatic reward settlement.

Main functions:

1. Monitor pending rewards.
2. Start settlement.
3. Process payments in batches of up to 20 recipients.
4. Continue processing until settlement is complete.

The Keeper requires a wallet with TRX for network transaction fees.

## Environment Variables

The `.env` file contains:

- TRON_NETWORK
- TRON_PRIVATE_KEY
- CONTRACT_ADDRESS
- TRON_API_KEY

Never upload private keys or `.env` files to GitHub.

## Installation

Install dependencies:

```bash
npm install
```

Start Keeper:

```bash
npm start
```

## Development Status

Project is under development.

The contract and Keeper must be compiled, tested and reviewed before deployment.

Initial testing must take place on the TRON Nile Testnet.

## Security Notice

This software has not been independently audited.

Do not use real funds or deploy to the TRON Mainnet until testing and security review are complete.
