// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {UserVaultFactory} from "../src/UserVaultFactory.sol";

/// @notice Creates a new UserVault for the broadcaster via the factory.
///
/// Usage:
///   forge script script/CreateVault.s.sol --rpc-url <RPC> \
///       --private-key <KEY> --broadcast \
///       --sig "run(address,address)" <FACTORY_ADDR> <EXECUTOR_ADDR>
///
/// Set EXECUTOR_ADDR to address(0) to skip whitelisting a default executor.
contract CreateVault is Script {
    function run(address factoryAddr, address defaultExecutor) external returns (address vaultAddr) {
        UserVaultFactory factory = UserVaultFactory(factoryAddr);

        vm.startBroadcast();
        vaultAddr = factory.createVault(defaultExecutor);
        vm.stopBroadcast();

        console.log("Vault created:", vaultAddr);
        console.log("Owner:        ", msg.sender);
        console.log("Executor:     ", defaultExecutor);
    }
}
