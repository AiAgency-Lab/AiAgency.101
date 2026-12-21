import { ethers } from "ethers";

const RPC_URL = process.env.ANVIL_RPC_URL ?? "http://127.0.0.1:8545";
const CONTRACT_ADDRESS = "0xB7f8BC63BbcaD18155201308C8f3540b07f84F5e";

const ABI = [
  "event GeoEcoAnchored(string subject, bytes32 indexed subjectHash, bytes32 indexed blockHash, address indexed minter, uint256 fundedWei)",
  "function genesisBySubject(bytes32) view returns (bytes32)",
  "function treasuryBalance() view returns (uint256)",
];

async function main() {
  const provider = new ethers.JsonRpcProvider(RPC_URL);
  const contract = new ethers.Contract(CONTRACT_ADDRESS, ABI, provider);

  const [network, latestBlock, treasuryWei] = await Promise.all([
    provider.getNetwork(),
    provider.getBlockNumber(),
    contract.treasuryBalance(),
  ]);

  const topicHash = contract.interface.getEvent("GeoEcoAnchored")!.topicHash;
  const logs = await provider.getLogs({
    address: CONTRACT_ADDRESS,
    topics: [topicHash],
    fromBlock: 0,
    toBlock: "latest",
  });

  const events = logs.map((log) => {
    const parsed = contract.interface.parseLog(log)!;
    return {
      blockNumber: log.blockNumber,
      txHash: log.transactionHash,
      subject: parsed.args.subject,
      subjectHash: parsed.args.subjectHash,
      blockHash: parsed.args.blockHash,
      minter: parsed.args.minter,
      fundedWei: parsed.args.fundedWei.toString(),
      fundedEth: ethers.formatEther(parsed.args.fundedWei),
    };
  });

  console.log(
    JSON.stringify(
      {
        rpcUrl: RPC_URL,
        chainId: network.chainId.toString(),
        latestBlock,
        contract: CONTRACT_ADDRESS,
        treasuryWei: treasuryWei.toString(),
        treasuryEth: ethers.formatEther(treasuryWei),
        eventCount: events.length,
        events,
      },
      null,
      2
    )
  );
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});