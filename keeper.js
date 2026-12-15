/*
 * BinaryTreeReward Keeper
 * TRON Nile Testnet
 *
 * Install:
 * npm install tronweb dotenv
 *
 * IMPORTANT:
 * Never upload .env or private keys to GitHub.
 */

require("dotenv").config();

const { TronWeb } = require("tronweb");

// ==================================
// Configuration
// ==================================

const NETWORK = process.env.TRON_NETWORK;
const PRIVATE_KEY = process.env.TRON_PRIVATE_KEY_KEEPER;
const CONTRACT_ADDRESS = process.env.CONTRACT_ADDRESS;
const API_KEY = process.env.TRON_API_KEY || "";

const FULL_HOST = "https://nile.trongrid.io";

// ==================================
// Safety Checks
// ==================================

if (NETWORK !== "nile") {
    throw new Error(
        "For safety, this keeper only allows TRON Nile."
    );
}

if (!PRIVATE_KEY) {
    throw new Error(
        "TRON_PRIVATE_KEY_KEEPER is missing in .env"
    );
}

if (!CONTRACT_ADDRESS) {
    throw new Error(
        "CONTRACT_ADDRESS is missing in .env"
    );
}

// ==================================
// Initialize TronWeb
// ==================================

const tronWeb = new TronWeb({
    fullHost: FULL_HOST,
    privateKey: PRIVATE_KEY,
    headers: API_KEY
        ? { "TRON-PRO-API-KEY": API_KEY }
        : {}
});

if (!tronWeb.isAddress(CONTRACT_ADDRESS)) {
    throw new Error("Invalid contract address.");
}

const KEEPER_ADDRESS = tronWeb.defaultAddress.base58;

if (!KEEPER_ADDRESS) {
    throw new Error(
        "Could not determine keeper wallet address."
    );
}

// ==================================
// Transaction Settings
// ==================================

const FEE_LIMIT = 100_000_000;
const BATCH_SIZE = 20;

const POLL_MS = 15000;
const CONFIRMATION_WAIT_MS = 3000;
const MAX_CONFIRMATION_ATTEMPTS = 30;

const MIN_TRX_WARNING = 50;

// ==================================
// Contract ABI
// ==================================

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
        "name": "currentPendingRewards",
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
        "name": "nextPendingRewards",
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
    },
    {
        "inputs": [],
        "name": "getContractBalance",
        "outputs": [
            {
                "internalType": "uint256",
                "name": "",
                "type": "uint256"
            }
        ],
        "stateMutability": "view",
        "type": "function"
    }
];

// ==================================
// Utilities
// ==================================

const sleep = ms =>
    new Promise(resolve => setTimeout(resolve, ms));

function formatUSDT(value) {
    const amount = BigInt(value);

    const whole = amount / 1_000_000n;

    const decimal = (amount % 1_000_000n)
        .toString()
        .padStart(6, "0");

    return `${whole}.${decimal}`;
}

function formatTRX(value) {
    return (Number(value) / 1_000_000).toFixed(2);
}

// ==================================
// Transaction Confirmation
// ==================================

async function sendAndConfirm(transactionPromise, label) {
    console.log(label);

    const txid = await transactionPromise;

    if (!txid) {
        throw new Error(
            "Transaction ID was not returned."
        );
    }

    console.log("Transaction ID:", txid);

    for (
        let attempt = 1;
        attempt <= MAX_CONFIRMATION_ATTEMPTS;
        attempt++
    ) {
        await sleep(CONFIRMATION_WAIT_MS);

        try {
            const info =
                await tronWeb.trx.getTransactionInfo(txid);

            if (
                info &&
                info.receipt &&
                info.receipt.result
            ) {
                if (info.receipt.result !== "SUCCESS") {
                    throw new Error(
                        `Transaction failed: ${info.receipt.result}`
                    );
                }

                console.log(
                    "Transaction confirmed:",
                    txid
                );

                return txid;
            }
        } catch (error) {
            if (
                error.message &&
                error.message.startsWith("Transaction failed:")
            ) {
                throw error;
            }
        }
    }

    throw new Error(
        `Confirmation not received for ${txid}. Check TRON Nile before retrying.`
    );
}

// ==================================
// Main Keeper
// ==================================

async function main() {
    const contract = await tronWeb.contract(
        ABI,
        CONTRACT_ADDRESS
    );

    console.log("------------------------------------");
    console.log("BinaryTreeReward Keeper Started");
    console.log("Network: TRON Nile Testnet");
    console.log("Contract:", CONTRACT_ADDRESS);
    console.log("Keeper wallet:", KEEPER_ADDRESS);
    console.log("Batch size:", BATCH_SIZE);
    console.log("------------------------------------");

    while (true) {
        try {
            // Check Keeper TRX balance

            const trxBalance =
                await tronWeb.trx.getBalance(KEEPER_ADDRESS);

            const trxAmount =
                Number(trxBalance) / 1_000_000;

            console.log(
                "Keeper TRX balance:",
                formatTRX(trxBalance),
                "TRX"
            );

            if (trxAmount < MIN_TRX_WARNING) {
                console.warn(
                    "WARNING: Keeper wallet TRX balance is low."
                );
            }

            // Read contract status

            const active =
                await contract.settlementActive().call();

            const currentPending = BigInt(
                (
                    await contract.currentPendingRewards().call()
                ).toString()
            );

            const nextPending = BigInt(
                (
                    await contract.nextPendingRewards().call()
                ).toString()
            );

            const totalPending = BigInt(
                (
                    await contract.totalPendingRewards().call()
                ).toString()
            );

            const contractBalance = BigInt(
                (
                    await contract.getContractBalance().call()
                ).toString()
            );

            console.log("------------------------------------");

            console.log(
                "Settlement active:",
                active
            );

            console.log(
                "Current queue:",
                formatUSDT(currentPending),
                "USDT"
            );

            console.log(
                "Next queue:",
                formatUSDT(nextPending),
                "USDT"
            );

            console.log(
                "All pending rewards:",
                formatUSDT(totalPending),
                "USDT"
            );

            console.log(
                "Contract balance:",
                formatUSDT(contractBalance),
                "USDT"
            );

            // Continue an existing settlement

            if (active) {
                console.log(
                    "Existing settlement detected."
                );

                await sendAndConfirm(
                    contract
                        .processSettlement(BATCH_SIZE)
                        .send({
                            feeLimit: FEE_LIMIT
                        }),
                    "Processing reward batch..."
                );
            }

            // Start a new settlement

            else if (currentPending > 0n) {
                if (contractBalance === 0n) {
                    console.warn(
                        "No USDT balance available for settlement."
                    );
                } else {
                    console.log(
                        "Current queue has pending rewards."
                    );

                    await sendAndConfirm(
                        contract
                            .startSettlement()
                            .send({
                                feeLimit: FEE_LIMIT
                            }),
                        "Starting new settlement..."
                    );
                }
            }

            // No current rewards

            else {
                console.log(
                    "No rewards waiting in current queue."
                );

                if (nextPending > 0n) {
                    console.warn(
                        "Next queue has rewards but current queue is empty. Check contract state."
                    );
                }
            }

            console.log("------------------------------------");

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
