// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseTest} from "./utils/BaseTest.t.sol";
import {UserVault} from "../src/UserVault.sol";
import {IUserVault} from "../src/interfaces/IUserVault.sol";
import {DCALib} from "../src/libraries/DCALib.sol";

contract UserVaultTest is BaseTest {
    UserVault internal vault;

    // Mirror events from UserVault for vm.expectEmit assertions
    event Deposited(address indexed sender, address indexed token, uint256 amount);
    event DCAExecuted(
        address indexed executor,
        address indexed outputToken,
        uint256 inputSpent,
        uint256 outputReceived,
        uint64 executedAt
    );

    function setUp() public override {
        super.setUp();
        vault = _createVaultForAlice();
    }

    // ---- Initialization ----

    function test_Initialize_SetsOwner() public view {
        assertEq(vault.owner(), alice);
    }

    function test_Initialize_WhitelistsDefaultExecutor() public view {
        assertTrue(vault.isExecutor(keeper));
    }

    function test_Initialize_ZeroOwnerReverts() public {
        vm.expectRevert(IUserVault.ZeroAddress.selector);
        new UserVault(address(0), keeper);
    }

    function test_Initialize_NoDefaultExecutorAllowed() public {
        vm.prank(bob);
        UserVault bobVault = UserVault(factory.createVault(address(0)));
        assertFalse(bobVault.isExecutor(keeper));
        assertEq(bobVault.owner(), bob);
    }

    // ---- DCA Config ----

    function test_SetDCAConfig_ByOwner() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 1_000e6);
        vault.deposit(address(usdc), 1_000e6);
        vault.setSwapRouter(address(router));
        vault.setDCAConfig(address(weth), 100e6, 1 days, 3000, 0, 0);
        vm.stopPrank();

        DCALib.DCAConfig memory cfg = vault.getConfig();
        assertEq(cfg.outputToken, address(weth));
        assertEq(cfg.amountPerPeriod, 100e6);
        assertEq(cfg.periodDuration, 1 days);
        assertEq(cfg.poolFee, 3000);
        assertTrue(cfg.active);
    }

    function test_SetDCAConfig_ByNonOwner_Reverts() public {
        vm.prank(attacker);
        vm.expectRevert(IUserVault.NotOwner.selector);
        vault.setDCAConfig(address(weth), 100e6, 1 days, 3000, 0, 0);
    }

    function test_SetDCAConfig_ZeroOutputToken_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(DCALib.ZeroAddress.selector);
        vault.setDCAConfig(address(0), 100e6, 1 days, 3000, 0, 0);
    }

    function test_SetDCAConfig_ZeroAmount_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(DCALib.InvalidAmount.selector);
        vault.setDCAConfig(address(weth), 0, 1 days, 3000, 0, 0);
    }

    function test_SetDCAConfig_ZeroPeriod_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(DCALib.InvalidPeriod.selector);
        vault.setDCAConfig(address(weth), 100e6, 0, 3000, 0, 0);
    }

    function test_SetDCAConfig_ZeroPoolFee_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(DCALib.InvalidPoolFee.selector);
        vault.setDCAConfig(address(weth), 100e6, 1 days, 0, 0, 0);
    }

    function test_SetDCAConfig_EndBeforeStart_Reverts() public {
        uint64 start = uint64(block.timestamp) + 1 days;
        uint64 end = uint64(block.timestamp); // end < start
        vm.prank(alice);
        vm.expectRevert(DCALib.EndBeforeStart.selector);
        vault.setDCAConfig(address(weth), 100e6, 1 days, 3000, start, end);
    }

    // ---- Deposit ----

    function test_Deposit_UpdatesIdleBalance() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 500e6);
        vault.deposit(address(usdc), 500e6);
        vm.stopPrank();

        assertEq(vault.idleBalance(), 500e6);
    }

    function test_Deposit_EmitsEvent() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 500e6);
        vm.expectEmit(true, true, false, true);
        emit Deposited(alice, address(usdc), 500e6);
        vault.deposit(address(usdc), 500e6);
        vm.stopPrank();
    }

    function test_Deposit_ZeroAmount_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(IUserVault.ZeroAmount.selector);
        vault.deposit(address(usdc), 0);
    }

    function test_Deposit_SetsInputTokenOnFirstDeposit() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 100e6);
        vault.deposit(address(usdc), 100e6);
        vm.stopPrank();

        assertEq(vault.getConfig().inputToken, address(usdc));
    }

    // ---- Withdraw ----

    function test_Withdraw_ByOwner() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 200e6);
        vault.deposit(address(usdc), 200e6);
        vault.withdraw(address(usdc), 200e6);
        vm.stopPrank();

        assertEq(vault.idleBalance(), 0);
        assertEq(usdc.balanceOf(alice), 10_000e6); // back to initial
    }

    function test_Withdraw_ByNonOwner_Reverts() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 200e6);
        vault.deposit(address(usdc), 200e6);
        vm.stopPrank();

        vm.prank(attacker);
        vm.expectRevert(IUserVault.NotOwner.selector);
        vault.withdraw(address(usdc), 200e6);
    }

    function test_Withdraw_ZeroAmount_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(IUserVault.ZeroAmount.selector);
        vault.withdraw(address(usdc), 0);
    }

    // ---- Executor Whitelist ----

    function test_SetExecutor_AddAndRemove() public {
        address newKeeper = makeAddr("newKeeper");
        vm.prank(alice);
        vault.setExecutor(newKeeper, true);
        assertTrue(vault.isExecutor(newKeeper));

        vm.prank(alice);
        vault.setExecutor(newKeeper, false);
        assertFalse(vault.isExecutor(newKeeper));
    }

    function test_SetExecutor_ByNonOwner_Reverts() public {
        vm.prank(attacker);
        vm.expectRevert(IUserVault.NotOwner.selector);
        vault.setExecutor(attacker, true);
    }

    function test_SetExecutor_ZeroAddress_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(IUserVault.ZeroAddress.selector);
        vault.setExecutor(address(0), true);
    }

    // ---- canExecute ----

    function test_CanExecute_FalseWhenNotActive() public {
        _setupDCA(vault);
        vm.prank(alice);
        vault.setActive(false);
        assertFalse(vault.canExecute());
    }

    function test_CanExecute_FalseBeforeStart() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 1_000e6);
        vault.deposit(address(usdc), 1_000e6);
        vault.setSwapRouter(address(router));
        uint64 futureStart = uint64(block.timestamp) + 7 days;
        vault.setDCAConfig(address(weth), 100e6, 1 days, 3000, futureStart, 0);
        vm.stopPrank();

        assertFalse(vault.canExecute());
    }

    function test_CanExecute_FalseAfterEnd() public {
        uint64 start = uint64(block.timestamp);
        uint64 end = uint64(block.timestamp) + 1 days;

        vm.startPrank(alice);
        usdc.approve(address(vault), 1_000e6);
        vault.deposit(address(usdc), 1_000e6);
        vault.setSwapRouter(address(router));
        vault.setDCAConfig(address(weth), 100e6, 1 hours, 3000, start, end);
        vm.stopPrank();

        vm.warp(block.timestamp + 2 days);
        assertFalse(vault.canExecute());
    }

    function test_CanExecute_FalseIfInsufficientBalance() public {
        vm.startPrank(alice);
        usdc.approve(address(vault), 50e6);
        vault.deposit(address(usdc), 50e6); // only 50 USDC
        vault.setSwapRouter(address(router));
        vault.setDCAConfig(address(weth), 100e6, 1 days, 3000, 0, 0); // needs 100
        vm.stopPrank();

        assertFalse(vault.canExecute());
    }

    function test_CanExecute_FalseIfPeriodNotElapsed() public {
        _setupDCA(vault);
        // Execute once
        vm.prank(keeper);
        vault.execute(0);
        // Immediately try again — period not elapsed
        assertFalse(vault.canExecute());
    }

    function test_CanExecute_TrueWhenAllConditionsMet() public {
        _setupDCA(vault);
        assertTrue(vault.canExecute());
    }

    // ---- execute ----

    function test_Execute_ByNonExecutor_Reverts() public {
        _setupDCA(vault);
        vm.prank(attacker);
        vm.expectRevert(IUserVault.NotExecutor.selector);
        vault.execute(0);
    }

    function test_Execute_WhenNotReady_Reverts() public {
        _setupDCA(vault);
        vm.prank(alice);
        vault.setActive(false);

        vm.prank(keeper);
        vm.expectRevert(IUserVault.NotReady.selector);
        vault.execute(0);
    }

    function test_Execute_UpdatesLastExecutedAt() public {
        _setupDCA(vault);
        uint64 before = uint64(block.timestamp);

        vm.prank(keeper);
        vault.execute(0);

        assertEq(vault.getConfig().lastExecutedAt, before);
    }

    function test_Execute_EmitsDCAExecuted() public {
        _setupDCA(vault);

        vm.prank(keeper);
        vm.expectEmit(true, true, false, false); // don't check outputReceived (varies)
        emit DCAExecuted(keeper, address(weth), 100e6, 0, 0);
        vault.execute(0);
    }

    function test_Execute_ReducesInputBalance() public {
        _setupDCA(vault);
        assertEq(vault.idleBalance(), 1_000e6);

        vm.prank(keeper);
        vault.execute(0);

        assertEq(vault.idleBalance(), 900e6);
    }

    function test_Execute_IncreasesOutputBalance() public {
        _setupDCA(vault);

        vm.prank(keeper);
        vault.execute(0);

        // 100e6 USDC * 5e14 / 1e18 = 5e4 wei of WETH
        assertGt(weth.balanceOf(address(vault)), 0);
    }

    function test_Execute_CannotExecuteTwiceInSamePeriod() public {
        _setupDCA(vault);
        vm.prank(keeper);
        vault.execute(0);

        vm.prank(keeper);
        vm.expectRevert(IUserVault.NotReady.selector);
        vault.execute(0);
    }

    // ---- setActive ----

    function test_SetActive_PausesAndResumes() public {
        _setupDCA(vault);
        assertTrue(vault.canExecute());

        vm.prank(alice);
        vault.setActive(false);
        assertFalse(vault.canExecute());

        vm.prank(alice);
        vault.setActive(true);
        assertTrue(vault.canExecute());
    }

    // ---- Strategy ----

    function test_SetStrategy_ByOwner() public {
        address mockStrategy = makeAddr("strategy");
        vm.prank(alice);
        vault.setStrategy(mockStrategy);
    }

    function test_DeployToStrategy_NoStrategySet_Reverts() public {
        _setupDCA(vault);
        vm.prank(alice);
        vm.expectRevert(IUserVault.NoStrategySet.selector);
        vault.deployToStrategy(100e6);
    }

    function test_WithdrawFromStrategy_NoStrategySet_Reverts() public {
        vm.prank(alice);
        vm.expectRevert(IUserVault.NoStrategySet.selector);
        vault.withdrawFromStrategy(100e6);
    }
}
