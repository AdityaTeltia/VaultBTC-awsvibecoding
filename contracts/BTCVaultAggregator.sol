// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title BTCVaultAggregator
 * @notice Core protocol for yield optimization of vaultBTC across multiple DeFi strategies
 * @dev Manages deposits, strategy allocation, and automated rebalancing
 */
contract BTCVaultAggregator is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;
    
    IERC20 public immutable vaultBTC;
    
    struct UserPosition {
        uint256 depositedAmount;
        uint256 shares;
        uint256 depositTime;
        uint256 lastRebalanceTime;
    }
    
    struct Strategy {
        address strategyAddress;
        uint256 allocatedAmount;
        uint256 targetAllocation;  // Percentage in basis points (10000 = 100%)
        uint256 healthFactor;      // Current health factor (10000 = 1.0)
        bool isActive;
    }
    
    mapping(address => UserPosition) public userPositions;
    mapping(uint256 => Strategy) public strategies;
    uint256 public strategyCount;
    
    uint256 public totalDeposits;
    uint256 public totalShares;
    uint256 public safetyBufferBps = 2000; // 20% kept liquid for rebalancing
    uint256 public minHealthFactor = 15000; // 1.5x minimum health factor
    
    uint256 private constant BPS = 10000;
    uint256 private constant HEALTH_FACTOR_PRECISION = 10000;
    
    event Deposit(address indexed user, uint256 amount, uint256 shares);
    event Withdraw(address indexed user, uint256 amount, uint256 shares);
    event StrategyAdded(uint256 indexed strategyId, address strategyAddress);
    event Rebalanced(uint256 indexed strategyId, uint256 newAllocation);
    event EmergencyWithdrawal(address indexed user, uint256 amount);
    
    constructor(address _vaultBTC) Ownable(msg.sender) {
        require(_vaultBTC != address(0), "Invalid vaultBTC address");
        vaultBTC = IERC20(_vaultBTC);
    }
    
    /**
     * @notice Deposit vaultBTC and receive shares
     */
    function deposit(uint256 amount) external nonReentrant {
        require(amount > 0, "Amount must be positive");
        
        vaultBTC.safeTransferFrom(msg.sender, address(this), amount);
        
        uint256 shares = totalShares == 0 ? amount : (amount * totalShares) / totalDeposits;
        
        userPositions[msg.sender].depositedAmount += amount;
        userPositions[msg.sender].shares += shares;
        userPositions[msg.sender].depositTime = block.timestamp;
        
        totalDeposits += amount;
        totalShares += shares;
        
        emit Deposit(msg.sender, amount, shares);
        
        // Auto-allocate to strategies
        _allocateToStrategies(amount);
    }
    
    /**
     * @notice Withdraw vaultBTC by burning shares
     */
    function withdraw(uint256 shares) external nonReentrant {
        require(shares > 0, "Shares must be positive");
        require(userPositions[msg.sender].shares >= shares, "Insufficient shares");
        
        uint256 amount = (shares * totalDeposits) / totalShares;
        
        userPositions[msg.sender].shares -= shares;
        userPositions[msg.sender].depositedAmount -= amount;
        totalShares -= shares;
        totalDeposits -= amount;
        
        // Withdraw from strategies if needed
        _withdrawFromStrategies(amount);
        
        vaultBTC.safeTransfer(msg.sender, amount);
        
        emit Withdraw(msg.sender, amount, shares);
    }
    
    /**
     * @notice Add a new yield strategy
     */
    function addStrategy(
        address strategyAddress,
        uint256 targetAllocation
    ) external onlyOwner {
        require(strategyAddress != address(0), "Invalid strategy address");
        require(targetAllocation <= BPS, "Invalid allocation");
        
        strategies[strategyCount] = Strategy({
            strategyAddress: strategyAddress,
            allocatedAmount: 0,
            targetAllocation: targetAllocation,
            healthFactor: HEALTH_FACTOR_PRECISION * 2, // Start at 2.0x
            isActive: true
        });
        
        emit StrategyAdded(strategyCount, strategyAddress);
        strategyCount++;
    }
    
    /**
     * @notice Rebalance strategies based on health factors
     */
    function rebalance() external {
        for (uint256 i = 0; i < strategyCount; i++) {
            Strategy storage strategy = strategies[i];
            
            if (!strategy.isActive) continue;
            
            // Simulate health factor check (in production, query actual protocol)
            uint256 currentHealth = _getStrategyHealth(i);
            strategy.healthFactor = currentHealth;
            
            // If health factor too low, reduce allocation
            if (currentHealth < minHealthFactor) {
                uint256 reduceAmount = strategy.allocatedAmount / 4; // Reduce by 25%
                _withdrawFromStrategy(i, reduceAmount);
                emit Rebalanced(i, strategy.allocatedAmount);
            }
        }
    }
    
    /**
     * @notice Emergency withdrawal bypassing normal flow
     */
    function emergencyWithdraw() external nonReentrant {
        uint256 shares = userPositions[msg.sender].shares;
        require(shares > 0, "No position");
        
        uint256 amount = (shares * totalDeposits) / totalShares;
        
        userPositions[msg.sender].shares = 0;
        userPositions[msg.sender].depositedAmount = 0;
        totalShares -= shares;
        totalDeposits -= amount;
        
        vaultBTC.safeTransfer(msg.sender, amount);
        
        emit EmergencyWithdrawal(msg.sender, amount);
    }
    
    /**
     * @notice Get user's current position value
     */
    function getUserValue(address user) external view returns (uint256) {
        if (totalShares == 0) return 0;
        return (userPositions[user].shares * totalDeposits) / totalShares;
    }
    
    /**
     * @notice Internal: Allocate funds to strategies
     */
    function _allocateToStrategies(uint256 amount) internal {
        uint256 safetyBuffer = (amount * safetyBufferBps) / BPS;
        uint256 allocatable = amount - safetyBuffer;
        
        for (uint256 i = 0; i < strategyCount; i++) {
            if (!strategies[i].isActive) continue;
            
            uint256 allocation = (allocatable * strategies[i].targetAllocation) / BPS;
            strategies[i].allocatedAmount += allocation;
        }
    }
    
    /**
     * @notice Internal: Withdraw from strategies
     */
    function _withdrawFromStrategies(uint256 amount) internal {
        uint256 remaining = amount;
        
        for (uint256 i = 0; i < strategyCount && remaining > 0; i++) {
            if (strategies[i].allocatedAmount == 0) continue;
            
            uint256 withdrawAmount = remaining > strategies[i].allocatedAmount 
                ? strategies[i].allocatedAmount 
                : remaining;
            
            _withdrawFromStrategy(i, withdrawAmount);
            remaining -= withdrawAmount;
        }
    }
    
    /**
     * @notice Internal: Withdraw from specific strategy
     */
    function _withdrawFromStrategy(uint256 strategyId, uint256 amount) internal {
        strategies[strategyId].allocatedAmount -= amount;
    }
    
    /**
     * @notice Internal: Get strategy health factor (simulated)
     */
    function _getStrategyHealth(uint256 strategyId) internal view returns (uint256) {
        // Simulate health factor calculation
        // In production, this would query actual lending protocol
        return strategies[strategyId].healthFactor;
    }
    
    /**
     * @notice Update safety buffer percentage
     */
    function setSafetyBuffer(uint256 newBufferBps) external onlyOwner {
        require(newBufferBps <= BPS, "Invalid buffer");
        safetyBufferBps = newBufferBps;
    }
    
    /**
     * @notice Update minimum health factor
     */
    function setMinHealthFactor(uint256 newMinHealth) external onlyOwner {
        require(newMinHealth > HEALTH_FACTOR_PRECISION, "Health factor too low");
        minHealthFactor = newMinHealth;
    }
}
