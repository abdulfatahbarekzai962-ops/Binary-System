require("dotenv").config();

const BscBinaryRewardTreeFinal = artifacts.require(
    "BscBinaryRewardTreeFinal"
);

module.exports = async function (deployer, network, accounts) {
    const usdtAddress =
        process.env.BSC_USDT_ADDRESS ||
        process.env.USDT_TOKEN_ADDRESS_BSC;

    const rootAddress =
        process.env.BSC_ROOT_ADDRESS ||
        accounts[0];

    if (!usdtAddress) {
        throw new Error(
            "BSC_USDT_ADDRESS (or USDT_TOKEN_ADDRESS_BSC) is missing in .env"
        );
    }

    if (!rootAddress) {
        throw new Error(
            "BSC_ROOT_ADDRESS is missing and no fallback account is available"
        );
    }

    await deployer.deploy(
        BscBinaryRewardTreeFinal,
        usdtAddress,
        rootAddress
    );
};
