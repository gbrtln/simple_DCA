// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {IUserVault} from "../src/interfaces/IUserVault.sol";
import {IERC20} from "../src/interfaces/IERC20.sol";
import {DCALib} from "../src/libraries/DCALib.sol";

/// @notice Triggers one DCA purchase on an existing vault and prints balance changes.
///
/// Usage:
///   forge script script/Execute.s.sol \
///       --rpc-url http://127.0.0.1:8545 \
///       --private-key <PRIVATE_KEY> \
///       --broadcast \
///       --sig "run(address,uint256)" <VAULT_ADDRESS> <MIN_AMOUNT_OUT>
///
/// Example — no slippage guard (local fork testing):
///   forge script script/Execute.s.sol \
///       --rpc-url http://127.0.0.1:8545 \
///       --private-key <PRIVATE-KEY> \
///       --broadcast \
///       --sig "run(address,uint256)" <VAULT_ADDRESS> 0
///
/// MIN_AMOUNT_OUT is in output-token wei (e.g. 30000000000000000 for 0.03 WETH).
/// Pass 0 to skip the slippage guard (only safe on a local fork).
contract Execute is Script {
    function run(address vaultAddr, uint256 minAmountOut) external {
        IUserVault vault = IUserVault(vaultAddr);
        DCALib.DCAConfig memory cfg = vault.getConfig();

        // ---- Read balances BEFORE ----
        uint256 inputBefore  = vault.idleBalance();
        uint256 outputBefore = IERC20(cfg.outputToken).balanceOf(vaultAddr);

        console.log("=== Before execute() ===");
        console.log("  inputToken  :", cfg.inputToken);
        console.log("  idle balance:", inputBefore);
        console.log("  outputToken :", cfg.outputToken);
        console.log("  out balance :", outputBefore);

        // ---- Execute ----
        vm.startBroadcast();
        vault.execute(minAmountOut);
        vm.stopBroadcast();

        // ---- Read balances AFTER ----
        uint256 inputAfter  = vault.idleBalance();
        uint256 outputAfter = IERC20(cfg.outputToken).balanceOf(vaultAddr);

        console.log("");
        console.log("=== After execute() ===");
        console.log("  idle balance:", inputAfter);
        console.log("  out balance :", outputAfter);

        console.log("");
        console.log("=== Delta ===");
        console.log("  Input  spent  (raw):", inputBefore  - inputAfter);
        console.log("  Output gained (raw):", outputAfter  - outputBefore);
    }
}
