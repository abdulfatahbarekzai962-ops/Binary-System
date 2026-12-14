const TronWeb = require('tronweb');
const { TronWeb: TronWebClass } = TronWeb;
const fs = require('fs');
const solc = require('solc');

async function main() {
  const privateKey = process.env.PRIVATE_KEY_NILE;
  if (!privateKey) throw new Error("PRIVATE_KEY_NILE is not set");

  const tronWeb = new TronWebClass({
    fullHost: 'https://api.nileex.io',
    privateKey: privateKey
  });

  // مسیر مستقیم و ساده برای پیدا کردن فایل
  const contractPath = './contracts/Binary.sol';
  
  if (!fs.existsSync(contractPath)) {
    throw new Error(`File not found at: ${contractPath}.`);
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

  // نام دقیق قرارداد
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
