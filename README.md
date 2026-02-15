# Simple DCA

A minimal Dollar Cost Averaging (DCA) system built with Solidity and Foundry. Users deposit stablecoins into personal vaults that periodically swap into a target token via Uniswap V3.

## Architecture

```
UserVaultFactory (registry)
       |
       |-- createVault() --> UserVault (one per user)
                                |
                                |-- DCALib (validation & timing)
                                |-- SafeTransfer (safe ERC20 ops)
                                |-- ISwapRouter (Uniswap V3)
                                |-- IStrategy (optional yield)
```

### Contracts

| Contract | Description |
|---|---|
| **UserVault** | Core vault that holds funds and executes periodic swaps. Each vault has a single owner, a DCA configuration, and a set of whitelisted executors. |
| **UserVaultFactory** | Deploys and registers vaults. Enforces one vault per user. Provides lookup by owner address or sequential ID. |
| **DCALib** | Library with the `DCAConfig` struct and shared logic for config validation and execution-readiness checks. |
| **SafeTransfer** | Library handling ERC20 tokens that don't return `bool` on transfers (e.g., USDT). |

### Interfaces

| Interface | Purpose |
|---|---|
| **IUserVault** | Full external API for vault interaction |
| **IUserVaultFactory** | Vault creation and lookup |
| **IStrategy** | Yield strategy for idle funds (deposit, withdraw, balanceOf) |
| **ISwapRouter** | Minimal Uniswap V3 interface (`exactInputSingle` only) |
| **IERC20** | Standard ERC20 |

## How It Works

1. **Create** a vault via the factory (optionally set a default executor)
2. **Deposit** stablecoins (the input token is auto-set on first deposit)
3. **Configure** DCA parameters: output token, amount per period, period duration, pool fee, start/end times
4. **Whitelist** one or more executors
5. **Execute** - an executor calls `execute()` which:
   - Checks all preconditions via `canExecute()`
   - Approves the exact swap amount to the router
   - Calls `exactInputSingle()` on Uniswap V3
   - Revokes leftover approval
   - Updates `lastExecutedAt`
6. **Repeat** after `periodDuration` seconds have elapsed

### DCA Configuration

```solidity
struct DCAConfig {
    address inputToken;        // Stablecoin to sell (auto-set on first deposit)
    address outputToken;       // Token to accumulate (e.g., WETH)
    uint256 amountPerPeriod;   // Amount to swap each execution
    uint24  poolFee;           // Uniswap V3 fee tier (500 / 3000 / 10000)
    uint64  periodDuration;    // Seconds between executions
    uint64  lastExecutedAt;    // Timestamp of last swap
    uint64  startAt;           // Earliest execution time
    uint64  endAt;             // Expiry (0 = no expiry)
    bool    active;            // Pause/resume toggle
}
```

### Timing Logic

- **First execution**: allowed immediately at `startAt`
- **Subsequent executions**: require `periodDuration` seconds since `lastExecutedAt`
- **Expiry**: no execution allowed when `block.timestamp >= endAt` (if `endAt != 0`)

## Design Trade-offs

This system prioritizes simplicity and clarity over feature completeness.

### No Reentrancy Guard

`execute()` does not use a `nonReentrant` modifier. This is acceptable here because:

- Vaults are single-user with whitelisted executors only
- The swap router is a trusted Uniswap V3 deployment
- State (`lastExecutedAt`) is updated after the swap, but the executor whitelist prevents external exploitation

In a production multi-user system, a reentrancy guard would be strongly recommended.

### Single Pool for Swaps

Each vault uses one Uniswap V3 pool (defined by the `inputToken`/`outputToken`/`poolFee` triple). There is no multi-hop routing or dynamic path optimization. This means:

- Swaps may get worse pricing than an aggregator for large amounts
- Only token pairs with a direct V3 pool are supported
- The pool fee tier is fixed at config time

This keeps the swap logic to a single `exactInputSingle` call with no routing complexity.

### Fixed Swap Amount

`amountPerPeriod` is constant. There's no accumulation of missed periods or variable sizing. If an execution window is missed, it's simply skipped - the next execution still swaps the same fixed amount.

### One Vault Per User

The factory enforces a single vault per address. Users who want multiple DCA strategies need separate wallets.

### Strategy Interface (Optional)

The `IStrategy` interface allows deploying idle funds to yield protocols, but this is a placeholder for extensibility - no concrete strategy is implemented or deeply tested.

## Project Structure

```
src/
  UserVault.sol              # Core DCA vault
  UserVaultFactory.sol       # Vault creation & registry
  interfaces/                # Contract interfaces
  libraries/
    DCALib.sol               # Config struct, validation, timing
    SafeTransfer.sol         # Safe ERC20 wrappers
script/
  Deploy.s.sol               # Production: deploy factory only
  DeployLocal.s.sol          # Local: factory + mock tokens
  DeployFork.s.sol           # Mainnet fork: full setup with real Uniswap
  CreateVault.s.sol          # Create a vault for a user
  Execute.s.sol              # Trigger one DCA execution
test/
  UserVault.t.sol            # Vault unit tests
  UserVaultFactory.t.sol     # Factory unit tests
  integration/DCAFlow.t.sol  # End-to-end DCA flow tests
  utils/
    BaseTest.t.sol           # Shared test setup
    MockERC20.sol            # Mock token
    MockSwapRouter.sol        # Mock Uniswap V3 router
```

## Testing

### Unit Tests

```shell
forge test
```

Tests cover vault initialization, configuration validation, deposits/withdrawals, executor access control, `canExecute` timing logic, execution flow, and factory operations. Integration tests verify the full DCA lifecycle including multi-cycle execution, time windows, pause/resume, and independent multi-user vaults. A fuzz test validates arbitrary amounts and period durations.

### Local Deployment (Anvil)

Start a local chain and deploy with mock tokens:

```shell
# Terminal 1 - start Anvil
anvil

# Terminal 2 - deploy factory + mock USDC/WETH
forge script script/DeployLocal.s.sol:DeployLocal --rpc-url http://127.0.0.1:8545 --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 --broadcast
```

This deploys the factory and two mock tokens (USDC with 6 decimals, WETH with 18 decimals), minting 100,000 USDC and 50 WETH to the deployer.

### Mainnet Fork Testing

Test against real Uniswap V3 with live pricing:

```shell
# Start Anvil forking mainnet
anvil --fork-url <YOUR_RPC_URL>

# Deploy and execute a full DCA flow
forge script script/DeployFork.s.sol:DeployFork --rpc-url http://127.0.0.1:8545 --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 --broadcast
```

The fork script wraps ETH into WETH, swaps WETH for USDC on real Uniswap pools, deploys the factory, creates a vault, deposits 5,000 USDC, and configures a DCA (100 USDC every 5 seconds into WETH via the 0.05% fee pool).

### Creating Vaults & Executing Swaps

After deployment, use the operational scripts:

```shell
# Create a vault (pass factory address and default executor)
forge script script/CreateVault.s.sol:CreateVault --rpc-url http://127.0.0.1:8545 --private-key <KEY> --broadcast --sig "run(address,address)" <FACTORY_ADDR> <EXECUTOR_ADDR>

# Execute one DCA swap (pass vault address and minimum output amount)
forge script script/Execute.s.sol:Execute --rpc-url http://127.0.0.1:8545 --private-key <KEY> --broadcast --sig "run(address,uint256)" <VAULT_ADDR> <MIN_AMOUNT_OUT>
```

The `Execute` script logs before/after balances and the swap delta for easy verification.

## Build

```shell
forge build
```

## License

MIT
