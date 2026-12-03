// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "./vendor/reactive-lib-omni/src/interfaces/ISystemContract.sol";
import { IReactive } from "./vendor/reactive-lib-omni/src/interfaces/IReactive.sol";
import { AbstractReactive } from "./vendor/reactive-lib-omni/src/base/AbstractReactive.sol";

/// @title GoalKeeperReactive
/// @notice Lives on Reactive Lasna. Subscribes to `GoalReached` events from
///         GoalVault on Ethereum Sepolia. When a saver hits their target,
///         this contract automatically requests a callback to BadgeMinter on
///         Ethereum Sepolia, which mints their achievement badge. The whole
///         loop runs on-chain — no off-chain bot or keeper involved.
contract GoalKeeperReactive is AbstractReactive {
    uint256 public immutable ORIGIN_CHAIN_ID;
    address public immutable VAULT;
    uint256 public immutable GOAL_REACHED_TOPIC0;
    uint256 public immutable DESTINATION_CHAIN_ID;
    address public immutable OWNER;

    /// @notice BadgeMinter on the destination chain; set after deployment.
    address public badgeMinter;

    uint64 public constant CALLBACK_GAS_LIMIT = 1_000_000;

    /// @dev Replay guard: one callback per origin transaction.
    mapping(uint256 => bool) private _processedTx;

    event BadgeCallbackRequested(address indexed user, uint256 amount, uint256 originTxHash);
    event BadgeMinterSet(address badgeMinter);

    error NotOwner();
    error BadgeMinterNotSet();

    constructor(
        uint256 originChainId_,
        address vault_,
        uint256 goalReachedTopic0_,
        uint256 destinationChainId_
    ) payable {
        ORIGIN_CHAIN_ID = originChainId_;
        VAULT = vault_;
        GOAL_REACHED_TOPIC0 = goalReachedTopic0_;
        DESTINATION_CHAIN_ID = destinationChainId_;
        OWNER = msg.sender;

        SYSTEM.subscribe(
            originChainId_,
            vault_,
            goalReachedTopic0_,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    /// @notice Point the reactive contract at the deployed BadgeMinter.
    function setBadgeMinter(address badgeMinter_) external {
        if (msg.sender != OWNER) revert NotOwner();
        badgeMinter = badgeMinter_;
        emit BadgeMinterSet(badgeMinter_);
    }

    /// @inheritdoc IReactive
    /// @dev GoalReached(address indexed user, uint256 amount, uint256 target)
    ///      arrives as a LOG2: topic1 = user, data = (amount, target).
    function react(LogRecord calldata log_) external onlySystem {
        if (log_.topic0 != GOAL_REACHED_TOPIC0) return;
        if (log_.chainId != ORIGIN_CHAIN_ID) return;
        if (log_.contractAddress != VAULT) return;
        if (log_.opCode != 2) return;
        if (_processedTx[log_.txHash]) return;
        _processedTx[log_.txHash] = true;

        address user = address(uint160(log_.topic1));
        (uint256 amount, ) = abi.decode(log_.data, (uint256, uint256));

        address recipient = badgeMinter;
        if (recipient == address(0)) revert BadgeMinterNotSet();

        // First argument is overwritten by the callback proxy with this
        // contract's address for authentication on the destination side.
        bytes memory payload = abi.encodeWithSignature(
            "awardBadge(address,address,uint256)",
            address(0),
            user,
            amount
        );

        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: DESTINATION_CHAIN_ID,
                recipient: recipient,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );

        emit BadgeCallbackRequested(user, amount, log_.txHash);
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    function coverDebt() external {
        _coverDebt();
    }
}
