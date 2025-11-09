const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("BTCVaultAggregator", function () {
  let vaultBTC, aggregator;
  let owner, user1, user2;

  beforeEach(async function () {
    [owner, user1, user2] = await ethers.getSigners();

    // Deploy VaultBTC
    const VaultBTC = await ethers.getContractFactory("VaultBTC");
    vaultBTC = await VaultBTC.deploy();

    // Deploy Aggregator
    const BTCVaultAggregator = await ethers.getContractFactory("BTCVaultAggregator");
    aggregator = await BTCVaultAggregator.deploy(await vaultBTC.getAddress());

    // Mint some vaultBTC for testing
    await vaultBTC.mint(user1.address, ethers.parseEther("10"));
    await vaultBTC.mint(user2.address, ethers.parseEther("5"));
  });

  describe("Deposits", function () {
    it("Should allow users to deposit vaultBTC", async function () {
      const depositAmount = ethers.parseEther("1");
      
      await vaultBTC.connect(user1).approve(await aggregator.getAddress(), depositAmount);
      await aggregator.connect(user1).deposit(depositAmount);

      const position = await aggregator.userPositions(user1.address);
      expect(position.depositedAmount).to.equal(depositAmount);
    });

    it("Should mint correct shares on deposit", async function () {
      const depositAmount = ethers.parseEther("1");
      
      await vaultBTC.connect(user1).approve(await aggregator.getAddress(), depositAmount);
      await aggregator.connect(user1).deposit(depositAmount);

      const position = await aggregator.userPositions(user1.address);
      expect(position.shares).to.equal(depositAmount); // First deposit: 1:1 ratio
    });

    it("Should handle multiple deposits correctly", async function () {
      const amount1 = ethers.parseEther("1");
      const amount2 = ethers.parseEther("2");
      
      await vaultBTC.connect(user1).approve(await aggregator.getAddress(), amount1 + amount2);
      await aggregator.connect(user1).deposit(amount1);
      await aggregator.connect(user1).deposit(amount2);

      const position = await aggregator.userPositions(user1.address);
      expect(position.depositedAmount).to.equal(amount1 + amount2);
    });
  });

  describe("Withdrawals", function () {
    beforeEach(async function () {
      const depositAmount = ethers.parseEther("2");
      await vaultBTC.connect(user1).approve(await aggregator.getAddress(), depositAmount);
      await aggregator.connect(user1).deposit(depositAmount);
    });

    it("Should allow users to withdraw", async function () {
      const position = await aggregator.userPositions(user1.address);
      const sharesToWithdraw = position.shares / 2n;
      
      const balanceBefore = await vaultBTC.balanceOf(user1.address);
      await aggregator.connect(user1).withdraw(sharesToWithdraw);
      const balanceAfter = await vaultBTC.balanceOf(user1.address);

      expect(balanceAfter).to.be.gt(balanceBefore);
    });

    it("Should revert on insufficient shares", async function () {
      const tooManyShares = ethers.parseEther("100");
      
      await expect(
        aggregator.connect(user1).withdraw(tooManyShares)
      ).to.be.revertedWith("Insufficient shares");
    });
  });

  describe("Strategies", function () {
    it("Should allow owner to add strategies", async function () {
      const strategyAddress = user2.address; // Mock strategy
      const targetAllocation = 5000; // 50%

      await aggregator.addStrategy(strategyAddress, targetAllocation);

      const strategy = await aggregator.strategies(0);
      expect(strategy.strategyAddress).to.equal(strategyAddress);
      expect(strategy.targetAllocation).to.equal(targetAllocation);
    });

    it("Should not allow non-owner to add strategies", async function () {
      await expect(
        aggregator.connect(user1).addStrategy(user2.address, 5000)
      ).to.be.reverted;
    });
  });

  describe("Emergency Withdrawal", function () {
    it("Should allow emergency withdrawal", async function () {
      const depositAmount = ethers.parseEther("1");
      
      await vaultBTC.connect(user1).approve(await aggregator.getAddress(), depositAmount);
      await aggregator.connect(user1).deposit(depositAmount);

      const balanceBefore = await vaultBTC.balanceOf(user1.address);
      await aggregator.connect(user1).emergencyWithdraw();
      const balanceAfter = await vaultBTC.balanceOf(user1.address);

      expect(balanceAfter).to.be.gt(balanceBefore);
      
      const position = await aggregator.userPositions(user1.address);
      expect(position.shares).to.equal(0);
    });
  });

  describe("View Functions", function () {
    it("Should return correct user value", async function () {
      const depositAmount = ethers.parseEther("1");
      
      await vaultBTC.connect(user1).approve(await aggregator.getAddress(), depositAmount);
      await aggregator.connect(user1).deposit(depositAmount);

      const userValue = await aggregator.getUserValue(user1.address);
      expect(userValue).to.equal(depositAmount);
    });
  });
});
