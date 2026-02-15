// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {UserVaultFactory} from "../src/UserVaultFactory.sol";
import {IUserVault} from "../src/interfaces/IUserVault.sol";
import {ISwapRouter} from "../src/interfaces/ISwapRouter.sol";
import {IERC20} from "../src/interfaces/IERC20.sol";

interface IWETH {
    function deposit() external payable;
}

/// @notice Deploy script for Anvil mainnet fork.
///         The signer wraps 100 ETH → WETH, swaps it for USDC via Uniswap V3,
///         then deploys the factory and sets up a ready-to-use DCA vault.
///
/// Prerequisites:
///   anvil --fork-url https://eth.llamarpc.com
///
/// Usage:
///   forge script script/DeployFork.s.sol \
///       --rpc-url http://127.0.0.1:8545 \
///       --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
///       --broadcast
///
/// After running, copy the printed FACTORY_ADDRESS into your client.
contract DeployFork is Script {
    // ---- Mainnet addresses ----
    address constant USDC       = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant WETH       = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant UNI_ROUTER = 0xE592427A0AEce92De3Edee1F18E0157C05861564;

    // Swap params
    uint256 constant ETH_IN   = 10 ether;
    uint24  constant SWAP_FEE = 500;   // 0.05% WETH/USDC pool (most liquid)

    // Vault params
    uint256 constant DEPOSIT_AMOUNT    = 5_000e6;  // 5 000 USDC
    uint256 constant AMOUNT_PER_PERIOD = 100e6;    // 100 USDC per execution
    uint64  constant PERIOD_DURATION   = 5;        // 5 seconds for quick local testing
    uint24  constant POOL_FEE          = 500;

    function run() external {
        address broadcaster = msg.sender;

        vm.startBroadcast();

        // ---- Step 1: Wrap 100 ETH → WETH ----
        IWETH(WETH).deposit{value: ETH_IN}();

        // ---- Step 2: Swap 100 WETH → USDC ----
        IERC20(WETH).approve(UNI_ROUTER, ETH_IN);

        uint256 usdcReceived = ISwapRouter(UNI_ROUTER).exactInputSingle(
            ISwapRouter.ExactInputSingleParams({
                tokenIn:           WETH,
                tokenOut:          USDC,
                fee:               SWAP_FEE,
                recipient:         broadcaster,
                deadline:          type(uint).max,
                amountIn:          ETH_IN,
                amountOutMinimum:  0,
                sqrtPriceLimitX96: 0
            })
        );

        // ---- Step 3: Deploy factory + vault ----
        UserVaultFactory factory = new UserVaultFactory();
        address vaultAddr = factory.createVault(msg.sender);
        IUserVault vault = IUserVault(vaultAddr);

        // ---- Step 4: Deposit 5 000 USDC and configure DCA ----
        IERC20(USDC).approve(vaultAddr, DEPOSIT_AMOUNT);
        vault.deposit(USDC, DEPOSIT_AMOUNT);
        vault.setSwapRouter(UNI_ROUTER);
        vault.setDCAConfig(WETH, AMOUNT_PER_PERIOD, PERIOD_DURATION, POOL_FEE, 0, 0);

        vm.stopBroadcast();

        // ---- Output ----
        console.log("Swapped 10 WETH -> %s USDC", usdcReceived / 1e6);
        console.log("Factory: %s", address(factory));
        console.log("Vault:   %s", vaultAddr);
        console.log("Owner:   %s", broadcaster);
        console.log("Balance: 5000 USDC deposited, ~%s USDC remaining", (usdcReceived - DEPOSIT_AMOUNT) / 1e6);
        console.log("DCA:     100 USDC/5s -> WETH (pool fee 0.05%%)");
    }
}
