/*
 * BscBinaryRewardTreeFinal Deployment
 * BNB Smart Chain (BSC)
 *
 * Development / deployment helper.
 * Never upload private keys or .env to GitHub.
 */

require("dotenv").config();

const fs = require("fs");
const path = require("path");
const { ethers } = require("ethers");
const solc = require("solc");

// ==================================
// Environment & Network Configuration
// ==================================

const NETWORK = process.env.BSC_NETWORK || "bscTestnet";
const RPC_URL = process.env.BSC_RPC_URL;
const PRIVATE_KEY = process.env.BSC_DEPLOYER_PRIVATE_KEY;
const TOKEN_ADDRESS =
    process.env.BSC_USDT_ADDRESS || process.env.USDT_TOKEN_ADDRESS_BSC;
const ROOT_ADDRESS = process.env.BSC_ROOT_ADDRESS;

// ==================================
// Safety Checks
// ==================================

if (!RPC_URL) {
    throw new Error("BSC_RPC_URL is missing in .env");
}

if (!PRIVATE_KEY) {
    throw new Error("BSC_DEPLOYER_PRIVATE_KEY is missing in .env");
}

if (!TOKEN_ADDRESS) {
    throw new Error(
        "BSC_USDT_ADDRESS (or USDT_TOKEN_ADDRESS_BSC) is missing in .env"
    );
}

if (!ethers.isAddress(TOKEN_ADDRESS)) {
    throw new Error("Invalid BSC USDT token address.");
}

// ==================================
// Initialize Provider & Wallet
// ==================================

const provider = new ethers.JsonRpcProvider(RPC_URL);
const wallet = new ethers.Wallet(PRIVATE_KEY, provider);
const resolvedRootAddress = ROOT_ADDRESS || wallet.address;

if (!ethers.isAddress(resolvedRootAddress)) {
    throw new Error("Invalid BSC_ROOT_ADDRESS.");
}

// ==================================
// Main Deployment
// ==================================

async function main() {
    console.log("--------------------------------");
    console.log("BscBinaryRewardTreeFinal Deployment");
    console.log("Network:", NETWORK);
    console.log("Solidity compiler:", solc.version());
    console.log("--------------------------------");

    const networkInfo = await provider.getNetwork();
    console.log("Chain ID:", networkInfo.chainId.toString());
    console.log("Deployer:", wallet.address);
    console.log("Root Address:", resolvedRootAddress);
    console.log("USDT Token:", TOKEN_ADDRESS);

    // Check BNB balance for gas fees
    const bnbBalanceWei = await provider.getBalance(wallet.address);
    console.log(
        "Deployer BNB balance:",
        ethers.formatEther(bnbBalanceWei),
        "BNB"
    );

    if (bnbBalanceWei <= 0n) {
        throw new Error(
            "Deployer wallet has no BNB for gas fees on BSC."
        );
    }

    // Verify token contract bytecode exists on BSC
    console.log("--------------------------------");
    console.log("Checking USDT token contract on BSC...");

    const tokenCode = await provider.getCode(TOKEN_ADDRESS);
    if (!tokenCode || tokenCode === "0x") {
        throw new Error(
            "Token contract bytecode was not found at TOKEN_ADDRESS."
        );
    }

    console.log("USDT token contract exists on target network.");

    // Read Solidity source
    const contractPath = path.join(
        __dirname,
        "contracts",
        "Binary.sol"
    );

    if (!fs.existsSync(contractPath)) {
        throw new Error(`Contract file not found: ${contractPath}`);
    }

    const contractSource = fs.readFileSync(contractPath, "utf8");
    if (!contractSource.trim()) {
        throw new Error("Binary.sol is empty.");
    }

    // Solidity compiler input (keep optimizer settings consistent for BscScan verify)
    const input = {
        language: "Solidity",
        sources: {
            "Binary.sol": {
                content: contractSource
            }
        },
        settings: {
            optimizer: {
                enabled: true,
                runs: 200
            },
            outputSelection: {
                "*": {
                    "*": ["abi", "evm.bytecode.object"]
                }
            }
        }
    };

    // Compile Solidity
    console.log("--------------------------------");
    console.log("Compiling Solidity contract...");

    const compiled = solc.compile(JSON.stringify(input));
    const output = JSON.parse(compiled);

    if (output.errors) {
        for (const item of output.errors) {
            console.log(item.formattedMessage);
        }

        const errors = output.errors.filter(
            (item) => item.severity === "error"
        );

        if (errors.length > 0) {
            throw new Error("Solidity compilation failed.");
        }
    }

    const artifact =
        output.contracts?.["Binary.sol"]?.["BscBinaryRewardTreeFinal"];

    if (!artifact) {
        throw new Error(
            "BscBinaryRewardTreeFinal contract not found in Binary.sol."
        );
    }

    const abi = artifact.abi;
    const bytecode = artifact.evm.bytecode.object;

    if (!bytecode || bytecode.length === 0) {
        throw new Error("Contract bytecode is empty.");
    }

    console.log("Compilation completed.");
    console.log("Bytecode size:", Math.floor(bytecode.length / 2), "bytes");

    // ==================================
    // Deployment
    // ==================================

    console.log("--------------------------------");
    console.log("Deploying BscBinaryRewardTreeFinal...");
    console.log("Do not close terminal/Termux during deployment.");

    const factory = new ethers.ContractFactory(abi, bytecode, wallet);
    const contract = await factory.deploy(TOKEN_ADDRESS, resolvedRootAddress);

    const deploymentTx = contract.deploymentTransaction();
    if (deploymentTx) {
        console.log("Deployment Tx Hash:", deploymentTx.hash);
    }

    await contract.waitForDeployment();
    const contractAddress = await contract.getAddress();

    if (!contractAddress || !ethers.isAddress(contractAddress)) {
        throw new Error("Deployment failed: invalid contract address.");
    }

    // Verify deployed contract code on chain
    const deployedCode = await provider.getCode(contractAddress);
    if (!deployedCode || deployedCode === "0x") {
        throw new Error("Deployment could not be verified on BSC.");
    }

    console.log("--------------------------------");
    console.log("Deployment completed.");
    console.log("Network:", NETWORK);
    console.log("Contract Address:", contractAddress);
    console.log("Deployer:", wallet.address);
    console.log("Root Address:", resolvedRootAddress);
    console.log("--------------------------------");
    console.log("Save this address as CONTRACT_ADDRESS in .env.");
    console.log(
        "Open the address on BscScan and verify the contract source code."
    );
}

// ==================================
// Error Handling
// ==================================

main().catch((error) => {
    console.error("--------------------------------");
    console.error("Deployment Error:");
    console.error(error.message || error);
    console.error("--------------------------------");
    process.exitCode = 1;
});
