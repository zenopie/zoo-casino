#!/usr/bin/env bash
set -euo pipefail

# Permissionlessly settle the ended Zoo Casino weekly round using the official
# League of Entropy drand Quicknet BLS12-381 beacon.
#
# Usage:
#   CONTRACT=earth1... KEY=mykey ./settle-round.sh

CONTRACT="${CONTRACT:?Set CONTRACT to the Zoo Casino contract address}"
KEY="${KEY:?Set KEY to your earthd keyring account name}"
NODE="${NODE:-https://rpc.erth.network:443}"
CHAIN_ID="${CHAIN_ID:-earth-2}"
GAS_PRICES="${GAS_PRICES:-0.025uerth}"
DRAND_QUICKNET_URL="https://api.drand.sh/52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971/public"

ROUND_JSON=$(earthd q wasm contract-state smart "$CONTRACT" '{"current_round":{}}' --node "$NODE" -o json)
TARGET_DRAND=$(echo "$ROUND_JSON" | jq -r '.data.target_drand_round')
ROUND_ID=$(echo "$ROUND_JSON" | jq -r '.data.round_id')

echo "Settling Zoo Casino Round #$ROUND_ID using drand Quicknet round #$TARGET_DRAND..."
BEACON=$(curl -fsSL "$DRAND_QUICKNET_URL/$TARGET_DRAND")
SIG_HEX=$(echo "$BEACON" | jq -r '.signature')

SETTLE_MSG=$(jq -nc --argjson r "$TARGET_DRAND" --arg s "$SIG_HEX" '{
  settle_round: {
    drand_round: $r,
    signature_hex: $s
  }
}')

earthd tx wasm execute "$CONTRACT" "$SETTLE_MSG" \
  --from "$KEY" \
  --chain-id "$CHAIN_ID" \
  --node "$NODE" \
  --gas auto --gas-adjustment 1.4 --gas-prices "$GAS_PRICES" \
  --broadcast-mode sync -y
