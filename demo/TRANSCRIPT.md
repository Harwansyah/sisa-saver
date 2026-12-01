# SisaSaver demo — narration transcript

SisaSaver is an automatic spare-change sweep to savings, built for the
Reactive Omni Buildathon, track "Set It and Forget It".

The idea: you set how much spending money you want to keep. Every time
money lands in your vault, anything above that is swept to your savings
address — on-chain, in seconds, with no bot and no keeper.

Three contracts work together. SisaVault on Base Sepolia holds deposits
and emits an event for every deposit. SisaReactive on Reactive Lasna
watches that event, computes the excess over your keep amount, and asks
for a callback when there is one. SisaExecutor on Base Sepolia re-checks
the live excess and releases it to savings.

In the demo we run three live loops. Each loop deposits 0.0005 ETH with
a keep amount of 0.0002 ETH. Loop one sweeps 0.0003, loops two and three
sweep 0.0005 each — 0.0013 ETH in total lands in savings.

Then we verify everything live on-chain: the savings balance is 0.0013
ETH, the reactive contract recorded 3 sweeps, and the vault balance is
exactly the keep amount — 0.0002 ETH.

SisaSaver: set it once, forget it forever.
Repo: github.com/Harwansyah/sisa-saver
