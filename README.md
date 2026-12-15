BinaryTreeReward

Smart contract project for the TRON Nile Testnet.

Project Structure

Binary-System/
├── contracts/
│   ├── Binary.sol
│   └── Migrations.sol
│
├── migrations/
│   ├── 1_initial_migration.js
│   └── 2_deploy_binary.js
│
├── .github/
│   └── workflows/
│
├── keeper.js
├── deploy.js
├── tronbox-config.js
├── package.json
├── .env.example
├── .gitignore
└── README.md

Current Configuration

- Network: TRON Nile Testnet
- Token: TRC20 with 6 decimals
- Registration fee: 10 USDT
- Owner share: 4 USDT
- Reward reserve: 6 USDT per registration
- Maximum members: 50,000
- Maximum tree depth: 64
- Maximum reward levels: 14

Reward Rules

Each member can receive each reward level only once.

Level| Members required on each side| Reward
1| 1| 4 USDT
2| 3| 8 USDT
3| 7| 16 USDT
4| 15| 32 USDT
5| 31| 64 USDT
6| 63| 128 USDT
7| 127| 256 USDT
8| 255| 512 USDT
9| 511| 1,024 USDT
10| 1,023| 2,048 USDT
11| 2,047| 4,096 USDT
12| 4,095| 8,192 USDT
13| 8,191| 16,384 USDT
14| 16,383| 32,768 USDT

Registration

A member registers under a parent and selects an available left or right position.

The contract collects 10 USDT:

- 4 USDT is transferred to the owner.
- 6 USDT remains in the contract as the reward reserve.

Automatic Rewards

When a member completes a reward level, the contract attempts to transfer the reward directly to that member's wallet.

There is no member withdrawal function and no keeper-based reward settlement.

If the contract does not have enough USDT for a triggered reward, the registration transaction reverts. This means the registration and its related transfers are cancelled.

Environment Variables

Copy ".env.example" to ".env" and enter the required values locally.

Never commit ".env" or expose private keys.

Required variables:

TRON_NETWORK=nile
TRON_DEPLOYER_PRIVATE_KEY=YOUR_NEW_DEPLOYER_PRIVATE_KEY
USDT_TOKEN_ADDRESS_NILE=YOUR_NILE_TEST_TOKEN_ADDRESS
CONTRACT_ADDRESS=YOUR_NILE_CONTRACT_ADDRESS
TRON_API_KEY=YOUR_TRONGRID_API_KEY

The deployer private key is required for deployment. The monitoring script does not need a private key.

Installation

npm install

Compilation

npm run compile

Deployment

npm run deploy

Deployment is currently configured for the TRON Nile Testnet.

Monitoring

npm start

The monitoring script reads contract information every 30 seconds. It does not send transactions or pay rewards.

Security Notice

This project is a development draft and has not been independently audited.

The reward model depends on future registrations and available contract reserves. There is no guarantee that the reserve will always cover every triggered reward.

Do not use real funds before thorough testing, mathematical review, and an independent security audit.
