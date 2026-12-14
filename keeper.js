/*
 * BinaryTreeReward Keeper
 * TRON Nile Testnet
 *
 * Install:
 * npm install tronweb dotenv
 *
 * IMPORTANT:
 * Never upload your .env file or private key to GitHub.
 */

require("dotenv").config();

const { TronWeb } = require("tronweb");

const NETWORK = process.env.TRON_NETWORK;
const PRIVATE_KEY = process.env.TRON_PRIVATE_KEY;
const CONTRACT_ADDRESS = process.env.CONTRACT_ADDRESS;
const API_KEY = process.env.TRON_API_KEY || "";

if (NETWORK !== "nile") {
    throw new Error("For safety, this keeper only allows TRON Nile.");
}

if (!PRIVATE_KEY || !CONTRACT_ADDRESS) {
    throw new Error(
        "Please configure TRON_PRIVATE_KEY and CONTRACT_ADDRESS in .env"
    );
}

const tronWeb = new TronWeb({
    fullHost: "https://nile.trongrid.io",
    privateKey: PRIVATE_KEY,
    headers: API_KEY
        ? { "TRON-PRO-API-KEY": API_KEY }
        : {}
});

if (!tronWeb.isAddress(CONTRACT_ADDRESS)) {
    throw new Error("Invalid contract address.");
}

const FEE_LIMIT = 100_000_000;
const BATCH_SIZE = 20;
const POLL_MS = 15000;

const ABI = [
    {
        "inputs": [],
        "name": "settlementActive",
        "outputs": [
            {
                "internalType": "bool",
                "name": "",
                "type": "bool"
            }
        ],
        "stateMutability": "view",
        "type": "function"
    },
    {
        "inputs": [],
        "name": "totalPendingRewards",
        "outputs": [
            {
                "internalType": "uint256",
                "name": "",
                "type": "uint256"
            }
        ],
        "stateMutability": "view",
        "type": "function"
    },
    {
        "inputs": [],
        "name": "startSettlement",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function"
    },
    {
        "inputs": [
            {
                "internalType": "uint256",
                "name": "batchSize",
                "type": "uint256"
            }
        ],
        "name": "processSettlement",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function"
    }
];

const sleep = (ms) =>
    new Promise(resolve => setTimeout(resolve, ms));

async function main() {
    const contract = await tronWeb.contract(
        ABI,
        CONTRACT_ADDRESS
    );

    console.log("--------------------------------");
    console.log("BinaryTreeReward Keeper Started");
    console.log("Network: TRON Nile Testnet");
    console.log("Contract:", CONTRACT_ADDRESS);
    console.log("--------------------------------");

    while (true) {
        try {
            const active =
                await contract.settlementActive().call();

            const pending = BigInt(
                (
                    await contract.totalPendingRewards().call()
                ).toString()
            );

            if (!active && pending > 0n) {
                console.log("Pending rewards detected.");
                console.log("Starting settlement...");

                const tx = await contract
                    .startSettlement()
                    .send({
                        feeLimit: FEE_LIMIT
                    });

                console.log("Settlement started:", tx);

            } else if (active) {
                console.log("Settlement is active.");
                console.log("Processing batch:", BATCH_SIZE);

                const tx = await contract
                    .processSettlement(BATCH_SIZE)
                    .send({
                        feeLimit: FEE_LIMIT
                    });

                console.log("Batch processed:", tx);

            } else {
                console.log("No pending rewards.");
            }

        } catch (error) {
            console.error(
                "Keeper error:",
                error.message || error
            );
        }

        await sleep(POLL_MS);
    }
}

main().catch(error => {
    console.error("Keeper stopped:", error);
    process.exit(1);
});
