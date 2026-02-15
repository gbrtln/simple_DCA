// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IUserVaultFactory} from "./interfaces/IUserVaultFactory.sol";
import {UserVault} from "./UserVault.sol";

/// @title UserVaultFactory
/// @notice Deploys UserVault instances and maintains an owner → vault registry.
///         One vault per user address.
contract UserVaultFactory is IUserVaultFactory {
    // owner → vault address
    mapping(address => address) private _vaults;

    // Ordered list of all vaults (index = vaultId)
    address[] private _allVaults;

    /// @inheritdoc IUserVaultFactory
    function createVault(address defaultExecutor) external returns (address vault) {
        if (_vaults[msg.sender] != address(0)) revert VaultAlreadyExists();

        vault = address(new UserVault(msg.sender, defaultExecutor));

        _vaults[msg.sender] = vault;
        uint256 vaultId = _allVaults.length;
        _allVaults.push(vault);

        emit VaultCreated(msg.sender, vault, vaultId);
    }

    // ---- View ----

    /// @inheritdoc IUserVaultFactory
    function getVault(address owner_) external view returns (address) {
        return _vaults[owner_];
    }

    /// @inheritdoc IUserVaultFactory
    function getVaultById(uint256 id) external view returns (address) {
        return _allVaults[id];
    }

    /// @inheritdoc IUserVaultFactory
    function vaultCount() external view returns (uint256) {
        return _allVaults.length;
    }
}
