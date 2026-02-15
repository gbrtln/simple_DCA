// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseTest} from "./utils/BaseTest.t.sol";
import {UserVault} from "../src/UserVault.sol";
import {IUserVaultFactory} from "../src/interfaces/IUserVaultFactory.sol";

contract UserVaultFactoryTest is BaseTest {
    // Mirror event for vm.expectEmit
    event VaultCreated(address indexed owner, address indexed vault, uint256 vaultId);

    function test_CreateVault_Deploys() public {
        vm.prank(alice);
        address vault = factory.createVault(keeper);
        assertTrue(vault != address(0));
    }

    function test_CreateVault_EmitsVaultCreated() public {
        vm.prank(alice);
        vm.expectEmit(true, false, false, true);
        // We don't know the vault address ahead of time, so only check owner + vaultId
        emit VaultCreated(alice, address(0), 0);
        factory.createVault(keeper);
    }

    function test_CreateVault_SetsOwnerCorrectly() public {
        vm.prank(alice);
        address vaultAddr = factory.createVault(keeper);
        assertEq(UserVault(vaultAddr).owner(), alice);
    }

    function test_CreateVault_SetsExecutorCorrectly() public {
        vm.prank(alice);
        address vaultAddr = factory.createVault(keeper);
        assertTrue(UserVault(vaultAddr).isExecutor(keeper));
    }

    function test_CreateVault_DuplicateReverts() public {
        vm.prank(alice);
        factory.createVault(keeper);

        vm.prank(alice);
        vm.expectRevert(IUserVaultFactory.VaultAlreadyExists.selector);
        factory.createVault(keeper);
    }

    function test_GetVault_ReturnsCorrectAddress() public {
        vm.prank(alice);
        address vaultAddr = factory.createVault(keeper);
        assertEq(factory.getVault(alice), vaultAddr);
    }

    function test_GetVault_UnknownOwnerReturnsZero() public view {
        assertEq(factory.getVault(attacker), address(0));
    }

    function test_GetVaultById_ReturnsCorrectAddress() public {
        vm.prank(alice);
        address aliceVault = factory.createVault(keeper);
        vm.prank(bob);
        address bobVault = factory.createVault(keeper);

        assertEq(factory.getVaultById(0), aliceVault);
        assertEq(factory.getVaultById(1), bobVault);
    }

    function test_VaultCount_IncreasesOnEachCreate() public {
        assertEq(factory.vaultCount(), 0);

        vm.prank(alice);
        factory.createVault(keeper);
        assertEq(factory.vaultCount(), 1);

        vm.prank(bob);
        factory.createVault(keeper);
        assertEq(factory.vaultCount(), 2);
    }

    function test_MultipleUsers_GetSeparateVaults() public {
        vm.prank(alice);
        address aliceVault = factory.createVault(keeper);

        vm.prank(bob);
        address bobVault = factory.createVault(keeper);

        assertTrue(aliceVault != bobVault);
        assertEq(UserVault(aliceVault).owner(), alice);
        assertEq(UserVault(bobVault).owner(), bob);
    }

}
