// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

interface IAavePool {
    function supply(
        address asset,
        uint256 amount,
        address onBehalfOf,
        uint16 referralCode
    ) external;
    
    function withdraw(
        address asset,
        uint256 amount,
        address to
    ) external returns (uint256);
    
    function getUserAccountData(address user)
        external
        view
        returns (
            uint256 totalCollateralBase,
            uint256 totalDebtBase,
            uint256 availableBorrowsBase,
            uint256 currentLiquidationThreshold,
            uint256 ltv,
            uint256 healthFactor
        );
}

/**
 * @title AaveStrategy
 * @notice Strategy for lending vaultBTC on Aave
 * @dev This would be deployed separately and called by BTCVaultAggregator
 */
contract AaveStrategy is Ownable {
    using SafeERC20 for IERC20;
    
    IERC20 public immutable vaultBTC;
    IAavePool public immutable aavePool;
    address public immutable aggregator;
    
    uint256 public totalDeposited;
    
    event Deposited(uint256 amount);
    event Withdrawn(uint256 amount);
    
    modifier onlyAggregator() {
        require(msg.sender == aggregator, "Only aggregator");
        _;
    }
    
    constructor(
        address _vaultBTC,
        address _aavePool,
        address _aggregator
    ) Ownable(msg.sender) {
        vaultBTC = IERC20(_vaultBTC);
        aavePool = IAavePool(_aavePool);
        aggregator = _aggregator;
    }
    
    /**
     * @notice Deposit vaultBTC into Aave
     * @param amount Amount to deposit
     */
    function deposit(uint256 amount) external onlyAggregator returns (uint256) {
        require(amount > 0, "Amount must be positive");
        
        // Receive tokens from aggregator
        vaultBTC.safeTransferFrom(msg.sender, address(this), amount);
        
        // Approve Aave
        vaultBTC.forceApprove(address(aavePool), amount);
        
        // Supply to Aave
        aavePool.supply(
            address(vaultBTC),
            amount,
            address(this),
            0  // No referral code
        );
        
        totalDeposited += amount;
        emit Deposited(amount);
        
        return amount;
    }
    
    /**
     * @notice Withdraw vaultBTC from Aave
     * @param amount Amount to withdraw
     */
    function withdraw(uint256 amount) external onlyAggregator returns (uint256) {
        require(amount > 0, "Amount must be positive");
        require(amount <= totalDeposited, "Insufficient balance");
        
        // Withdraw from Aave
        uint256 withdrawn = aavePool.withdraw(
            address(vaultBTC),
            amount,
            aggregator  // Send directly to aggregator
        );
        
        totalDeposited -= withdrawn;
        emit Withdrawn(withdrawn);
        
        return withdrawn;
    }
    
    /**
     * @notice Get current health factor from Aave
     * @return Health factor (1e18 = 1.0)
     */
    function getHealthFactor() external view returns (uint256) {
        (, , , , , uint256 healthFactor) = aavePool.getUserAccountData(address(this));
        return healthFactor;
    }
    
    /**
     * @notice Get total value in strategy
     * @return Current balance in Aave
     */
    function getTotalValue() external view returns (uint256) {
        return totalDeposited; // In production, query aToken balance
    }
    
    /**
     * @notice Emergency withdraw all funds
     */
    function emergencyWithdraw() external onlyOwner {
        uint256 balance = totalDeposited;
        if (balance > 0) {
            aavePool.withdraw(address(vaultBTC), balance, aggregator);
            totalDeposited = 0;
        }
    }
}

