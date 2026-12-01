// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script } from "forge-std/Script.sol";
import { SisaReactive } from "../src/SisaReactive.sol";

/// @notice Deploys SisaReactive on Reactive Lasna, funded with lREACT.
///         Env: VAULT_ADDRESS (SisaVault on Base Sepolia).
///         Prints the reactive address.
contract DeployReactive is Script {
    uint256 internal constant BASE_SEPOLIA = 84532;
    uint256 internal constant TOPIC0 =
        0x63a1b41340d3fd2fe3898ccd22c34c3e3accb29dba1b64eafbfc63316106c6d3; // DepositReceived(address,uint256,uint256,uint256)

    function run() external returns (address reactive) {
        address vault = vm.envAddress("VAULT_ADDRESS");
        vm.startBroadcast();
        SisaReactive r = new SisaReactive{ value: 0.2 ether }(
            BASE_SEPOLIA,
            vault,
            TOPIC0,
            BASE_SEPOLIA
        );
        vm.stopBroadcast();
        reactive = address(r);
    }
}
