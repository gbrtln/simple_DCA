// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {UserVault} from "../../src/UserVault.sol";
import {UserVaultFactory} from "../../src/UserVaultFactory.sol";
import {MockERC20} from "./MockERC20.sol";
import {MockSwapRouter} from "./MockSwapRouter.sol";

abstract contract BaseTest is Test {
    UserVaultFactory internal factory;

    MockERC20 internal usdc;
    MockERC20 internal weth;
    MockSwapRouter internal router;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper"); // executor
    address internal attacker = makeAddr("attacker");

    // 1 USDC buys 0.0005 WETH (i.e. 1 WETH = 2000 USDC)
    // rate = 0.0005e18 = 5e14
    uint256 internal constant SWAP_RATE = 5e14;

    function setUp() public virtual {
        usdc = new MockERC20("USD Coin", "USDC", 6);
        weth = new MockERC20("Wrapped Ether", "WETH", 18);
        router = new MockSwapRouter(SWAP_RATE);
        factory = new UserVaultFactory();

        // Fund alice with 10 000 USDC
        usdc.mint(alice, 10_000e6);

        vm.label(address(usdc), "USDC");
        vm.label(address(weth), "WETH");
        vm.label(address(router), "MockSwapRouter");
        vm.label(address(factory), "UserVaultFactory");
        vm.label(alice, "alice");
        vm.label(bob, "bob");
        vm.label(keeper, "keeper");
        vm.label(attacker, "attacker");
    }

    // ---- Helpers ----

    /// @dev Creates a vault for alice via the factory and returns it.
    function _createVaultForAlice() internal returns (UserVault vault) {
        vm.prank(alice);
        vault = UserVault(factory.createVault(keeper));
    }

    /// @dev Configures a standard daily DCA from USDC to WETH (100 USDC/day).
    ///      Uses the 0.3% Uniswap V3 fee tier (poolFee = 3000).
    function _setupDCA(UserVault vault) internal {
        vm.startPrank(alice);
        usdc.approve(address(vault), type(uint256).max);
        vault.deposit(address(usdc), 1_000e6);
        vault.setSwapRouter(address(router));
        vault.setDCAConfig(
            address(weth),
            100e6, // 100 USDC per execution
            1 days, // every day
            3000, // 0.3% Uniswap V3 pool fee
            0, // start now
            0 // no expiry
        );
        vm.stopPrank();
    }
}
