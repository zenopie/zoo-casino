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

pub const CONFIG: Item<Config> = Item::new("config_v2");
pub const CURRENT_ROUND_ID: Item<u64> = Item::new("current_round_id_v2");
pub const ROUNDS: Map<u64, RoundState> = Map::new("rounds_v2");
pub const TICKETS: Map<(u64, u64), Ticket> = Map::new("tickets_v2");
pub const HUMAN_TICKETS: Map<(u64, &str), Vec<u64>> = Map::new("human_tickets_v2");
pub const USED_PCS: Map<&[u8], bool> = Map::new("used_pcs_v2");
pub const USED_APP_NULLIFIERS: Map<(u64, &[u8]), bool> = Map::new("used_app_nullifiers_v2");
pub const STATS: Item<LedgerStats> = Item::new("stats_v2");

#[cw_serde]
pub struct DerbyRaceState {
    pub race_id: u64,
    pub started_at: u64,
    pub ends_at: u64,
    pub target_drand_round: u64,
    pub base_price_uanml: Uint128,
    pub total_pool_uanml: Uint128,
    pub rollover_in_uanml: Uint128,
    pub lane_pools_uanml: Vec<Uint128>,
    pub lane_bet_counts: Vec<u64>,
    pub total_bets: u64,
    pub unique_humans: u64,
    pub settled: bool,
    pub winning_lane: Option<u8>,
    pub rolled_over: bool,
    pub randomness_hex: Option<String>,
}

#[cw_serde]
pub struct DerbyBet {
    pub bet_id: u64,
    pub race_id: u64,
    pub handle: String,
    pub owner_nullifier: String,
    pub bet_index: u32,
    pub lane: u8,
    pub paid_uanml: Uint128,
    pub net_stake_uanml: Uint128,
    pub entered_at: u64,
    pub payout_pc: Vec<u8>,
    pub payout_ciphertext: Vec<u8>,
}

pub const CURRENT_DERBY_ID: Item<u64> = Item::new("current_derby_id_v2");
pub const DERBY_RACES: Map<u64, DerbyRaceState> = Map::new("derby_races_v2");
pub const DERBY_BETS: Map<(u64, u64), DerbyBet> = Map::new("derby_bets_v2");
pub const HUMAN_DERBY_BETS: Map<(u64, &str), Vec<u64>> = Map::new("human_derby_bets_v2");
