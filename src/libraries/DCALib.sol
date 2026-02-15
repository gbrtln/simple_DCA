// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title DCALib
/// @notice Shared data structures and pure/view helpers for DCA vaults.
library DCALib {
    // ---- Errors ----
    error ZeroAddress();
    error InvalidAmount();
    error InvalidPeriod();
    error InvalidPoolFee();
    error EndBeforeStart();
    error InvalidStartTime();

    // ---- DCA Configuration ----

    /// @dev poolFee + the four uint64 fields + bool pack into a single 32-byte slot.
    struct DCAConfig {
        address inputToken; // stablecoin deposited (e.g. USDC)
        address outputToken; // token to accumulate (e.g. WETH)
        uint256 amountPerPeriod; // input token units to swap per execution
        uint24 poolFee; // Uniswap V3 fee tier (500 | 3000 | 10000)
        uint64 periodDuration; // minimum seconds between executions
        uint64 lastExecutedAt; // timestamp of the last successful execution
        uint64 startAt; // earliest valid execution timestamp
        uint64 endAt; // 0 = no expiry; otherwise stop after this timestamp
        bool active; // pause/resume toggle
    }

    /// @notice Validates that a DCAConfig is logically consistent.
    function validate(DCAConfig memory cfg) internal view {
        if (cfg.inputToken == address(0)) revert ZeroAddress();
        if (cfg.outputToken == address(0)) revert ZeroAddress();
        if (cfg.amountPerPeriod == 0) revert InvalidAmount();
        if (cfg.periodDuration == 0) revert InvalidPeriod();
        if (cfg.poolFee != 500 && cfg.poolFee != 3_000 && cfg.poolFee != 10_000) revert InvalidPoolFee();
        if (cfg.startAt < block.timestamp) revert InvalidStartTime();
        if (cfg.endAt != 0 && cfg.endAt <= cfg.startAt) revert EndBeforeStart();
    }

    /// @notice Returns true if the DCA is ready to execute at `currentTime`.
    ///         First execution is valid immediately at `startAt`.
    ///         Subsequent executions require a full `periodDuration` to have elapsed.
    function isReady(DCAConfig storage cfg, uint64 currentTime) internal view returns (bool) {
        if (!cfg.active) return false;
        if (currentTime < cfg.startAt) return false;
        if (cfg.endAt != 0 && currentTime >= cfg.endAt) return false;
        // lastExecutedAt == 0 means never executed: first execution is valid right at startAt.
        if (cfg.lastExecutedAt != 0 && currentTime < cfg.lastExecutedAt + cfg.periodDuration) {
            return false;
        }
        return true;
    }
}
