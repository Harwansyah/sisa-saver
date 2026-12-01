// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script } from "forge-std/Script.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { SisaExecutor } from "../src/SisaExecutor.sol";

/// @notice Deploys SisaExecutor on Base Sepolia, funded with ETH for
///         callback gas.
///         Env: REACTIVE_ADDRESS (SisaReactive on Lasna),
///              VAULT_ADDRESS (SisaVault on Base Sepolia).
///         Prints the executor address.
contract DeployExecutor is Script {
    address internal constant BASE_SEPOLIA_CALLBACK_PROXY =
        0x476F44b11F5C942c58f4c8E3d0300E5710743585;

    function run() external returns (address executor) {
        address reactive = vm.envAddress("REACTIVE_ADDRESS");
        address vault = vm.envAddress("VAULT_ADDRESS");
        vm.startBroadcast();
        SisaExecutor e = new SisaExecutor{ value: 0.002 ether }(
            IPayable(payable(BASE_SEPOLIA_CALLBACK_PROXY)),
            reactive,
            vault
        );
        vm.stopBroadcast();
        executor = address(e);
    }
}
