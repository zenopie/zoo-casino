use std::collections::BTreeMap;

use cosmwasm_std::{
    Binary, CosmosMsg, Deps, DepsMut, Env, Order, Response, StdResult, SubMsg, Uint128,
};

use crate::contract::{
    decode_canonical_field_hex, extract_single_denom_amount, normalize_handle,
    stepped_ticket_price, BPS_DENOM, REPLY_BURN_SWAP,
};
use crate::drand::{derive_uniform_u64, target_drand_round, verify_quicknet_signature};
use crate::earth::{
    decode_shielded_address, msg_mint_shielded_note, msg_swap_vault, query_handle,
    query_vault_deposit, EarthCustomMsg, EarthCustomQuery,
};
use crate::error::ContractError;
use crate::msg::{
    DerbyBetView, DerbyLaneView, DerbyRaceResponse, HumanDerbyBetsResponse,
    RecentDerbyRacesResponse,
};
use crate::poseidon2::{compute_payout_pc, fr_from_be_bytes_canonical};
use crate::state::{
    DerbyBet, DerbyRaceState, CONFIG, CURRENT_DERBY_ID, DERBY_BETS, DERBY_RACES,
    HUMAN_DERBY_BETS, STATS, USED_PCS,
};

pub const DERBY_LANE_NAMES: [&str; 6] = ["Lion", "Viper", "Owl", "Stag", "Whale", "Falcon"];
pub const DERBY_BASE_PRICE_UANML: u128 = 250_000; // 0.25 ANML
pub const DERBY_DURATION_SECONDS: u64 = 900; // 15 minutes
pub const DERBY_DEALER_TIP_BPS: u16 = 200; // 2% Dealer Tip

pub fn init_derby_race(
    deps: DepsMut<EarthCustomQuery>,
    env: &Env,
    race_id: u64,
    rollover_uanml: Uint128,
) -> StdResult<DerbyRaceState> {
    let now = env.block.time.seconds();
    let ends_at = now.saturating_add(DERBY_DURATION_SECONDS);
    let race = DerbyRaceState {
        race_id,
        started_at: now,
        ends_at,
        target_drand_round: target_drand_round(ends_at),
        base_price_uanml: Uint128::new(DERBY_BASE_PRICE_UANML),
        total_pool_uanml: rollover_uanml,
        rollover_in_uanml: rollover_uanml,
        lane_pools_uanml: vec![Uint128::zero(); DERBY_LANE_NAMES.len()],
        lane_bet_counts: vec![0; DERBY_LANE_NAMES.len()],
        total_bets: 0,
        unique_humans: 0,
        settled: false,
        winning_lane: None,
        rolled_over: false,
        randomness_hex: None,
    };
    CURRENT_DERBY_ID.save(deps.storage, &race_id)?;
    DERBY_RACES.save(deps.storage, race_id, &race)?;
    Ok(race)
}

#[allow(clippy::too_many_arguments)]
pub fn execute_enter_derby(
    deps: DepsMut<EarthCustomQuery>,
    env: Env,
    raw_handle: String,
    lane: u8,
    quantity: u32,
    payout_rho_hex: String,
    payout_rcm_hex: String,
    payout_ciphertext_hex: String,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    if (lane as usize) >= DERBY_LANE_NAMES.len() {
        return Err(ContractError::InvalidDerbyLane { lane });
    }
    let config = CONFIG.load(deps.storage)?;
    let race_id = CURRENT_DERBY_ID.load(deps.storage)?;
    let mut race = DERBY_RACES.load(deps.storage, race_id)?;
    let mut stats = STATS.load(deps.storage)?;

    let now = env.block.time.seconds();
    if race.settled || now >= race.ends_at {
        return Err(ContractError::RoundNotOpen { round_id: race_id });
    }
    if quantity == 0 || quantity > config.max_tickets_per_human {
        return Err(ContractError::InvalidQuantity {
            quantity,
            max: config.max_tickets_per_human,
        });
    }

    let handle = normalize_handle(&raw_handle);
    let handle_resp = query_handle(deps.as_ref(), &handle)?;
    let entry = match handle_resp.handle {
        Some(e) if handle_resp.found && e.status == "live" && !e.owner.is_empty() => e,
        _ => return Err(ContractError::HandleNotLive { handle }),
    };

    let decoded_addr = decode_shielded_address(&handle, &entry.address)?;
    let owner_pk_bytes = decoded_addr.owner_pk;
    let rho_bytes = decode_canonical_field_hex(&payout_rho_hex, "payout_rho_hex")?;
    let rcm_bytes = decode_canonical_field_hex(&payout_rcm_hex, "payout_rcm_hex")?;
    let payout_ct = hex::decode(payout_ciphertext_hex.trim()).map_err(|_| {
        ContractError::InvalidFieldElement {
            field: "payout_ciphertext_hex".to_string(),
        }
    })?;
    if payout_ct.len() != 177 {
        return Err(ContractError::InvalidCiphertextLength {
            got: payout_ct.len(),
        });
    }
    let payout_pc = compute_payout_pc(&owner_pk_bytes, &rho_bytes, &rcm_bytes).ok_or_else(|| {
        ContractError::InvalidFieldElement {
            field: "payout_pc".to_string(),
        }
    })?;
    if USED_PCS.has(deps.storage, &payout_pc) {
        return Err(ContractError::DuplicatePayoutCommitment {});
    }

    let mut held_ids = HUMAN_DERBY_BETS
        .may_load(deps.storage, (race_id, &entry.owner))?
        .unwrap_or_default();
    let held_count = held_ids.len() as u32;
    if held_count + quantity > config.max_tickets_per_human {
        return Err(ContractError::MaxTicketsReached {
            max: config.max_tickets_per_human,
        });
    }

    let mut total_expected = Uint128::zero();
    let mut total_burn = Uint128::zero();
    let mut plan: Vec<(u32, Uint128, Uint128)> = Vec::with_capacity(quantity as usize);
    for offset in 0..quantity {
        let idx = held_count + 1 + offset;
        let (_, price) =
            stepped_ticket_price(race.base_price_uanml, idx, config.max_tickets_per_human)?;
        let bps = if idx == 1 {
            config.burn_bps
        } else {
            config.extra_ticket_burn_bps
        };
        let burn = price.multiply_ratio(bps as u128, BPS_DENOM);
        total_expected += price;
        total_burn += burn;
        plan.push((idx, price, price.saturating_sub(burn)));
    }

    let vault_funds = query_vault_deposit(deps.as_ref())?;
    let incoming_anml = extract_single_denom_amount(&vault_funds, &config.anml_denom)?;
    if incoming_anml != total_expected {
        return Err(ContractError::InvalidFunds {
            denom: config.anml_denom,
            expected: total_expected.u128(),
            got: incoming_anml.u128(),
        });
    }

    let total_net = total_expected.saturating_sub(total_burn);
    for (idx, price, net_stake) in plan {
        let bet_id = race.total_bets;
        DERBY_BETS.save(
            deps.storage,
            (race_id, bet_id),
            &DerbyBet {
                bet_id,
                race_id,
                handle: handle.clone(),
                owner_nullifier: entry.owner.clone(),
                bet_index: idx,
                lane,
                paid_uanml: price,
                net_stake_uanml: net_stake,
                entered_at: now,
                payout_pc: payout_pc.to_vec(),
                payout_ciphertext: payout_ct.clone(),
            },
        )?;
        held_ids.push(bet_id);
        race.total_bets += 1;
        race.lane_bet_counts[lane as usize] += 1;
    }

    if held_count == 0 {
        race.unique_humans += 1;
    }
    race.total_pool_uanml += total_net;
    race.lane_pools_uanml[lane as usize] += total_net;
    DERBY_RACES.save(deps.storage, race_id, &race)?;
    HUMAN_DERBY_BETS.save(deps.storage, (race_id, &entry.owner), &held_ids)?;
    USED_PCS.save(deps.storage, &payout_pc, &true)?;

    stats.total_anml_burned_for_erth_uanml += total_burn;
    STATS.save(deps.storage, &stats)?;

    let mut resp = Response::new()
        .add_attribute("action", "enter_derby")
        .add_attribute("race_id", race_id.to_string())
        .add_attribute("lane", lane.to_string())
        .add_attribute("quantity", quantity.to_string())
        .add_attribute("paid_uanml", total_expected.to_string());

    if !total_burn.is_zero() {
        resp = resp.add_submessage(SubMsg::reply_on_success(
            msg_swap_vault(
                config.anml_denom,
                total_burn.u128(),
                config.erth_denom,
                1,
                true,
            ),
            REPLY_BURN_SWAP,
        ));
    }
    Ok(resp)
}

pub fn execute_settle_derby(
    mut deps: DepsMut<EarthCustomQuery>,
    env: Env,
    drand_round: u64,
    signature_hex: String,
    dealer_payout_pc: Option<Binary>,
    dealer_payout_ciphertext: Option<Binary>,
) -> Result<Response<EarthCustomMsg>, ContractError> {
    let config = CONFIG.load(deps.storage)?;
    let race_id = CURRENT_DERBY_ID.load(deps.storage)?;
    let mut race = DERBY_RACES.load(deps.storage, race_id)?;
    let mut stats = STATS.load(deps.storage)?;

    if race.settled {
        return Err(ContractError::RoundAlreadySettled { round_id: race_id });
    }
    let now = env.block.time.seconds();
    if now < race.ends_at {
        return Err(ContractError::RoundNotEnded {
            round_id: race_id,
            ends_at: race.ends_at,
        });
    }
    if drand_round != race.target_drand_round {
        return Err(ContractError::InvalidDrand {
            reason: format!(
                "expected drand round {}, got {}",
                race.target_drand_round, drand_round
            ),
        });
    }

    let seed = verify_quicknet_signature(
        deps.api,
        drand_round,
        &signature_hex,
        config.allow_insecure_dev_beacon,
    )?;
    let winning_lane =
        derive_uniform_u64(&seed, b"zoo-derby-winner", race_id, DERBY_LANE_NAMES.len() as u64)
            as u8;

    let mut payout_msgs: Vec<CosmosMsg<EarthCustomMsg>> = Vec::new();
    let mut distributable = race.total_pool_uanml;
    let mut total_paid = Uint128::zero();

    // Optional 2% Dealer Tip paid in shielded ANML when a Dealer provides a valid pc + ciphertext.
    if let (Some(d_pc), Some(d_ct)) = (dealer_payout_pc, dealer_payout_ciphertext) {
        if d_pc.len() == 32
            && fr_from_be_bytes_canonical(d_pc.as_slice()).is_some()
            && d_ct.len() == 177
            && !distributable.is_zero()
        {
            let tip = distributable.multiply_ratio(DERBY_DEALER_TIP_BPS as u128, BPS_DENOM);
            if !tip.is_zero() {
                distributable = distributable.saturating_sub(tip);
                total_paid += tip;
                payout_msgs.push(msg_mint_shielded_note(
                    config.anml_denom.clone(),
                    tip.u128(),
                    d_pc.to_vec(),
                    d_ct.to_vec(),
                ));
            }
        }
    }

    let winning_lane_stake = race.lane_pools_uanml[winning_lane as usize];
    let rollover_next: Uint128;
    let mut rolled_over = false;

    if winning_lane_stake.is_zero() || distributable.is_zero() {
        rollover_next = distributable;
        rolled_over = !distributable.is_zero();
    } else {
        let mut payouts_by_pc: BTreeMap<Vec<u8>, (Uint128, Vec<u8>)> = BTreeMap::new();
        let mut allocated = Uint128::zero();
        for bet_id in 0..race.total_bets {
            let bet = DERBY_BETS.load(deps.storage, (race_id, bet_id))?;
            if bet.lane != winning_lane || bet.net_stake_uanml.is_zero() {
                continue;
            }
            let share = distributable.multiply_ratio(bet.net_stake_uanml, winning_lane_stake);
            if !share.is_zero() {
                allocated += share;
                payouts_by_pc
                    .entry(bet.payout_pc)
                    .and_modify(|(amt, _)| *amt += share)
                    .or_insert((share, bet.payout_ciphertext));
            }
        }
        // Any tiny integer rounding dust rolls cleanly into the next race.
        rollover_next = distributable.saturating_sub(allocated);
        for (pc, (amt, ct)) in payouts_by_pc {
            total_paid += amt;
            payout_msgs.push(msg_mint_shielded_note(
                config.anml_denom.clone(),
                amt.u128(),
                pc,
                ct,
            ));
        }
    }

    race.settled = true;
    race.winning_lane = Some(winning_lane);
    race.rolled_over = rolled_over;
    race.randomness_hex = Some(hex::encode(seed));
    DERBY_RACES.save(deps.storage, race_id, &race)?;

    let next_id = race_id + 1;
    init_derby_race(deps.branch(), &env, next_id, rollover_next)?;

    stats.total_prizes_paid_uanml += total_paid;
    STATS.save(deps.storage, &stats)?;

    Ok(Response::new()
        .add_messages(payout_msgs)
        .add_attribute("action", "settle_derby")
        .add_attribute("settled_race_id", race_id.to_string())
        .add_attribute("winning_lane", winning_lane.to_string())
        .add_attribute("rolled_over", rolled_over.to_string())
        .add_attribute("total_paid_uanml", total_paid.to_string()))
}

pub fn derby_to_response(r: DerbyRaceState) -> DerbyRaceResponse {
    let lanes = DERBY_LANE_NAMES
        .iter()
        .enumerate()
        .map(|(i, name)| DerbyLaneView {
            lane: i as u8,
            name: (*name).to_string(),
            pool_uanml: r.lane_pools_uanml.get(i).copied().unwrap_or_default(),
            bet_count: r.lane_bet_counts.get(i).copied().unwrap_or(0),
        })
        .collect();
    DerbyRaceResponse {
        race_id: r.race_id,
        started_at: r.started_at,
        ends_at: r.ends_at,
        target_drand_round: r.target_drand_round,
        base_price_uanml: r.base_price_uanml,
        total_pool_uanml: r.total_pool_uanml,
        rollover_in_uanml: r.rollover_in_uanml,
        dealer_tip_bps: DERBY_DEALER_TIP_BPS,
        total_bets: r.total_bets,
        unique_humans: r.unique_humans,
        lanes,
        settled: r.settled,
        winning_lane: r.winning_lane,
        rolled_over: r.rolled_over,
        randomness_hex: r.randomness_hex,
    }
}

pub fn query_current_derby(deps: Deps<EarthCustomQuery>) -> StdResult<DerbyRaceResponse> {
    let id = CURRENT_DERBY_ID.load(deps.storage)?;
    Ok(derby_to_response(DERBY_RACES.load(deps.storage, id)?))
}

pub fn query_recent_derby_races(
    deps: Deps<EarthCustomQuery>,
    limit: u32,
) -> StdResult<RecentDerbyRacesResponse> {
    let lim = limit.clamp(1, 20) as usize;
    let races = DERBY_RACES
        .range(deps.storage, None, None, Order::Descending)
        .filter_map(|item| item.ok().map(|(_, r)| r))
        .filter(|r| r.settled)
        .take(lim)
        .map(derby_to_response)
        .collect();
    Ok(RecentDerbyRacesResponse { races })
}

pub fn query_human_derby_bets(
    deps: Deps<EarthCustomQuery>,
    raw_handle: &str,
    race_id: Option<u64>,
) -> StdResult<HumanDerbyBetsResponse> {
    let rid = match race_id {
        Some(id) => id,
        None => CURRENT_DERBY_ID.load(deps.storage)?,
    };
    let handle = normalize_handle(raw_handle);
    let mut bets = Vec::new();
    if let Ok(resp) = query_handle(deps, &handle) {
        if let Some(entry) = resp.handle {
            if resp.found && !entry.owner.is_empty() {
                let ids = HUMAN_DERBY_BETS
                    .may_load(deps.storage, (rid, &entry.owner))?
                    .unwrap_or_default();
                for bid in ids {
                    if let Ok(b) = DERBY_BETS.load(deps.storage, (rid, bid)) {
                        bets.push(DerbyBetView {
                            bet_id: b.bet_id,
                            bet_index: b.bet_index,
                            lane: b.lane,
                            paid_uanml: b.paid_uanml,
                            net_stake_uanml: b.net_stake_uanml,
                            entered_at: b.entered_at,
                        });
                    }
                }
            }
        }
    }
    Ok(HumanDerbyBetsResponse {
        race_id: rid,
        handle,
        bets,
    })
}
