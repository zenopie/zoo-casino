#!/usr/bin/env bash
set -euo pipefail

# Build, upload, instantiate Zoo Casino lottery contract, and register its
# permissionless Caretaker ADDRESS option on Earth Network.
#
# Usage:
#   KEY=mykey NODE=https://rpc.erth.network:443 CHAIN_ID=earth-4 ./deploy-and-register-caretaker.sh

KEY="${KEY:?Set KEY to your earthd keyring account name}"
NODE="${NODE:-https://rpc.erth.network:443}"
CHAIN_ID="${CHAIN_ID:-earth-4}"
GAS_PRICES="${GAS_PRICES:-0.025uerth}"
BASE_PRICE_UANML="${BASE_PRICE_UANML:-1000000}" # 1.000000 ANML base step (Ticket #1 is free)
CARETAKER_DESCRIPTION="${CARETAKER_DESCRIPTION:-Zoo Casino — Human-unique weekly lottery jackpot (100% flows to player prizes, burns ERTH)}"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WASM_PATH="$ROOT_DIR/contract/target/wasm32-unknown-unknown/release/zoo_casino_lottery.wasm"

echo "==> 1. Building optimized MVP wasm32 contract..."
(cd "$ROOT_DIR/contract" && RUSTFLAGS="-C target-cpu=mvp -C link-arg=-s" cargo build --release --target wasm32-unknown-unknown --lib)

if command -v wasm-opt >/dev/null 2>&1; then
  echo "==> Lowering & optimizing with wasm-opt -Oz for CosmWasm 2.1 MVP..."
  wasm-opt -Oz \
    --enable-bulk-memory \
    --enable-sign-ext \
    --enable-nontrapping-float-to-int \
    --llvm-memory-copy-fill-lowering \
    --signext-lowering \
    --llvm-nontrapping-fptoint-lowering \
    "$WASM_PATH" -o "${WASM_PATH%.wasm}.mvp.wasm"
  WASM_PATH="${WASM_PATH%.wasm}.mvp.wasm"
fi

echo "==> 2. Uploading contract to $CHAIN_ID..."
STORE_TX=$(earthd tx wasm store "$WASM_PATH" \
  --from "$KEY" \
  --chain-id "$CHAIN_ID" \
  --node "$NODE" \
  --gas auto --gas-adjustment 1.4 --gas-prices "$GAS_PRICES" \
  --broadcast-mode sync -y -o json)
STORE_HASH=$(echo "$STORE_TX" | jq -r '.txhash')
echo "Store tx: $STORE_HASH (waiting 8s for inclusion...)"
sleep 8

CODE_ID=$(earthd q tx "$STORE_HASH" --node "$NODE" -o json | jq -r '
  .events[] | select(.type=="store_code") | .attributes[] | select(.key=="code_id") | .value
' | head -n1)
echo "Stored Code ID: $CODE_ID"

ADMIN_ADDR=$(earthd keys show "$KEY" -a)
INIT_MSG=$(jq -nc \
  --arg admin "$ADMIN_ADDR" \
  --arg base_price "$BASE_PRICE_UANML" '{
    admin: $admin,
    erth_denom: "uerth",
    anml_denom: "uanml",
    anml_pool_id: 1,
    base_price_uanml: $base_price,
    round_duration_seconds: 604800,
    burn_bps: 1000,
    extra_ticket_burn_bps: 1000,
    grand_jackpot_bps: 7000,
    min_jackpot_odds: 1000,
    max_tickets_per_human: 50,
    caretaker_jackpot_bps: 8000,
    allow_insecure_dev_beacon: false
  }')

echo "==> 3. Instantiating Zoo Casino contract..."
INST_TX=$(earthd tx wasm instantiate "$CODE_ID" "$INIT_MSG" \
  --label "Zoo Casino Weekly Lottery ($CHAIN_ID)" \
  --admin "$ADMIN_ADDR" \
  --from "$KEY" \
  --chain-id "$CHAIN_ID" \
  --node "$NODE" \
  --gas auto --gas-adjustment 1.4 --gas-prices "$GAS_PRICES" \
  --broadcast-mode sync -y -o json)
INST_HASH=$(echo "$INST_TX" | jq -r '.txhash')
echo "Instantiate tx: $INST_HASH (waiting 8s...)"
sleep 8

CONTRACT_ADDR=$(earthd q tx "$INST_HASH" --node "$NODE" -o json | jq -r '
  .events[] | select(.type=="instantiate") | .attributes[] | select(.key=="_contract_address") | .value
' | head -n1)
echo "Contract Address: $CONTRACT_ADDR"

echo "==> 4. Listing permissionless Caretaker ADDRESS option (claimer empty = anyone/contract can sweep)..."
CT_TX=$(earthd tx allocation add-address-option caretaker "$CONTRACT_ADDR" "$CARETAKER_DESCRIPTION" \
  --from "$KEY" \
  --chain-id "$CHAIN_ID" \
  --node "$NODE" \
  --gas auto --gas-adjustment 1.4 --gas-prices "$GAS_PRICES" \
  --broadcast-mode sync -y -o json)
CT_HASH=$(echo "$CT_TX" | jq -r '.txhash')
echo "Caretaker option tx: $CT_HASH (waiting 8s...)"
sleep 8

OPTION_ID=$(earthd q tx "$CT_HASH" --node "$NODE" -o json | jq -r '
  .events[] | select(.type=="add_address_option" or .type=="allocation_option_added") | .attributes[] | select(.key=="option_id" or .key=="id") | .value
' | head -n1)
echo "Caretaker Option ID: ${OPTION_ID:-<check tx $CT_HASH>}"

if [[ -n "$OPTION_ID" ]]; then
  echo "==> 5. Linking Caretaker option #$OPTION_ID to Zoo Casino contract..."
  ATTACH_MSG=$(jq -nc --argjson id "$OPTION_ID" '{ set_caretaker_option: { option_id: $id } }')
  earthd tx wasm execute "$CONTRACT_ADDR" "$ATTACH_MSG" \
    --from "$KEY" \
    --chain-id "$CHAIN_ID" \
    --node "$NODE" \
    --gas auto --gas-adjustment 1.4 --gas-prices "$GAS_PRICES" \
    --broadcast-mode sync -y -o json
fi

echo ""
echo "=================================================="
echo "Zoo Casino Deployed!"
echo "  Contract:         $CONTRACT_ADDR"
echo "  Caretaker Option: ${OPTION_ID:-check tx $CT_HASH}"
echo "  Update ZOO_CONFIG.contractAddress & caretakerOptionId in web/src/chain/lcd.ts."
echo "=================================================="
