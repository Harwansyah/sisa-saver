// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script } from "forge-std/Script.sol";
import { SisaVault } from "../src/SisaVault.sol";
import { SisaReactive } from "../src/SisaReactive.sol";

/// @notice Wires the three contracts together. Run twice (once per chain):
///         - On Base Sepolia: sets the executor on the vault.
///         - On Lasna: sets the executor on the reactive contract.
///         Env: VAULT_ADDRESS, REACTIVE_ADDRESS, EXECUTOR_ADDRESS,
///              CONFIGURE_TARGET ("vault" or "reactive").
contract Configure is Script {
    function run() external {
        address vault = vm.envAddress("VAULT_ADDRESS");
        address reactive = vm.envAddress("REACTIVE_ADDRESS");
        address executor = vm.envAddress("EXECUTOR_ADDRESS");
        string memory target = vm.envString("CONFIGURE_TARGET");
        vm.startBroadcast();
        if (keccak256(bytes(target)) == keccak256(bytes("vault"))) {
            SisaVault(vault).setExecutor(executor);
        } else {
            SisaReactive(payable(reactive)).setExecutor(executor);
        }
        vm.stopBroadcast();
    }
}
