const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  const Anchor = await hre.ethers.getContractFactory("RobdoeNetGeoEcoAnchor");
  const anchor = await Anchor.deploy();
  await anchor.waitForDeployment();
  const addr = await anchor.getAddress();

  const hash0 = "0x0ab426175ce7f4705da9a8e0b044e6ef98ca9913a6b41a67985c05b7f7bc12e3";
  const hash1 = "0x05bfb02e34468363a603ba401fd1cb850b24550783b2e4104b372512dbba752e";
  const fund  = hre.ethers.parseEther("0.1");

  const tx0 = await anchor.anchorAndFund("RobdoeNet.com", hash0, { value: fund });
  await tx0.wait();

  const tx1 = await anchor.anchorAndFund("RobdoeNet.com", hash1, { value: fund });
  await tx1.wait();

  const latest = await anchor.latestAnchor("RobdoeNet.com");
  console.log(JSON.stringify({
    network: hre.network.name,
    deployer: deployer.address,
    contractAddress: addr,
    anchoredHeight0: hash0,
    anchoredHeight1: latest.rootHash,
    fundedWei: latest.fundedWei.toString(),
    height: Number(latest.height)
  }, null, 2));
}

main().catch((e) => { console.error(e); process.exit(1); });