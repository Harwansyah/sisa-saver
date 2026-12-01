// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { AbstractReactive } from "@reactive/src/base/AbstractReactive.sol";

/// @title SisaReactive — the brain of SisaSaver, living on Reactive Lasna
/// @notice Subscribes to DepositReceived events from SisaVault on Base
///         Sepolia. On every deposit it computes the excess over the user's
///         keep amount and, when there is one, requests a callback to
///         SisaExecutor on Base Sepolia to sweep that excess to savings.
///         The reactive contract does the real work here: it reads the
///         deposit, does the math, and decides whether a sweep happens.
/// @dev Deployed on Reactive Lasna (chain 5318007). Must stay funded with
///      lREACT — reactive transactions are billed to this contract.
contract SisaReactive is AbstractReactive {
    address public owner;
    uint256 public immutable originChainId;
    address public immutable vault;
    uint256 public immutable topic0;
    uint256 public immutable destChainId;
    address public executor;

    uint64 private constant CALLBACK_GAS_LIMIT = 1_000_000;

    uint256 public totalSweeps;
    uint256 public totalSwept;
    mapping(address => uint256) public sweptOf;

    event SweepRequested(address indexed user, uint256 excess);
    event ExecutorSet(address indexed executor);

    error NotOwner();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    /// @param originChainId_ Chain the vault lives on (Base Sepolia: 84532).
    /// @param vault_         SisaVault address on the origin chain.
    /// @param topic0_        Topic 0 of DepositReceived(address,uint256,uint256,uint256).
    /// @param destChainId_   Chain the executor lives on (Base Sepolia: 84532).
    constructor(uint256 originChainId_, address vault_, uint256 topic0_, uint256 destChainId_) payable {
        owner = msg.sender;
        originChainId = originChainId_;
        vault = vault_;
        topic0 = topic0_;
        destChainId = destChainId_;
        SYSTEM.subscribe(
            originChainId_,
            vault_,
            topic0_,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    /// @notice Point the reactive contract at the executor (set after the
    ///         executor is deployed, since it needs this contract's address).
    function setExecutor(address executor_) external onlyOwner {
        executor = executor_;
        emit ExecutorSet(executor_);
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    function coverDebt() external {
        _coverDebt();
    }

    /// @inheritdoc IReactive
    function react(LogRecord memory log_) external onlySystem {
        // DepositReceived has 2 topics (signature + indexed user) -> LOG2.
        if (log_.topic0 != topic0 || log_.opCode != 2) return;
        address user = address(uint160(log_.topic1));
        (uint256 amount, uint256 newBalance, uint256 keepAmount) = abi.decode(
            log_.data,
            (uint256, uint256, uint256)
        );
        amount; // in the event for transparency; the math needs balance + keep
        if (newBalance <= keepAmount) return;
        uint256 excess = newBalance - keepAmount;
        if (executor == address(0)) return;

        totalSweeps += 1;
        totalSwept += excess;
        sweptOf[user] += excess;
        emit SweepRequested(user, excess);

        bytes memory payload = abi.encodeWithSignature(
            "sweepCallback(address,address,uint256)",
            address(0), // replaced by Reactive with this contract's address
            user,
            excess
        );
        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: destChainId,
                recipient: executor,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );
    }
}
