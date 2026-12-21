use cosmwasm_schema::cw_serde;
use cosmwasm_std::{
    Binary, Coin, CosmosMsg, CustomMsg, CustomQuery, Deps, QueryRequest, StdError, StdResult,
};
use prost::Message;

use crate::error::ContractError;
use crate::poseidon2::fr_from_be_bytes_canonical;

// -----------------------------------------------------------------------------
// Earth Network Custom CosmWasm Queries & Messages (v1.8.0)
// Matches earth-network-chain/app/wasm_membership.go and app/wasm_vault.go
// -----------------------------------------------------------------------------

#[cw_serde]
pub enum EarthCustomQuery {
    VerifyMembership {
        app_scope: Binary,
        signal: Binary,
        root: Binary,
        nullifier: Binary,
        proof: Binary,
        #[serde(default)]
        max_activation: u64,
        #[serde(default)]
        max_predecessor: u64,
    },
    VaultDeposit {},
    VaultBalance {
        #[serde(skip_serializing_if = "Option::is_none")]
        contract: Option<String>,
        denom: String,
    },
    VaultBalances {
        #[serde(skip_serializing_if = "Option::is_none")]
        contract: Option<String>,
    },
    PrivateCaller {},
}

impl CustomQuery for EarthCustomQuery {}

#[cw_serde]
pub enum EarthCustomMsg {
    MintShieldedNote {
        denom: String,
        amount: String,
        pc: Binary,
        ciphertext: Binary,
    },
    TransferVault {
        to_contract: String,
        denom: String,
        amount: String,
        #[serde(skip_serializing_if = "Option::is_none")]
        execute_msg: Option<Binary>,
    },
    BurnVault {
        denom: String,
        amount: String,
    },
    SwapVault {
        denom_in: String,
        amount_in: String,
        denom_out: String,
        min_amount_out: String,
        #[serde(default)]
        burn_output: bool,
    },
    DepositToVault {
        denom: String,
        amount: String,
    },
}

impl CustomMsg for EarthCustomMsg {}

#[cw_serde]
pub struct VerifyAppMembershipResponse {
    pub valid: bool,
    pub scope_hex: String,
    pub nullifier_hex: String,
}

#[cw_serde]
pub struct VaultDepositResponse {
    pub coins: Vec<Coin>,
}

#[cw_serde]
pub struct VaultBalanceResponse {
    pub amount: Coin,
}

#[cw_serde]
pub struct SwapVaultReplyData {
    pub denom: String,
    pub amount: String,
    pub burned: bool,
}

#[allow(clippy::too_many_arguments)]
pub fn verify_app_membership(
    deps: Deps<EarthCustomQuery>,
    app_scope: Vec<u8>,
    signal: Vec<u8>,
    root: Binary,
    nullifier: Binary,
    proof: Binary,
    max_activation: u64,
    max_predecessor: u64,
) -> StdResult<VerifyAppMembershipResponse> {
    let req: QueryRequest<EarthCustomQuery> =
        QueryRequest::Custom(EarthCustomQuery::VerifyMembership {
            app_scope: Binary::from(app_scope),
            signal: Binary::from(signal),
            root,
            nullifier,
            proof,
            max_activation,
            max_predecessor,
        });
    deps.querier.query(&req)
}

pub fn query_vault_deposit(deps: Deps<EarthCustomQuery>) -> StdResult<Vec<Coin>> {
    let req: QueryRequest<EarthCustomQuery> = QueryRequest::Custom(EarthCustomQuery::VaultDeposit {});
    let resp: VaultDepositResponse = deps.querier.query(&req)?;
    Ok(resp.coins)
}

pub fn query_vault_balance(deps: Deps<EarthCustomQuery>, denom: &str) -> StdResult<Coin> {
    let req: QueryRequest<EarthCustomQuery> = QueryRequest::Custom(EarthCustomQuery::VaultBalance {
        contract: None,
        denom: denom.to_string(),
    });
    let resp: VaultBalanceResponse = deps.querier.query(&req)?;
    Ok(resp.amount)
}

pub fn msg_mint_shielded_note(
    denom: String,
    amount: u128,
    pc: Vec<u8>,
    ciphertext: Vec<u8>,
) -> CosmosMsg<EarthCustomMsg> {
    CosmosMsg::Custom(EarthCustomMsg::MintShieldedNote {
        denom,
        amount: amount.to_string(),
        pc: Binary::from(pc),
        ciphertext: Binary::from(ciphertext),
    })
}

pub fn msg_swap_vault(
    denom_in: String,
    amount_in: u128,
    denom_out: String,
    min_amount_out: u128,
    burn_output: bool,
) -> CosmosMsg<EarthCustomMsg> {
    CosmosMsg::Custom(EarthCustomMsg::SwapVault {
        denom_in,
        amount_in: amount_in.to_string(),
        denom_out,
        min_amount_out: min_amount_out.to_string(),
        burn_output,
    })
}

pub fn msg_deposit_to_vault(denom: String, amount: u128) -> CosmosMsg<EarthCustomMsg> {
    CosmosMsg::Custom(EarthCustomMsg::DepositToVault {
        denom,
        amount: amount.to_string(),
    })
}

// -----------------------------------------------------------------------------
// Earth Network protobuf query & message types (matching earth-network-chain)
// -----------------------------------------------------------------------------

#[derive(Clone, PartialEq, Message)]
pub struct ProtoCoin {
    #[prost(string, tag = "1")]
    pub denom: String,
    #[prost(string, tag = "2")]
    pub amount: String,
}

// --- x/personhood ---

#[derive(Clone, PartialEq, Message)]
pub struct QueryHandleRequest {
    #[prost(string, tag = "1")]
    pub handle: String,
}

#[derive(Clone, PartialEq, Message)]
pub struct HandleEntry {
    #[prost(string, tag = "1")]
    pub handle: String,
    #[prost(string, tag = "2")]
    pub address: String,
    #[prost(string, tag = "3")]
    pub status: String,
    #[prost(int64, tag = "4")]
    pub expires_at: i64,
    #[prost(int64, tag = "5")]
    pub renewal_until: i64,
    #[prost(string, tag = "6")]
    pub owner: String,
}

#[derive(Clone, PartialEq, Message)]
pub struct QueryHandleResponse {
    #[prost(bool, tag = "1")]
    pub found: bool,
    #[prost(message, optional, tag = "2")]
    pub handle: Option<HandleEntry>,
}

#[derive(Clone, PartialEq, Message)]
pub struct QueryRegistrationCountRequest {}

#[derive(Clone, PartialEq, Message)]
pub struct QueryRegistrationCountResponse {
    #[prost(uint64, tag = "1")]
    pub count: u64,
}

// --- x/dex ---

#[derive(Clone, PartialEq, Message)]
pub struct QueryGetPoolRequest {
    #[prost(uint64, tag = "1")]
    pub pool_id: u64,
}

#[derive(Clone, PartialEq, Message)]
pub struct PoolView {
    #[prost(uint64, tag = "1")]
    pub pool_id: u64,
    #[prost(message, optional, tag = "2")]
    pub reserve_erth: Option<ProtoCoin>,
    #[prost(message, optional, tag = "3")]
    pub reserve_token: Option<ProtoCoin>,
    #[prost(string, tag = "4")]
    pub volume_erth: String,
    #[prost(uint64, tag = "5")]
    pub last_traded_day: u64,
}

#[derive(Clone, PartialEq, Message)]
pub struct QueryGetPoolResponse {
    #[prost(message, optional, tag = "1")]
    pub pool: Option<PoolView>,
}

// --- x/allocation ---

pub const STREAM_ID_CARETAKER: i32 = 1;

#[derive(Clone, PartialEq, Message)]
pub struct QueryOptionRequest {
    #[prost(int32, tag = "1")]
    pub stream: i32,
    #[prost(uint64, tag = "2")]
    pub id: u64,
}

#[derive(Clone, PartialEq, Message)]
pub struct AllocationOption {
    #[prost(uint64, tag = "1")]
    pub id: u64,
    #[prost(string, tag = "2")]
    pub description: String,
    #[prost(int32, tag = "3")]
    pub kind: i32,
    #[prost(string, tag = "4")]
    pub recipient: String,
    #[prost(string, tag = "5")]
    pub amount_allocated: String,
    #[prost(string, tag = "6")]
    pub last_reward_index: String,
    #[prost(string, tag = "7")]
    pub accumulated: String,
    #[prost(string, tag = "8")]
    pub handler: String,
    #[prost(string, tag = "9")]
    pub claimer: String,
    #[prost(int32, tag = "10")]
    pub stream: i32,
    #[prost(bool, tag = "11")]
    pub removed: bool,
}

#[derive(Clone, PartialEq, Message)]
pub struct QueryOptionResponse {
    #[prost(message, optional, tag = "1")]
    pub option: Option<AllocationOption>,
}

#[derive(Clone, PartialEq, Message)]
pub struct QueryOptionsRequest {
    #[prost(int32, tag = "1")]
    pub stream: i32,
}

#[derive(Clone, PartialEq, Message)]
pub struct QueryOptionsResponse {
    #[prost(message, repeated, tag = "1")]
    pub options: Vec<AllocationOption>,
    #[prost(string, tag = "2")]
    pub reward_index: String,
    #[prost(string, tag = "3")]
    pub total_weight: String,
    #[prost(uint64, tag = "4")]
    pub epoch: u64,
}

#[derive(Clone, PartialEq, Message)]
pub struct MsgClaimAllocation {
    #[prost(string, tag = "1")]
    pub creator: String,
    #[prost(int32, tag = "2")]
    pub stream: i32,
    #[prost(uint64, tag = "3")]
    pub option_id: u64,
}

// -----------------------------------------------------------------------------
// Query & message helpers
// -----------------------------------------------------------------------------

pub fn query_handle<Q: CustomQuery>(deps: Deps<Q>, handle: &str) -> StdResult<QueryHandleResponse> {
    let req = QueryHandleRequest {
        handle: handle.to_string(),
    };
    let raw: Binary = deps.querier.query_grpc(
        "/earth.personhood.v1.Query/Handle".to_string(),
        Binary::from(req.encode_to_vec()),
    )?;
    QueryHandleResponse::decode(raw.as_slice())
        .map_err(|e| StdError::generic_err(format!("decode QueryHandleResponse: {e}")))
}

pub fn query_registration_count<Q: CustomQuery>(deps: Deps<Q>) -> StdResult<u64> {
    let req = QueryRegistrationCountRequest {};
    let raw: Binary = deps.querier.query_grpc(
        "/earth.personhood.v1.Query/RegistrationCount".to_string(),
        Binary::from(req.encode_to_vec()),
    )?;
    let resp = QueryRegistrationCountResponse::decode(raw.as_slice())
        .map_err(|e| StdError::generic_err(format!("decode QueryRegistrationCountResponse: {e}")))?;
    Ok(resp.count)
}

pub fn query_pool<Q: CustomQuery>(deps: Deps<Q>, pool_id: u64) -> StdResult<Option<PoolView>> {
    let req = QueryGetPoolRequest { pool_id };
    let raw: Binary = deps.querier.query_grpc(
        "/earth.dex.v1.Query/GetPool".to_string(),
        Binary::from(req.encode_to_vec()),
    )?;
    let resp = QueryGetPoolResponse::decode(raw.as_slice())
        .map_err(|e| StdError::generic_err(format!("decode QueryGetPoolResponse: {e}")))?;
    Ok(resp.pool)
}

pub fn query_caretaker_option<Q: CustomQuery>(
    deps: Deps<Q>,
    option_id: u64,
) -> StdResult<Option<AllocationOption>> {
    let req = QueryOptionRequest {
        stream: STREAM_ID_CARETAKER,
        id: option_id,
    };
    let raw: Binary = deps.querier.query_grpc(
        "/earth.allocation.v1.Query/Option".to_string(),
        Binary::from(req.encode_to_vec()),
    )?;
    let resp = QueryOptionResponse::decode(raw.as_slice())
        .map_err(|e| StdError::generic_err(format!("decode QueryOptionResponse: {e}")))?;
    Ok(resp.option)
}

pub fn query_caretaker_options<Q: CustomQuery>(deps: Deps<Q>) -> StdResult<QueryOptionsResponse> {
    let req = QueryOptionsRequest {
        stream: STREAM_ID_CARETAKER,
    };
    let raw: Binary = deps.querier.query_grpc(
        "/earth.allocation.v1.Query/Options".to_string(),
        Binary::from(req.encode_to_vec()),
    )?;
    QueryOptionsResponse::decode(raw.as_slice())
        .map_err(|e| StdError::generic_err(format!("decode QueryOptionsResponse: {e}")))
}

pub fn msg_claim_caretaker(creator: &str, option_id: u64) -> CosmosMsg<EarthCustomMsg> {
    let msg = MsgClaimAllocation {
        creator: creator.to_string(),
        stream: STREAM_ID_CARETAKER,
        option_id,
    };
    CosmosMsg::Any(cosmwasm_std::AnyMsg {
        type_url: "/earth.allocation.v1.MsgClaimAllocation".to_string(),
        value: Binary::from(msg.encode_to_vec()),
    })
}

// -----------------------------------------------------------------------------
// Earth Shielded Address (erthz1...) BIP-350 bech32m decoder
// Matches earth-network-chain/zk/privacy/address.go bit-for-bit.
// -----------------------------------------------------------------------------

const BECH32_CHARSET: &[u8] = b"qpzry9x8gf2tvdw0s3jn54khce6mua7l";
const BECH32M_CONST: u32 = 0x2bc830a3;

pub struct DecodedShieldedAddress {
    pub owner_pk: [u8; 32],
    pub ek_pub: [u8; 32],
}

fn bech32_polymod(values: &[u8]) -> u32 {
    const GEN: [u32; 5] = [0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3];
    let mut chk: u32 = 1;
    for &v in values {
        let top = chk >> 25;
        chk = ((chk & 0x1ffffff) << 5) ^ (v as u32);
        for (i, g) in GEN.iter().enumerate() {
            if (top >> i) & 1 == 1 {
                chk ^= g;
            }
        }
    }
    chk
}

fn bech32_hrp_expand(hrp: &str) -> Vec<u8> {
    let mut out = Vec::with_capacity(hrp.len() * 2 + 1);
    for b in hrp.bytes() {
        out.push(b >> 5);
    }
    out.push(0);
    for b in hrp.bytes() {
        out.push(b & 31);
    }
    out
}

fn convert_5_to_8(data: &[u8]) -> Result<Vec<u8>, String> {
    let mut acc: u32 = 0;
    let mut bits: u32 = 0;
    let mut out = Vec::with_capacity(data.len() * 5 / 8);
    for &b in data {
        if (b >> 5) != 0 {
            return Err("invalid 5-bit value".to_string());
        }
        acc = (acc << 5) | (b as u32);
        bits += 5;
        while bits >= 8 {
            bits -= 8;
            out.push(((acc >> bits) & 0xff) as u8);
        }
    }
    if bits >= 5 || ((acc << (8 - bits)) & 0xff) != 0 {
        return Err("invalid bech32m padding".to_string());
    }
    Ok(out)
}

pub fn decode_shielded_address(
    handle: &str,
    addr: &str,
) -> Result<DecodedShieldedAddress, ContractError> {
    let err = |reason: &str| ContractError::InvalidShieldedAddress {
        handle: handle.to_string(),
        reason: reason.to_string(),
    };

    if addr.to_lowercase() != addr && addr.to_uppercase() != addr {
        return Err(err("mixed case"));
    }
    let lower = addr.to_lowercase();
    let pos = lower.rfind('1').ok_or_else(|| err("missing separator"))?;
    if pos < 1 || pos + 7 > lower.len() {
        return Err(err("malformed separator or checksum"));
    }
    let hrp = &lower[..pos];
    if hrp != "erthz" {
        return Err(err("expected hrp 'erthz'"));
    }

    let mut data = Vec::with_capacity(lower.len() - pos - 1);
    for b in lower[pos + 1..].bytes() {
        let idx = BECH32_CHARSET
            .iter()
            .position(|&c| c == b)
            .ok_or_else(|| err("invalid bech32m character"))?;
        data.push(idx as u8);
    }

    let mut check_input = bech32_hrp_expand(hrp);
    check_input.extend_from_slice(&data);
    if bech32_polymod(&check_input) != BECH32M_CONST {
        return Err(err("bad checksum"));
    }

    let payload = convert_5_to_8(&data[..data.len() - 6]).map_err(|e| err(&e))?;
    if payload.len() != 65 {
        return Err(err("expected 65 payload bytes"));
    }
    if payload[0] != 0x01 {
        return Err(err("unknown address version"));
    }

    let mut owner_pk = [0u8; 32];
    owner_pk.copy_from_slice(&payload[1..33]);
    if fr_from_be_bytes_canonical(&owner_pk).is_none() {
        return Err(err("non-canonical owner_pk field element"));
    }

    let mut ek_pub = [0u8; 32];
    ek_pub.copy_from_slice(&payload[33..65]);

    Ok(DecodedShieldedAddress { owner_pk, ek_pub })
}
