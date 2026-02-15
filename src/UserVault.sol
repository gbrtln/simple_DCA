// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IUserVault} from "./interfaces/IUserVault.sol";
import {IStrategy} from "./interfaces/IStrategy.sol";
import {ISwapRouter} from "./interfaces/ISwapRouter.sol";
import {IERC20} from "./interfaces/IERC20.sol";
import {DCALib} from "./libraries/DCALib.sol";
import {SafeTransfer} from "./libraries/SafeTransfer.sol";

/// @title UserVault
/// @notice Single-user DCA vault. Holds stablecoins, stores DCA configuration,
///         and lets whitelisted executors trigger periodic swaps via Uniswap V3.
contract UserVault is IUserVault {
    using SafeTransfer for address;
    using DCALib for DCALib.DCAConfig;

    // ---- Storage ----

    address private immutable _owner;

    address public swapRouter;

    IStrategy private _strategy;
    DCALib.DCAConfig private _config;

    mapping(address => bool) private _executors;

    // ---- Modifiers ----

    modifier onlyOwner() {
        if (msg.sender != _owner) revert NotOwner();
        _;
    }

    modifier onlyExecutor() {
        if (!_executors[msg.sender]) revert NotExecutor();
        _;
    }

    // ---- Constructor ----

    constructor(address owner_, address defaultExecutor) {
        if (owner_ == address(0)) revert ZeroAddress();
        _owner = owner_;
        if (defaultExecutor != address(0)) {
            _executors[defaultExecutor] = true;
            emit ExecutorWhitelisted(defaultExecutor, true);
        }
        emit VaultInitialized(owner_);
    }

    // ---- DCA Configuration ----

    /// @inheritdoc IUserVault
    function setDCAConfig(
        address outputToken,
        uint256 amountPerPeriod,
        uint64 periodDuration,
        uint24 poolFee,
        uint64 startAt,
        uint64 endAt
    ) external onlyOwner {
        uint64 resolvedStart = startAt == 0 ? uint64(block.timestamp) : startAt;
        
        DCALib.DCAConfig memory cfg = DCALib.DCAConfig({
            inputToken: _config.inputToken,
            outputToken: outputToken,
            amountPerPeriod: amountPerPeriod,
            poolFee: poolFee,
            periodDuration: periodDuration,
            lastExecutedAt: 0,
            startAt: resolvedStart,
            endAt: endAt,
            active: true
        });
        DCALib.validate(cfg);
        _config = cfg;
        emit DCAConfigUpdated(outputToken, amountPerPeriod, periodDuration, poolFee, resolvedStart, endAt);
    }

    /// @inheritdoc IUserVault
    function setActive(bool active) external onlyOwner {
        _config.active = active;
        emit DCAActivated(active);
    }

    /// @inheritdoc IUserVault
    function setSwapRouter(address router) external onlyOwner {
        if (router == address(0)) revert ZeroAddress();
        swapRouter = router;
    }

    /// @inheritdoc IUserVault
    function setStrategy(address strategy) external onlyOwner {
        _strategy = IStrategy(strategy);
        emit StrategySet(strategy);
    }

    // ---- Executor Whitelist ----

    /// @inheritdoc IUserVault
    function setExecutor(address executor, bool whitelisted) external onlyOwner {
        if (executor == address(0)) revert ZeroAddress();
        _executors[executor] = whitelisted;
        emit ExecutorWhitelisted(executor, whitelisted);
    }

    /// @inheritdoc IUserVault
    function isExecutor(address account) external view returns (bool) {
        return _executors[account];
    }

    // ---- Funds Management ----

    /// @inheritdoc IUserVault
    function deposit(address token, uint256 amount) external onlyOwner {
        if (amount == 0) revert ZeroAmount();
        if (token == address(0)) revert ZeroAddress();
        // Auto-set inputToken on first deposit if not already configured.
        if (_config.inputToken == address(0)) {
            _config.inputToken = token;
        }
        token.safeTransferFrom(msg.sender, address(this), amount);
        emit Deposited(msg.sender, token, amount);
    }

    /// @inheritdoc IUserVault
    function withdraw(address token, uint256 amount) external onlyOwner {
        if (amount == 0) revert ZeroAmount();
        token.safeTransfer(msg.sender, amount);
        emit Withdrawn(_owner, token, amount);
    }

    /// @inheritdoc IUserVault
    function deployToStrategy(uint256 amount) external onlyOwner {
        if (address(_strategy) == address(0)) revert NoStrategySet();
        if (amount == 0) revert ZeroAmount();
        address input = _config.inputToken;
        input.safeApprove(address(_strategy), amount);
        _strategy.deposit(input, amount);
        emit FundsDeployedToStrategy(address(_strategy), amount);
    }

    /// @inheritdoc IUserVault
    function withdrawFromStrategy(uint256 amount) external onlyOwner {
        if (address(_strategy) == address(0)) revert NoStrategySet();
        _strategy.withdraw(_config.inputToken, amount);
        emit FundsWithdrawnFromStrategy(address(_strategy), amount);
    }

    // ---- DCA Execution ----

    /// @inheritdoc IUserVault
    function canExecute() public view returns (bool) {
        if (_config.amountPerPeriod == 0) return false;
        if (idleBalance() < _config.amountPerPeriod) return false;
        return DCALib.isReady(_config, uint64(block.timestamp));
    }

    /// @inheritdoc IUserVault
    function execute(uint256 minAmountOut) external onlyExecutor {
        if (!canExecute()) revert NotReady();

        DCALib.DCAConfig storage cfg = _config;
        address inputToken = cfg.inputToken;
        address outputToken = cfg.outputToken;
        uint256 inputAmount = cfg.amountPerPeriod;

        // Approve the Uniswap V3 router for exactly inputAmount.
        inputToken.safeApprove(swapRouter, inputAmount);

        // Call exactInputSingle — reverts internally on slippage or pool issues.
        uint256 amountOut = ISwapRouter(swapRouter).exactInputSingle(
            ISwapRouter.ExactInputSingleParams({
                tokenIn: inputToken,
                tokenOut: outputToken,
                fee: cfg.poolFee,
                recipient: address(this),
                deadline: block.timestamp,
                amountIn: inputAmount,
                amountOutMinimum: minAmountOut,
                sqrtPriceLimitX96: 0
            })
        );

        // Revoke any leftover approval.
        if (IERC20(inputToken).allowance(address(this), swapRouter) > 0) {
            inputToken.safeApprove(swapRouter, 0);
        }

        uint64 executedAt = uint64(block.timestamp);
        cfg.lastExecutedAt = executedAt;

        emit DCAExecuted(msg.sender, outputToken, inputAmount, amountOut, executedAt);
    }

    // ---- View ----

    /// @inheritdoc IUserVault
    function getConfig() external view returns (DCALib.DCAConfig memory) {
        return _config;
    }

    /// @inheritdoc IUserVault
    function owner() external view returns (address) {
        return _owner;
    }

    /// @inheritdoc IUserVault
    function idleBalance() public view returns (uint256) {
        if (_config.inputToken == address(0)) return 0;
        return IERC20(_config.inputToken).balanceOf(address(this));
    }

    /// @inheritdoc IUserVault
    function strategyBalance() public view returns (uint256) {
        if (address(_strategy) == address(0)) return 0;
        return _strategy.balanceOf(_config.inputToken);
    }
}
