/*
 * BscBinaryRewardTreeFinal Read-Only Monitor
 * BNB Smart Chain (BSC)
 *
 * Reads contract state every 30 seconds without sending transactions.
 */

require("dotenv").config();

const { ethers } = require("ethers");

// ==================================
// Configuration
// ==================================

const NETWORK = process.env.BSC_NETWORK || "bscTestnet";
const RPC_URL = process.env.BSC_RPC_URL;
const CONTRACT_ADDRESS = process.env.CONTRACT_ADDRESS;

if (!RPC_URL) {
    throw new Error("BSC_RPC_URL is missing in .env");
}

if (!CONTRACT_ADDRESS) {
    throw new Error("CONTRACT_ADDRESS is missing in .env");
}

if (!ethers.isAddress(CONTRACT_ADDRESS)) {
    throw new Error("Invalid BSC contract address.");
}

// ==================================
// Initialize Provider
// ==================================

const provider = new ethers.JsonRpcProvider(RPC_URL);

// ==================================
// Contract ABI (Read-Only Functions)
// ==================================

const ABI = [
    "function getContractBalance() external view returns (uint256)",
    "function getTotalMembers() external view returns (uint256)",
    "function getTotalRewardsPaid() external view returns (uint256)",
    "function getTotalOwnerPaid() external view returns (uint256)",
    "function getOwner() external view returns (address)",
    "function getRoot() external view returns (address)"
];

// ==================================
// Utilities
// ==================================

function formatUSDT(value) {
    return ethers.formatUnits(value, 18);
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// ==================================
// Monitoring Loop
// ==================================

async function main() {
    const contract = new ethers.Contract(CONTRACT_ADDRESS, ABI, provider);
    const networkInfo = await provider.getNetwork();

    console.log("--------------------------------");
    console.log("BscBinaryRewardTreeFinal Monitor Started");
    console.log("Network:", NETWORK, `(Chain ID: ${networkInfo.chainId.toString()})`);
    console.log("Contract:", CONTRACT_ADDRESS);
    console.log("Read-only mode: ON");
    console.log("--------------------------------");

    while (true) {
        try {
            const [
                balance,
                members,
                rewards,
                ownerPaid,
                owner,
                root
            ] = await Promise.all([
                contract.getContractBalance(),
                contract.getTotalMembers(),
                contract.getTotalRewardsPaid(),
                contract.getTotalOwnerPaid(),
                contract.getOwner(),
                contract.getRoot()
            ]);

            console.log("--------------------------------");
            console.log("Contract balance:", formatUSDT(balance), "USDT");
            console.log("Total members:", members.toString());
            console.log("Total rewards paid:", formatUSDT(rewards), "USDT");
            console.log("Total owner payments:", formatUSDT(ownerPaid), "USDT");
            console.log("Owner:", owner);
            console.log("Root:", root);
            console.log("--------------------------------");
        } catch (error) {
            console.error("Monitoring error:", error.message || error);
        }

        await sleep(30000);
    }
}

main().catch((error) => {
    console.error("Monitor stopped:", error);
    process.exit(1);
});
