# SisaSaver — Set It and Forget It: automatic spare-change sweep to savings

**Reactive Omni Buildathon · Track: Set It and Forget It · by [@Harwansyah](https://github.com/Harwansyah)**

> *"Sisa" is Indonesian for "the leftover / the change."*
> Set how much spending money you want to keep. Every time money lands in
> your vault, anything above that is swept to your savings — on-chain, in
> seconds, with no bot and no keeper. Set it once, forget it forever.

## The problem

Money that sits in your spending wallet gets spent. A separate savings
account only works if you remember to move the money — and most of us don't.
SisaSaver makes the transfer automatic and unstoppable: the rule lives
on-chain, so it runs whether or not you open the app.

## How it works

```
You deposit ETH ──► SisaVault (Base Sepolia)
                        │ emits DepositReceived(user, amount, newBalance, keepAmount)
                        ▼
                 SisaReactive (Reactive Lasna)
                   computes excess = newBalance − keepAmount
                   (only when excess > 0)
                        │ requests callback
                        ▼
                 SisaExecutor (Base Sepolia)
                   re-checks the live excess, then releases it
                        │
                        ▼
                 your savings address receives the excess
```

One deposit produces three on-chain transactions that prove the full loop:
deposit (Base Sepolia) → reactive transaction (Lasna) → callback (Base Sepolia).
See [Proof](#proof-of-the-loop) below.

## Contracts

| Contract | Chain | Address |
| --- | --- | --- |
| SisaVault | Base Sepolia (84532) | *deployed — see `deployments.json`* |
| SisaReactive | Reactive Lasna (5318007) | *deployed — see `deployments.json`* |
| SisaExecutor | Base Sepolia (84532) | *deployed — see `deployments.json`* |

All contracts are verified on Sourcify. Sources: [`src/`](src/).

### SisaVault (origin, Base Sepolia)
- `configure(keepAmount, savings)` — set your keep amount and savings address.
- `deposit()` (payable) — add ETH; emits `DepositReceived`.
- `release(user, amount)` — only the executor; the vault re-checks that the
  amount is within the user's genuine excess, so a bad callback can never
  over-sweep.
- `withdraw(amount)` — take your own money back anytime.

### SisaReactive (Lasna)
- Subscribes to `DepositReceived` from the vault.
- `react()` decodes the deposit, computes `excess = newBalance − keepAmount`,
  records the sweep, and requests a callback to the executor. No excess, no
  callback — it costs nothing to stay subscribed.
- Funded with lREACT; `coverDebt()` is exposed for topping up.

### SisaExecutor (callback, Base Sepolia)
- `sweepCallback(reactive, user, amount)` — guarded by `onlyServiceProvider`
  (the Base Sepolia callback proxy) **and** `onlyCallbackSender` (the
  reactive contract). It clamps the sweep to the vault's live excess, so a
  stale callback (e.g. after a withdrawal) can never move too much.
- Funded with Base Sepolia ETH — callbacks are billed to this contract.

## Try it yourself

1. Open the dashboard: **https://harwansyah.github.io/sisa-saver/** (or open
   [`docs/index.html`](docs/index.html) locally).
2. Connect a wallet on Base Sepolia (or just watch — the dashboard is
   read-only without a wallet).
3. `configure()` your keep amount and savings address, then `deposit()` some
   test ETH. Watch the sweep land in your savings address a few seconds
   later, and check the three transactions linked on the dashboard.

## Proof of the loop

*Live loops will be listed here after deployment (deposit tx → reactive tx → callback tx).*

## Demo video

*Under 3 minutes — link added after recording.*

## Deploy it yourself

Prerequisites: [Foundry](https://book.getfoundry.sh/getting-started/installation)
(`forge`, `cast`), and a fresh deployer wallet.

```bash
git clone https://github.com/Harwansyah/sisa-saver
cd sisa-saver
forge install   # pulls reactive-lib-omni + reactive-test-lib
```

**1. Fund the deployer.** Get Base Sepolia ETH from a faucet (e.g.
[Alchemy](https://www.alchemy.com/faucets/base-sepolia) or
[Chainlink](https://faucets.chain.link/base-sepolia)), then turn 0.1 of it
into Lasna lREACT (1 ETH → 100 lREACT) via the Lasna faucet contract on
Base Sepolia (`0x2afaFD298b23b62760711756088F75B7409f5967`):

```bash
cast send 0x2afaFD298b23b62760711756088F75B7409f5967 \
  --rpc-url https://sepolia.base.org --private-key $KEY \
  "request(address)" $YOUR_ADDRESS --value 0.1ether
```

**2. Deploy.** The key is read from `../deployer-wallet.json` (mode 600)
and never printed:

```bash
./deploy.sh
```

This deploys Vault (Base Sepolia) → Reactive (Lasna, funded with 0.5 lREACT)
→ Executor (Base Sepolia, funded with 0.02 ETH), wires them together, and
writes `deployments.json`.

**3. Test locally.**

```bash
forge test   # 6 tests: full loop, below-keep, stale-callback clamp,
             # access control, withdrawals
```

## Why Reactive (and not a bot)

- The rule is enforced by the chain, not by a server that can go down.
- The reactive contract sees the deposit the moment it lands and acts in
  ~1 second — faster than any keeper, with no polling.
- The vault's own excess check means even a compromised callback path
  cannot drain users.

## License

MIT — see [LICENSE](LICENSE).
