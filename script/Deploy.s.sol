// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {UserVaultFactory} from "../src/UserVaultFactory.sol";

/// @notice Deploys the UserVaultFactory.
///
/// Usage (local Anvil):
///   anvil &
///   forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 \
///       --private-key <ANVIL_KEY> --broadcast
///
/// The deployed address is printed to stdout and can be read from
/// broadcast/Deploy.s.sol/<chainId>/run-latest.json.
contract Deploy is Script {
    function run() external returns (address factoryAddr) {
        vm.startBroadcast();

        factoryAddr = address(new UserVaultFactory());

        vm.stopBroadcast();

        console.log("UserVaultFactory:", factoryAddr);
    }
}
