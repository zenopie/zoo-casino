# Zoo Casino — Earth Network

A luxury *Salon Privé* weekly lottery built specifically for Earth Network (`earth-3`) using passport proof-of-personhood, shielded ANML entries & payouts, ERTH deflationary burns, Caretaker patronage, and Orchard-grade Full Viewing Key (`erthfvk1...`) scanning.

Live web app (desktop Chrome/Brave with Earth Wallet Extension + mobile inside Earth Wallet): **https://zoo.casino**

## Network (`earth-3`)

- **Chain ID:** `earth-3`
- **LCD:** `https://lcd.erth.network`
- **Privacy Indexer:** `https://api.erth.network` (`/privacy/status` -> `/privacy/earth-3/<genesis>`)
- **Lottery Contract:** `earth14hj2tavq8fpesdwxxcu44rty3hh90vhujrvcmstl4zr3txmfvw9sc2aa9c`

## Mechanics

- **Free Ticket #1 + Linear ANML Ladder Per Human:** Every verified human gets Ticket `#1` **FREE** (`0 ANML`); each additional ticket in the round steps linearly (`1, 2, 3, ... ANML`, up to 50 tickets/human), paid in shielded `uanml` via a single UltraHonk proof (`PrivateEnterRoundBatch` via `MsgExecuteContractPrivate`).
- **Sybil-Resistant Per-Human Pricing:** Enforced via `/earth.personhood.v1.Query/Handle` keyed on `handle.owner` (the human's handle-scope nullifier), so changing `@handle` mid-round cannot reset the ticket ladder.
- **Permanent ERTH Burn (`SwapVault`):** `10%` of paid ticket ANML is swapped to `uerth` on Pool 1 and permanently burned on-chain (`burn_output: true`).
- **Rollover Grand Jackpot + Guaranteed Weekly Mini Prizes:** Paid ticket proceeds split `70%` into the Rollover Grand Jackpot and `20%` into Guaranteed Weekly Mini Prizes (60% Main Winner + 40% split across up to 5 Lucky Humans every draw).
- **Shielded ANML Payouts:** On entry, the client encrypts a fresh value-blind v2 payout note (177 bytes) to the player's `ek_pub` and the contract computes `payout_pc = Poseidon2(TagPC, owner_pk, rho, rcm)` on-chain, locking `MintShieldedNote` payouts directly to that human's shielded ANML balance.
- **Caretaker `ADDRESS` Option:** Listed permissionlessly via `MsgAddAddressOption` (`claimer = ""`) pointing at the contract address. Swept Caretaker ERTH is atomically swapped to ANML and routed `80%` to the Rollover Grand Jackpot and `20%` to Mini Prizes.
- **Unbiasable Randomness:** Verified on-chain against League of Entropy **drand Quicknet** BLS12-381 beacons.

## Layout

- `web/` — Responsive React + Vite web app hosted at `https://zoo.casino` on Cloudflare Pages (`zoo-casino`). Works in desktop browsers with the **Earth Wallet Chrome Extension** (`window.earth`) and inside **Earth Wallet** on mobile.
- `contract/` — CosmWasm contract (`zoo-casino-lottery`), BN254 Poseidon2 verifier, drand Quicknet BLS verifier, Earth gRPC & custom wasm_vault queries/messages, and unit tests.
- `scripts/` — Deployment + Caretaker `ADDRESS` option registration (`deploy-and-register-caretaker.sh`) and permissionless drand settlement (`settle-round.sh`).

## Quick Commands

```bash
# Develop & build the web app
cd web && npm install && npm run dev
cd web && npm run build

# Deploy to Cloudflare Pages (https://zoo.casino)
cd web && npx wrangler pages deploy dist --project-name zoo-casino --branch main

# Test & build CosmWasm contract
cd contract && cargo test && cargo build --release --target wasm32-unknown-unknown --lib
```
