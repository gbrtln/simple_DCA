// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MockERC20} from "./MockERC20.sol";
import {ISwapRouter} from "../../src/interfaces/ISwapRouter.sol";

/// @title MockSwapRouter
/// @notice Simulates a Uniswap V3 SwapRouter for testing. Accepts tokenIn and mints
///         tokenOut at a configurable fixed rate, enforcing the amountOutMinimum check.
contract MockSwapRouter {
    // outputAmount = inputAmount * outputRate / 1e18
    uint256 public immutable outputRate;

    constructor(uint256 rate) {
        outputRate = rate;
    }

    /// @notice Simulates ISwapRouter.exactInputSingle.
    function exactInputSingle(ISwapRouter.ExactInputSingleParams calldata p)
        external
        returns (uint256 amountOut)
    {
        MockERC20(p.tokenIn).transferFrom(msg.sender, address(this), p.amountIn);
        amountOut = (p.amountIn * outputRate) / 1e18;
        require(amountOut >= p.amountOutMinimum, "MockSwapRouter: slippage");
        MockERC20(p.tokenOut).mint(msg.sender, amountOut);
    }
}
