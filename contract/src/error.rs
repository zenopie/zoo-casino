use cosmwasm_std::StdError;
use thiserror::Error;

#[derive(Error, Debug, PartialEq)]
pub enum ContractError {
    #[error("{0}")]
    Std(#[from] StdError),

    #[error("Unauthorized")]
    Unauthorized {},

    #[error("Invalid configuration: {reason}")]
    InvalidConfig { reason: String },

    #[error("Round {round_id} is not open for ticket purchases")]
    RoundNotOpen { round_id: u64 },

    #[error("Round {round_id} has not ended yet (ends at {ends_at})")]
    RoundNotEnded { round_id: u64, ends_at: u64 },

    #[error("Round {round_id} is already settled")]
    RoundAlreadySettled { round_id: u64 },

    #[error("Handle '{handle}' is not live in x/personhood")]
    HandleNotLive { handle: String },

    #[error("Invalid shielded address on handle '{handle}': {reason}")]
    InvalidShieldedAddress { handle: String, reason: String },

    #[error("Invalid payout ciphertext length: expected 177 bytes, got {got}")]
    InvalidCiphertextLength { got: usize },

    #[error("Invalid 32-byte field element for {field}")]
    InvalidFieldElement { field: String },

    #[error("Payout commitment (pc) was already used by an earlier ticket")]
    DuplicatePayoutCommitment {},

    #[error("Membership nullifier was already used for this ticket tier in round {round_id}")]
    DuplicateMembershipNullifier { round_id: u64 },

    #[error("Invalid ZK membership proof: {reason}")]
    InvalidMembershipProof { reason: String },

    #[error("Must send exactly {expected} {denom} (got {got})")]
    InvalidFunds {
        denom: String,
        expected: u128,
        got: u128,
    },

    #[error("Unexpected token denomination '{denom}'; only '{expected}' is accepted")]
    UnexpectedDenom { denom: String, expected: String },

    #[error("Maximum tickets per human per round ({max}) reached")]
    MaxTicketsReached { max: u32 },

    #[error("Invalid ticket quantity {quantity}: must be in 1..={max}")]
    InvalidQuantity { quantity: u32, max: u32 },

    #[error("Duplicate ticket index {ticket_index} in batch")]
    DuplicateTicketIndex { ticket_index: u32 },

    #[error("Invalid drand randomness: {reason}")]
    InvalidDrand { reason: String },

    #[error("Caretaker option is not configured")]
    NoCaretakerOption {},

    #[error("Public bank funds are not accepted; use shielded ANML via MsgExecuteContractPrivate")]
    UnexpectedPublicFunds {},

    #[error("Legacy entry path is disabled; use PrivateEnterRoundBatch")]
    LegacyEntryDisabled {},
}
