Binary-System

A binary referral reward system built on the TRON blockchain using Solidity and USDT TRC20.

Project Structure

Binary-System/
│
├── contracts/
│   └── Binary.sol
│
├── deploy.js
├── keeper.js
├── package.json
├── .env.example
├── .gitignore
└── README.md

Smart Contract Information

- Contract Name: "BinaryTreeReward"
- Blockchain: TRON
- Development Network: Nile Testnet
- Token: TRC20 (6 decimals)
- Registration Fee: 10 USDT
- Owner Share: 4 USDT
- Reward Reserve: 6 USDT
- Maximum Members: 50,000
- Maximum Tree Depth: 64

Binary Tree Structure

Each member has:

- One direct parent
- One left position
- One right position

The contract tracks descendants on both sides of the binary tree.

Reward Levels

Level| Required Members| Reward
1| 2| 4 USDT
2| 6| 8 USDT
3| 14| 16 USDT
4| 30| 32 USDT
5| 62| 64 USDT
6| 126| 128 USDT
7| 254| 256 USDT
8| 510| 512 USDT
9| 1,022| 1,024 USDT
10| 2,046| 2,048 USDT
11| 4,094| 4,096 USDT
12| 8,190| 8,192 USDT
13| 16,382| 16,384 USDT
14| 32,766| 32,768 USDT

Each reward level can be paid only once per member.

Rewards are subject to available contract funds. They are not guaranteed profits.

Automatic Keeper System

The Keeper is an external JavaScript service responsible for automatic settlement.

Its responsibilities:

- Monitor pending rewards.
- Start reward settlement.
- Process payments in batches of up to 20 recipients.
- Continue processing until the settlement is completed.

The Keeper wallet requires TRX to pay network transaction fees.

Two-Queue Settlement System

The contract is designed to use two separate reward queues:

1. Current Queue: Rewards included in the active settlement.
2. Next Queue: New rewards generated while settlement is running.

New registrations remain enabled during settlement.

The settlement ratio is determined when a settlement starts. Unpaid reward balances are intended to carry forward to a later settlement.

The exact accounting and payment behavior must be verified through testing before deployment.

Environment Variables

Create a private ".env" file using ".env.example" as a template.

Required variables:

TRON_NETWORK=nile

TRON_DEPLOYER_PRIVATE_KEY=YOUR_DEPLOYER_PRIVATE_KEY

TRON_PRIVATE_KEY_KEEPER=YOUR_KEEPER_PRIVATE_KEY

USDT_TOKEN_ADDRESS_NILE=YOUR_NILE_TEST_TOKEN_ADDRESS

CONTRACT_ADDRESS=YOUR_NILE_CONTRACT_ADDRESS

TRON_API_KEY=YOUR_TRONGRID_API_KEY

Important:

- "TRON_DEPLOYER_PRIVATE_KEY" is used by "deploy.js".
- "TRON_PRIVATE_KEY_KEEPER" is used by "keeper.js".
- Never upload ".env" to GitHub.
- Never share private keys publicly.
- ".env.example" must contain placeholders, not real private keys.

Installation

Install dependencies:

npm install

Deployment

The deployment command is:

npm run deploy

Deployment must only be performed after compilation, testing and review.

Start Keeper

The Keeper command is:

npm start

The Keeper must run continuously and have sufficient TRX for network fees.

Development Status

This project is under development.

Before deployment, the following work is required:

- Solidity compilation and error checking.
- Contract logic and accounting review.
- Two-queue settlement testing.
- Keeper and contract ABI verification.
- Testnet registration and payment tests.
- Security review.

Initial testing must take place on the TRON Nile Testnet.

Security Notice

This software has not been independently audited.

Do not use real funds or deploy to TRON Mainnet until all testing and security reviews are complete.

There is no guarantee that the contract will always have enough funds to pay every pending reward.
