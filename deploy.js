const TronWeb = require('tronweb');
const { TronWeb: TronWebClass } = TronWeb;
const fs = require('fs');
const solc = require('solc');
const path = require('path');

async function main() {
  const privateKey = process.env.PRIVATE_KEY_NILE;
  if (!privateKey) throw new Error("PRIVATE_KEY_NILE is not set");

  const tronWeb = new TronWebClass({
    fullHost: 'https://api.nileex.io',
    privateKey: privateKey
  });

  // استفاده از __dirname برای پیدا کردن پوشه فعلی در گیت‌هاب
  const contractPath = path.join(__dirname, 'contracts', 'Binary.sol');
  
  if (!fs.existsSync(contractPath)) {
    throw new Error(`File not found at: ${contractPath}. Please check folder name.`);
  }

  const contractSource = fs.readFileSync(contractPath, 'utf8');
  
  const input = {
    language: 'Solidity',
    sources: { 'Binary.sol': { content: contractSource } },
    settings: { outputSelection: { '*': { '*': ['abi', 'evm.bytecode.object'] } } }
  };

  const output = JSON.parse(solc.compile(JSON.stringify(input)));
  if (output.errors) {
    console.error(output.errors);
    throw new Error("Compilation failed");
  }

  const contract = output.contracts['Binary.sol']['BinarySystemDirect'];
  const abi = contract.abi;
  const bytecode = contract.evm.bytecode.object;

  console.log("Contract compiled successfully! Deploying...");

  const contractInstance = await tronWeb.contract().new({
    abi: abi,
    bytecode: bytecode,
    feeLimit: 1000 * 1e6,
    callValue: 0,
    parameters: []
  });

  console.log("\n✅ Contract deployed successfully!");
  console.log("Address:", contractInstance.address);
}

main().catch((error) => {
  console.error("\n❌ Error:");
  console.error(error);
});
