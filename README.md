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
| SisaVault | Base Sepolia (84532) | [`0xa7d2743e8d3602bb8db144f27d214151b419dece`](https://sepolia.basescan.org/address/0xa7d2743e8d3602bb8db144f27d214151b419dece) |
| SisaReactive | Reactive Lasna (5318007) | [`0xf0546C1F90A30e8F3D9B30DE94a13C4eDD10AA0a`](https://lasna.reactscan.net/address/0xf0546C1F90A30e8F3D9B30DE94a13C4eDD10AA0a) |
| SisaExecutor | Base Sepolia (84532) | [`0x93a8066aca3e3eee9cbd4438476748f88f8af83e`](https://sepolia.basescan.org/address/0x93a8066aca3e3eee9cbd4438476748f88f8af83e) |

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

Live loops run 1 Dec 2026 (keep amount 0.0002 ETH, savings
`0x20d3ef4ED0BAD4D32555103c702d52179BEbcBe4`). Each deposit produced all
three transactions. Total swept: **0.0013 ETH**; vault balance after the
loops equals the keep amount (0.0002 ETH).

| Loop | Deposit (Base Sepolia) | Reactive (Lasna) | Callback (Base Sepolia) | Swept |
| --- | --- | --- | --- | --- |
| 1 | [`0x20038b…`](https://sepolia.basescan.org/tx/0x20038b6ffb596557699c066c0afe8be9f36b538b60141f671725680b52057923) | [`0xe6a18e…`](https://lasna.reactscan.net/tx/0xe6a18ed0edad7affe001d9acdcac031319ecf13344ec69a734fd4f19f6f3672a) | [`0x7aaa37…`](https://sepolia.basescan.org/tx/0x7aaa37858438ce305e3f4ea4b52423683637e83278d639d287dbaed6b0aad0e6) | 0.0003 ETH |
| 2 | [`0xed63c9…`](https://sepolia.basescan.org/tx/0xed63c91ab92026289c9d7d98cf6fc683e4bd9a1ef51b0dd23cc03bc8ec6f632e) | [`0x9701b3…`](https://lasna.reactscan.net/tx/0x9701b33ec187f2a0929cb428e9a78c3dc99ff48627a31fef100d64628e7cfbe2) | [`0xbf7364…`](https://sepolia.basescan.org/tx/0xbf73644f3ed6cb8701af27b7a7890d71f3a726dd6280e936d787bda1340bddb1) | 0.0005 ETH |
| 3 | [`0x54d9c4…`](https://sepolia.basescan.org/tx/0x54d9c47a0c676df1039010a32a253de9fb1ceeb08d8b7c2a167a4ea120adc6e7) | [`0x3f279c…`](https://lasna.reactscan.net/tx/0x3f279cfecdbb66c935ba846a37ee394594d43197700a8cbad49d582b52f2745d) | [`0xe8e7bb…`](https://sepolia.basescan.org/tx/0xe8e7bb053ef3b7b60558730dd06e955ca6caf21fa5722166c8c8a1ec3e728492) | 0.0005 ETH |

Deployment transactions: vault
[`0xe1d0ca…`](https://sepolia.basescan.org/tx/0xe1d0ca704c46b247fc14ff3181a79ae8f428bf39b88c9fc93bb8d64849cc1601),
reactive
[`0xfbad84…`](https://lasna.reactscan.net/tx/0xfbad84f16ae73420d02d7dd14b4100521760d26eab9ee3da92d3ae31c3159a85),
executor
[`0x5d0f6c…`](https://sepolia.basescan.org/tx/0x5d0f6cee69106b22971527498ceb51f5a9df244dc1637a4844fe1f75d9307a1b).
Funding: 0.01 Sepolia ETH from a friend, bridged to Base Sepolia via the
official Base bridge
([deposit `0x61ab0c…`](https://sepolia.etherscan.io/tx/0x61ab0c0a053893e016862c73dfd242596d796a3fe3b7b036e7ebecd0aa499669));
0.006 ETH → 0.6 lREACT via the Lasna faucet contract. Budget adaptations
vs the original plan: executor funded with 0.002 ETH (was 0.02), reactive
with 0.2 lREACT (was 0.5) — Lasna base fee is a fixed 100 gwei, so the
original amounts did not fit the 0.01 ETH budget.

## Demo video

Under 3 minutes — [`demo/sisa-saver-demo.mp4`](demo/sisa-saver-demo.mp4):
a live walkthrough of one full loop (deposit → reactive → callback) with
the on-chain proof from the table above.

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
