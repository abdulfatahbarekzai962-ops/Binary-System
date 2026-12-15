
/*
 * BinaryTreeReward Deployment
 * TRON Nile Testnet
 *
 * IMPORTANT:
 * Never upload private keys to GitHub.
 */

require("dotenv").config();

const fs = require("fs");
const path = require("path");
const { TronWeb } = require("tronweb");
const solc = require("solc");

// ==================================
// Network Configuration
// ==================================

const NETWORK = process.env.TRON_NETWORK;
const PRIVATE_KEY = process.env.TRON_DEPLOYER_PRIVATE_KEY;
const TOKEN_ADDRESS = process.env.USDT_TOKEN_ADDRESS_NILE;
const API_KEY = process.env.TRON_API_KEY || "";

const FULL_HOST = "https://nile.trongrid.io";
const FEE_LIMIT = 1_000_000_000;

// ==================================
// Safety Checks
// ==================================

if (NETWORK !== "nile") {
    throw new Error(
        "Deployment is restricted to TRON Nile Testnet."
    );
}

if (!PRIVATE_KEY) {
    throw new Error(
        "TRON_DEPLOYER_PRIVATE_KEY is missing."
    );
}

if (!TOKEN_ADDRESS) {
    throw new Error(
        "USDT_TOKEN_ADDRESS_NILE is missing."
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

if (!tronWeb.isAddress(TOKEN_ADDRESS)) {
    throw new Error("Invalid Nile token address.");
}

// ==================================
// Compile and Deploy
// ==================================

async function main() {

    console.log("--------------------------------");
    console.log("BinaryTreeReward Deployment");
    console.log("Network: TRON Nile Testnet");
    console.log("--------------------------------");

    // Check deployer wallet

    const deployerAddress =
        tronWeb.defaultAddress.base58;

    if (!deployerAddress) {
        throw new Error(
            "Could not determine deployer wallet."
        );
    }

    console.log("Deployer:", deployerAddress);
    console.log("Token:", TOKEN_ADDRESS);

    // Read Solidity source

    const contractPath = path.join(
        __dirname,
        "contracts",
        "Binary.sol"
    );

    if (!fs.existsSync(contractPath)) {
        throw new Error(
            `Contract file not found: ${contractPath}`
        );
    }

    const contractSource = fs.readFileSync(
        contractPath,
        "utf8"
    );

    // Solidity compiler input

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
                    "*": [
                        "abi",
                        "evm.bytecode.object"
                    ]
                }
            }
        }
    };

    // Compile Solidity

    console.log("Preparing Solidity compilation...");

    const compiled = solc.compile(
        JSON.stringify(input)
    );

    const output = JSON.parse(compiled);

    if (output.errors) {

        const errors = output.errors.filter(
            item => item.severity === "error"
        );

        for (const item of output.errors) {
            console.log(item.formattedMessage);
        }

        if (errors.length > 0) {
            throw new Error(
                "Solidity compilation failed."
            );
        }
    }

    // Get contract artifact

    const artifact =
        output.contracts?.["Binary.sol"]?.["BinaryTreeReward"];

    if (!artifact) {
        throw new Error(
            "BinaryTreeReward contract not found."
        );
    }

    const ABI = artifact.abi;

    const BYTECODE =
        artifact.evm.bytecode.object;

    if (!BYTECODE) {
        throw new Error(
            "Contract bytecode is empty."
        );
    }

    // ==================================
    // Deploy Contract
    // ==================================

    console.log("Contract compilation completed.");
    console.log("Preparing deployment...");

    const deployedContract = await tronWeb.contract().new({
        abi: ABI,
        bytecode: BYTECODE,
        feeLimit: FEE_LIMIT,
        callValue: 0,
        parameters: [TOKEN_ADDRESS]
    });

    // ==================================
    // Deployment Result
    // ==================================

    const contractAddress =
        deployedContract.address;

    if (!contractAddress) {
        throw new Error(
            "Deployment failed: contract address not returned."
        );
    }

    console.log("--------------------------------");
    console.log("Deployment completed.");
    console.log("Network: TRON Nile Testnet");
    console.log("Contract:", contractAddress);
    console.log("Deployer:", deployerAddress);
    console.log("--------------------------------");

    console.log(
        "Save this contract address in your .env file."
    );
}

// ==================================
// Error Handling
// ==================================

main().catch(error => {

    console.error("--------------------------------");
    console.error("Deployment Error:");
    console.error(error.message);
    console.error("--------------------------------");

    process.exitCode = 1;
});
