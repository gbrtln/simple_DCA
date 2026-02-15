// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IUserVaultFactory
/// @notice Creates and tracks UserVault instances using ERC-1167 minimal proxies.
interface IUserVaultFactory {
    // ---- Events ----

    event VaultCreated(address indexed owner, address indexed vault, uint256 vaultId);

    // ---- Errors ----

    error VaultAlreadyExists();

    // ---- Functions ----

    /// @notice Deploy a new vault clone for msg.sender.
    /// @param defaultExecutor Initial executor to whitelist (address(0) to skip).
    /// @return vault Address of the newly deployed vault.
    function createVault(address defaultExecutor) external returns (address vault);

    /// @notice Returns the vault address owned by `owner_`, or address(0) if none.
    function getVault(address owner_) external view returns (address vault);

    /// @notice Returns the vault at position `id` in the global creation order.
    function getVaultById(uint256 id) external view returns (address vault);

    /// @notice Total number of vaults ever created.
    function vaultCount() external view returns (uint256);
}
