const hre = require("hardhat");

async function main() {
  console.log("Deploying Bitcoin Vault DeFi Aggregator...");

  // Deploy VaultBTC
  const VaultBTC = await hre.ethers.getContractFactory("VaultBTC");
  const vaultBTC = await VaultBTC.deploy();
  await vaultBTC.waitForDeployment();
  const vaultBTCAddress = await vaultBTC.getAddress();
  console.log("VaultBTC deployed to:", vaultBTCAddress);

  // Deploy BTCVaultAggregator
  const BTCVaultAggregator = await hre.ethers.getContractFactory("BTCVaultAggregator");
  const aggregator = await BTCVaultAggregator.deploy(vaultBTCAddress);
  await aggregator.waitForDeployment();
  const aggregatorAddress = await aggregator.getAddress();
  console.log("BTCVaultAggregator deployed to:", aggregatorAddress);

  // Mint some test tokens
  const [deployer] = await hre.ethers.getSigners();
  const mintAmount = hre.ethers.parseEther("100");
  await vaultBTC.mint(deployer.address, mintAmount);
  console.log("Minted", hre.ethers.formatEther(mintAmount), "vaultBTC to deployer");

  console.log("\n=== Deployment Summary ===");
  console.log("VaultBTC:", vaultBTCAddress);
  console.log("BTCVaultAggregator:", aggregatorAddress);
  console.log("Network:", hre.network.name);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
