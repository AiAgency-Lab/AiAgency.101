const fs = require("fs");
const { ethers } = require("hardhat");

async function main() {
  const receiptPath = "C:\\bitcoin-erc721\\erc_metadata\\deployment_receipt.json";
  if (!fs.existsSync(receiptPath)) {
    throw new Error(`Missing deployment receipt: ${receiptPath}`);
  }

  const raw = fs.readFileSync(receiptPath, "utf8").replace(/^\uFEFF/, "");
  const receipt = JSON.parse(raw);

  const network = await ethers.provider.getNetwork();
  const code20 = await ethers.provider.getCode(receipt.contracts.erc20_rbdn);
  const code721 = await ethers.provider.getCode(receipt.contracts.erc721_seal);
  const code1155 = await ethers.provider.getCode(receipt.contracts.erc1155_geo);

  if (code20 === "0x" || code721 === "0x" || code1155 === "0x") {
    throw new Error(
      `One or more contracts have no bytecode on chain ${network.chainId}. If using an ephemeral Hardhat run, point --network at a running node.`
    );
  }

  const holder = receipt.deployer;
  const sealId = BigInt(receipt.mints.erc721_token_id || 1);
  const batchId = BigInt(receipt.mints.erc1155_token_id || 1);

  const token = await ethers.getContractAt("RobdoeToken", receipt.contracts.erc20_rbdn);
  const seal = await ethers.getContractAt("RobdoeTriAnchorSeal", receipt.contracts.erc721_seal);
  const geo = await ethers.getContractAt("RobdoeEcoGeo1155", receipt.contracts.erc1155_geo);

  const [erc20Balance, decimals, symbol] = await Promise.all([
    token.balanceOf(holder),
    token.decimals(),
    token.symbol(),
  ]);

  const [sealOwner, sealUri, sealProof] = await Promise.all([
    seal.ownerOf(sealId),
    seal.tokenURI(sealId),
    seal.seals(sealId),
  ]);

  const [geoBalance, batchMeta] = await Promise.all([
    geo.balanceOf(holder, batchId),
    geo.batchMeta(batchId),
  ]);

  const output = {
    chain_id: network.chainId.toString(),
    holder,
    erc20: {
      address: receipt.contracts.erc20_rbdn,
      symbol,
      balance_raw: erc20Balance.toString(),
      balance_formatted: ethers.formatUnits(erc20Balance, decimals),
    },
    erc721: {
      address: receipt.contracts.erc721_seal,
      token_id: sealId.toString(),
      owner: sealOwner,
      token_uri: sealUri,
      tri_merkle_root: sealProof.triMerkleRoot,
      ledger_entry_hash: sealProof.ledgerEntryHash,
      btc_height: sealProof.btcHeight.toString(),
      utc_epoch_sec: sealProof.utcEpochSec.toString(),
    },
    erc1155: {
      address: receipt.contracts.erc1155_geo,
      token_id: batchId.toString(),
      balance: geoBalance.toString(),
      geo_cell_hash: batchMeta.geoCellHash,
      audit_chain_tip: batchMeta.auditChainTip,
      regime: batchMeta.regime,
    },
  };

  console.log(JSON.stringify(output, null, 2));
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});