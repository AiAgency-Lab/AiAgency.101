const fs = require("fs");
const path = require("path");
const { ethers } = require("hardhat");

async function main() {
  const manifestPath = "C:\\bitcoin-erc721\\erc_metadata\\mint_manifest.json";
  if (!fs.existsSync(manifestPath)) {
    throw new Error(`Missing manifest: ${manifestPath}`);
  }

  const raw = fs.readFileSync(manifestPath, "utf8").replace(/^\uFEFF/, "");
  const manifest = JSON.parse(raw);

  const [deployer] = await ethers.getSigners();
  console.log("Deployer :", deployer.address);
  console.log("Schema   :", manifest.schema);

  const initialSupply = ethers.parseUnits("1000000", 18);
  const RobdoeToken = await ethers.getContractFactory("RobdoeToken");
  const token = await RobdoeToken.deploy(deployer.address, initialSupply);
  await token.waitForDeployment();
  const tokenAddr = await token.getAddress();
  console.log("RobdoeToken (ERC-20)         :", tokenAddr);

  const RobdoeTriAnchorSeal = await ethers.getContractFactory("RobdoeTriAnchorSeal");
  const seal = await RobdoeTriAnchorSeal.deploy(deployer.address);
  await seal.waitForDeployment();
  const sealAddr = await seal.getAddress();
  console.log("RobdoeTriAnchorSeal (ERC-721):", sealAddr);

  const RobdoeEcoGeo1155 = await ethers.getContractFactory("RobdoeEcoGeo1155");
  const geo = await RobdoeEcoGeo1155.deploy(deployer.address, manifest.erc1155_geo.uri);
  await geo.waitForDeployment();
  const geoAddr = await geo.getAddress();
  console.log("RobdoeEcoGeo1155 (ERC-1155)  :", geoAddr);

  const s = manifest.erc721_seal;
  const tx721 = await seal.mintSeal(
    deployer.address,
    s.tri_merkle_root,
    s.ledger_entry_hash,
    BigInt(s.btc_height),
    BigInt(s.utc_epoch_sec),
    s.token_uri
  );
  const receipt721 = await tx721.wait();
  console.log("Minted ERC-721 Seal #1       :", receipt721.hash);

  const g = manifest.erc1155_geo;
  const tx1155 = await geo.mintGeoBatch(
    deployer.address,
    BigInt(g.token_id),
    BigInt(g.amount),
    g.geo_cell_hash,
    g.audit_chain_tip,
    g.regime,
    "0x"
  );
  const receipt1155 = await tx1155.wait();
  console.log("Minted ERC-1155 Batch #1     :", receipt1155.hash);

  const network = await ethers.provider.getNetwork();
  const receiptOut = {
    schema: "robdoenet-deployment-receipt-v1",
    deployed_at: new Date().toISOString(),
    chain_id: network.chainId.toString(),
    deployer: deployer.address,
    contracts: {
      erc20_rbdn: tokenAddr,
      erc721_seal: sealAddr,
      erc1155_geo: geoAddr,
    },
    mints: {
      erc721_seal_tx: receipt721.hash,
      erc721_token_id: 1,
      erc1155_geo_tx: receipt1155.hash,
      erc1155_token_id: g.token_id,
      erc1155_amount: g.amount,
    },
    manifest_source: manifestPath,
  };

  const outPath = path.join(path.dirname(manifestPath), "deployment_receipt.json");
  fs.writeFileSync(outPath, JSON.stringify(receiptOut, null, 2), "utf8");
  console.log("Receipt saved ->", outPath);
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
