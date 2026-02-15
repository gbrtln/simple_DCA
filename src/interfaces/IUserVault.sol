// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {DCALib} from "../libraries/DCALib.sol";

/// @title IUserVault
/// @notice Full external interface for the single-user DCA vault.
interface IUserVault {
    // ---- Events ----

    event VaultInitialized(address indexed owner);
    event DCAConfigUpdated(
        address indexed outputToken,
        uint256 amountPerPeriod,
        uint64 periodDuration,
        uint24 poolFee,
        uint64 startAt,
        uint64 endAt
    );
    event DCAExecuted(
        address indexed executor,
        address indexed outputToken,
        uint256 inputSpent,
        uint256 outputReceived,
        uint64 executedAt
    );
    event Deposited(address indexed sender, address indexed token, uint256 amount);
    event Withdrawn(address indexed owner, address indexed token, uint256 amount);
    event ExecutorWhitelisted(address indexed executor, bool whitelisted);
    event DCAActivated(bool active);
    event StrategySet(address indexed strategy);
    event FundsDeployedToStrategy(address indexed strategy, uint256 amount);
    event FundsWithdrawnFromStrategy(address indexed strategy, uint256 amount);

    // ---- Errors ----

    error NotOwner();
    error NotExecutor();
    error NotReady();
    error InsufficientBalance();
    error SwapFailed();
    error NoStrategySet();
    error ZeroAmount();
    error ZeroAddress();
    error Reentrancy();

    // ---- DCA Configuration ----

    /// @notice Set or update the DCA configuration. Only callable by the owner.
    /// @param poolFee Uniswap V3 fee tier for the swap pool (e.g. 500, 3000, 10000).
    function setDCAConfig(
        address outputToken,
        uint256 amountPerPeriod,
        uint64 periodDuration,
        uint24 poolFee,
        uint64 startAt,
        uint64 endAt
    ) external;

    /// @notice Pause or resume DCA execution without wiping the config.
    function setActive(bool active) external;

    /// @notice Set the Uniswap V3 SwapRouter address that the vault calls during execute().
    function setSwapRouter(address router) external;

    /// @notice Set the yield strategy for idle input token funds.
    function setStrategy(address strategy) external;

    // ---- Executor Whitelist ----

    /// @notice Add or remove an executor from the whitelist.
    function setExecutor(address executor, bool whitelisted) external;

    /// @notice Returns true if `account` is a whitelisted executor.
    function isExecutor(address account) external view returns (bool);

    // ---- Funds Management ----

    /// @notice Deposit `amount` of `token` into the vault.
    ///         Auto-sets inputToken on first deposit if not already configured.
    function deposit(address token, uint256 amount) external;

    /// @notice Withdraw `amount` of `token` to the owner. Only callable by the owner.
    function withdraw(address token, uint256 amount) external;

    /// @notice Move `amount` of inputToken from idle balance into the strategy.
    function deployToStrategy(uint256 amount) external;

    /// @notice Pull `amount` of inputToken back from the strategy into idle balance.
    function withdrawFromStrategy(uint256 amount) external;

    // ---- DCA Execution ----

    /// @notice Returns true if all conditions are met for an execution to succeed.
    function canExecute() external view returns (bool);

    /// @notice Triggered by a whitelisted executor to perform one DCA swap.
    /// @param minAmountOut Minimum output tokens the vault must receive (slippage guard).
    function execute(uint256 minAmountOut) external;

    // ---- View ----

    /// @notice Returns the full DCA configuration.
    function getConfig() external view returns (DCALib.DCAConfig memory);

    /// @notice Returns the vault owner address.
    function owner() external view returns (address);

    /// @notice Returns the idle inputToken balance held directly in the vault.
    function idleBalance() external view returns (uint256);

    /// @notice Returns the inputToken balance currently deployed in the strategy.
    function strategyBalance() external view returns (uint256);
}
