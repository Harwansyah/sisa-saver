#!/usr/bin/env bash
# SisaSaver testnet deployment.
# Prereqs: deployer funded with Base Sepolia ETH (faucet) and lREACT
# (send Base Sepolia ETH to the Lasna faucet contract — see README).
# Usage: DEPLOYER_KEY_FILE=../deployer-wallet.json ./deploy.sh
# The private key is read from the file only; it is never printed.
set -euo pipefail
cd "$(dirname "$0")"

export PATH="$PATH:/home/hatch/.foundry/bin"
KEY_FILE="${DEPLOYER_KEY_FILE:-../deployer-wallet.json}"
PRIVKEY=$(python3 -c "import json; print(json.load(open('$KEY_FILE'))['data'][0]['private_key'])")
BASE_RPC="https://sepolia.base.org"
LASNA_RPC="https://lasna-rpc.rnk.dev"
DEPLOYMENTS="../deployments.json"

# Read the contract address created by a forge script broadcast.
created_addr() {
  python3 -c "
import json,sys
d = json.load(open(sys.argv[1]))
for t in d.get('transactions', []):
    if t.get('contractAddress'):
        print(t['contractAddress']); break
" "$1"
}

if [ -f "$DEPLOYMENTS" ]; then
  VAULT=$(python3 -c "import json; print(json.load(open('$DEPLOYMENTS')).get('vault_base_sepolia',''))" 2>/dev/null || echo "")
else
  VAULT=""
fi

echo "== 1. Deploy SisaVault on Base Sepolia =="
if [ -z "$VAULT" ]; then
  forge script script/DeployVault.s.sol --rpc-url "$BASE_RPC" --private-key "$PRIVKEY" --broadcast --verify --verifier sourcify --chain-id 84532
  VAULT=$(created_addr broadcast/DeployVault.s.sol/84532/run-latest.json)
  echo "vault: $VAULT"
else
  echo "vault (existing): $VAULT"
fi

echo "== 2. Deploy SisaReactive on Lasna =="
export VAULT_ADDRESS="$VAULT"
forge script script/DeployReactive.s.sol --rpc-url "$LASNA_RPC" --private-key "$PRIVKEY" --broadcast --verify --verifier sourcify --chain-id 5318007
REACTIVE=$(created_addr broadcast/DeployReactive.s.sol/5318007/run-latest.json)
echo "reactive: $REACTIVE"

echo "== 3. Deploy SisaExecutor on Base Sepolia =="
export REACTIVE_ADDRESS="$REACTIVE"
forge script script/DeployExecutor.s.sol --rpc-url "$BASE_RPC" --private-key "$PRIVKEY" --broadcast --verify --verifier sourcify --chain-id 84532
EXECUTOR=$(created_addr broadcast/DeployExecutor.s.sol/84532/run-latest.json)
echo "executor: $EXECUTOR"

echo "== 4. Wire up =="
export EXECUTOR_ADDRESS="$EXECUTOR"
CONFIGURE_TARGET=vault forge script script/Configure.s.sol --rpc-url "$BASE_RPC" --private-key "$PRIVKEY" --broadcast --chain-id 84532
CONFIGURE_TARGET=reactive forge script script/Configure.s.sol --rpc-url "$LASNA_RPC" --private-key "$PRIVKEY" --broadcast --chain-id 5318007

python3 - "$VAULT" "$REACTIVE" "$EXECUTOR" <<'EOF'
import json, sys
data = {
    "vault_base_sepolia": sys.argv[1],
    "reactive_lasna": sys.argv[2],
    "executor_base_sepolia": sys.argv[3],
    "base_sepolia_callback_proxy": "0x476F44b11F5C942c58f4c8E3d0300E5710743585",
    "lasna_faucet_contract_base_sepolia": "0x2afaFD298b23b62760711756088F75B7409f5967",
    "deployer": "0x9cd155352291f092F473A98458cD409Ef9D3849A",
}
json.dump(data, open("../deployments.json", "w"), indent=2)
print(json.dumps(data, indent=2))
EOF
echo "Deployments saved to $DEPLOYMENTS"
