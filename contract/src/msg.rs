use cosmwasm_schema::{cw_serde, QueryResponses};
use cosmwasm_std::{Binary, Uint128};

#[cw_serde]
pub struct InstantiateMsg {
    pub admin: Option<String>,
    pub erth_denom: Option<String>,
    pub anml_denom: Option<String>,
    pub anml_pool_id: Option<u64>,
    /// Base price of Ticket #1 in uanml (default: 1_000_000 = 1 ANML).
    pub base_price_uanml: Option<Uint128>,
    pub round_duration_seconds: Option<u64>,
    /// Share of Ticket #1 ANML swapped to ERTH and permanently burned (default: 1000 = 10%).
    pub burn_bps: Option<u16>,
    /// Share of doubling Ticket #2+ ANML swapped to ERTH and burned (default: 1500 = 15%).
    pub extra_ticket_burn_bps: Option<u16>,
    /// Share of post-burn ANML routed to the Rollover Grand Jackpot (default: 6500 = 65%).
    pub grand_jackpot_bps: Option<u16>,
    pub min_jackpot_odds: Option<u64>,
    pub max_tickets_per_human: Option<u32>,
    pub caretaker_option_id: Option<u64>,
    /// Share of Caretaker-swapped ANML routed to Grand Jackpot (default: 8000 = 80%).
    pub caretaker_jackpot_bps: Option<u16>,
    pub allow_insecure_dev_beacon: Option<bool>,
}

#[cw_serde]
pub struct MigrateMsg {
    pub base_price_uanml: Option<Uint128>,
}

/// One ZK personhood membership proof for a specific doubling ticket slot.
#[cw_serde]
pub struct PrivateTicketEntry {
    /// Doubling tier slot being purchased (1 = 1 ANML, 2 = 2 ANML, 3 = 4 ANML, ...).
    pub ticket_index: u32,
    /// 32-byte identity tree anchor root.
    pub root: Binary,
    /// 32-byte scoped membership nullifier for `(contract, round_id, ticket_index)`.
    pub nullifier: Binary,
    /// UltraHonk membership proof bytes.
    pub proof: Binary,
}

#[cw_serde]
pub enum ExecuteMsg {
    /// Buy `quantity` (default 1) consecutive doubling tickets for `handle` using
    /// shielded ANML deposited via `MsgExecuteContractPrivate` into `wasm_vault`.
    ///
    /// Ticket #1 costs `base_price_uanml` (1 ANML), Ticket #2 costs 2 ANML,
    /// Ticket #3 costs 4 ANML, etc. Buying multiple tickets in one call sums
    /// the doubling ladder (`2^held * (2^quantity - 1) * base_price_uanml`).
    ///
    /// The `10%`/`15%` burn slice of ANML is swapped to ERTH on Pool 1 and
    /// permanently burned via `SwapVault(burn_output: true)`.
    EnterRound {
        handle: String,
        /// Number of consecutive tickets to purchase in this transaction (default: 1).
        quantity: Option<u32>,
        payout_rho_hex: String,
        payout_rcm_hex: String,
        payout_ciphertext_hex: String,
    },

    /// 100% private ZK entry using Earth's `VerifyMembership` + `MsgExecuteContractPrivate`.
    /// Supports purchasing 1 or more doubling ticket tiers in a single shielded ANML tx!
    PrivateEnterRound {
        entries: Vec<PrivateTicketEntry>,
        payout_pc: Binary,
        payout_ciphertext: Binary,
    },

    /// Permissionlessly claim accrued Caretaker ERTH and swap it into the ANML jackpot.
    SweepCaretaker {},

    /// Settle the ended round with a verifiable drand Quicknet BLS12-381 signature,
    /// pay winners directly in shielded ANML via `MintShieldedNote`, and open the next round.
    SettleRound {
        drand_round: u64,
        signature_hex: String,
    },

    /// Place 1 or more doubling bets on a Zoo Derby animal lane (0..=5) in shielded ANML.
    /// First bet = 0.25 ANML (10% ERTH burn); each extra bet doubles (15% ERTH burn).
    EnterDerby {
        handle: String,
        lane: u8,
        quantity: Option<u32>,
        payout_rho_hex: String,
        payout_rcm_hex: String,
        payout_ciphertext_hex: String,
    },

    /// Permissionlessly settle an ended Zoo Derby race with its drand Quicknet BLS12-381
    /// signature, earning a 2% Dealer Tip in shielded ANML and paying winning lane bettors.
    SettleDerby {
        drand_round: u64,
        signature_hex: String,
        dealer_payout_pc: Option<Binary>,
        dealer_payout_ciphertext: Option<Binary>,
    },

    SetCaretakerOption {
        option_id: Option<u64>,
    },

    UpdateConfig {
        base_price_uanml: Option<Uint128>,
        round_duration_seconds: Option<u64>,
        burn_bps: Option<u16>,
        extra_ticket_burn_bps: Option<u16>,
        grand_jackpot_bps: Option<u16>,
        min_jackpot_odds: Option<u64>,
        max_tickets_per_human: Option<u32>,
        caretaker_jackpot_bps: Option<u16>,
    },
}

#[cw_serde]
#[derive(QueryResponses)]
pub enum QueryMsg {
    #[returns(ConfigResponse)]
    Config {},

    #[returns(RoundResponse)]
    CurrentRound {},

    #[returns(RoundResponse)]
    Round { round_id: u64 },

    /// Quote the exact ANML cost and burn slice for buying `quantity` (default 1) tickets.
    #[returns(TicketQuoteResponse)]
    TicketQuote {
        handle: String,
        quantity: Option<u32>,
    },

    #[returns(HumanTicketsResponse)]
    HumanTickets {
        handle: String,
        round_id: Option<u64>,
    },

    #[returns(LedgerStatsResponse)]
    LedgerStats {},

    #[returns(RecentDrawsResponse)]
    RecentDraws { limit: Option<u32> },

    #[returns(DerbyRaceResponse)]
    CurrentDerby {},

    #[returns(RecentDerbyRacesResponse)]
    RecentDerbyRaces { limit: Option<u32> },

    #[returns(HumanDerbyBetsResponse)]
    HumanDerbyBets {
        handle: String,
        race_id: Option<u64>,
    },
}

#[cw_serde]
pub struct ConfigResponse {
    pub admin: String,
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
}

#[cw_serde]
pub struct WinnerRecord {
    pub ticket_id: u64,
    pub handle: String,
    pub prize_tier: String,
    pub amount_uanml: Uint128,
}

#[cw_serde]
pub struct RoundResponse {
    pub round_id: u64,
    pub started_at: u64,
    pub ends_at: u64,
    pub target_drand_round: u64,
    pub base_price_uanml: Uint128,
    pub grand_jackpot_uanml: Uint128,
    pub guaranteed_pool_uanml: Uint128,
    /// Actual ERTH permanently burned in this round via ANML->ERTH DEX swaps.
    pub round_burned_uerth: Uint128,
    /// ANML converted to ERTH and burned in this round.
    pub round_burned_anml_uanml: Uint128,
    /// Caretaker ERTH converted into ANML for this round's prize pools.
    pub caretaker_inflow_uanml: Uint128,
    pub total_tickets: u64,
    pub unique_humans: u64,
    pub settled: bool,
    pub jackpot_won: bool,
    pub randomness_hex: Option<String>,
    pub winners: Vec<WinnerRecord>,
}

#[cw_serde]
pub struct TicketQuoteResponse {
    pub round_id: u64,
    pub handle: String,
    pub handle_live: bool,
    pub tickets_held: u32,
    pub quantity: u32,
    pub first_ticket_index: u32,
    pub last_ticket_index: u32,
    pub total_price_uanml: Uint128,
    pub burn_anml_uanml: Uint128,
    pub max_tickets_per_human: u32,
}

#[cw_serde]
pub struct TicketView {
    pub ticket_id: u64,
    pub ticket_index: u32,
    pub anml_multiple_bps: u64,
    pub paid_uanml: Uint128,
    pub burned_anml_uanml: Uint128,
    pub entered_at: u64,
}

#[cw_serde]
pub struct HumanTicketsResponse {
    pub round_id: u64,
    pub handle: String,
    pub tickets: Vec<TicketView>,
}

#[cw_serde]
pub struct LedgerStatsResponse {
    pub current_round_id: u64,
    pub total_erth_burned_uerth: Uint128,
    pub total_anml_burned_for_erth_uanml: Uint128,
    pub total_prizes_paid_uanml: Uint128,
    pub total_caretaker_received_uanml: Uint128,
    pub total_tickets_sold: u64,
    pub current_grand_jackpot_uanml: Uint128,
    pub caretaker_option_id: Option<u64>,
    pub caretaker_pending_uerth: Uint128,
}

#[cw_serde]
pub struct RecentDrawsResponse {
    pub draws: Vec<RoundResponse>,
}

#[cw_serde]
pub struct DerbyLaneView {
    pub lane: u8,
    pub name: String,
    pub pool_uanml: Uint128,
    pub bet_count: u64,
}

#[cw_serde]
pub struct DerbyRaceResponse {
    pub race_id: u64,
    pub started_at: u64,
    pub ends_at: u64,
    pub target_drand_round: u64,
    pub base_price_uanml: Uint128,
    pub total_pool_uanml: Uint128,
    pub rollover_in_uanml: Uint128,
    pub dealer_tip_bps: u16,
    pub total_bets: u64,
    pub unique_humans: u64,
    pub lanes: Vec<DerbyLaneView>,
    pub settled: bool,
    pub winning_lane: Option<u8>,
    pub rolled_over: bool,
    pub randomness_hex: Option<String>,
}

#[cw_serde]
pub struct RecentDerbyRacesResponse {
    pub races: Vec<DerbyRaceResponse>,
}

#[cw_serde]
pub struct DerbyBetView {
    pub bet_id: u64,
    pub bet_index: u32,
    pub lane: u8,
    pub paid_uanml: Uint128,
    pub net_stake_uanml: Uint128,
    pub entered_at: u64,
}

#[cw_serde]
pub struct HumanDerbyBetsResponse {
    pub race_id: u64,
    pub handle: String,
    pub bets: Vec<DerbyBetView>,
}
