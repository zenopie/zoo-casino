// Unified `window.earth` wallet adapter for zoo.casino.
// Works identically in Earth Wallet iOS (in-wallet WKWebView browser) and
// Earth Wallet Chrome Extension on desktop.

import {
  bytesToBase64,
  concatBytes,
  decodeAnyViewingKey,
  decodeShieldedAddress,
  makeBlindPayoutWithPC,
  u32ToBytesBE,
  u64ToBytesBE,
} from "../crypto/earthCrypto";
import { ZOO_CONFIG, formatAnml, toBigIntSafe } from "../chain/lcd";
import type { EscalatorTier } from "../data/badges";

export interface EarthAccountPayload {
  chainId?: string;
  scope?: string;
  handle?: string;
  registered?: boolean;
  isRegistered?: boolean;
  address?: string;
  shieldedAddress?: string;
  shieldedErthUerth?: string;
  shieldedAnmlUanml?: string;
  balances?: {
    shielded?: Record<string, string>;
    public?: Record<string, string>;
  };
  shieldedBalances?: Record<string, string>;
  fvk?: string;
  ivk?: string;
  fullViewingKey?: string;
  incomingViewingKey?: string;
}

interface EarthViewingKeyPayload {
  fvk?: string;
  ivk?: string;
  fullViewingKey?: string;
  incomingViewingKey?: string;
  shieldedAddress?: string;
}

export interface EarthMembershipProofRequest {
  appScopeB64: string;
  signalB64: string;
  maxActivation?: number;
  maxPredecessor?: number;
}

export interface EarthProvider {
  isEarthWallet: true;
  isInWalletBrowser?: boolean;
  version?: string;
  chainId?: string;
  connect: (options?: { scope?: "fvk" | "ivk" | "identity" }) => Promise<EarthAccountPayload>;
  disconnect: () => Promise<unknown>;
  getAccount: () => Promise<EarthAccountPayload | null>;
  getViewingKeys?: () => Promise<EarthViewingKeyPayload>;
  getBalances?: () => Promise<EarthAccountPayload>;
  sync?: () => Promise<EarthAccountPayload>;
  executeContractPrivate: (params: {
    contract: string;
    title?: string;
    msg: Record<string, unknown> | string;
    denom?: string;
    amount?: string | number;
    wasmGasLimit?: number;
    membershipProofs?: EarthMembershipProofRequest[];
  }) => Promise<{
    txHash: string;
    shieldedErthUerth?: string;
    shieldedAnmlUanml?: string;
  }>;
  voteCaretaker?: (params?: { optionId?: number }) => Promise<unknown>;
  setCaretaker?: (params: { percentages: Array<{ optionId: number; percent: number }> }) => Promise<unknown>;
  on?: (event: string, fn: (payload: unknown) => void) => void;
  off?: (event: string, fn: (payload: unknown) => void) => void;
}

declare global {
  interface Window {
    earth?: EarthProvider;
  }
}

export interface ConnectedWallet {
  handle: string;
  registered: boolean;
  address: string;
  shieldedAddress: string;
  shieldedErthUerth: bigint;
  shieldedAnmlUanml: bigint;
  fvk?: string;
  ivk?: string;
  isInWalletBrowser: boolean;
}

export function getEarthProvider(): EarthProvider | null {
  const p = window.earth;
  return p && p.isEarthWallet ? p : null;
}

function normalizeAccount(
  raw: EarthAccountPayload,
  viewingKeys?: EarthViewingKeyPayload | null,
): ConnectedWallet {
  const shieldedMap = raw.balances?.shielded ?? raw.shieldedBalances;
  const erthRaw = raw.shieldedErthUerth ?? shieldedMap?.uerth ?? "0";
  const anmlRaw = raw.shieldedAnmlUanml ?? shieldedMap?.uanml ?? "0";
  const fvk = raw.fvk ?? raw.fullViewingKey ?? viewingKeys?.fvk ?? viewingKeys?.fullViewingKey;
  const ivk = raw.ivk ?? raw.incomingViewingKey ?? viewingKeys?.ivk ?? viewingKeys?.incomingViewingKey;
  const decodedVk = decodeAnyViewingKey(fvk, ivk);

  return {
    handle: raw.handle ?? "",
    registered: Boolean(raw.registered ?? raw.isRegistered),
    address: raw.address ?? "",
    shieldedAddress: raw.shieldedAddress || viewingKeys?.shieldedAddress || decodedVk?.shieldedAddress || "",
    shieldedErthUerth: toBigIntSafe(erthRaw),
    shieldedAnmlUanml: toBigIntSafe(anmlRaw),
    fvk,
    ivk,
    isInWalletBrowser: Boolean(getEarthProvider()?.isInWalletBrowser),
  };
}

export async function connectEarthWallet(): Promise<ConnectedWallet> {
  const provider = getEarthProvider();
  if (!provider) {
    throw new Error("Open zoo.casino inside Earth Wallet or install the Earth Wallet browser extension.");
  }
  const acc = await provider.connect({ scope: "ivk" });
  let vk: EarthViewingKeyPayload | null = null;
  if (!acc.fvk && !acc.fullViewingKey && !acc.ivk && !acc.incomingViewingKey && provider.getViewingKeys) {
    try {
      vk = await provider.getViewingKeys();
    } catch {
      // optional on extension if user granted identity-only
    }
  }
  return normalizeAccount(acc, vk);
}

export async function restoreEarthSession(): Promise<ConnectedWallet | null> {
  const provider = getEarthProvider();
  if (!provider) return null;
  try {
    const acc = await provider.getAccount();
    if (!acc || (!acc.address && !acc.shieldedAddress)) return null;
    let vk: EarthViewingKeyPayload | null = null;
    if (!acc.fvk && !acc.fullViewingKey && !acc.ivk && !acc.incomingViewingKey && provider.getViewingKeys) {
      try {
        vk = await provider.getViewingKeys();
      } catch {
        // ignore
      }
    }
    return normalizeAccount(acc, vk);
  } catch {
    return null;
  }
}

export async function syncEarthWallet(): Promise<ConnectedWallet | null> {
  const provider = getEarthProvider();
  if (!provider) return null;
  const acc = provider.sync
    ? await provider.sync()
    : provider.getBalances
      ? await provider.getBalances()
      : await provider.getAccount();
  if (!acc) return null;
  let vk: EarthViewingKeyPayload | null = null;
  if (!acc.fvk && !acc.fullViewingKey && !acc.ivk && !acc.incomingViewingKey && provider.getViewingKeys) {
    try {
      vk = await provider.getViewingKeys();
    } catch {
      // ignore
    }
  }
  return normalizeAccount(acc, vk);
}

export async function disconnectEarthWallet(): Promise<void> {
  const provider = getEarthProvider();
  if (provider) {
    try {
      await provider.disconnect();
    } catch {
      // ignore
    }
  }
}

/**
 * Executes 100% anonymous `PrivateEnterRoundBatch` directly via Earth Wallet using
 * ONE single UltraHonk membership proof for `1..=50` consecutive tickets under a
 * round-scoped anonymous pseudonym (`zoo:round:<round_id>`) and a blind v2 payout note.
 */
export async function executePrivateEnterRound(params: {
  wallet: ConnectedWallet;
  roundId: number;
  roundStartedAt: number;
  tiers: EscalatorTier[];
  totalAmountUanml: bigint;
}): Promise<{ txHash: string; shieldedErthUerth?: bigint; shieldedAnmlUanml?: bigint }> {
  const provider = getEarthProvider();
  if (!provider) throw new Error("Earth Wallet is not available.");
  if (params.tiers.length === 0) throw new Error("Select at least one ticket.");

  const vk = decodeAnyViewingKey(params.wallet.fvk, params.wallet.ivk);
  const recipient = vk
    ? { ownerPk: vk.ownerPk, ekPub: vk.ekPub }
    : params.wallet.shieldedAddress
      ? decodeShieldedAddress(params.wallet.shieldedAddress)
      : null;

  if (!recipient) {
    throw new Error("Missing shielded address. Reconnect Earth Wallet and try again.");
  }

  const payout = makeBlindPayoutWithPC(
    recipient.ownerPk,
    recipient.ekPub,
    `Zoo Casino R${params.roundId}`,
  );
  const maxPredecessor = params.roundStartedAt >= 86_400 ? params.roundStartedAt - 86_400 : undefined;
  const qty = params.tiers.length;
  const firstTier = params.tiers[0];
  const startTicketIndex = firstTier.ticketIndex;

  // Single round-scoped pseudonym proof (`zoo:round:<round_id>`) covers 1..=50 tickets.
  const appScope = new TextEncoder().encode(`zoo:round:${params.roundId}`);
  const signal = concatBytes(
    u64ToBytesBE(params.roundId),
    u32ToBytesBE(startTicketIndex),
    u32ToBytesBE(qty),
    payout.pcBytes,
    payout.ciphertextBytes,
  );

  const proofReq: EarthMembershipProofRequest = {
    appScopeB64: bytesToBase64(appScope),
    signalB64: bytesToBase64(signal),
    ...(maxPredecessor !== undefined ? { maxPredecessor } : {}),
  };
  const membershipProofs: EarthMembershipProofRequest[] = [proofReq];

  const msg = {
    private_enter_round_batch: {
      start_ticket_index: startTicketIndex,
      quantity: qty,
      root: "{{PROOF_0_ROOT}}",
      nullifier: "{{PROOF_0_NULLIFIER}}",
      proof: "{{PROOF_0_PROOF}}",
      payout_pc: bytesToBase64(payout.pcBytes),
      payout_ciphertext: bytesToBase64(payout.ciphertextBytes),
    },
  };

  // One proof verification (~2M gas) + linear ticket writes + burn swap.
  const wasmGasLimit = Math.min(8_000_000, 3_500_000 + qty * 50_000);

  let title: string;
  if (params.totalAmountUanml === 0n) {
    title = `Claim Free Ticket #${startTicketIndex}`;
  } else if (qty === 1) {
    title = `Buy Ticket #${startTicketIndex} · ${formatAnml(params.totalAmountUanml)} ANML`;
  } else {
    title = `Buy ${qty} Tickets · ${formatAnml(params.totalAmountUanml)} ANML`;
  }

  const res = await provider.executeContractPrivate({
    contract: ZOO_CONFIG.contractAddress,
    title,
    msg,
    denom: "uanml",
    amount: params.totalAmountUanml.toString(),
    wasmGasLimit,
    membershipProofs,
  });

  let shieldedErthUerth = res.shieldedErthUerth ? toBigIntSafe(res.shieldedErthUerth) : undefined;
  let shieldedAnmlUanml = res.shieldedAnmlUanml ? toBigIntSafe(res.shieldedAnmlUanml) : undefined;
  if (shieldedAnmlUanml === undefined && provider.getBalances) {
    try {
      const fresh = await provider.getBalances();
      const map = fresh.balances?.shielded ?? fresh.shieldedBalances;
      if (map?.uerth) shieldedErthUerth = toBigIntSafe(map.uerth);
      if (map?.uanml) shieldedAnmlUanml = toBigIntSafe(map.uanml);
    } catch {
      // keep existing balance until next sync
    }
  }

  return {
    txHash: res.txHash,
    shieldedErthUerth,
    shieldedAnmlUanml,
  };
}

export async function executeSweepCaretaker(): Promise<{ txHash: string }> {
  const provider = getEarthProvider();
  if (!provider) throw new Error("Earth Wallet is not available.");
  const res = await provider.executeContractPrivate({
    contract: ZOO_CONFIG.contractAddress,
    title: "Claim Caretaker Rewards",
    msg: { sweep_caretaker: {} },
    denom: "uanml",
    amount: "0",
    wasmGasLimit: 1_500_000,
  });
  return { txHash: res.txHash };
}

export async function executeSettleRound(
  roundId: number,
  drandRound: number,
  signatureHex: string,
): Promise<{ txHash: string }> {
  const provider = getEarthProvider();
  if (!provider) throw new Error("Earth Wallet is not available.");
  const res = await provider.executeContractPrivate({
    contract: ZOO_CONFIG.contractAddress,
    title: `Settle Lottery Round #${roundId}`,
    msg: {
      settle_round: {
        drand_round: drandRound,
        signature_hex: signatureHex,
      },
    },
    denom: "uanml",
    amount: "0",
    wasmGasLimit: 5_000_000,
  });
  return { txHash: res.txHash };
}
