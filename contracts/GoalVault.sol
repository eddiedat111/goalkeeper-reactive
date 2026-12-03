// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title GoalVault
/// @notice A personal savings-goal vault. Users set a target, deposit ETH,
///         and the vault emits `GoalReached` the moment their balance hits
///         the target. GoalKeeper's reactive contract listens for that event
///         on Reactive Network and automatically awards an on-chain badge —
///         no bots, no keepers, no manual claims.
contract GoalVault {
    struct Goal {
        uint256 target;
        uint256 saved;
        bool reached;
        uint256 reachedAt;
    }

    mapping(address => Goal) public goals;

    event GoalSet(address indexed user, uint256 target);
    event Deposited(address indexed user, uint256 amount, uint256 totalSaved);
    event GoalReached(address indexed user, uint256 amount, uint256 target);
    event Withdrawn(address indexed user, uint256 amount);

    error NoGoalSet();
    error ZeroAmount();
    error NothingToWithdraw();

    /// @notice Set (or reset) your savings target. Resetting clears the
    ///         "reached" flag so a new cycle can earn a new badge.
    function setGoal(uint256 target_) external {
        if (target_ == 0) revert ZeroAmount();
        Goal storage g = goals[msg.sender];
        g.target = target_;
        g.reached = false;
        g.reachedAt = 0;
        emit GoalSet(msg.sender, target_);
    }

    /// @notice Deposit ETH toward your goal.
    function deposit() external payable {
        if (msg.value == 0) revert ZeroAmount();
        Goal storage g = goals[msg.sender];
        if (g.target == 0) revert NoGoalSet();
        g.saved += msg.value;
        emit Deposited(msg.sender, msg.value, g.saved);
        if (!g.reached && g.saved >= g.target) {
            g.reached = true;
            g.reachedAt = block.timestamp;
            emit GoalReached(msg.sender, g.saved, g.target);
        }
    }

    /// @notice Withdraw everything you saved.
    function withdraw() external {
        Goal storage g = goals[msg.sender];
        uint256 amount = g.saved;
        if (amount == 0) revert NothingToWithdraw();
        g.saved = 0;
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "transfer failed");
        emit Withdrawn(msg.sender, amount);
    }

    function progress(address user_) external view returns (uint256 saved, uint256 target, bool reached) {
        Goal storage g = goals[user_];
        return (g.saved, g.target, g.reached);
    }
}
