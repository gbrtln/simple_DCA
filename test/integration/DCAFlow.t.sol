// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseTest} from "../utils/BaseTest.t.sol";
import {UserVault} from "../../src/UserVault.sol";
import {IUserVault} from "../../src/interfaces/IUserVault.sol";

contract DCAFlowTest is BaseTest {
    UserVault internal vault;

    function setUp() public override {
        super.setUp();
        vault = _createVaultForAlice();
        _setupDCA(vault);
    }

    // ---- Full DCA Flow ----

    function test_FullFlow_DepositConfigureExecute() public {
        // Alice's vault: 1000 USDC, 100 USDC/day DCA into WETH
        assertEq(vault.idleBalance(), 1_000e6);
        assertTrue(vault.canExecute());

        vm.prank(keeper);
        vault.execute(0);

        // 100 USDC consumed
        assertEq(vault.idleBalance(), 900e6);
        // Some WETH received
        assertGt(weth.balanceOf(address(vault)), 0);
        // Timestamps updated
        assertEq(vault.getConfig().lastExecutedAt, uint64(block.timestamp));
    }

    function test_Flow_KeeperExecutesMultipleCycles() public {
        uint256 initialBalance = vault.idleBalance();
        uint256 wethBefore = weth.balanceOf(address(vault));

        for (uint256 i = 0; i < 3; i++) {
            vm.prank(keeper);
            vault.execute(0);
            // Advance one full period before next execution
            vm.warp(block.timestamp + 1 days);
        }

        assertEq(vault.idleBalance(), initialBalance - 3 * 100e6);
        assertGt(weth.balanceOf(address(vault)), wethBefore);
    }

    function test_Flow_ExecutionStopsAtEndAt() public {
        // Reconfigure with a 2-day window
        vm.startPrank(alice);
        uint64 start = uint64(block.timestamp);
        uint64 end = uint64(block.timestamp) + 2 days;
        vault.setDCAConfig(address(weth), 100e6, 1 days, 3000, start, end);
        vm.stopPrank();

        // Execute on day 0 (valid)
        vm.prank(keeper);
        vault.execute(0);

        // Warp past the end
        vm.warp(block.timestamp + 3 days);
        assertFalse(vault.canExecute());

        vm.prank(keeper);
        vm.expectRevert(IUserVault.NotReady.selector);
        vault.execute(0);
    }

    function test_Flow_AttackerCannotExecute() public {
        vm.prank(attacker);
        vm.expectRevert(IUserVault.NotExecutor.selector);
        vault.execute(0);
    }

    function test_Flow_PauseAndResume() public {
        // Pause mid-flow
        vm.prank(alice);
        vault.setActive(false);
        assertFalse(vault.canExecute());

        vm.prank(keeper);
        vm.expectRevert(IUserVault.NotReady.selector);
        vault.execute(0);

        // Resume
        vm.prank(alice);
        vault.setActive(true);
        assertTrue(vault.canExecute());

        // Execute successfully
        vm.prank(keeper);
        vault.execute(0);
        assertEq(vault.idleBalance(), 900e6);
    }

    function test_Flow_OwnerCanWithdrawOutputTokenAnytime() public {
        // Execute once to receive WETH
        vm.prank(keeper);
        vault.execute(0);

        uint256 wethBalance = weth.balanceOf(address(vault));
        assertGt(wethBalance, 0);

        // Owner withdraws the accumulated WETH
        vm.prank(alice);
        vault.withdraw(address(weth), wethBalance);

        assertEq(weth.balanceOf(address(vault)), 0);
        assertEq(weth.balanceOf(alice), wethBalance);
    }

    function test_Flow_CannotRunDryIfBalanceInsufficient() public {
        // Drain most of the balance first
        vm.prank(alice);
        vault.withdraw(address(usdc), 950e6); // only 50 USDC left

        // 50 USDC < 100 USDC amountPerPeriod
        assertFalse(vault.canExecute());

        vm.prank(keeper);
        vm.expectRevert(IUserVault.NotReady.selector);
        vault.execute(0);
    }

    function test_Flow_SecondUserGetsIndependentVault() public {
        // Bob creates his own vault with different settings
        usdc.mint(bob, 5_000e6);
        vm.prank(bob);
        UserVault bobVault = UserVault(factory.createVault(keeper));

        vm.startPrank(bob);
        usdc.approve(address(bobVault), type(uint256).max);
        bobVault.deposit(address(usdc), 500e6);
        bobVault.setSwapRouter(address(router));
        bobVault.setDCAConfig(address(weth), 50e6, 12 hours, 3000, 0, 0);
        vm.stopPrank();

        // Both vaults can execute independently
        assertTrue(vault.canExecute());
        assertTrue(bobVault.canExecute());

        vm.prank(keeper);
        vault.execute(0);
        vm.prank(keeper);
        bobVault.execute(0);

        assertEq(vault.idleBalance(), 900e6);
        assertEq(bobVault.idleBalance(), 450e6);
    }

    // ---- Fuzz ----

    function testFuzz_AmountAndPeriod(uint96 amount, uint32 period) public {
        // Bound inputs to realistic ranges
        uint256 boundedAmount = bound(uint256(amount), 1, 10_000e6); // 1 to 10k USDC
        uint64 boundedPeriod = uint64(bound(uint256(period), 1 hours, 365 days));

        // Fund alice with enough
        usdc.mint(alice, boundedAmount * 2);

        vm.prank(bob);
        UserVault fuzzVault = UserVault(factory.createVault(keeper));

        usdc.mint(bob, boundedAmount * 2);
        vm.startPrank(bob);
        usdc.approve(address(fuzzVault), type(uint256).max);
        fuzzVault.deposit(address(usdc), boundedAmount * 2);
        fuzzVault.setSwapRouter(address(router));
        fuzzVault.setDCAConfig(address(weth), boundedAmount, boundedPeriod, 3000, 0, 0);
        vm.stopPrank();

        assertTrue(fuzzVault.canExecute());

        vm.prank(keeper);
        fuzzVault.execute(0);

        assertEq(fuzzVault.idleBalance(), boundedAmount); // one period worth remains
        assertEq(fuzzVault.getConfig().lastExecutedAt, uint64(block.timestamp));
    }
}
