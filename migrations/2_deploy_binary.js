require("dotenv").config();

const BinaryTreeReward = artifacts.require(
    "BinaryTreeReward"
);

module.exports = async function (deployer) {

    const tokenAddress =
        process.env.USDT_TOKEN_ADDRESS_NILE;

    if (!tokenAddress) {
        throw new Error(
            "USDT_TOKEN_ADDRESS_NILE is missing in .env"
        );
    }

    await deployer.deploy(
        BinaryTreeReward,
        tokenAddress
    );
};
