const fs = require("fs");
const solc = require("solc");

const source = fs.readFileSync("contracts/Binary.sol", "utf8");
const input = {
  language: "Solidity",
  sources: { "Binary.sol": { content: source } },
  settings: {
    optimizer: { enabled: true, runs: 200 },
    outputSelection: {
      "*": { "*": ["abi", "evm.bytecode.object"] }
    }
  }
};

const output = JSON.parse(solc.compile(JSON.stringify(input)));

if (output.errors) {
  output.errors.forEach(e => console.log(e.formattedMessage));
  if (output.errors.some(e => e.severity === "error")) process.exit(1);
}

const artifact = output.contracts?.["Binary.sol"]?.["BscBinaryRewardTreeFinal"];
if (!artifact?.evm?.bytecode?.object) {
  throw new Error("Contract artifact not found");
}

console.log("BSC contract compiled successfully.");
console.log("Bytecode size:", artifact.evm.bytecode.object.length / 2, "bytes");
