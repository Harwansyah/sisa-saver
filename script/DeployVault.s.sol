// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script } from "forge-std/Script.sol";
import { SisaVault } from "../src/SisaVault.sol";

/// @notice Deploys SisaVault on Base Sepolia.
///         Env: none. Prints the vault address.
contract DeployVault is Script {
    function run() external returns (address vault) {
        vm.startBroadcast();
        SisaVault v = new SisaVault();
        vm.stopBroadcast();
        vault = address(v);
    }
}
