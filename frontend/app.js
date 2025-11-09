// Contract addresses (update after deployment)
const VAULT_BTC_ADDRESS = "0x959922bE3CAee4b8Cd9a407cc3ac1C251C2007B1";
const AGGREGATOR_ADDRESS = "0x9A9f2CCfdE556A7E9Ff0848998Aa4a0CFD8863AE";

// ABIs
const VAULT_BTC_ABI = [
    "function balanceOf(address) view returns (uint256)",
    "function approve(address spender, uint256 amount) returns (bool)",
    "function allowance(address owner, address spender) view returns (uint256)"
];

const AGGREGATOR_ABI = [
    "function deposit(uint256 amount)",
    "function withdraw(uint256 shares)",
    "function emergencyWithdraw()",
    "function getUserValue(address user) view returns (uint256)",
    "function userPositions(address) view returns (uint256 depositedAmount, uint256 shares, uint256 depositTime, uint256 lastRebalanceTime)"
];

let provider, signer, vaultBTC, aggregator, userAddress;
let depositTimestamp = null;
const ANNUAL_APY = 0.0824; // 8.24%

async function connectWallet() {
    try {
        if (typeof ethers === 'undefined') {
            showFeedback('depositFeedback', '⏳ Loading libraries...', 'pending');
            return;
        }
        
        if (VAULT_BTC_ADDRESS === "YOUR_VAULTBTC_ADDRESS") {
            showFeedback('depositFeedback', '⚠️ Deploy contracts first! Check console.', 'error');
            console.error('Run: npm run deploy:local');
            return;
        }
        
        if (typeof window.ethereum === 'undefined') {
            showFeedback('depositFeedback', '🦊 Please install MetaMask', 'error');
            return;
        }

        provider = new ethers.providers.Web3Provider(window.ethereum);
        await provider.send("eth_requestAccounts", []);
        signer = provider.getSigner();
        userAddress = await signer.getAddress();

        vaultBTC = new ethers.Contract(VAULT_BTC_ADDRESS, VAULT_BTC_ABI, signer);
        aggregator = new ethers.Contract(AGGREGATOR_ADDRESS, AGGREGATOR_ABI, signer);

        // Update UI
        document.getElementById('connectSection').classList.add('hidden');
        document.getElementById('walletSection').classList.remove('hidden');
        document.getElementById('heroSection').classList.add('hidden');
        document.getElementById('dashboard').classList.remove('hidden');
        document.getElementById('walletAddress').textContent = 
            userAddress.substring(0, 6) + '...' + userAddress.substring(38);

        await updateBalances();
        
        // Refresh every 5 seconds
        setInterval(updateBalances, 5000);
        
        // Update yield every second for smooth animation
        setInterval(updateYieldDisplay, 1000);
        
        console.log('✅ Connected:', userAddress);
    } catch (error) {
        console.error(error);
        showFeedback('depositFeedback', '❌ Connection failed: ' + error.message, 'error');
    }
}

async function updateBalances() {
    try {
        const balance = await vaultBTC.balanceOf(userAddress);
        const balanceFormatted = parseFloat(ethers.utils.formatEther(balance)).toFixed(4);
        
        document.getElementById('vaultBTCBalance').textContent = balanceFormatted;
        document.getElementById('depositBalance').textContent = balanceFormatted;

        const position = await aggregator.userPositions(userAddress);
        const depositedAmount = parseFloat(ethers.utils.formatEther(position.depositedAmount));
        const shares = parseFloat(ethers.utils.formatEther(position.shares));
        depositTimestamp = position.depositTime.toNumber();

        document.getElementById('depositedAmount').textContent = depositedAmount.toFixed(4);
        document.getElementById('withdrawBalance').textContent = shares.toFixed(4);

        const positionValue = await aggregator.getUserValue(userAddress);
        window.basePositionValue = parseFloat(ethers.utils.formatEther(positionValue));
        window.depositedAmountValue = depositedAmount;
        
        updateYieldDisplay();
    } catch (error) {
        console.error('Update error:', error);
    }
}

function updateYieldDisplay() {
    if (!window.depositedAmountValue || window.depositedAmountValue === 0) {
        document.getElementById('positionValue').textContent = '0.00';
        document.getElementById('yieldEarned').textContent = '+0.00';
        document.getElementById('yieldChange').textContent = '+0.00%';
        return;
    }

    const now = Math.floor(Date.now() / 1000);
    const timeElapsed = depositTimestamp ? (now - depositTimestamp) : 0;
    
    const secondsPerYear = 365 * 24 * 60 * 60;
    const yieldMultiplier = 1 + (ANNUAL_APY * (timeElapsed / secondsPerYear));
    const currentValue = window.depositedAmountValue * yieldMultiplier;
    const yieldEarned = currentValue - window.depositedAmountValue;
    const yieldPercentage = window.depositedAmountValue > 0 
        ? ((yieldEarned / window.depositedAmountValue) * 100) 
        : 0;

    document.getElementById('positionValue').textContent = currentValue.toFixed(4);
    document.getElementById('yieldEarned').textContent = '+' + yieldEarned.toFixed(6);
    document.getElementById('yieldChange').textContent = '+' + yieldPercentage.toFixed(3) + '%';
}

function setMaxDeposit() {
    const balance = document.getElementById('depositBalance').textContent;
    document.getElementById('depositAmount').value = parseFloat(balance);
}

function setMaxWithdraw() {
    const balance = document.getElementById('withdrawBalance').textContent;
    document.getElementById('withdrawAmount').value = parseFloat(balance);
}

async function deposit() {
    const amount = document.getElementById('depositAmount').value;
    
    if (!amount || amount <= 0) {
        showFeedback('depositFeedback', '⚠️ Enter a valid amount', 'error');
        return;
    }

    try {
        const amountWei = ethers.utils.parseEther(amount);
        
        // Check allowance first
        const currentAllowance = await vaultBTC.allowance(userAddress, AGGREGATOR_ADDRESS);
        
        if (currentAllowance.lt(amountWei)) {
            showFeedback('depositFeedback', '🔐 Step 1/2: Approving tokens... (Check MetaMask)', 'pending');
            const approveTx = await vaultBTC.approve(AGGREGATOR_ADDRESS, amountWei);
            showFeedback('depositFeedback', `⏳ Approval pending... <div class="tx-hash">TX: ${approveTx.hash}</div>`, 'pending');
            await approveTx.wait();
            showFeedback('depositFeedback', '✅ Approved! Now depositing...', 'success');
        }
        
        showFeedback('depositFeedback', '💰 Step 2/2: Depositing... (Check MetaMask)', 'pending');
        const depositTx = await aggregator.deposit(amountWei);
        showFeedback('depositFeedback', `⏳ Transaction pending... <div class="tx-hash">TX: ${depositTx.hash}</div>`, 'pending');
        
        await depositTx.wait();
        
        showFeedback('depositFeedback', `🎉 Successfully deposited ${amount} vaultBTC!<div class="tx-hash">TX: ${depositTx.hash}</div>`, 'success');
        document.getElementById('depositAmount').value = '';
        
        depositTimestamp = Math.floor(Date.now() / 1000);
        await updateBalances();
        
        setTimeout(() => {
            document.getElementById('depositFeedback').classList.remove('show');
        }, 8000);
    } catch (error) {
        console.error(error);
        if (error.code === 4001) {
            showFeedback('depositFeedback', '❌ Transaction rejected by user', 'error');
        } else {
            showFeedback('depositFeedback', '❌ Failed: ' + error.message, 'error');
        }
    }
}

async function withdraw() {
    const shares = document.getElementById('withdrawAmount').value;
    
    if (!shares || shares <= 0) {
        showFeedback('withdrawFeedback', '⚠️ Enter a valid amount', 'error');
        return;
    }

    try {
        showFeedback('withdrawFeedback', '💸 Withdrawing... (Check MetaMask)', 'pending');
        const sharesWei = ethers.utils.parseEther(shares);
        const tx = await aggregator.withdraw(sharesWei);
        showFeedback('withdrawFeedback', `⏳ Transaction pending... <div class="tx-hash">TX: ${tx.hash}</div>`, 'pending');
        
        await tx.wait();
        
        showFeedback('withdrawFeedback', `🎉 Successfully withdrew ${shares} shares!<div class="tx-hash">TX: ${tx.hash}</div>`, 'success');
        document.getElementById('withdrawAmount').value = '';
        await updateBalances();
        
        setTimeout(() => {
            document.getElementById('withdrawFeedback').classList.remove('show');
        }, 8000);
    } catch (error) {
        console.error(error);
        if (error.code === 4001) {
            showFeedback('withdrawFeedback', '❌ Transaction rejected by user', 'error');
        } else {
            showFeedback('withdrawFeedback', '❌ Failed: ' + error.message, 'error');
        }
    }
}

async function emergencyWithdraw() {
    if (!confirm('⚠️ Emergency withdraw ALL funds? This exits all positions immediately.')) {
        return;
    }

    try {
        showFeedback('emergencyFeedback', '🚨 Emergency withdrawing... (Check MetaMask)', 'pending');
        const tx = await aggregator.emergencyWithdraw();
        showFeedback('emergencyFeedback', `⏳ Transaction pending... <div class="tx-hash">TX: ${tx.hash}</div>`, 'pending');
        
        await tx.wait();
        
        showFeedback('emergencyFeedback', `✅ Emergency withdrawal complete!<div class="tx-hash">TX: ${tx.hash}</div>`, 'success');
        await updateBalances();
        
        setTimeout(() => {
            document.getElementById('emergencyFeedback').classList.remove('show');
        }, 8000);
    } catch (error) {
        console.error(error);
        if (error.code === 4001) {
            showFeedback('emergencyFeedback', '❌ Transaction rejected by user', 'error');
        } else {
            showFeedback('emergencyFeedback', '❌ Failed: ' + error.message, 'error');
        }
    }
}

function showFeedback(elementId, message, type) {
    const element = document.getElementById(elementId);
    element.innerHTML = message;
    element.className = `tx-feedback ${type} show`;
}
