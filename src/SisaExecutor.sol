// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { AbstractCallback } from "@reactive/src/base/AbstractCallback.sol";

interface ISisaVault {
    function release(address user_, uint256 amount_) external;
    function savingsOf(address user_) external view returns (address);
    function balanceOf(address user_) external view returns (uint256);
    function keepAmountOf(address user_) external view returns (uint256);
}

/// @title SisaExecutor — the hands of SisaSaver, living on Base Sepolia
/// @notice Receives callbacks from SisaReactive on Lasna and sweeps the
///         excess to the user's savings address. It re-checks the excess
///         against the vault's live state before moving anything, so a
///         stale or oversized callback can never over-sweep (it clamps to
///         the real excess, and sweeps nothing when there is none).
/// @dev Deployed on Base Sepolia (chain 84532). Must stay funded with
///      Base Sepolia ETH — callbacks are billed to this contract.
contract SisaExecutor is AbstractCallback {
    ISisaVault public immutable vault;

    event Swept(address indexed user, address indexed savings, uint256 requested, uint256 swept);

    /// @param callbackProxy_ Base Sepolia callback proxy (0x476F44b11F5C942c58f4c8E3d0300E5710743585).
    /// @param callbackSender_ SisaReactive address on Lasna.
    /// @param vault_          SisaVault address on Base Sepolia.
    constructor(
        IPayable callbackProxy_,
        address callbackSender_,
        address vault_
    ) payable AbstractCallback(callbackProxy_, callbackSender_) {
        vault = ISisaVault(vault_);
    }

    /// @notice Called by Reactive Network (via the callback proxy) when the
    ///         reactive contract requested a sweep. `reactive_` is injected
    ///         by the network with the requesting reactive contract's address.
    function sweepCallback(address reactive_, address user_, uint256 amount_)
        external
        onlyServiceProvider
        onlyCallbackSender(reactive_)
    {
        address savings = vault.savingsOf(user_);
        uint256 balance = vault.balanceOf(user_);
        uint256 keep = vault.keepAmountOf(user_);
        uint256 actualExcess = balance > keep ? balance - keep : 0;
        uint256 toSweep = amount_ < actualExcess ? amount_ : actualExcess;
        if (toSweep > 0 && savings != address(0)) {
            vault.release(user_, toSweep);
        }
        emit Swept(user_, savings, amount_, toSweep);
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    function coverDebt() external {
        _coverDebt();
    }
}
