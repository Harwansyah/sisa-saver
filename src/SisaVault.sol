// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title SisaVault — spending vault with an automatic savings sweep
/// @notice Users deposit ETH, set how much they want to KEEP in the vault
///         (their spending money) and where the rest should go (their
///         savings address). Every deposit emits DepositReceived, which the
///         SisaReactive contract on Reactive Lasna watches. When a deposit
///         pushes the balance above the keep amount, the reactive contract
///         asks SisaExecutor to sweep the excess to savings — fully on-chain,
///         no bot, no keeper.
/// @dev Origin contract on Base Sepolia (chain 84532). Holds pooled ETH;
///      per-user balances are tracked in storage.
contract SisaVault {
    address public owner;
    address public executor;

    mapping(address => uint256) public balanceOf;
    mapping(address => uint256) public keepAmountOf;
    mapping(address => address) public savingsOf;

    event Configured(address indexed user, uint256 keepAmount, address savings);
    event DepositReceived(address indexed user, uint256 amount, uint256 newBalance, uint256 keepAmount);
    event Released(address indexed user, address indexed savings, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event ExecutorSet(address indexed executor);

    error NotOwner();
    error OnlyExecutor();
    error NoSavingsSet();
    error InsufficientBalance();
    error ExceedsExcess();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    /// @notice Point the vault at the executor (the only contract allowed
    ///         to move funds out as a sweep). Set once by the owner after
    ///         the executor is deployed.
    function setExecutor(address executor_) external onlyOwner {
        executor = executor_;
        emit ExecutorSet(executor_);
    }

    /// @notice Set your keep amount (wei you want to keep as spending
    ///         money) and your savings address. Can be updated anytime.
    function configure(uint256 keepAmount_, address savings_) external {
        keepAmountOf[msg.sender] = keepAmount_;
        savingsOf[msg.sender] = savings_;
        emit Configured(msg.sender, keepAmount_, savings_);
    }

    /// @notice Deposit ETH into your vault balance.
    function deposit() external payable {
        balanceOf[msg.sender] += msg.value;
        emit DepositReceived(
            msg.sender,
            msg.value,
            balanceOf[msg.sender],
            keepAmountOf[msg.sender]
        );
    }

    /// @notice Move `amount` of a user's balance above their keep amount to
    ///         their savings address. Only the executor may call this, and
    ///         only for the genuine excess — the vault re-checks the excess
    ///         itself, so a bad callback can never drain a user.
    function release(address user_, uint256 amount_) external {
        if (msg.sender != executor) revert OnlyExecutor();
        address savings = savingsOf[user_];
        if (savings == address(0)) revert NoSavingsSet();
        uint256 balance = balanceOf[user_];
        uint256 keep = keepAmountOf[user_];
        if (balance <= keep) revert ExceedsExcess();
        if (amount_ > balance - keep) revert ExceedsExcess();
        balanceOf[user_] = balance - amount_;
        (bool ok, ) = savings.call{value: amount_}("");
        if (!ok) revert InsufficientBalance();
        emit Released(user_, savings, amount_);
    }

    /// @notice Withdraw your own funds anytime. Sweeps never touch money
    ///         below your keep amount, and neither does anyone else.
    function withdraw(uint256 amount_) external {
        if (amount_ > balanceOf[msg.sender]) revert InsufficientBalance();
        balanceOf[msg.sender] -= amount_;
        (bool ok, ) = msg.sender.call{value: amount_}("");
        if (!ok) revert InsufficientBalance();
        emit Withdrawn(msg.sender, amount_);
    }
}
