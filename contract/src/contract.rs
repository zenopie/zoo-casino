use std::collections::{BTreeMap, BTreeSet};

#[cfg(not(feature = "library"))]
use cosmwasm_std::entry_point;
use cosmwasm_std::{
    from_json, to_json_binary, Binary, Coin, CosmosMsg, Deps, DepsMut, Env, MessageInfo, Order,
    Reply, Response, StdError, StdResult, SubMsg, SubMsgResult, Uint128, Uint256,
};
use cw_storage_plus::Bound;

use crate::drand::{derive_uniform_u64, target_drand_round, verify_quicknet_signature};
use crate::earth::{
    msg_claim_caretaker, msg_deposit_to_vault, msg_mint_shielded_note, msg_swap_vault,
    query_caretaker_option, query_caretaker_options, query_handle, query_registration_count,
    query_vault_balance, query_vault_deposit, verify_app_membership, EarthCustomMsg,
    EarthCustomQuery, SwapVaultReplyData,
};
use crate::error::ContractError;
use crate::msg::{
    ConfigResponse, EncryptedTicketView, ExecuteMsg, HumanTicketsResponse, InstantiateMsg,
    LedgerStatsResponse, MigrateMsg, QueryMsg, RecentDrawsResponse, RoundResponse,
    RoundTicketsResponse, TicketQuoteResponse, TicketView, WinnerRecord,
};
use crate::poseidon2::fr_from_be_bytes_canonical;
use crate::state::{
    Config, LedgerStats, RoundState, Ticket, CONFIG, CURRENT_ROUND_ID, HUMAN_TICKETS,
    LAST_CARETAKER_SWAP_AT, ROUNDS, ROUND_PSEUDONYM_COUNT, STATS, TICKETS, USED_PCS,
};

const DEFAULT_BASE_PRICE_UANML: u128 = 1_000_000; // 1.000000 ANML
pub(crate) const BPS_DENOM: u128 = 10_000;
const DEFAULT_ROUND_DURATION: u64 = 7 * 86_400; // 7 days
const DEFAULT_BURN_BPS: u16 = 1_000; // 10% of paid ticket ANML swapped to ERTH & burned
const DEFAULT_EXTRA_TICKET_BURN_BPS: u16 = 1_000; // 10% for all paid tickets (#2+)
const DEFAULT_GRAND_JACKPOT_BPS: u16 = 7_000; // 70% of gross paid ticket ANML to Rollover Grand Jackpot (leaving 20% Mini Prizes)
const DEFAULT_CARETAKER_JACKPOT_BPS: u16 = 8_000; // 80% of Caretaker-swapped ANML to Grand Jackpot
const DEFAULT_MIN_JACKPOT_ODDS: u64 = 1_000;
const DEFAULT_MAX_TICKETS_PER_HUMAN: u32 = 50; // #1 FREE, then 1..49 ANML linear (1,225 ANML max)
const MAX_LUCKY_MINI_WINNERS: usize = 5;

pub(crate) const REPLY_BURN_SWAP: u64 = 1;
const REPLY_CARETAKER_SWAP: u64 = 2;
const REPLY_CARETAKER_CLAIM: u64 = 3;
/// Minimum Caretaker ERTH balance (1 ERTH) required before swapping to ANML so
/// dust griefing can never trigger a zero-output DEX swap revert.
const MIN_CARETAKER_SWAP_UERTH: u128 = 1_000_000;
/// Maximum Caretaker ERTH swapped in a single sweep (500 ERTH) so large accrued
/// balances are chunked over time and cannot be drained via a single-block MEV sandwich.
const MAX_CARETAKER_SWAP_UERTH: u128 = 500_000_000;
/// Minimum interval (60 seconds) between successful Caretaker swaps so a searcher
/// cannot chain multiple chunked sweeps within the same block or back-to-back blocks.
const CARETAKER_SWAP_COOLDOWN_SECONDS: u64 = 60;

#[cfg_attr(not(feature = "library"), entry_point)]
pub fn instantiate(
    deps: DepsMut<EarthCustomQuery>,
    env: Env,
    info: MessageInfo,
    msg: InstantiateMsg,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let admin = match msg.admin {
        Some(a) => deps.api.addr_validate(&a)?,
        None => info.sender.clone(),
    };
    let erth_denom = msg.erth_denom.unwrap_or_else(|| "uerth".to_string());
    let anml_denom = msg.anml_denom.unwrap_or_else(|| "uanml".to_string());
    let anml_pool_id = msg.anml_pool_id.unwrap_or(1);
    let base_price_uanml = msg
        .base_price_uanml
        .unwrap_or_else(|| Uint128::new(DEFAULT_BASE_PRICE_UANML));
    let round_duration_seconds = msg
        .round_duration_seconds
        .unwrap_or(DEFAULT_ROUND_DURATION);
    let burn_bps = msg.burn_bps.unwrap_or(DEFAULT_BURN_BPS);
    let extra_ticket_burn_bps = msg
        .extra_ticket_burn_bps
        .unwrap_or(DEFAULT_EXTRA_TICKET_BURN_BPS);
    let grand_jackpot_bps = msg.grand_jackpot_bps.unwrap_or(DEFAULT_GRAND_JACKPOT_BPS);
    let caretaker_jackpot_bps = msg
        .caretaker_jackpot_bps
        .unwrap_or(DEFAULT_CARETAKER_JACKPOT_BPS);
    let min_jackpot_odds = msg.min_jackpot_odds.unwrap_or(DEFAULT_MIN_JACKPOT_ODDS);
    let max_tickets_per_human = msg
        .max_tickets_per_human
        .unwrap_or(DEFAULT_MAX_TICKETS_PER_HUMAN);

    validate_config_values(
        base_price_uanml,
        round_duration_seconds,
        burn_bps,
        extra_ticket_burn_bps,
        grand_jackpot_bps,
        caretaker_jackpot_bps,
        min_jackpot_odds,
        max_tickets_per_human,
    )?;

    let config = Config {
        admin,
        erth_denom,
        anml_denom,
        anml_pool_id,
        base_price_uanml,
        round_duration_seconds,
        burn_bps,
        extra_ticket_burn_bps,
        grand_jackpot_bps,
        min_jackpot_odds,
        max_tickets_per_human,
        caretaker_option_id: msg.caretaker_option_id,
        caretaker_jackpot_bps,
        allow_insecure_dev_beacon: msg.allow_insecure_dev_beacon.unwrap_or(false),
    };
    init_state(deps, &env, config)
}

#[cfg_attr(not(feature = "library"), entry_point)]
pub fn migrate(
    deps: DepsMut<EarthCustomQuery>,
    _env: Env,
    msg: MigrateMsg,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let mut config = CONFIG.load(deps.storage)?;
    if let Some(base_price_uanml) = msg.base_price_uanml {
        validate_config_values(
            base_price_uanml,
            config.round_duration_seconds,
            config.burn_bps,
            config.extra_ticket_burn_bps,
            config.grand_jackpot_bps,
            config.caretaker_jackpot_bps,
            config.min_jackpot_odds,
            config.max_tickets_per_human,
        )?;
        config.base_price_uanml = base_price_uanml;
        CONFIG.save(deps.storage, &config)?;
    }
    Ok(Response::new()
        .add_attribute("action", "migrate")
        .add_attribute("base_price_uanml", config.base_price_uanml.to_string()))
}

fn init_state(
    deps: DepsMut<EarthCustomQuery>,
    env: &Env,
    config: Config,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let base_price = config.base_price_uanml;
    let now = env.block.time.seconds();
    let ends_at = now.saturating_add(config.round_duration_seconds);

    let round1 = RoundState {
        round_id: 1,
        started_at: now,
        ends_at,
        target_drand_round: target_drand_round(ends_at),
        base_price_uanml: base_price,
        grand_jackpot_uanml: Uint128::zero(),
        guaranteed_pool_uanml: Uint128::zero(),
        round_burned_uerth: Uint128::zero(),
        round_burned_anml_uanml: Uint128::zero(),
        caretaker_inflow_uanml: Uint128::zero(),
        total_tickets: 0,
        unique_humans: 0,
        settled: false,
        jackpot_won: false,
        randomness_hex: None,
        winners: vec![],
    };

    CONFIG.save(deps.storage, &config)?;
    CURRENT_ROUND_ID.save(deps.storage, &1)?;
    ROUNDS.save(deps.storage, 1, &round1)?;
    STATS.save(
        deps.storage,
        &LedgerStats {
            total_erth_burned_uerth: Uint128::zero(),
            total_anml_burned_for_erth_uanml: Uint128::zero(),
            total_prizes_paid_uanml: Uint128::zero(),
            total_caretaker_received_uanml: Uint128::zero(),
            total_tickets_sold: 0,
        },
    )?;

    Ok(Response::new()
        .add_attribute("action", "instantiate")
        .add_attribute("round_id", "1")
        .add_attribute("base_price_uanml", base_price.to_string())
        .add_attribute("ends_at", ends_at.to_string()))
}

#[cfg_attr(not(feature = "library"), entry_point)]
pub fn execute(
    deps: DepsMut<EarthCustomQuery>,
    env: Env,
    info: MessageInfo,
    msg: ExecuteMsg,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    if !info.funds.is_empty() {
        return Err(ContractError::UnexpectedPublicFunds {});
    }
    match msg {
        ExecuteMsg::EnterRound { .. } | ExecuteMsg::PrivateEnterRound { .. } => {
            Err(ContractError::LegacyEntryDisabled {})
        }
        ExecuteMsg::PrivateEnterRoundBatch {
            start_ticket_index,
            quantity,
            root,
            nullifier,
            proof,
            payout_pc,
            payout_ciphertext,
        } => execute_private_enter_round_batch(
            deps,
            env,
            start_ticket_index,
            quantity,
            root,
            nullifier,
            proof,
            payout_pc,
            payout_ciphertext,
        ),
        ExecuteMsg::SweepCaretaker {} => execute_sweep_caretaker(deps, env),
        ExecuteMsg::SettleRound {
            drand_round,
            signature_hex,
        } => execute_settle_round(deps, env, drand_round, signature_hex),
        ExecuteMsg::SetCaretakerOption { option_id } => {
            execute_set_caretaker_option(deps, info, option_id)
        }
        ExecuteMsg::UpdateConfig {
            base_price_uanml,
            round_duration_seconds,
            burn_bps,
            extra_ticket_burn_bps,
            grand_jackpot_bps,
            min_jackpot_odds,
            max_tickets_per_human,
            caretaker_jackpot_bps,
        } => execute_update_config(
            deps,
            info,
            base_price_uanml,
            round_duration_seconds,
            burn_bps,
            extra_ticket_burn_bps,
            grand_jackpot_bps,
            min_jackpot_odds,
            max_tickets_per_human,
            caretaker_jackpot_bps,
        ),
    }
}

#[cfg_attr(not(feature = "library"), entry_point)]
pub fn reply(
    deps: DepsMut<EarthCustomQuery>,
    env: Env,
    msg: Reply,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    if msg.id == REPLY_CARETAKER_CLAIM {
        // Never abort early on Caretaker claim error (e.g., if governance removed the
        // option): still proceed to sweep any ERTH already held in bank or wasm_vault.
        let claim_err = match msg.result {
            SubMsgResult::Err(err) => Some(err),
            SubMsgResult::Ok(_) => None,
        };
        let with_claim_err = |mut resp: Response<EarthCustomMsg>| -> Response<EarthCustomMsg> {
            if let Some(ref err) = claim_err {
                resp = resp.add_attribute("claim_error", err.clone());
            }
            resp
        };
        let config = CONFIG.load(deps.storage)?;
        let now = env.block.time.seconds();
        let last_swap_at = LAST_CARETAKER_SWAP_AT.may_load(deps.storage)?.unwrap_or(0);
        if last_swap_at > 0 && now < last_swap_at.saturating_add(CARETAKER_SWAP_COOLDOWN_SECONDS) {
            return Ok(with_claim_err(
                Response::new()
                    .add_attribute("action", "caretaker_swap_cooldown")
                    .add_attribute("last_swap_at", last_swap_at.to_string())
                    .add_attribute(
                        "next_swap_at",
                        last_swap_at
                            .saturating_add(CARETAKER_SWAP_COOLDOWN_SECONDS)
                            .to_string(),
                    ),
            ));
        }
        let bank_erth = deps
            .querier
            .query_balance(&env.contract.address, &config.erth_denom)?
            .amount
            .u128();
        let vault_erth = query_vault_balance(deps.as_ref(), &config.erth_denom)
            .map(|c| c.amount.u128())
            .unwrap_or(0);
        let total_erth = bank_erth.saturating_add(vault_erth);
        if total_erth < MIN_CARETAKER_SWAP_UERTH {
            return Ok(with_claim_err(
                Response::new()
                    .add_attribute("action", "caretaker_claim_below_threshold")
                    .add_attribute("erth_balance_uerth", total_erth.to_string())
                    .add_attribute("min_swap_uerth", MIN_CARETAKER_SWAP_UERTH.to_string()),
            ));
        }
        let swap_amount = total_erth.min(MAX_CARETAKER_SWAP_UERTH);
        // Reuse any ERTH already sitting in wasm_vault first (e.g. from a prior failed swap),
        // and only deposit the additional amount needed from the contract's bank balance.
        let deposit_amount = swap_amount.saturating_sub(vault_erth).min(bank_erth);
        let mut resp = Response::new();
        if deposit_amount > 0 {
            resp = resp.add_message(msg_deposit_to_vault(
                config.erth_denom.clone(),
                deposit_amount,
            ));
        }
        return Ok(with_claim_err(
            resp.add_submessage(SubMsg::reply_always(
                msg_swap_vault(
                    config.erth_denom,
                    swap_amount,
                    config.anml_denom,
                    1,
                    false,
                ),
                REPLY_CARETAKER_SWAP,
            ))
            .add_attribute("action", "caretaker_claim_swapping")
            .add_attribute("deposited_caretaker_uerth", deposit_amount.to_string())
            .add_attribute("swapped_caretaker_uerth", swap_amount.to_string()),
        ));
    }

    if msg.id == REPLY_CARETAKER_SWAP {
        if let SubMsgResult::Err(err) = msg.result {
            return Ok(Response::new()
                .add_attribute("action", "caretaker_swap_skipped")
                .add_attribute("reason", err));
        }
    }

    let swap_data = decode_swap_reply(&msg.result)?;
    let out_amt = swap_data
        .amount
        .parse::<u128>()
        .map(Uint128::from)
        .map_err(|_| StdError::generic_err("invalid swap reply amount"))?;

    let config = CONFIG.load(deps.storage)?;
    let round_id = CURRENT_ROUND_ID.load(deps.storage)?;
    let mut round = ROUNDS.load(deps.storage, round_id)?;
    let mut stats = STATS.load(deps.storage)?;

    match msg.id {
        REPLY_BURN_SWAP => {
            if swap_data.denom != config.erth_denom || !swap_data.burned {
                return Err(ContractError::Std(StdError::generic_err(
                    "unexpected burn swap reply",
                )));
            }
            round.round_burned_uerth += out_amt;
            stats.total_erth_burned_uerth += out_amt;
            ROUNDS.save(deps.storage, round_id, &round)?;
            STATS.save(deps.storage, &stats)?;
            Ok(Response::new()
                .add_attribute("action", "erth_burn_settled")
                .add_attribute("burned_uerth", out_amt.to_string()))
        }
        REPLY_CARETAKER_SWAP => {
            if swap_data.denom != config.anml_denom || swap_data.burned {
                return Err(ContractError::Std(StdError::generic_err(
                    "unexpected caretaker swap reply",
                )));
            }
            let to_jackpot =
                out_amt.multiply_ratio(config.caretaker_jackpot_bps as u128, BPS_DENOM);
            let to_guaranteed = out_amt.checked_sub(to_jackpot).unwrap_or_default();
            round.grand_jackpot_uanml += to_jackpot;
            round.guaranteed_pool_uanml += to_guaranteed;
            round.caretaker_inflow_uanml += out_amt;
            stats.total_caretaker_received_uanml += out_amt;
            ROUNDS.save(deps.storage, round_id, &round)?;
            STATS.save(deps.storage, &stats)?;
            LAST_CARETAKER_SWAP_AT.save(deps.storage, &env.block.time.seconds())?;
            Ok(Response::new()
                .add_attribute("action", "caretaker_anml_credited")
                .add_attribute("credited_uanml", out_amt.to_string()))
        }
        id => Err(ContractError::Std(StdError::generic_err(format!(
            "unknown reply id {id}"
        )))),
    }
}

#[allow(clippy::too_many_arguments)]
fn execute_private_enter_round_batch(
    deps: DepsMut<EarthCustomQuery>,
    env: Env,
    start_ticket_index: u32,
    quantity: u32,
    root: Binary,
    nullifier: Binary,
    proof: Binary,
    payout_pc: Binary,
    payout_ciphertext: Binary,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let config = CONFIG.load(deps.storage)?;
    let round_id = CURRENT_ROUND_ID.load(deps.storage)?;
    let mut round = ROUNDS.load(deps.storage, round_id)?;
    let mut stats = STATS.load(deps.storage)?;

    let now = env.block.time.seconds();
    if round.settled || now >= round.ends_at {
        return Err(ContractError::RoundNotOpen { round_id });
    }
    if quantity == 0 || quantity > config.max_tickets_per_human {
        return Err(ContractError::InvalidQuantity {
            quantity,
            max: config.max_tickets_per_human,
        });
    }
    if start_ticket_index == 0 {
        return Err(ContractError::MaxTicketsReached {
            max: config.max_tickets_per_human,
        });
    }
    let end_ticket_index = start_ticket_index
        .checked_add(quantity)
        .and_then(|v| v.checked_sub(1))
        .ok_or(ContractError::MaxTicketsReached {
            max: config.max_tickets_per_human,
        })?;
    if end_ticket_index > config.max_tickets_per_human {
        return Err(ContractError::MaxTicketsReached {
            max: config.max_tickets_per_human,
        });
    }
    if payout_pc.len() != 32 || fr_from_be_bytes_canonical(payout_pc.as_slice()).is_none() {
        return Err(ContractError::InvalidFieldElement {
            field: "payout_pc".to_string(),
        });
    }
    if payout_ciphertext.len() != 177 {
        return Err(ContractError::InvalidCiphertextLength {
            got: payout_ciphertext.len(),
        });
    }
    if USED_PCS.has(deps.storage, payout_pc.as_slice()) {
        return Err(ContractError::DuplicatePayoutCommitment {});
    }

    let prev_count = ROUND_PSEUDONYM_COUNT
        .may_load(deps.storage, (round_id, nullifier.as_slice()))?
        .unwrap_or(0);
    if start_ticket_index != prev_count + 1 {
        return Err(ContractError::DuplicateTicketIndex {
            ticket_index: start_ticket_index,
        });
    }

    // Omit max_activation (None -> chain NoBound), and only bind max_predecessor
    // when round.started_at >= 86_400 (matching earth-network-chain `*int64`).
    let max_predecessor = if round.started_at >= 86_400 {
        i64::try_from(round.started_at - 86_400).ok()
    } else {
        None
    };

    // ONE single UltraHonk proof for the entire batch (1..=50 tickets) under
    // the round-scoped anonymous pseudonym `zoo:round:<round_id>`.
    let app_scope = format!("zoo:round:{round_id}").into_bytes();
    let mut signal = Vec::with_capacity(16 + 32 + 177);
    signal.extend_from_slice(&round_id.to_be_bytes());
    signal.extend_from_slice(&start_ticket_index.to_be_bytes());
    signal.extend_from_slice(&quantity.to_be_bytes());
    signal.extend_from_slice(payout_pc.as_slice());
    signal.extend_from_slice(payout_ciphertext.as_slice());

    let verified = verify_app_membership(
        deps.as_ref(),
        app_scope,
        signal,
        root,
        nullifier.clone(),
        proof,
        None,
        max_predecessor,
    )
    .map_err(|e| ContractError::InvalidMembershipProof {
        reason: e.to_string(),
    })?;
    if !verified.valid {
        return Err(ContractError::InvalidMembershipProof {
            reason: "verifier returned valid=false".to_string(),
        });
    }

    let mut total_expected_anml = Uint128::zero();
    let mut total_burn_anml = Uint128::zero();
    let mut tiers: Vec<(u32, u64, Uint128, Uint128)> = Vec::with_capacity(quantity as usize);

    for ticket_index in start_ticket_index..=end_ticket_index {
        let (mult_bps, price) = lottery_ticket_price(
            round.base_price_uanml,
            ticket_index,
            config.max_tickets_per_human,
        )?;
        let burn_bps = if ticket_index <= 1 {
            0
        } else if ticket_index == 2 {
            config.burn_bps
        } else {
            config.extra_ticket_burn_bps
        };
        let burn_anml = price.multiply_ratio(burn_bps as u128, BPS_DENOM);
        total_expected_anml += price;
        total_burn_anml += burn_anml;
        tiers.push((ticket_index, mult_bps, price, burn_anml));
    }

    let incoming_anml = if total_expected_anml.is_zero() {
        match query_vault_deposit(deps.as_ref()) {
            Ok(vault_funds) => extract_single_denom_amount(&vault_funds, &config.anml_denom)?,
            Err(_) => Uint128::zero(),
        }
    } else {
        let vault_funds = query_vault_deposit(deps.as_ref())?;
        extract_single_denom_amount(&vault_funds, &config.anml_denom)?
    };

    if incoming_anml != total_expected_anml {
        return Err(ContractError::InvalidFunds {
            denom: config.anml_denom,
            expected: total_expected_anml.u128(),
            got: incoming_anml.u128(),
        });
    }

    let net_pool_anml = total_expected_anml
        .checked_sub(total_burn_anml)
        .unwrap_or_default();
    let to_jackpot = total_expected_anml
        .multiply_ratio(config.grand_jackpot_bps as u128, BPS_DENOM)
        .min(net_pool_anml);
    let to_guaranteed = net_pool_anml.checked_sub(to_jackpot).unwrap_or_default();

    let nullifier_hex = hex::encode(nullifier.as_slice());
    let first_ticket_id = round.total_tickets;
    for (ticket_index, mult_bps, price, burn_anml) in tiers {
        let ticket_id = round.total_tickets;
        TICKETS.save(
            deps.storage,
            (round_id, ticket_id),
            &Ticket {
                ticket_id,
                round_id,
                handle: "Anonymous".to_string(),
                owner_nullifier: nullifier_hex.clone(),
                ticket_index,
                anml_multiple_bps: mult_bps,
                paid_uanml: price,
                burned_anml_uanml: burn_anml,
                entered_at: now,
                payout_pc: payout_pc.to_vec(),
                payout_ciphertext: payout_ciphertext.to_vec(),
            },
        )?;
        if ticket_index == 1 {
            round.unique_humans += 1;
        }
        round.total_tickets += 1;
    }

    ROUND_PSEUDONYM_COUNT.save(deps.storage, (round_id, nullifier.as_slice()), &end_ticket_index)?;
    USED_PCS.save(deps.storage, payout_pc.as_slice(), &true)?;
    round.grand_jackpot_uanml += to_jackpot;
    round.guaranteed_pool_uanml += to_guaranteed;
    round.round_burned_anml_uanml += total_burn_anml;
    ROUNDS.save(deps.storage, round_id, &round)?;

    stats.total_anml_burned_for_erth_uanml += total_burn_anml;
    stats.total_tickets_sold += quantity as u64;
    STATS.save(deps.storage, &stats)?;

    let mut resp = Response::new()
        .add_attribute("action", "private_enter_round_batch")
        .add_attribute("round_id", round_id.to_string())
        .add_attribute("first_ticket_id", first_ticket_id.to_string())
        .add_attribute("start_ticket_index", start_ticket_index.to_string())
        .add_attribute("quantity", quantity.to_string())
        .add_attribute("paid_uanml", total_expected_anml.to_string())
        .add_attribute("burn_swap_uanml", total_burn_anml.to_string());

    if !total_burn_anml.is_zero() {
        resp = resp.add_submessage(SubMsg::reply_on_success(
            msg_swap_vault(
                config.anml_denom,
                total_burn_anml.u128(),
                config.erth_denom,
                1,
                true,
            ),
            REPLY_BURN_SWAP,
        ));
    }

    Ok(resp)
}

fn execute_sweep_caretaker(
    deps: DepsMut<EarthCustomQuery>,
    env: Env,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let config = CONFIG.load(deps.storage)?;
    let option_id = config
        .caretaker_option_id
        .ok_or(ContractError::NoCaretakerOption {})?;

    // 1. Claim newly accrued Caretaker ERTH first; REPLY_CARETAKER_CLAIM then
    //    checks the minimum ERTH threshold, deposits into wasm_vault, and swaps
    //    into ANML inside the same atomic transaction.
    Ok(Response::new()
        .add_submessage(SubMsg::reply_always(
            msg_claim_caretaker(env.contract.address.as_str(), option_id),
            REPLY_CARETAKER_CLAIM,
        ))
        .add_attribute("action", "sweep_caretaker")
        .add_attribute("caretaker_option_id", option_id.to_string()))
}

fn execute_settle_round(
    deps: DepsMut<EarthCustomQuery>,
    env: Env,
    drand_round: u64,
    signature_hex: String,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let config = CONFIG.load(deps.storage)?;
    let round_id = CURRENT_ROUND_ID.load(deps.storage)?;
    let mut round = ROUNDS.load(deps.storage, round_id)?;
    let mut stats = STATS.load(deps.storage)?;

    if round.settled {
        return Err(ContractError::RoundAlreadySettled { round_id });
    }
    let now = env.block.time.seconds();
    if now < round.ends_at {
        return Err(ContractError::RoundNotEnded {
            round_id,
            ends_at: round.ends_at,
        });
    }
    if drand_round != round.target_drand_round {
        return Err(ContractError::InvalidDrand {
            reason: format!(
                "expected drand round {}, got {}",
                round.target_drand_round, drand_round
            ),
        });
    }

    let seed = verify_quicknet_signature(
        deps.api,
        drand_round,
        &signature_hex,
        config.allow_insecure_dev_beacon,
    )?;

    let mut payout_msgs: Vec<CosmosMsg<EarthCustomMsg>> = Vec::new();
    let mut winners: Vec<WinnerRecord> = Vec::new();
    let mut total_paid_this_round = Uint128::zero();
    let mut rollover_jackpot = round.grand_jackpot_uanml;
    let mut rollover_guaranteed = Uint128::zero();
    let mut jackpot_won = false;

    if round.total_tickets == 0 {
        rollover_guaranteed = round.guaranteed_pool_uanml;
    } else {
        // Aggregate winnings by payout_pc so a multi-ticket winner winning two tiers
        // receives a single clean shielded ANML note without duplicate pc collisions.
        let mut payouts_by_pc: BTreeMap<Vec<u8>, (Uint128, Vec<u8>)> = BTreeMap::new();

        // 1. Rollover Grand Jackpot hit check
        let reg_count = query_registration_count(deps.as_ref()).unwrap_or(0);
        let odds_denom = config.min_jackpot_odds.max(reg_count).max(1);
        let hit_roll = derive_uniform_u64(&seed, b"zoo-jackpot-hit", round_id, odds_denom);

        if !round.grand_jackpot_uanml.is_zero() && hit_roll < round.total_tickets.min(odds_denom) {
            let jp_ticket_id =
                derive_uniform_u64(&seed, b"zoo-jackpot-winner", round_id, round.total_tickets);
            let ticket = TICKETS.load(deps.storage, (round_id, jp_ticket_id))?;
            payouts_by_pc
                .entry(ticket.payout_pc.clone())
                .and_modify(|(amt, _)| *amt += round.grand_jackpot_uanml)
                .or_insert((round.grand_jackpot_uanml, ticket.payout_ciphertext));
            winners.push(WinnerRecord {
                ticket_id: jp_ticket_id,
                handle: ticket.handle,
                prize_tier: "Grand Jackpot".to_string(),
                amount_uanml: round.grand_jackpot_uanml,
            });
            total_paid_this_round += round.grand_jackpot_uanml;
            rollover_jackpot = Uint128::zero();
            jackpot_won = true;
        }

        // 2. Guaranteed Weekly Winners
        if !round.guaranteed_pool_uanml.is_zero() {
            let main_ticket_id =
                derive_uniform_u64(&seed, b"zoo-weekly-main", round_id, round.total_tickets);

            let mini_slots =
                (round.total_tickets.saturating_sub(1) as usize).min(MAX_LUCKY_MINI_WINNERS);
            let mut mini_ticket_ids: Vec<u64> = Vec::with_capacity(mini_slots);
            let mut chosen: BTreeSet<u64> = BTreeSet::new();
            chosen.insert(main_ticket_id);

            let mut counter: u64 = 0;
            while mini_ticket_ids.len() < mini_slots && counter < 64 {
                let candidate =
                    derive_uniform_u64(&seed, b"zoo-weekly-mini", counter, round.total_tickets);
                counter += 1;
                if chosen.insert(candidate) {
                    mini_ticket_ids.push(candidate);
                }
            }

            let (main_prize, mini_prize) = if mini_ticket_ids.is_empty() {
                (round.guaranteed_pool_uanml, Uint128::zero())
            } else {
                let mini_total = round.guaranteed_pool_uanml.multiply_ratio(40u128, 100u128);
                let per_mini = mini_total / Uint128::from(mini_ticket_ids.len() as u128);
                let actual_mini_total = per_mini * Uint128::from(mini_ticket_ids.len() as u128);
                let main = round
                    .guaranteed_pool_uanml
                    .checked_sub(actual_mini_total)
                    .unwrap_or_default();
                (main, per_mini)
            };

            if !main_prize.is_zero() {
                let ticket = TICKETS.load(deps.storage, (round_id, main_ticket_id))?;
                payouts_by_pc
                    .entry(ticket.payout_pc.clone())
                    .and_modify(|(amt, _)| *amt += main_prize)
                    .or_insert((main_prize, ticket.payout_ciphertext));
                winners.push(WinnerRecord {
                    ticket_id: main_ticket_id,
                    handle: ticket.handle,
                    prize_tier: "Salon Grand Prize".to_string(),
                    amount_uanml: main_prize,
                });
                total_paid_this_round += main_prize;
            }

            if !mini_prize.is_zero() {
                for tid in mini_ticket_ids {
                    let ticket = TICKETS.load(deps.storage, (round_id, tid))?;
                    payouts_by_pc
                        .entry(ticket.payout_pc.clone())
                        .and_modify(|(amt, _)| *amt += mini_prize)
                        .or_insert((mini_prize, ticket.payout_ciphertext));
                    winners.push(WinnerRecord {
                        ticket_id: tid,
                        handle: ticket.handle,
                        prize_tier: "Lucky Human".to_string(),
                        amount_uanml: mini_prize,
                    });
                    total_paid_this_round += mini_prize;
                }
            }
        }

        // Pay every winner directly in shielded ANML notes from wasm_vault!
        for (pc, (amount, ciphertext)) in payouts_by_pc {
            if amount.is_zero() {
                continue;
            }
            payout_msgs.push(msg_mint_shielded_note(
                config.anml_denom.clone(),
                amount.u128(),
                pc,
                ciphertext,
            ));
        }
    }

    round.settled = true;
    round.jackpot_won = jackpot_won;
    round.randomness_hex = Some(hex::encode(seed));
    round.winners = winners;
    ROUNDS.save(deps.storage, round_id, &round)?;

    // Open the next weekly round.
    let next_round_id = round_id + 1;
    let next_ends_at = now.saturating_add(config.round_duration_seconds);
    let next_round = RoundState {
        round_id: next_round_id,
        started_at: now,
        ends_at: next_ends_at,
        target_drand_round: target_drand_round(next_ends_at),
        base_price_uanml: config.base_price_uanml,
        grand_jackpot_uanml: rollover_jackpot,
        guaranteed_pool_uanml: rollover_guaranteed,
        round_burned_uerth: Uint128::zero(),
        round_burned_anml_uanml: Uint128::zero(),
        caretaker_inflow_uanml: Uint128::zero(),
        total_tickets: 0,
        unique_humans: 0,
        settled: false,
        jackpot_won: false,
        randomness_hex: None,
        winners: vec![],
    };

    CURRENT_ROUND_ID.save(deps.storage, &next_round_id)?;
    ROUNDS.save(deps.storage, next_round_id, &next_round)?;

    stats.total_prizes_paid_uanml += total_paid_this_round;
    STATS.save(deps.storage, &stats)?;

    let mut resp = Response::new()
        .add_messages(payout_msgs)
        .add_attribute("action", "settle_round")
        .add_attribute("settled_round_id", round_id.to_string())
        .add_attribute("next_round_id", next_round_id.to_string())
        .add_attribute("jackpot_won", jackpot_won.to_string())
        .add_attribute("total_paid_uanml", total_paid_this_round.to_string())
        .add_attribute("rollover_jackpot_uanml", rollover_jackpot.to_string());

    if let Some(opt_id) = config.caretaker_option_id {
        resp = resp.add_submessage(SubMsg::reply_always(
            msg_claim_caretaker(env.contract.address.as_str(), opt_id),
            REPLY_CARETAKER_CLAIM,
        ));
    }

    Ok(resp)
}

fn execute_set_caretaker_option(
    deps: DepsMut<EarthCustomQuery>,
    info: MessageInfo,
    option_id: Option<u64>,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let mut config = CONFIG.load(deps.storage)?;
    if info.sender != config.admin {
        return Err(ContractError::Unauthorized {});
    }
    config.caretaker_option_id = option_id;
    CONFIG.save(deps.storage, &config)?;
    Ok(Response::new()
        .add_attribute("action", "set_caretaker_option")
        .add_attribute(
            "caretaker_option_id",
            option_id
                .map(|v| v.to_string())
                .unwrap_or_else(|| "none".into()),
        ))
}

#[allow(clippy::too_many_arguments)]
fn execute_update_config(
    deps: DepsMut<EarthCustomQuery>,
    info: MessageInfo,
    base_price_uanml: Option<Uint128>,
    round_duration_seconds: Option<u64>,
    burn_bps: Option<u16>,
    extra_ticket_burn_bps: Option<u16>,
    grand_jackpot_bps: Option<u16>,
    min_jackpot_odds: Option<u64>,
    max_tickets_per_human: Option<u32>,
    caretaker_jackpot_bps: Option<u16>,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let mut config = CONFIG.load(deps.storage)?;
    if info.sender != config.admin {
        return Err(ContractError::Unauthorized {});
    }
    if let Some(v) = base_price_uanml {
        config.base_price_uanml = v;
    }
    if let Some(v) = round_duration_seconds {
        config.round_duration_seconds = v;
    }
    if let Some(v) = burn_bps {
        config.burn_bps = v;
    }
    if let Some(v) = extra_ticket_burn_bps {
        config.extra_ticket_burn_bps = v;
    }
    if let Some(v) = grand_jackpot_bps {
        config.grand_jackpot_bps = v;
    }
    if let Some(v) = min_jackpot_odds {
        config.min_jackpot_odds = v;
    }
    if let Some(v) = max_tickets_per_human {
        config.max_tickets_per_human = v;
    }
    if let Some(v) = caretaker_jackpot_bps {
        config.caretaker_jackpot_bps = v;
    }
    validate_config_values(
        config.base_price_uanml,
        config.round_duration_seconds,
        config.burn_bps,
        config.extra_ticket_burn_bps,
        config.grand_jackpot_bps,
        config.caretaker_jackpot_bps,
        config.min_jackpot_odds,
        config.max_tickets_per_human,
    )?;
    CONFIG.save(deps.storage, &config)?;
    Ok(Response::new().add_attribute("action", "update_config"))
}

// -----------------------------------------------------------------------------
// Queries
// -----------------------------------------------------------------------------

#[cfg_attr(not(feature = "library"), entry_point)]
pub fn query(deps: Deps<EarthCustomQuery>, env: Env, msg: QueryMsg) -> StdResult<Binary> {
    match msg {
        QueryMsg::Config {} => {
            let c = CONFIG.load(deps.storage)?;
            to_json_binary(&ConfigResponse {
                admin: c.admin.to_string(),
                erth_denom: c.erth_denom,
                anml_denom: c.anml_denom,
                anml_pool_id: c.anml_pool_id,
                base_price_uanml: c.base_price_uanml,
                round_duration_seconds: c.round_duration_seconds,
                burn_bps: c.burn_bps,
                extra_ticket_burn_bps: c.extra_ticket_burn_bps,
                grand_jackpot_bps: c.grand_jackpot_bps,
                min_jackpot_odds: c.min_jackpot_odds,
                max_tickets_per_human: c.max_tickets_per_human,
                caretaker_option_id: c.caretaker_option_id,
                caretaker_jackpot_bps: c.caretaker_jackpot_bps,
            })
        }
        QueryMsg::CurrentRound {} => {
            let id = CURRENT_ROUND_ID.load(deps.storage)?;
            let r = ROUNDS.load(deps.storage, id)?;
            to_json_binary(&round_to_response(r))
        }
        QueryMsg::Round { round_id } => {
            let r = ROUNDS.load(deps.storage, round_id)?;
            to_json_binary(&round_to_response(r))
        }
        QueryMsg::TicketQuote { handle, quantity } => {
            to_json_binary(&query_ticket_quote(deps, &handle, quantity.unwrap_or(1))?)
        }
        QueryMsg::HumanTickets { handle, round_id } => {
            to_json_binary(&query_human_tickets(deps, &handle, round_id)?)
        }
        QueryMsg::RoundTickets {
            round_id,
            start_after,
            limit,
        } => to_json_binary(&query_round_tickets(deps, round_id, start_after, limit)?),
        QueryMsg::LedgerStats {} => to_json_binary(&query_ledger_stats(deps, &env)?),
        QueryMsg::RecentDraws { limit } => {
            let lim = limit.unwrap_or(10).min(50) as usize;
            let draws: Vec<RoundResponse> = ROUNDS
                .range(deps.storage, None, None, Order::Descending)
                .filter_map(|item| item.ok().map(|(_, r)| r))
                .filter(|r| r.settled)
                .take(lim)
                .map(round_to_response)
                .collect();
            to_json_binary(&RecentDrawsResponse { draws })
        }
    }
}

fn query_ticket_quote(
    deps: Deps<EarthCustomQuery>,
    raw_handle: &str,
    requested_qty: u32,
) -> StdResult<TicketQuoteResponse> {
    let config = CONFIG.load(deps.storage)?;
    let round_id = CURRENT_ROUND_ID.load(deps.storage)?;
    let round = ROUNDS.load(deps.storage, round_id)?;
    let handle = normalize_handle(raw_handle);

    let (handle_live, tickets_held) = match query_handle(deps, &handle) {
        Ok(resp) => match resp.handle {
            Some(e) if resp.found && e.status == "live" && !e.owner.is_empty() => {
                let held = HUMAN_TICKETS
                    .may_load(deps.storage, (round_id, &e.owner))?
                    .map(|v| v.len() as u32)
                    .unwrap_or(0);
                (true, held)
            }
            _ => (false, 0),
        },
        Err(_) => (false, 0),
    };

    let remaining = config.max_tickets_per_human.saturating_sub(tickets_held);
    let qty = requested_qty.max(1).min(remaining);
    let first_idx = tickets_held + 1;
    let last_idx = tickets_held + qty;

    let mut total_price = Uint128::zero();
    let mut total_burn = Uint128::zero();
    for offset in 0..qty {
        let idx = first_idx + offset;
        if let Ok((_, price)) =
            lottery_ticket_price(round.base_price_uanml, idx, config.max_tickets_per_human)
        {
            let bps = if idx <= 1 {
                0
            } else if idx == 2 {
                config.burn_bps
            } else {
                config.extra_ticket_burn_bps
            };
            total_price += price;
            total_burn += price.multiply_ratio(bps as u128, BPS_DENOM);
        }
    }

    Ok(TicketQuoteResponse {
        round_id,
        handle,
        handle_live,
        tickets_held,
        quantity: qty,
        first_ticket_index: first_idx,
        last_ticket_index: last_idx,
        total_price_uanml: total_price,
        burn_anml_uanml: total_burn,
        max_tickets_per_human: config.max_tickets_per_human,
    })
}

fn query_round_tickets(
    deps: Deps<EarthCustomQuery>,
    round_id: Option<u64>,
    start_after: Option<u64>,
    limit: Option<u32>,
) -> StdResult<RoundTicketsResponse> {
    let rid = match round_id {
        Some(id) => id,
        None => CURRENT_ROUND_ID.load(deps.storage)?,
    };
    let lim = limit.unwrap_or(100).clamp(1, 200) as usize;
    let start = start_after.map(Bound::exclusive);
    let tickets: Vec<EncryptedTicketView> = TICKETS
        .prefix(rid)
        .range(deps.storage, start, None, Order::Ascending)
        .take(lim)
        .filter_map(|item| {
            item.ok().map(|(_, t)| EncryptedTicketView {
                ticket_id: t.ticket_id,
                ticket_index: t.ticket_index,
                anml_multiple_bps: t.anml_multiple_bps,
                paid_uanml: t.paid_uanml,
                burned_anml_uanml: t.burned_anml_uanml,
                entered_at: t.entered_at,
                payout_pc: Binary::from(t.payout_pc),
                payout_ciphertext: Binary::from(t.payout_ciphertext),
            })
        })
        .collect();
    Ok(RoundTicketsResponse {
        round_id: rid,
        tickets,
    })
}

fn query_human_tickets(
    deps: Deps<EarthCustomQuery>,
    raw_handle: &str,
    round_id: Option<u64>,
) -> StdResult<HumanTicketsResponse> {
    let rid = match round_id {
        Some(id) => id,
        None => CURRENT_ROUND_ID.load(deps.storage)?,
    };
    let handle = normalize_handle(raw_handle);
    let mut views = Vec::new();

    if let Ok(resp) = query_handle(deps, &handle) {
        if let Some(entry) = resp.handle {
            if resp.found && !entry.owner.is_empty() {
                if let Some(ids) = HUMAN_TICKETS.may_load(deps.storage, (rid, &entry.owner))? {
                    for id in ids {
                        if let Some(t) = TICKETS.may_load(deps.storage, (rid, id))? {
                            views.push(TicketView {
                                ticket_id: t.ticket_id,
                                ticket_index: t.ticket_index,
                                anml_multiple_bps: t.anml_multiple_bps,
                                paid_uanml: t.paid_uanml,
                                burned_anml_uanml: t.burned_anml_uanml,
                                entered_at: t.entered_at,
                            });
                        }
                    }
                }
            }
        }
    }

    Ok(HumanTicketsResponse {
        round_id: rid,
        handle,
        tickets: views,
    })
}

fn query_ledger_stats(deps: Deps<EarthCustomQuery>, env: &Env) -> StdResult<LedgerStatsResponse> {
    let config = CONFIG.load(deps.storage)?;
    let stats = STATS.load(deps.storage)?;
    let round_id = CURRENT_ROUND_ID.load(deps.storage)?;
    let round = ROUNDS.load(deps.storage, round_id)?;

    let mut pending_caretaker = Uint128::zero();
    if let Some(opt_id) = config.caretaker_option_id {
        if let Ok(opts_resp) = query_caretaker_options(deps) {
            if let Some(opt) = opts_resp.options.into_iter().find(|o| o.id == opt_id) {
                if let Ok(acc) = opt.accumulated.parse::<u128>() {
                    pending_caretaker += Uint128::from(acc);
                }
                if let (Ok(r_idx), Ok(l_idx), Ok(alloc)) = (
                    opts_resp.reward_index.parse::<Uint256>(),
                    opt.last_reward_index.parse::<Uint256>(),
                    opt.amount_allocated.parse::<Uint256>(),
                ) {
                    if r_idx > l_idx && !alloc.is_zero() {
                        let delta = r_idx - l_idx;
                        let precision = Uint256::from(1_000_000_000_000_000_000u128);
                        let unsettled = alloc.saturating_mul(delta) / precision;
                        if let Ok(u) = Uint128::try_from(unsettled) {
                            pending_caretaker += u;
                        }
                    }
                }
            }
        } else if let Ok(Some(opt)) = query_caretaker_option(deps, opt_id) {
            if let Ok(acc) = opt.accumulated.parse::<u128>() {
                pending_caretaker += Uint128::from(acc);
            }
        }
    }
    if let Ok(bal) = deps
        .querier
        .query_balance(&env.contract.address, &config.erth_denom)
    {
        pending_caretaker += bal.amount;
    }

    Ok(LedgerStatsResponse {
        current_round_id: round_id,
        total_erth_burned_uerth: stats.total_erth_burned_uerth,
        total_anml_burned_for_erth_uanml: stats.total_anml_burned_for_erth_uanml,
        total_prizes_paid_uanml: stats.total_prizes_paid_uanml,
        total_caretaker_received_uanml: stats.total_caretaker_received_uanml,
        total_tickets_sold: stats.total_tickets_sold,
        current_grand_jackpot_uanml: round.grand_jackpot_uanml,
        caretaker_option_id: config.caretaker_option_id,
        caretaker_pending_uerth: pending_caretaker,
    })
}

// -----------------------------------------------------------------------------
// Internal Helpers
// -----------------------------------------------------------------------------

#[allow(deprecated)]
fn decode_swap_reply(result: &SubMsgResult) -> Result<SwapVaultReplyData, ContractError> {
    let sub_resp = result
        .clone()
        .into_result()
        .map_err(|e| ContractError::Std(StdError::generic_err(e)))?;

    if let Some(first) = sub_resp.msg_responses.first() {
        if !first.value.is_empty() {
            if let Ok(parsed) = from_json::<SwapVaultReplyData>(&first.value) {
                return Ok(parsed);
            }
        }
    }
    if let Some(data) = sub_resp.data {
        if let Ok(parsed) = from_json::<SwapVaultReplyData>(&data) {
            return Ok(parsed);
        }
    }
    Err(ContractError::Std(StdError::generic_err(
        "missing swap_vault reply payload",
    )))
}

#[allow(clippy::too_many_arguments)]
fn validate_config_values(
    base_price_uanml: Uint128,
    round_duration_seconds: u64,
    burn_bps: u16,
    extra_ticket_burn_bps: u16,
    grand_jackpot_bps: u16,
    caretaker_jackpot_bps: u16,
    min_jackpot_odds: u64,
    max_tickets_per_human: u32,
) -> Result<(), ContractError> {
    let bad = |reason: &str| ContractError::InvalidConfig {
        reason: reason.to_string(),
    };
    if base_price_uanml.is_zero() {
        return Err(bad("base_price_uanml must be > 0"));
    }
    if round_duration_seconds < 60 {
        return Err(bad("round_duration_seconds must be >= 60"));
    }
    if burn_bps > 5_000 || extra_ticket_burn_bps > 5_000 {
        return Err(bad("burn bps cannot exceed 5000 (50%)"));
    }
    if (burn_bps as u128 + grand_jackpot_bps as u128) > BPS_DENOM
        || (extra_ticket_burn_bps as u128 + grand_jackpot_bps as u128) > BPS_DENOM
        || caretaker_jackpot_bps as u128 > BPS_DENOM
    {
        return Err(bad("burn + jackpot bps cannot exceed 10000"));
    }
    if min_jackpot_odds == 0 {
        return Err(bad("min_jackpot_odds must be >= 1"));
    }
    if max_tickets_per_human == 0 || max_tickets_per_human > 100 {
        return Err(bad("max_tickets_per_human must be in 1..=100"));
    }
    Ok(())
}

pub(crate) fn normalize_handle(raw: &str) -> String {
    raw.trim().trim_start_matches('@').to_lowercase()
}

/// Weekly Lottery pricing: Ticket #1 is FREE for every verified human,
/// then steps linearly by +1 base unit per ticket (`base * (k - 1)`):
/// Ticket #1 = FREE (0 ANML), Ticket #2 = 1 ANML, Ticket #3 = 2 ANML, Ticket #4 = 3 ANML, ...
pub(crate) fn lottery_ticket_price(
    base_price_uanml: Uint128,
    ticket_index: u32,
    max_tickets: u32,
) -> Result<(u64, Uint128), ContractError> {
    if ticket_index == 0 || ticket_index > max_tickets {
        return Err(ContractError::MaxTicketsReached { max: max_tickets });
    }
    if ticket_index == 1 {
        return Ok((0, Uint128::zero()));
    }
    let mult = (ticket_index - 1) as u64;
    let mult_bps = mult
        .checked_mul(BPS_DENOM as u64)
        .ok_or(ContractError::MaxTicketsReached { max: max_tickets })?;
    let price = base_price_uanml
        .checked_mul(Uint128::from(mult))
        .map_err(|_| ContractError::MaxTicketsReached { max: max_tickets })?;
    Ok((mult_bps, price))
}

pub(crate) fn extract_single_denom_amount(funds: &[Coin], denom: &str) -> Result<Uint128, ContractError> {
    if funds.is_empty() {
        return Ok(Uint128::zero());
    }
    if funds.len() > 1 {
        let wrong = funds
            .iter()
            .find(|c| c.denom != denom)
            .map(|c| c.denom.clone())
            .unwrap_or_else(|| "multiple".to_string());
        return Err(ContractError::UnexpectedDenom {
            denom: wrong,
            expected: denom.to_string(),
        });
    }
    if funds[0].denom != denom {
        return Err(ContractError::UnexpectedDenom {
            denom: funds[0].denom.clone(),
            expected: denom.to_string(),
        });
    }
    Ok(funds[0].amount)
}

fn round_to_response(r: RoundState) -> RoundResponse {
    RoundResponse {
        round_id: r.round_id,
        started_at: r.started_at,
        ends_at: r.ends_at,
        target_drand_round: r.target_drand_round,
        base_price_uanml: r.base_price_uanml,
        grand_jackpot_uanml: r.grand_jackpot_uanml,
        guaranteed_pool_uanml: r.guaranteed_pool_uanml,
        round_burned_uerth: r.round_burned_uerth,
        round_burned_anml_uanml: r.round_burned_anml_uanml,
        caretaker_inflow_uanml: r.caretaker_inflow_uanml,
        total_tickets: r.total_tickets,
        unique_humans: r.unique_humans,
        settled: r.settled,
        jackpot_won: r.jackpot_won,
        randomness_hex: r.randomness_hex,
        winners: r.winners,
    }
}

// -----------------------------------------------------------------------------
// Unit Tests
// -----------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;
    use crate::earth::{
        AllocationOption, HandleEntry, QueryHandleRequest, QueryHandleResponse,
        QueryOptionResponse, QueryRegistrationCountResponse, VaultBalanceResponse,
        VaultDepositResponse, VerifyAppMembershipResponse,
    };
    use cosmwasm_std::testing::{
        message_info, mock_dependencies, mock_env, MockApi, MockQuerier, MockStorage,
    };
    use cosmwasm_std::{
        coin, MsgResponse, OwnedDeps, Querier, QuerierResult, QueryRequest, SubMsgResponse,
        SystemResult, Timestamp,
    };
    use prost::Message;
    use std::collections::HashMap;

    const GOLDEN_ERTHZ: &str = "erthz1qy4m4lwe79wu4p4gs6vqrtdhcngph2phnll9x5t296jdd9m5z4p0gpar0j7pggynezm4thqmzr5xedpxxa9dz64g20kshh7qk2ux68rudaur8p";

    fn dummy_ct_hex(seed: u8) -> String {
        hex::encode(vec![seed; 177])
    }

    fn field_hex(val: u8) -> String {
        let mut b = [0u8; 32];
        b[31] = val;
        hex::encode(b)
    }

    struct EarthMockQuerier {
        base: MockQuerier,
        handles: HashMap<String, HandleEntry>,
        vault_deposit: Vec<Coin>,
        vault_balances: HashMap<String, Uint128>,
        reg_count: u64,
        caretaker_acc: u128,
    }

    impl Querier for EarthMockQuerier {
        fn raw_query(&self, bin_request: &[u8]) -> QuerierResult {
            let req: QueryRequest<EarthCustomQuery> = match from_json(bin_request) {
                Ok(r) => r,
                Err(_) => return self.base.raw_query(bin_request),
            };
            if let QueryRequest::Custom(custom) = req {
                return match custom {
                    EarthCustomQuery::VerifyMembership {
                        app_scope,
                        nullifier,
                        proof,
                        ..
                    } => {
                        let valid = !proof.is_empty() && proof.as_slice() != b"bad-proof";
                        let resp = VerifyAppMembershipResponse {
                            valid,
                            scope_hex: hex::encode(app_scope.as_slice()),
                            nullifier_hex: hex::encode(nullifier.as_slice()),
                        };
                        SystemResult::Ok(cosmwasm_std::ContractResult::Ok(
                            to_json_binary(&resp).unwrap(),
                        ))
                    }
                    EarthCustomQuery::VaultDeposit {} => {
                        let resp = VaultDepositResponse {
                            coins: self.vault_deposit.clone(),
                        };
                        SystemResult::Ok(cosmwasm_std::ContractResult::Ok(
                            to_json_binary(&resp).unwrap(),
                        ))
                    }
                    EarthCustomQuery::VaultBalance { denom, .. } => {
                        let amount = self
                            .vault_balances
                            .get(&denom)
                            .copied()
                            .unwrap_or_else(Uint128::zero);
                        let resp = VaultBalanceResponse {
                            amount: Coin { denom, amount },
                        };
                        SystemResult::Ok(cosmwasm_std::ContractResult::Ok(
                            to_json_binary(&resp).unwrap(),
                        ))
                    }
                    _ => panic!("unexpected custom query"),
                };
            }
            if let QueryRequest::Grpc(grpc_req) = req {
                return match grpc_req.path.as_str() {
                    "/earth.personhood.v1.Query/Handle" => {
                        let q = QueryHandleRequest::decode(grpc_req.data.as_slice()).unwrap();
                        let resp = match self.handles.get(&q.handle) {
                            Some(e) => QueryHandleResponse {
                                found: true,
                                handle: Some(e.clone()),
                            },
                            None => QueryHandleResponse {
                                found: false,
                                handle: None,
                            },
                        };
                        SystemResult::Ok(cosmwasm_std::ContractResult::Ok(Binary::from(
                            resp.encode_to_vec(),
                        )))
                    }
                    "/earth.personhood.v1.Query/RegistrationCount" => {
                        let resp = QueryRegistrationCountResponse {
                            count: self.reg_count,
                        };
                        SystemResult::Ok(cosmwasm_std::ContractResult::Ok(Binary::from(
                            resp.encode_to_vec(),
                        )))
                    }
                    "/earth.allocation.v1.Query/Option" => {
                        let resp = QueryOptionResponse {
                            option: Some(AllocationOption {
                                id: 2,
                                stream: 1,
                                description: "Zoo Casino".to_string(),
                                kind: 2,
                                recipient: "cosmos2contract".to_string(),
                                amount_allocated: "50".to_string(),
                                last_reward_index: "0".to_string(),
                                accumulated: self.caretaker_acc.to_string(),
                                handler: String::new(),
                                claimer: String::new(),
                                removed: false,
                            }),
                        };
                        SystemResult::Ok(cosmwasm_std::ContractResult::Ok(Binary::from(
                            resp.encode_to_vec(),
                        )))
                    }
                    other => panic!("unexpected grpc query: {other}"),
                };
            }
            self.base.raw_query(bin_request)
        }
    }

    fn mock_earth_deps(
        handles: HashMap<String, HandleEntry>,
        reg_count: u64,
        caretaker_acc: u128,
    ) -> OwnedDeps<MockStorage, MockApi, EarthMockQuerier, EarthCustomQuery> {
        let base = mock_dependencies();
        OwnedDeps {
            storage: base.storage,
            api: base.api,
            querier: EarthMockQuerier {
                base: base.querier,
                handles,
                vault_deposit: vec![],
                vault_balances: HashMap::new(),
                reg_count,
                caretaker_acc,
            },
            custom_query_type: std::marker::PhantomData,
        }
    }

    fn make_handle(name: &str, owner_nf: &str) -> HandleEntry {
        HandleEntry {
            handle: name.to_string(),
            address: GOLDEN_ERTHZ.to_string(),
            status: "live".to_string(),
            expires_at: 2_000_000_000,
            renewal_until: 2_003_000_000,
            owner: owner_nf.to_string(),
        }
    }

    fn make_swap_reply(id: u64, denom: &str, amount: u128, burned: bool) -> Reply {
        let payload = to_json_binary(&SwapVaultReplyData {
            denom: denom.to_string(),
            amount: amount.to_string(),
            burned,
        })
        .unwrap();
        #[allow(deprecated)]
        Reply {
            id,
            payload: Binary::default(),
            gas_used: 0,
            result: SubMsgResult::Ok(SubMsgResponse {
                events: vec![],
                data: Some(payload.clone()),
                msg_responses: vec![MsgResponse {
                    type_url: String::new(),
                    value: payload,
                }],
            }),
        }
    }

    #[test]
    fn multi_ticket_anml_buy_erth_burn_and_shielded_anml_payout() {
        let mut handles = HashMap::new();
        handles.insert("alice".to_string(), make_handle("alice", &"a".repeat(64)));
        handles.insert("bob".to_string(), make_handle("bob", &"b".repeat(64)));

        let mut deps = mock_earth_deps(handles, 250, 5_000_000);
        let env = mock_env();
        let admin = deps.api.addr_make("admin");
        let caller = deps.api.addr_make("wasm_private_caller");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)), // 1 ANML
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),              // 10% burn
                extra_ticket_burn_bps: Some(1_000), // 10% burn for all paid tickets
                grand_jackpot_bps: Some(7_000),     // 70% jackpot, 20% mini prizes
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(50),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        // Quote Alice buying 4 tickets at once: #1 FREE (0) + #2 (1) + #3 (2) + #4 (3) = 6 ANML
        // 10/70/20 split -> Burn = 0.60 ANML, Jackpot = 4.20 ANML, Mini Pool = 1.20 ANML
        let q: TicketQuoteResponse = from_json(
            query(
                deps.as_ref(),
                env.clone(),
                QueryMsg::TicketQuote {
                    handle: "alice".to_string(),
                    quantity: Some(4),
                },
            )
            .unwrap(),
        )
        .unwrap();
        assert_eq!(q.total_price_uanml, Uint128::new(6_000_000));
        assert_eq!(q.burn_anml_uanml, Uint128::new(600_000));
        assert_eq!(q.first_ticket_index, 1);
        assert_eq!(q.last_ticket_index, 4);

        let root = Binary::from(vec![0x11u8; 32]);
        let alice_nf = Binary::from(vec![0xaa; 32]);
        let bob_nf = Binary::from(vec![0xbb; 32]);
        let proof = Binary::from(vec![0x33u8; 64]);

        // Alice buys 4 tickets (#1..#4) in ONE shielded ANML tx (6_000_000 uanml) via PrivateEnterRoundBatch
        deps.querier.vault_deposit = vec![coin(6_000_000, "uanml")];
        let res = execute(
            deps.as_mut(),
            env.clone(),
            message_info(&caller, &[]),
            ExecuteMsg::PrivateEnterRoundBatch {
                start_ticket_index: 1,
                quantity: 4,
                root: root.clone(),
                nullifier: alice_nf.clone(),
                proof: proof.clone(),
                payout_pc: Binary::from(hex::decode(field_hex(1)).unwrap()),
                payout_ciphertext: Binary::from(vec![1u8; 177]),
            },
        )
        .unwrap();

        // Must emit SwapVault(uanml -> uerth, burn_output: true) for 600_000 uanml!
        assert_eq!(res.messages.len(), 1);
        assert_eq!(res.messages[0].id, REPLY_BURN_SWAP);
        assert_eq!(
            res.messages[0].msg,
            CosmosMsg::Custom(EarthCustomMsg::SwapVault {
                denom_in: "uanml".to_string(),
                amount_in: "600000".to_string(),
                denom_out: "uerth".to_string(),
                min_amount_out: "1".to_string(),
                burn_output: true,
            })
        );

        // Deliver the SwapVault burn reply (0.60 ANML swapped into 51,990 ERTH and burned).
        reply(
            deps.as_mut(),
            env.clone(),
            make_swap_reply(REPLY_BURN_SWAP, "uerth", 51_990_000_000, true),
        )
        .unwrap();

        // Alice tries buying ticket #5 with 0 ANML -> rejected, must pay 4 ANML!
        deps.querier.vault_deposit = vec![];
        let err = execute(
            deps.as_mut(),
            env.clone(),
            message_info(&caller, &[]),
            ExecuteMsg::PrivateEnterRoundBatch {
                start_ticket_index: 5,
                quantity: 1,
                root: root.clone(),
                nullifier: alice_nf,
                proof: proof.clone(),
                payout_pc: Binary::from(hex::decode(field_hex(2)).unwrap()),
                payout_ciphertext: Binary::from(vec![2u8; 177]),
            },
        )
        .unwrap_err();
        assert_eq!(
            err,
            ContractError::InvalidFunds {
                denom: "uanml".to_string(),
                expected: 4_000_000,
                got: 0,
            }
        );

        // Bob claims his FREE Ticket #1 with ZERO vault deposit!
        deps.querier.vault_deposit = vec![];
        let bob_res = execute(
            deps.as_mut(),
            env.clone(),
            message_info(&caller, &[]),
            ExecuteMsg::PrivateEnterRoundBatch {
                start_ticket_index: 1,
                quantity: 1,
                root,
                nullifier: bob_nf,
                proof,
                payout_pc: Binary::from(hex::decode(field_hex(3)).unwrap()),
                payout_ciphertext: Binary::from(vec![3u8; 177]),
            },
        )
        .unwrap();
        assert!(bob_res.messages.is_empty(), "free ticket #1 must not emit burn swap");

        let r: RoundResponse =
            from_json(query(deps.as_ref(), env.clone(), QueryMsg::CurrentRound {}).unwrap())
                .unwrap();
        assert_eq!(r.total_tickets, 5);
        assert_eq!(r.unique_humans, 2);
        assert_eq!(r.grand_jackpot_uanml, Uint128::new(4_200_000));
        assert_eq!(r.guaranteed_pool_uanml, Uint128::new(1_200_000));
        assert_eq!(r.round_burned_uerth, Uint128::new(51_990_000_000));
        assert_eq!(r.round_burned_anml_uanml, Uint128::new(600_000));

        // Settle and verify winners are paid via MintShieldedNote in uanml!
        let mut settle_env = env.clone();
        settle_env.block.time = Timestamp::from_seconds(r.ends_at + 120);
        let settle_res = execute(
            deps.as_mut(),
            settle_env,
            message_info(&caller, &[]),
            ExecuteMsg::SettleRound {
                drand_round: r.target_drand_round,
                signature_hex: "deadbeef".to_string(),
            },
        )
        .unwrap();

        let mint_anml_count = settle_res
            .messages
            .iter()
            .filter(|m| {
                matches!(
                    &m.msg,
                    CosmosMsg::Custom(EarthCustomMsg::MintShieldedNote { denom, .. }) if denom == "uanml"
                )
            })
            .count();
        assert!(mint_anml_count >= 1, "must pay winners in shielded uanml");
    }

    #[test]
    fn legacy_entry_paths_rejected_and_first_buyer_must_start_at_ticket_one() {
        let mut deps = mock_earth_deps(HashMap::new(), 100, 0);
        let env = mock_env();
        let admin = deps.api.addr_make("admin");
        let caller = deps.api.addr_make("wasm_private_caller");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)),
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),
                extra_ticket_burn_bps: Some(1_000),
                grand_jackpot_bps: Some(7_000),
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(50),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        // C-8: Legacy EnterRound must be unconditionally rejected
        let err1 = execute(
            deps.as_mut(),
            env.clone(),
            message_info(&caller, &[]),
            ExecuteMsg::EnterRound {
                handle: "alice".to_string(),
                quantity: Some(1),
                payout_rho_hex: field_hex(1),
                payout_rcm_hex: field_hex(2),
                payout_ciphertext_hex: dummy_ct_hex(1),
            },
        )
        .unwrap_err();
        assert_eq!(err1, ContractError::LegacyEntryDisabled {});

        // C-8: Legacy PrivateEnterRound must be unconditionally rejected
        let err2 = execute(
            deps.as_mut(),
            env.clone(),
            message_info(&caller, &[]),
            ExecuteMsg::PrivateEnterRound {
                entries: vec![crate::msg::PrivateTicketEntry {
                    ticket_index: 1,
                    root: Binary::from(vec![1u8; 32]),
                    nullifier: Binary::from(vec![2u8; 32]),
                    proof: Binary::from(b"valid-proof-1".to_vec()),
                }],
                payout_pc: Binary::from(hex::decode(field_hex(9)).unwrap()),
                payout_ciphertext: Binary::from(vec![7u8; 177]),
            },
        )
        .unwrap_err();
        assert_eq!(err2, ContractError::LegacyEntryDisabled {});

        // C-8: First buyer (prev_count == 0) trying to skip Ticket #1 (start_ticket_index = 2) must be rejected
        deps.querier.vault_deposit = vec![coin(1_000_000, "uanml")];
        let err3 = execute(
            deps.as_mut(),
            env,
            message_info(&caller, &[]),
            ExecuteMsg::PrivateEnterRoundBatch {
                start_ticket_index: 2,
                quantity: 1,
                root: Binary::from(vec![0x11u8; 32]),
                nullifier: Binary::from(vec![0x22u8; 32]),
                proof: Binary::from(vec![0x33u8; 64]),
                payout_pc: Binary::from(hex::decode(field_hex(9)).unwrap()),
                payout_ciphertext: Binary::from(vec![7u8; 177]),
            },
        )
        .unwrap_err();
        assert_eq!(err3, ContractError::DuplicateTicketIndex { ticket_index: 2 });
    }

    #[test]
    fn settle_round_immune_to_one_uerth_dust_and_caretaker_failures() {
        let mut deps = mock_earth_deps(HashMap::new(), 10, 0);
        let env = mock_env();
        let admin = deps.api.addr_make("admin");
        let caller = deps.api.addr_make("wasm_private_caller");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)),
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),
                extra_ticket_burn_bps: Some(1_000),
                grand_jackpot_bps: Some(7_000),
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(50),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        // Advance past round end and settle
        let r: RoundResponse =
            from_json(query(deps.as_ref(), env.clone(), QueryMsg::CurrentRound {}).unwrap())
                .unwrap();
        let mut settle_env = env.clone();
        settle_env.block.time = Timestamp::from_seconds(r.ends_at + 120);
        let settle_res = execute(
            deps.as_mut(),
            settle_env.clone(),
            message_info(&caller, &[]),
            ExecuteMsg::SettleRound {
                drand_round: r.target_drand_round,
                signature_hex: "deadbeef".to_string(),
            },
        )
        .unwrap();

        // H-10: Caretaker claim submsg MUST use reply_always so errors cannot revert SettleRound
        let ct_sub = settle_res
            .messages
            .iter()
            .find(|m| m.id == REPLY_CARETAKER_CLAIM)
            .expect("caretaker claim submsg");
        assert_eq!(ct_sub.reply_on, cosmwasm_std::ReplyOn::Always);

        // Case 1: Attacker sends 1 uerth dust directly to contract -> REPLY_CARETAKER_CLAIM skips swap cleanly!
        deps.querier
            .base
            .bank
            .update_balance(settle_env.contract.address.as_str(), vec![coin(1, "uerth")]);
        #[allow(deprecated)]
        let dust_reply = Reply {
            id: REPLY_CARETAKER_CLAIM,
            payload: Binary::default(),
            gas_used: 0,
            result: SubMsgResult::Ok(cosmwasm_std::SubMsgResponse {
                events: vec![],
                data: None,
                msg_responses: vec![],
            }),
        };
        let dust_res = reply(deps.as_mut(), settle_env.clone(), dust_reply).unwrap();
        assert!(
            dust_res.messages.is_empty(),
            "1 uerth dust must NOT trigger DepositToVault or SwapVault"
        );

        // Case 2: Caretaker option removed / claim fails -> REPLY_CARETAKER_CLAIM swallows error cleanly!
        #[allow(deprecated)]
        let failed_claim = Reply {
            id: REPLY_CARETAKER_CLAIM,
            payload: Binary::default(),
            gas_used: 0,
            result: SubMsgResult::Err("allocation option removed".to_string()),
        };
        let claim_err_res = reply(deps.as_mut(), settle_env.clone(), failed_claim).unwrap();
        assert!(claim_err_res.messages.is_empty());

        // Case 3: DEX swap fails (e.g. illiquid pool / min_amount_out) -> REPLY_CARETAKER_SWAP swallows error cleanly!
        #[allow(deprecated)]
        let failed_swap = Reply {
            id: REPLY_CARETAKER_SWAP,
            payload: Binary::default(),
            gas_used: 0,
            result: SubMsgResult::Err("swap returned 0 uanml".to_string()),
        };
        let swap_err_res = reply(deps.as_mut(), settle_env, failed_swap).unwrap();
        assert!(swap_err_res.messages.is_empty());
    }

    #[test]
    fn caretaker_sweep_swaps_erth_to_anml_jackpot() {
        let mut deps = mock_earth_deps(HashMap::new(), 10, 0);
        let env = mock_env();
        let admin = deps.api.addr_make("admin");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)),
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),
                extra_ticket_burn_bps: Some(1_000),
                grand_jackpot_bps: Some(7_000),
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(12),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        // 1. SweepCaretaker claims Caretaker ERTH first via REPLY_CARETAKER_CLAIM.
        let res = execute(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            ExecuteMsg::SweepCaretaker {},
        )
        .unwrap();
        assert_eq!(res.messages.len(), 1);
        assert_eq!(res.messages[0].id, REPLY_CARETAKER_CLAIM);

        // 2. Simulate x/allocation paying out 100 ERTH to the contract, then deliver claim reply.
        deps.querier
            .base
            .bank
            .update_balance(env.contract.address.as_str(), vec![coin(100_000_000, "uerth")]);

        #[allow(deprecated)]
        let claim_reply = Reply {
            id: REPLY_CARETAKER_CLAIM,
            payload: Binary::default(),
            gas_used: 0,
            result: SubMsgResult::Ok(cosmwasm_std::SubMsgResponse {
                events: vec![],
                data: None,
                msg_responses: vec![],
            }),
        };
        let swap_res = reply(deps.as_mut(), env.clone(), claim_reply).unwrap();
        assert_eq!(swap_res.messages.len(), 2); // DepositToVault + SwapVault(uerth->uanml)
        assert_eq!(swap_res.messages[1].id, REPLY_CARETAKER_SWAP);

        // 3. Deliver swap reply (100 ERTH -> 1_150_000 uanml) -> 80% jackpot (920_000), 20% weekly (230_000)
        reply(
            deps.as_mut(),
            env.clone(),
            make_swap_reply(REPLY_CARETAKER_SWAP, "uanml", 1_150_000, false),
        )
        .unwrap();

        let r: RoundResponse =
            from_json(query(deps.as_ref(), env, QueryMsg::CurrentRound {}).unwrap()).unwrap();
        assert_eq!(r.grand_jackpot_uanml, Uint128::new(920_000));
        assert_eq!(r.guaranteed_pool_uanml, Uint128::new(230_000));
        assert_eq!(r.caretaker_inflow_uanml, Uint128::new(1_150_000));
    }

    #[test]
    fn migrate_preserves_state_and_updates_optional_base_price() {
        let mut deps = mock_earth_deps(HashMap::new(), 10, 0);
        let env = mock_env();
        let admin = deps.api.addr_make("admin");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)),
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),
                extra_ticket_burn_bps: Some(1_000),
                grand_jackpot_bps: Some(7_000),
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(50),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        migrate(
            deps.as_mut(),
            env.clone(),
            MigrateMsg {
                base_price_uanml: Some(Uint128::new(2_000_000)),
            },
        )
        .unwrap();

        let cfg: ConfigResponse =
            from_json(query(deps.as_ref(), env.clone(), QueryMsg::Config {}).unwrap()).unwrap();
        assert_eq!(cfg.base_price_uanml, Uint128::new(2_000_000));
        assert_eq!(cfg.caretaker_option_id, Some(2));
    }

    #[test]
    fn private_zk_single_proof_batch_supports_4_plus_tickets_and_blocks_replay() {
        let mut deps = mock_earth_deps(HashMap::new(), 10, 0);
        let env = mock_env();
        let admin = deps.api.addr_make("admin");
        let anon = deps.api.addr_make("private_caller");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)),
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),
                extra_ticket_burn_bps: Some(1_000),
                grand_jackpot_bps: Some(7_000),
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(50),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        let root = Binary::from(vec![0x11u8; 32]);
        let nullifier = Binary::from(vec![0x22u8; 32]);
        let proof = Binary::from(vec![0x33u8; 64]);
        let pc1 = Binary::from(vec![0x01u8; 32]);
        let ct = Binary::from(vec![0x44u8; 177]);

        // Buy 6 tickets (#1..#6) in ONE tx with ONE proof: 0 + 1 + 2 + 3 + 4 + 5 = 15 ANML
        deps.querier.vault_deposit = vec![coin(15_000_000, "uanml")];
        execute(
            deps.as_mut(),
            env.clone(),
            message_info(&anon, &[]),
            ExecuteMsg::PrivateEnterRoundBatch {
                start_ticket_index: 1,
                quantity: 6,
                root: root.clone(),
                nullifier: nullifier.clone(),
                proof: proof.clone(),
                payout_pc: pc1,
                payout_ciphertext: ct.clone(),
            },
        )
        .unwrap();

        // Trying to re-buy starting at #2 must fail with DuplicateTicketIndex
        let pc2 = Binary::from(vec![0x02u8; 32]);
        deps.querier.vault_deposit = vec![coin(1_000_000, "uanml")];
        let err = execute(
            deps.as_mut(),
            env.clone(),
            message_info(&anon, &[]),
            ExecuteMsg::PrivateEnterRoundBatch {
                start_ticket_index: 2,
                quantity: 1,
                root: root.clone(),
                nullifier: nullifier.clone(),
                proof: proof.clone(),
                payout_pc: pc2.clone(),
                payout_ciphertext: ct.clone(),
            },
        )
        .unwrap_err();
        assert!(matches!(err, ContractError::DuplicateTicketIndex { ticket_index: 2 }));

        // Buying the next 4 tickets (#7..#10) with 1 proof succeeds: 6 + 7 + 8 + 9 = 30 ANML
        deps.querier.vault_deposit = vec![coin(30_000_000, "uanml")];
        execute(
            deps.as_mut(),
            env.clone(),
            message_info(&anon, &[]),
            ExecuteMsg::PrivateEnterRoundBatch {
                start_ticket_index: 7,
                quantity: 4,
                root,
                nullifier,
                proof,
                payout_pc: pc2,
                payout_ciphertext: ct,
            },
        )
        .unwrap();

        let r: RoundResponse =
            from_json(query(deps.as_ref(), env, QueryMsg::CurrentRound {}).unwrap()).unwrap();
        assert_eq!(r.total_tickets, 10);
        assert_eq!(r.unique_humans, 1);
    }

    #[test]
    fn caretaker_retries_vault_balance_chunks_large_swaps_and_enforces_cooldown() {
        let mut deps = mock_earth_deps(HashMap::new(), 10, 0);
        let mut env = mock_env();
        let admin = deps.api.addr_make("admin");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)),
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),
                extra_ticket_burn_bps: Some(1_000),
                grand_jackpot_bps: Some(7_000),
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(50),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        #[allow(deprecated)]
        let ok_claim_reply = Reply {
            id: REPLY_CARETAKER_CLAIM,
            payload: Binary::default(),
            gas_used: 0,
            result: SubMsgResult::Ok(cosmwasm_std::SubMsgResponse {
                events: vec![],
                data: None,
                msg_responses: vec![],
            }),
        };

        // Case 1 (H-2): ERTH previously deposited into wasm_vault (0 bank ERTH, 25 ERTH in vault) ->
        // retries swap directly without emitting DepositToVault!
        deps.querier
            .vault_balances
            .insert("uerth".to_string(), Uint128::new(25_000_000));
        let retry_res = reply(deps.as_mut(), env.clone(), ok_claim_reply.clone()).unwrap();
        assert_eq!(retry_res.messages.len(), 1);
        assert_eq!(
            retry_res.messages[0].msg,
            CosmosMsg::Custom(EarthCustomMsg::SwapVault {
                denom_in: "uerth".to_string(),
                amount_in: "25000000".to_string(),
                denom_out: "uanml".to_string(),
                min_amount_out: "1".to_string(),
                burn_output: false,
            })
        );

        // Deliver successful swap reply -> records LAST_CARETAKER_SWAP_AT = env.block.time
        reply(
            deps.as_mut(),
            env.clone(),
            make_swap_reply(REPLY_CARETAKER_SWAP, "uanml", 200_000, false),
        )
        .unwrap();

        // Case 2 (H-2): Immediate second sweep in same block or within 60s cooldown is skipped!
        deps.querier
            .base
            .bank
            .update_balance(env.contract.address.as_str(), vec![coin(800_000_000, "uerth")]);
        deps.querier.vault_balances.clear();
        let cooldown_res = reply(deps.as_mut(), env.clone(), ok_claim_reply.clone()).unwrap();
        assert!(cooldown_res.messages.is_empty(), "must skip swap during 60s cooldown");

        // Case 3 (H-2): After 60s cooldown, 800 ERTH is capped to MAX_CARETAKER_SWAP_UERTH (500 ERTH)!
        env.block.time = env.block.time.plus_seconds(CARETAKER_SWAP_COOLDOWN_SECONDS);
        let capped_res = reply(deps.as_mut(), env.clone(), ok_claim_reply).unwrap();
        assert_eq!(capped_res.messages.len(), 2);
        assert_eq!(
            capped_res.messages[0].msg,
            CosmosMsg::Custom(EarthCustomMsg::DepositToVault {
                denom: "uerth".to_string(),
                amount: MAX_CARETAKER_SWAP_UERTH.to_string(),
            })
        );
        assert_eq!(
            capped_res.messages[1].msg,
            CosmosMsg::Custom(EarthCustomMsg::SwapVault {
                denom_in: "uerth".to_string(),
                amount_in: MAX_CARETAKER_SWAP_UERTH.to_string(),
                denom_out: "uanml".to_string(),
                min_amount_out: "1".to_string(),
                burn_output: false,
            })
        );

        // Case 4 (R3-L1): Even if Caretaker claim returns Err (e.g. option removed by governance),
        // already-held ERTH is STILL swapped instead of trapped forever!
        deps.querier
            .base
            .bank
            .update_balance(env.contract.address.as_str(), vec![coin(5_000_000, "uerth")]);
        deps.querier.vault_balances.clear();
        #[allow(deprecated)]
        let err_claim_reply = Reply {
            id: REPLY_CARETAKER_CLAIM,
            payload: Binary::default(),
            gas_used: 0,
            result: SubMsgResult::Err("option removed".to_string()),
        };
        let still_swaps = reply(deps.as_mut(), env, err_claim_reply).unwrap();
        assert_eq!(still_swaps.messages.len(), 2);
        assert!(still_swaps
            .attributes
            .iter()
            .any(|a| a.key == "claim_error" && a.value == "option removed"));
        assert_eq!(
            still_swaps.messages[1].msg,
            CosmosMsg::Custom(EarthCustomMsg::SwapVault {
                denom_in: "uerth".to_string(),
                amount_in: "5000000".to_string(),
                denom_out: "uanml".to_string(),
                min_amount_out: "1".to_string(),
                burn_output: false,
            })
        );
    }

    #[test]
    fn verify_membership_omits_unbounded_max_activation_and_execute_rejects_public_funds() {
        // H-3: VerifyMembership JSON omits max_activation when None (matching chain *int64)
        let q = EarthCustomQuery::VerifyMembership {
            app_scope: Binary::from(b"zoo:round:1".to_vec()),
            signal: Binary::from(b"sig".to_vec()),
            root: Binary::from(vec![1u8; 32]),
            nullifier: Binary::from(vec![2u8; 32]),
            proof: Binary::from(vec![3u8; 4]),
            max_activation: None,
            max_predecessor: Some(1_798_000_000),
        };
        let serialized = String::from_utf8(to_json_binary(&q).unwrap().to_vec()).unwrap();
        assert!(!serialized.contains("max_activation"));
        assert!(serialized.contains("\"max_predecessor\":1798000000"));

        // Explicit Some(0) MUST serialize as 0 (not omitted)
        let q_zero = EarthCustomQuery::VerifyMembership {
            app_scope: Binary::from(b"zoo:round:1".to_vec()),
            signal: Binary::from(b"sig".to_vec()),
            root: Binary::from(vec![1u8; 32]),
            nullifier: Binary::from(vec![2u8; 32]),
            proof: Binary::from(vec![3u8; 4]),
            max_activation: None,
            max_predecessor: Some(0),
        };
        let serialized_zero = String::from_utf8(to_json_binary(&q_zero).unwrap().to_vec()).unwrap();
        assert!(serialized_zero.contains("\"max_predecessor\":0"));

        // M-1: execute() must reject any attached public bank funds immediately
        let mut deps = mock_earth_deps(HashMap::new(), 10, 0);
        let env = mock_env();
        let admin = deps.api.addr_make("admin");
        let sender = deps.api.addr_make("sender");

        instantiate(
            deps.as_mut(),
            env.clone(),
            message_info(&admin, &[]),
            InstantiateMsg {
                admin: None,
                erth_denom: None,
                anml_denom: None,
                anml_pool_id: Some(1),
                base_price_uanml: Some(Uint128::new(1_000_000)),
                round_duration_seconds: Some(604_800),
                burn_bps: Some(1_000),
                extra_ticket_burn_bps: Some(1_000),
                grand_jackpot_bps: Some(7_000),
                min_jackpot_odds: Some(1_000),
                max_tickets_per_human: Some(50),
                caretaker_option_id: Some(2),
                caretaker_jackpot_bps: Some(8_000),
                allow_insecure_dev_beacon: Some(true),
            },
        )
        .unwrap();

        let err = execute(
            deps.as_mut(),
            env,
            message_info(&sender, &[coin(1_000, "uerth")]),
            ExecuteMsg::SweepCaretaker {},
        )
        .unwrap_err();
        assert_eq!(err, ContractError::UnexpectedPublicFunds {});
    }
}
