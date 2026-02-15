// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {UserVaultFactory} from "../src/UserVaultFactory.sol";
import {MockERC20} from "../test/utils/MockERC20.sol";

/// @notice Full local deployment for Anvil: deploys factory + mock USDC + mock WETH
///         and mints initial balances to the broadcaster.
///
/// Usage:
///   anvil &
///   forge script script/DeployLocal.s.sol \
///       --rpc-url http://127.0.0.1:8545 \
///       --private-key <ANVIL_PRIVATE_KEY> \
///       --broadcast
///
/// Copy the printed NEXT_PUBLIC_* lines into packages/ui/.env.local
contract DeployLocal is Script {
    function run() external {
        vm.startBroadcast();

        MockERC20 usdc = new MockERC20("USD Coin", "USDC", 6);
        MockERC20 weth = new MockERC20("Wrapped Ether", "WETH", 18);
        UserVaultFactory factory = new UserVaultFactory();

        // Mint generous starting balances to the deployer for local testing
        usdc.mint(msg.sender, 100_000e6); // 100 000 USDC
        weth.mint(msg.sender, 50e18);     // 50 WETH

        vm.stopBroadcast();

        console.log("=== Deployed addresses ===");
        console.log("Copy the lines below into packages/ui/.env.local\n");
        console.log("NEXT_PUBLIC_FACTORY_ADDRESS=%s", address(factory));
        console.log("NEXT_PUBLIC_USDC_ADDRESS=%s",    address(usdc));
        console.log("NEXT_PUBLIC_WETH_ADDRESS=%s",    address(weth));
        console.log("\nDeployer: %s", msg.sender);
        console.log("Chain ID: %s", block.chainid);
    }
}
