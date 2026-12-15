/*
 * BinaryTreeReward Deployment
 * TRON Nile Testnet
 *
 * Development only.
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
        "TRON_DEPLOYER_PRIVATE_KEY is missing in .env"
    );
}

if (!TOKEN_ADDRESS) {
    throw new Error(
        "USDT_TOKEN_ADDRESS_NILE is missing in .env"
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
    throw new Error(
        "Invalid Nile token address."
    );
}

// ==================================
// Main Deployment
// ==================================

async function main() {

    console.log("--------------------------------");
    console.log("BinaryTreeReward Deployment");
    console.log("Network: TRON Nile Testnet");
    console.log("Solidity compiler:", solc.version());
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

    const trxBalance =
        await tronWeb.trx.getBalance(deployerAddress);

    console.log(
        "Deployer TRX balance:",
        (Number(trxBalance) / 1_000_000).toFixed(3),
        "TRX"
    );

    if (trxBalance <= 0) {
        throw new Error(
            "Deployer wallet has no TRX for deployment."
        );
    }

    // Verify token contract on Nile

    console.log("--------------------------------");
    console.log("Checking token contract...");

    const tokenContract =
        await tronWeb.trx.getContract(TOKEN_ADDRESS);

    if (
        !tokenContract ||
        !tokenContract.bytecode ||
        tokenContract.bytecode.length === 0
    ) {
        throw new Error(
            "Token contract was not found on Nile."
        );
    }

    console.log("Token contract exists on Nile.");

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

    if (!contractSource.trim()) {
        throw new Error(
            "Binary.sol is empty."
        );
    }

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

    console.log("--------------------------------");
    console.log("Compiling Solidity contract...");

    const compiled = solc.compile(
        JSON.stringify(input)
    );

    const output = JSON.parse(compiled);

    if (output.errors) {

        for (const item of output.errors) {
            console.log(item.formattedMessage);
        }

        const errors = output.errors.filter(
            item => item.severity === "error"
        );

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

    if (!BYTECODE || BYTECODE.length === 0) {
        throw new Error(
            "Contract bytecode is empty."
        );
    }

    console.log("Compilation completed.");

    console.log(
        "Bytecode size:",
        (BYTECODE.length / 2).toFixed(0),
        "bytes"
    );

    // ==================================
    // Deployment
    // ==================================

    console.log("--------------------------------");
    console.log("Preparing deployment...");
    console.log("Do not close Termux during deployment.");

    const deployedContract = await tronWeb.contract().new({
        abi: ABI,
        bytecode: BYTECODE,
        feeLimit: FEE_LIMIT,
        callValue: 0,
        parameters: [TOKEN_ADDRESS]
    });

    // ==================================
    // Verify Deployment Result
    // ==================================

    const contractAddress =
        deployedContract.address;

    if (
        !contractAddress ||
        !tronWeb.isAddress(contractAddress)
    ) {
        throw new Error(
            "Deployment failed: invalid contract address."
        );
    }

    const deployedInfo =
        await tronWeb.trx.getContract(contractAddress);

    if (
        !deployedInfo ||
        !deployedInfo.bytecode ||
        deployedInfo.bytecode.length === 0
    ) {
        throw new Error(
            "Deployment could not be verified on Nile."
        );
    }

    console.log("--------------------------------");
    console.log("Deployment completed.");
    console.log("Network: TRON Nile Testnet");
    console.log("Contract:", contractAddress);
    console.log("Deployer:", deployerAddress);
    console.log("--------------------------------");

    console.log(
        "Save this address as CONTRACT_ADDRESS in .env."
    );

    console.log(
        "Verify the deployment on TRON Nile explorer before using the contract."
    );
}

// ==================================
// Error Handling
// ==================================

main().catch(error => {

    console.error("--------------------------------");
    console.error("Deployment Error:");
    console.error(error.message || error);
    console.error("--------------------------------");

    process.exitCode = 1;
});
