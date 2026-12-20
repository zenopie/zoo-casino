# Zoo Casino — Earth Network

A luxury *Salon Privé* weekly lottery built specifically for Earth Network's passport proof-of-personhood, ERTH deflationary burn model, and Caretaker public-goods funding stream.

## Live Mainnet (`earth-2`)

- **Code ID:** `1`
- **Contract Address:** `earth14hj2tavq8fpesdwxxcu44rty3hh90vhujrvcmstl4zr3txmfvw9sc2aa9c`
- **Caretaker `ADDRESS` Option:** `#2`

## Mechanics

- **1 ANML Base Price, Doubling Per Human:** Each weekly round snapshots the live `1 ANML` spot rate in `ERTH` from Earth's `x/dex` Pool 1 (`ANML/ERTH`). Ticket `#1` costs `1 ANML` equivalent in `ERTH`; each additional ticket by the same human in that round doubles (`2^(k-1)`: `1, 2, 4, 8, 16, 32, ... ANML` equivalent).
- **Sybil-Resistant Per-Human Pricing:** Enforced via `/earth.personhood.v1.Query/Handle` keyed on `handle.owner` (the human's handle-scope nullifier), so changing `@handle` mid-round cannot reset the doubling ladder.
- **Permanent ERTH Burn (`BankMsg::Burn`):** `10%` of Ticket `#1` and `15%` of doubling tickets (`#2+`) are permanently burned on-chain and counted under Earth's `wasm` burn counter (`/earth/earth/v1/burns`).
- **Rollover Grand Jackpot + Guaranteed Weekly Winners:** Post-burn ticket proceeds split `65%` into the Rollover Grand Jackpot and `35%` into Guaranteed Weekly Winners (1 Salon Grand Prize + up to 5 Lucky Human prizes paid every draw).
- **Shielded ERTH Payouts:** On entry, the contract decodes the handle's `erthz1...` shielded address and computes `payout_pc = Poseidon2(TagPC, owner_pk, rho, rcm)` on-chain, cryptographically locking automatic `/earth.shielded.v1.MsgShield` payouts strictly to that human's shielded balance.
- **Caretaker `ADDRESS` Option:** Listed permissionlessly via `MsgAddAddressOption` (`claimer = ""`) pointing at the contract address. Swept Caretaker ERTH flows `80%` to the Rollover Grand Jackpot and `20%` to Guaranteed Weekly Winners.
- **Unbiasable Randomness:** Verified on-chain against League of Entropy **drand Quicknet** BLS12-381 beacons.

## Layout

- `contract/` — CosmWasm contract (`zoo-casino-lottery`), BN254 Poseidon2 verifier, drand Quicknet BLS verifier, Earth gRPC queries, and unit tests.
- `scripts/` — Deployment + Caretaker `ADDRESS` option registration (`deploy-and-register-caretaker.sh`) and permissionless drand settlement (`settle-round.sh`).
- `ios/` — Standalone SwiftUI iOS app (`ZooCasino.xcodeproj`) styled as a Monte Carlo dark-luxury salon, hooking into `EarthWallet` over `earthwallet://v1/...` (`connect`, `enter_lottery`, `vote_caretaker`).

## Quick Commands

```bash
# Test & build CosmWasm contract
cd contract && cargo test && cargo build --release --target wasm32-unknown-unknown --lib

# Build Zoo Casino iOS app (iOS Simulator)
cd ios && xcodebuild -project ZooCasino.xcodeproj -scheme ZooCasino \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=NO build
```
