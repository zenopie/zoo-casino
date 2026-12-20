use cosmwasm_std::{Api, HashFunction, BLS12_381_G2_GENERATOR};
use sha2::{Digest, Sha256};

use crate::error::ContractError;

/// Official League of Entropy drand Quicknet parameters (unchained, 3-second period, G2 public key).
/// Chain hash: 52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971
pub const QUICKNET_GENESIS_TIME: u64 = 1_692_803_367;
pub const QUICKNET_PERIOD_SECONDS: u64 = 3;
/// Buffer after round close before the target drand beacon is emitted.
pub const DRAW_BEACON_DELAY_SECONDS: u64 = 60;

/// Domain separation tag for drand Quicknet (bls-unchained-g1-rfc9380).
const QUICKNET_DST: &[u8] = b"BLS_SIG_BLS12381G1_XMD:SHA-256_SSWU_RO_NUL_";

/// 96-byte compressed G2 public key for drand Quicknet.
pub const QUICKNET_PUBKEY_HEX: &str = "83cf0f2896adee7eb8b5f01fcad3912212c437e0073e911fb90022d3e760183c8c4b450b6a0a6c3ac6a5776a2d1064510d1fec758c921cc22b0e17e63aaf4bcb5ed66304de9cf809bd274ca73bab4af5a6e9c76a4bc09e76eae8991ef5ece45a";

/// Computes the deterministic future drand Quicknet round emitted at least
/// `DRAW_BEACON_DELAY_SECONDS` after `ends_at`.
pub fn target_drand_round(ends_at: u64) -> u64 {
    let target_time = ends_at.saturating_add(DRAW_BEACON_DELAY_SECONDS);
    if target_time <= QUICKNET_GENESIS_TIME {
        return 1;
    }
    let elapsed = target_time - QUICKNET_GENESIS_TIME;
    elapsed / QUICKNET_PERIOD_SECONDS + 1
}

/// Verifies a drand Quicknet BLS12-381 signature (48-byte compressed G1) using
/// CosmWasm 2.1 native host BLS12-381 instructions, returning `SHA-256(sig)`.
pub fn verify_quicknet_signature(
    api: &dyn Api,
    round: u64,
    signature_hex: &str,
    allow_insecure_dev_beacon: bool,
) -> Result<[u8; 32], ContractError> {
    let sig_bytes = hex::decode(signature_hex).map_err(|_| ContractError::InvalidDrand {
        reason: "signature_hex is not valid hex".to_string(),
    })?;

    if allow_insecure_dev_beacon {
        if sig_bytes.is_empty() {
            return Err(ContractError::InvalidDrand {
                reason: "empty dev beacon signature".to_string(),
            });
        }
        let mut hasher = Sha256::new();
        hasher.update(b"zoo-casino-dev-beacon:");
        hasher.update(round.to_be_bytes());
        hasher.update(&sig_bytes);
        let digest = hasher.finalize();
        let mut out = [0u8; 32];
        out.copy_from_slice(&digest);
        return Ok(out);
    }

    if sig_bytes.len() != 48 {
        return Err(ContractError::InvalidDrand {
            reason: format!("expected 48-byte G1 signature, got {}", sig_bytes.len()),
        });
    }

    let pk_bytes = hex::decode(QUICKNET_PUBKEY_HEX).expect("valid quicknet pubkey hex");

    // drand Quicknet unchained message = SHA-256(round_be_u64)
    let msg_hash = Sha256::digest(round.to_be_bytes());
    let h_g1 = api
        .bls12_381_hash_to_g1(HashFunction::Sha256, &msg_hash, QUICKNET_DST)
        .map_err(|e| ContractError::InvalidDrand {
            reason: format!("hash_to_g1 failed: {e}"),
        })?;

    // Verify e(H(m), pk) == e(sig, G2)
    let valid = api
        .bls12_381_pairing_equality(&h_g1, &pk_bytes, &sig_bytes, &BLS12_381_G2_GENERATOR)
        .map_err(|e| ContractError::InvalidDrand {
            reason: format!("pairing check failed: {e}"),
        })?;

    if !valid {
        return Err(ContractError::InvalidDrand {
            reason: "invalid drand Quicknet BLS signature".to_string(),
        });
    }

    let digest = Sha256::digest(&sig_bytes);
    let mut randomness = [0u8; 32];
    randomness.copy_from_slice(&digest);
    Ok(randomness)
}

/// Derives an unbiased uniform index in `0..bound` from `(seed, label, counter)` using SHA-256.
pub fn derive_uniform_u64(seed: &[u8; 32], label: &[u8], counter: u64, bound: u64) -> u64 {
    assert!(bound > 0);
    let mut attempt: u64 = 0;
    let zone = u64::MAX - (u64::MAX % bound);
    loop {
        let mut hasher = Sha256::new();
        hasher.update(seed);
        hasher.update(label);
        hasher.update(counter.to_be_bytes());
        hasher.update(attempt.to_be_bytes());
        let digest = hasher.finalize();
        let val = u64::from_be_bytes(digest[..8].try_into().unwrap());
        if val < zone {
            return val % bound;
        }
        attempt = attempt.wrapping_add(1);
    }
}
