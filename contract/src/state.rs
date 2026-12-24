use cosmwasm_schema::cw_serde;
use cosmwasm_std::{Addr, Uint128};
use cw_storage_plus::{Item, Map};

use crate::msg::WinnerRecord;

#[cw_serde]
pub struct Config {
    pub admin: Addr,
    pub erth_denom: String,
    pub anml_denom: String,
    pub anml_pool_id: u64,
    pub base_price_uanml: Uint128,
    pub round_duration_seconds: u64,
    pub burn_bps: u16,
    pub extra_ticket_burn_bps: u16,
    pub grand_jackpot_bps: u16,
    pub min_jackpot_odds: u64,
    pub max_tickets_per_human: u32,
    pub caretaker_option_id: Option<u64>,
    pub caretaker_jackpot_bps: u16,
    pub allow_insecure_dev_beacon: bool,
}

#[cw_serde]
pub struct RoundState {
    pub round_id: u64,
    pub started_at: u64,
    pub ends_at: u64,
    pub target_drand_round: u64,
    pub base_price_uanml: Uint128,
    pub grand_jackpot_uanml: Uint128,
    pub guaranteed_pool_uanml: Uint128,
    pub round_burned_uerth: Uint128,
    pub round_burned_anml_uanml: Uint128,
    pub caretaker_inflow_uanml: Uint128,
    pub total_tickets: u64,
    pub unique_humans: u64,
    pub settled: bool,
    pub jackpot_won: bool,
    pub randomness_hex: Option<String>,
    pub winners: Vec<WinnerRecord>,
}

#[cw_serde]
pub struct Ticket {
    pub ticket_id: u64,
    pub round_id: u64,
    pub handle: String,
    pub owner_nullifier: String,
    pub ticket_index: u32,
    pub anml_multiple_bps: u64,
    pub paid_uanml: Uint128,
    pub burned_anml_uanml: Uint128,
    pub entered_at: u64,
    pub payout_pc: Vec<u8>,
    pub payout_ciphertext: Vec<u8>,
}

#[cw_serde]
pub struct LedgerStats {
    pub total_erth_burned_uerth: Uint128,
    pub total_anml_burned_for_erth_uanml: Uint128,
    pub total_prizes_paid_uanml: Uint128,
    pub total_caretaker_received_uanml: Uint128,
    pub total_tickets_sold: u64,
}

pub const CONFIG: Item<Config> = Item::new("config");
pub const CURRENT_ROUND_ID: Item<u64> = Item::new("current_round_id");
pub const ROUNDS: Map<u64, RoundState> = Map::new("rounds");
pub const TICKETS: Map<(u64, u64), Ticket> = Map::new("tickets");
pub const HUMAN_TICKETS: Map<(u64, &str), Vec<u64>> = Map::new("human_tickets");
pub const USED_PCS: Map<&[u8], bool> = Map::new("used_pcs");
pub const USED_APP_NULLIFIERS: Map<(u64, &[u8]), bool> = Map::new("used_app_nullifiers");
/// Highest ticket tier already acquired by a round-scoped anonymous pseudonym
/// (`app_scope = "zoo:round:<round_id>"`) in `round_id`, enabling 1-proof batch purchases (1..=50).
pub const ROUND_PSEUDONYM_COUNT: Map<(u64, &[u8]), u32> = Map::new("round_pseudonym_count");
pub const STATS: Item<LedgerStats> = Item::new("stats");
/// Unix timestamp (seconds) of the last successful Caretaker ERTH -> ANML swap,
/// enforcing a cooldown between chunked sweeps to prevent same-block sandwiching.
pub const LAST_CARETAKER_SWAP_AT: Item<u64> = Item::new("last_caretaker_swap_at");
