// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title VaultBTC - Babylon Protocol Integration
 * @notice ERC20 token representing Bitcoin staked in Babylon Protocol
 * @dev Demo version with Babylon-ready architecture
 * 
 * Production Integration Path:
 * 1. Connect to Babylon's Bitcoin staking contracts
 * 2. Verify staking proofs from Babylon validators
 * 3. Mint vaultBTC 1:1 with staked Bitcoin
 * 4. Enable unstaking through Babylon's withdrawal process
 */
contract VaultBTC is ERC20, Ownable {
    
    // Babylon Protocol integration (for production)
    address public babylonStakingContract;
    
    struct BabylonStake {
        bytes32 babylonStakingTxId;   // Babylon staking transaction ID
        uint256 bitcoinAmount;         // Amount in satoshis (1 BTC = 1e8 satoshis)
        uint256 stakingHeight;         // Bitcoin block height when staked
        uint256 lockTime;              // Staking lock timestamp
        address owner;                 // Ethereum address of staker
    }
    
    mapping(address => BabylonStake) public babylonStakes;
    
    event BabylonStakeDeposit(address indexed user, uint256 amount, bytes32 stakingTxId);
    event BabylonStakeWithdraw(address indexed user, uint256 amount);
    
    constructor() ERC20("Vault Bitcoin (Babylon)", "vaultBTC") Ownable(msg.sender) {}
    
    /**
     * @notice Set Babylon staking contract address (owner only)
     * @dev For production deployment with real Babylon integration
     */
    function setBabylonContract(address _babylonContract) external onlyOwner {
        require(_babylonContract != address(0), "Invalid address");
        babylonStakingContract = _babylonContract;
    }
    
    /**
     * @notice Deposit Bitcoin staked through Babylon Protocol
     * @dev Current: Demo version for testing
     *      Production: Would verify Babylon staking proof
     * 
     * @param amount Amount of Bitcoin staked (in wei, 1 BTC = 1e18)
     * @param babylonTxId Babylon staking transaction ID
     * 
     * Production implementation would:
     * 1. Verify proof from Babylon validators
     * 2. Confirm Bitcoin is locked in Babylon staking contract
     * 3. Check staking parameters (timelock, etc.)
     */
    function deposit(uint256 amount, bytes32 babylonTxId) external {
        require(amount > 0, "Amount must be positive");
        
        // PRODUCTION: Add Babylon proof verification
        // require(verifyBabylonStakingProof(babylonTxId, amount), "Invalid Babylon stake");
        
        babylonStakes[msg.sender] = BabylonStake({
            babylonStakingTxId: babylonTxId,
            bitcoinAmount: amount,
            stakingHeight: block.number, // Would be Bitcoin block height in production
            lockTime: block.timestamp,
            owner: msg.sender
        });
        
        // Mint vaultBTC 1:1 with staked Bitcoin
        _mint(msg.sender, amount);
        emit BabylonStakeDeposit(msg.sender, amount, babylonTxId);
    }
    
    /**
     * @notice Withdraw and unstake from Babylon Protocol
     * @dev Current: Demo version
     *      Production: Would initiate Babylon unstaking process
     * 
     * @param amount Amount to unstake
     * 
     * Production implementation would:
     * 1. Burn vaultBTC tokens
     * 2. Initiate Babylon unstaking transaction
     * 3. Wait for Bitcoin network confirmation
     * 4. Release Bitcoin to user's BTC address
     */
    function withdraw(uint256 amount) external {
        require(balanceOf(msg.sender) >= amount, "Insufficient balance");
        
        // PRODUCTION: Initiate Babylon unstaking
        // babylonStaking.initiateUnstake(msg.sender, amount);
        
        _burn(msg.sender, amount);
        emit BabylonStakeWithdraw(msg.sender, amount);
    }
    
    /**
     * @notice Get Babylon stake details for an address
     */
    function getBabylonStake(address user) external view returns (BabylonStake memory) {
        return babylonStakes[user];
    }
    
    /**
     * @notice Mint tokens for testing (owner only)
     * @dev Remove this in production - only used for demo/testing
     */
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }
    
    /**
     * @notice Check if user has active Babylon stake
     */
    function hasActiveStake(address user) external view returns (bool) {
        return babylonStakes[user].bitcoinAmount > 0;
    }
}
