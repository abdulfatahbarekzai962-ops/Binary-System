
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

// Network configuration

const NETWORK = process.env.TRON_NETWORK;
const PRIVATE_KEY = process.env.TRON_PRIVATE_KEY;
const TOKEN_ADDRESS = process.env.USDT_TOKEN_ADDRESS_NILE;
const API_KEY = process.env.TRON_API_KEY || "";

const FULL_HOST = "https://nile.trongrid.io";

const FEE_LIMIT = 1_000_000_000;

// Safety checks

if (NETWORK !== "nile") {
    throw new Error(
        "Deployment is restricted to TRON Nile Testnet."
    );
}

if (!PRIVATE_KEY) {
    throw new Error(
        "TRON_PRIVATE_KEY is missing."
    );
}

if (!TOKEN_ADDRESS) {
    throw new Error(
        "USDT_TOKEN_ADDRESS_NILE is missing."
    );
}

// Initialize TronWeb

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

// Compile and deploy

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

    console.log("Compiling Solidity contract...");

    const output = JSON.parse(
        solc.compile(JSON.stringify(input))
    );

    // Display compiler messages

    if (output.errors) {
        for (const error of output.errors) {
            console.log(error.formattedMessage);
        }

        const hasErrors = output.errors.some(
            error => error.severity === "error"
        );

        if (hasErrors) {
            throw new Error(
                "Solidity compilation failed."
            );
        }
    }

    // Correct contract name

    const compiled =
        output.contracts?.["Binary.sol"]?.["BinaryTreeReward"];

    if (!compiled) {
        throw new Error(
            "BinaryTreeReward contract not found in compiler output."
        );
    }

    const abi = compiled.abi;
    const bytecode = compiled.evm.bytecode.object;

    if (!bytecode) {
        throw new Error(
            "Contract bytecode is empty."
        );
    }

    console.log("Compilation successful.");
    console.log("Deploying BinaryTreeReward...");

    // Deploy contract
    // Constructor requires the TRC20 token address.

    const contractInstance = await tronWeb
        .contract()
        .new({
            abi: abi,
            bytecode: bytecode,
            feeLimit: FEE_LIMIT,
            callValue: 0,
            parameters: [
                TOKEN_ADDRESS
            ]
        });

    if (!contractInstance.address) {
        throw new Error(
            "Deployment address was not returned."
        );
    }

    const deployedAddress =
        tronWeb.address.fromHex(
            contractInstance.address
        );

    console.log("--------------------------------");
    console.log("Deployment completed.");
    console.log("Network: TRON Nile Testnet");
    console.log("Contract: BinaryTreeReward");
    console.log("Address:", deployedAddress);
    console.log("--------------------------------");

    console.log(
        "Save this address for keeper configuration."
    );
}

main().catch(error => {
    console.error("--------------------------------");
    console.error("Deployment failed:");
    console.error(error.message || error);
    console.error("--------------------------------");

    process.exit(1);
});
