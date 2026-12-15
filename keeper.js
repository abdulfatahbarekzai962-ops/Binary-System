require("dotenv").config();

const { TronWeb } = require("tronweb");

// ==================================
// Configuration
// ==================================

const NETWORK = process.env.TRON_NETWORK;
const CONTRACT_ADDRESS = process.env.CONTRACT_ADDRESS;
const API_KEY = process.env.TRON_API_KEY || "";

const FULL_HOST = "https://nile.trongrid.io";

if (NETWORK !== "nile") {
    throw new Error("Only TRON Nile is allowed.");
}

if (!CONTRACT_ADDRESS) {
    throw new Error("CONTRACT_ADDRESS is missing in .env");
}

// ==================================
// Initialize TronWeb
// ==================================

const tronWeb = new TronWeb({
    fullHost: FULL_HOST,
    headers: API_KEY
        ? { "TRON-PRO-API-KEY": API_KEY }
        : {}
});

if (!tronWeb.isAddress(CONTRACT_ADDRESS)) {
    throw new Error("Invalid contract address.");
}

// ==================================
// Contract ABI
// ==================================

const ABI = [
    {
        "inputs": [],
        "name": "getContractBalance",
        "outputs": [{"type": "uint256", "name": ""}],
        "stateMutability": "view",
        "type": "function"
    },
    {
        "inputs": [],
        "name": "getTotalMembers",
        "outputs": [{"type": "uint256", "name": ""}],
        "stateMutability": "view",
        "type": "function"
    },
    {
        "inputs": [],
        "name": "getTotalRewardsPaid",
        "outputs": [{"type": "uint256", "name": ""}],
        "stateMutability": "view",
        "type": "function"
    },
    {
        "inputs": [],
        "name": "getTotalOwnerPaid",
        "outputs": [{"type": "uint256", "name": ""}],
        "stateMutability": "view",
        "type": "function"
    },
    {
        "inputs": [],
        "name": "getOwner",
        "outputs": [{"type": "address", "name": ""}],
        "stateMutability": "view",
        "type": "function"
    },
    {
        "inputs": [],
        "name": "getRoot",
        "outputs": [{"type": "address", "name": ""}],
        "stateMutability": "view",
        "type": "function"
    }
];

// ==================================
// Utilities
// ==================================

function formatUSDT(value) {
    const amount = BigInt(value.toString());

    const whole = amount / 1_000_000n;

    const decimal = (amount % 1_000_000n)
        .toString()
        .padStart(6, "0");

    return `${whole}.${decimal}`;
}

const sleep = ms =>
    new Promise(resolve => setTimeout(resolve, ms));

// ==================================
// Monitoring
// ==================================

async function main() {

    const contract = await tronWeb.contract(
        ABI,
        CONTRACT_ADDRESS
    );

    console.log("--------------------------------");
    console.log("BinaryTreeReward Monitor Started");
    console.log("Network: TRON Nile");
    console.log("Contract:", CONTRACT_ADDRESS);
    console.log("Read-only mode: ON");
    console.log("--------------------------------");

    while (true) {

        try {

            const balance =
                await contract.getContractBalance().call();

            const members =
                await contract.getTotalMembers().call();

            const rewards =
                await contract.getTotalRewardsPaid().call();

            const ownerPaid =
                await contract.getTotalOwnerPaid().call();

            const owner =
                await contract.getOwner().call();

            const root =
                await contract.getRoot().call();

            console.log("--------------------------------");

            console.log(
                "Contract balance:",
                formatUSDT(balance),
                "USDT"
            );

            console.log(
                "Total members:",
                members.toString()
            );

            console.log(
                "Total rewards paid:",
                formatUSDT(rewards),
                "USDT"
            );

            console.log(
                "Total owner payments:",
                formatUSDT(ownerPaid),
                "USDT"
            );

            console.log("Owner:", owner);
            console.log("Root:", root);

            console.log("--------------------------------");

        } catch (error) {

            console.error(
                "Monitoring error:",
                error.message || error
            );

        }

        await sleep(30000);
    }
}

main().catch(error => {
    console.error("Monitor stopped:", error);
    process.exit(1);
});
