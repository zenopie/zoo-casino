// Read-only Earth Network (earth-3) LCD client & formatters for zoo.casino.

import { base64ToBytes, matchesPayoutNote } from "../crypto/earthCrypto";

export const ZOO_CONFIG = {
  chainId: "earth-4",
  lcdBaseUrl: "https://lcd.erth.network",
  contractAddress: "earth14hj2tavq8fpesdwxxcu44rty3hh90vhujrvcmstl4zr3txmfvw9sc2aa9c",
  caretakerOptionId: 2,
  bettingLockWindowSeconds: 60,
  drandQuicknetBase:
    "https://api.drand.sh/52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971",
} as const;

export interface WinnerRecord {
  ticket_id: number;
  handle: string;
  prize_tier: string;
  amount_uanml: string;
}

export interface RoundSnapshot {
  round_id: number;
  started_at: number;
  ends_at: number;
  target_drand_round: number;
  base_price_uanml: string;
  grand_jackpot_uanml: string;
  guaranteed_pool_uanml: string;
  round_burned_uerth: string;
  caretaker_inflow_uanml: string;
  total_tickets: number;
  unique_humans: number;
  settled: boolean;
  jackpot_won: boolean;
  randomness_hex?: string | null;
  winners: WinnerRecord[];
}

export interface TicketRecord {
  ticket_id: number;
  ticket_index: number;
  anml_multiple_bps: number;
  paid_uanml: string;
  burned_anml_uanml: string;
  entered_at: number;
}

interface EncryptedTicketRecord extends TicketRecord {
  payout_pc: string;
  payout_ciphertext: string;
}

export interface LedgerStats {
  current_round_id: number;
  total_erth_burned_uerth: string;
  total_prizes_paid_uanml: string;
  total_caretaker_received_uanml: string;
  total_tickets_sold: number;
  current_grand_jackpot_uanml: string;
  caretaker_option_id?: number | null;
  caretaker_pending_uerth: string;
}

export interface CaretakerStatus {
  voteSharePercent: number;
  hourlyErth: number;
  pendingUerth: bigint;
}

export function emptyRound(): RoundSnapshot {
  const now = Math.floor(Date.now() / 1000);
  return {
    round_id: 1,
    started_at: now,
    ends_at: now + 7 * 86_400,
    target_drand_round: 0,
    base_price_uanml: "1000000",
    grand_jackpot_uanml: "0",
    guaranteed_pool_uanml: "0",
    round_burned_uerth: "0",
    caretaker_inflow_uanml: "0",
    total_tickets: 0,
    unique_humans: 0,
    settled: false,
    jackpot_won: false,
    randomness_hex: null,
    winners: [],
  };
}

export function emptyLedger(): LedgerStats {
  return {
    current_round_id: 1,
    total_erth_burned_uerth: "0",
    total_prizes_paid_uanml: "0",
    total_caretaker_received_uanml: "0",
    total_tickets_sold: 0,
    current_grand_jackpot_uanml: "0",
    caretaker_option_id: ZOO_CONFIG.caretakerOptionId,
    caretaker_pending_uerth: "0",
  };
}

function toBase64Url(json: string): string {
  const bytes = new TextEncoder().encode(json);
  let bin = "";
  for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_");
}

export async function smartQuery<T>(queryObject: Record<string, unknown>): Promise<T> {
  const b64u = toBase64Url(JSON.stringify(queryObject));
  const url = `${ZOO_CONFIG.lcdBaseUrl}/cosmwasm/wasm/v1/contract/${ZOO_CONFIG.contractAddress}/smart/${b64u}`;
  const res = await fetch(url, { cache: "no-store" });
  if (!res.ok) throw new Error(`LCD HTTP ${res.status}`);
  const envelope = (await res.json()) as { data: T };
  return envelope.data;
}

export async function fetchOneAnmlInUerth(): Promise<bigint | null> {
  try {
    const res = await fetch(`${ZOO_CONFIG.lcdBaseUrl}/earth/dex/v1/pool/1`, { cache: "no-store" });
    if (!res.ok) return null;
    const json = (await res.json()) as {
      pool?: { reserve_erth?: { amount?: string }; reserve_token?: { amount?: string } };
    };
    const e = Number(json.pool?.reserve_erth?.amount ?? "0");
    const a = Number(json.pool?.reserve_token?.amount ?? "0");
    if (!(e > 0 && a > 0)) return null;
    return BigInt(Math.max(1, Math.floor((e / a) * 1_000_000)));
  } catch {
    return null;
  }
}

export async function fetchCaretakerStatus(optionId: number): Promise<CaretakerStatus | null> {
  try {
    const res = await fetch(
      `${ZOO_CONFIG.lcdBaseUrl}/earth/allocation/v1/options/STREAM_ID_CARETAKER`,
      { cache: "no-store" },
    );
    if (!res.ok) return null;
    const json = (await res.json()) as {
      total_weight?: string;
      reward_index?: string;
      options?: Array<{
        id?: string;
        amount_allocated?: string;
        accumulated?: string;
        last_reward_index?: string;
      }>;
    };
    const opt = json.options?.find((o) => o.id === String(optionId));
    if (!opt) return null;

    const alloc = Number(opt.amount_allocated ?? "0");
    const totalWeight = Number(json.total_weight ?? "0");
    const voteSharePercent = totalWeight > 0 ? (alloc / totalWeight) * 100 : 0;

    let pendingUerth = BigInt(opt.accumulated ?? "0");
    const rewardIdx = BigInt(json.reward_index ?? "0");
    const lastIdx = BigInt(opt.last_reward_index ?? "0");
    const allocBig = BigInt(opt.amount_allocated ?? "0");
    if (rewardIdx > lastIdx && allocBig > 0n) {
      pendingUerth += (allocBig * (rewardIdx - lastIdx)) / 1_000_000_000_000_000_000n;
    }

    return {
      voteSharePercent,
      hourlyErth: 3_600 * (voteSharePercent / 100),
      pendingUerth,
    };
  } catch {
    return null;
  }
}

export interface ContractConfig {
  min_jackpot_odds: number;
  round_duration_seconds: number;
  base_price_uanml: string;
}

export async function fetchIdentityCount(): Promise<number> {
  try {
    const res = await fetch(`${ZOO_CONFIG.lcdBaseUrl}/earth/personhood/v1/registration_count`, {
      cache: "no-store",
    });
    if (!res.ok) return 0;
    const json = (await res.json()) as { count?: string | number };
    const n = Number(json.count ?? 0);
    return Number.isFinite(n) && n > 0 ? Math.trunc(n) : 0;
  } catch {
    return 0;
  }
}

export async function fetchLiveChainState(): Promise<{
  round: RoundSnapshot;
  ledger: LedgerStats;
  draws: RoundSnapshot[];
  oneAnmlUerth: bigint | null;
  caretaker: CaretakerStatus | null;
  jackpotOddsDenom: number;
}> {
  const [round, ledger, drawsPayload, oneAnmlUerth, caretaker, cfg, idCount] = await Promise.all([
    smartQuery<RoundSnapshot>({ current_round: {} }),
    smartQuery<LedgerStats>({ ledger_stats: {} }),
    smartQuery<{ draws: RoundSnapshot[] }>({ recent_draws: { limit: 10 } }),
    fetchOneAnmlInUerth(),
    fetchCaretakerStatus(ZOO_CONFIG.caretakerOptionId),
    smartQuery<ContractConfig>({ config: {} }).catch(() => null),
    fetchIdentityCount(),
  ]);
  const minOdds = cfg?.min_jackpot_odds && cfg.min_jackpot_odds > 0 ? cfg.min_jackpot_odds : 1_000;
  const jackpotOddsDenom = Math.max(minOdds, idCount, 1);
  return {
    round,
    ledger,
    draws: drawsPayload.draws ?? [],
    oneAnmlUerth,
    caretaker,
    jackpotOddsDenom,
  };
}

/**
 * Trustless FVK/IVK trial-decryption scan of all encrypted `round_tickets` on earth-3.
 * Recovers every anonymous ticket owned by the user across devices with zero backend.
 */
export async function scanOwnedRoundTickets(
  roundId: number,
  ek: Uint8Array,
  ownerPk: bigint,
): Promise<TicketRecord[]> {
  const found: TicketRecord[] = [];
  let startAfter: number | undefined = undefined;
  const limit = 200;

  for (let page = 0; page < 50; page++) {
    const q: Record<string, unknown> = { round_id: roundId, limit };
    if (startAfter !== undefined) q.start_after = startAfter;
    let payload: { round_id: number; tickets: EncryptedTicketRecord[] };
    try {
      payload = await smartQuery<{ round_id: number; tickets: EncryptedTicketRecord[] }>({
        round_tickets: q,
      });
    } catch {
      break;
    }
    const list = payload.tickets ?? [];
    for (const t of list) {
      try {
        const pc = base64ToBytes(t.payout_pc);
        const ct = base64ToBytes(t.payout_ciphertext);
        if (matchesPayoutNote(pc, ct, ek, ownerPk)) {
          found.push({
            ticket_id: t.ticket_id,
            ticket_index: t.ticket_index,
            anml_multiple_bps: t.anml_multiple_bps,
            paid_uanml: t.paid_uanml,
            burned_anml_uanml: t.burned_anml_uanml,
            entered_at: t.entered_at,
          });
        }
      } catch {
        // skip malformed entry
      }
    }
    if (list.length < limit) break;
    startAfter = list[list.length - 1].ticket_id;
  }

  return found.sort((a, b) => a.ticket_index - b.ticket_index);
}

export async function fetchDrandQuicknetSignature(drandRound: number): Promise<string> {
  const chainHash = "52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971";
  const urls = [
    `https://api.drand.sh/${chainHash}/public/${drandRound}`,
    `https://drand.cloudflare.com/${chainHash}/public/${drandRound}`,
  ];
  let lastErr: Error = new Error("drand beacon unavailable");
  for (const url of urls) {
    try {
      const res = await fetch(url);
      if (!res.ok) continue;
      const json = (await res.json()) as { signature?: string };
      if (json.signature && json.signature.length === 96) return json.signature;
    } catch (e) {
      lastErr = e instanceof Error ? e : new Error(String(e));
    }
  }
  throw lastErr;
}

// MARK: - Formatters (6 decimal places for both ANML and ERTH)

export function toBigIntSafe(v: string | number | bigint | undefined | null): bigint {
  if (typeof v === "bigint") return v;
  if (typeof v === "number") return BigInt(Math.max(0, Math.floor(v)));
  if (typeof v === "string" && /^\d+$/.test(v.trim())) return BigInt(v.trim());
  return 0n;
}

export function formatAnml(uanml: bigint | string, maxDecimals = 2): string {
  const val = Number(toBigIntSafe(uanml)) / 1_000_000;
  return val.toLocaleString("en-US", {
    minimumFractionDigits: 0,
    maximumFractionDigits: val >= 100 ? 0 : maxDecimals,
  });
}

export function formatErth(uerth: bigint | string, maxDecimals = 2): string {
  const val = Number(toBigIntSafe(uerth)) / 1_000_000;
  return val.toLocaleString("en-US", {
    minimumFractionDigits: val < 100 && maxDecimals >= 2 ? 2 : 0,
    maximumFractionDigits: maxDecimals,
  });
}

export function formatErthWhole(uerth: bigint | string): string {
  const val = Number(toBigIntSafe(uerth)) / 1_000_000;
  return Math.round(val).toLocaleString("en-US");
}

export function formatErthEquivalent(uanml: bigint | string, oneAnmlUerth: bigint): string {
  const anml = Number(toBigIntSafe(uanml)) / 1_000_000;
  const erth = anml * (Number(oneAnmlUerth) / 1_000_000);
  return Math.round(erth).toLocaleString("en-US");
}

export function formatCountdown(endsAt: number, nowSec: number): {
  days: number;
  hours: number;
  minutes: number;
  seconds: number;
} {
  const rem = Math.max(0, endsAt - nowSec);
  return {
    days: Math.floor(rem / 86_400),
    hours: Math.floor((rem % 86_400) / 3_600),
    minutes: Math.floor((rem % 3_600) / 60),
    seconds: rem % 60,
  };
}

/**
 * Exact on-chain Grand Jackpot hit probability:
 *   hit_prob = min(total_tickets, odds_denom) / odds_denom
 * where odds_denom = max(config.min_jackpot_odds, registered_humans, 1).
 */
export function formatJackpotHitRate(totalTickets: number, oddsDenom: number): string {
  if (totalTickets <= 0) return "0%";
  const denom = Math.max(1, oddsDenom);
  const pct = Math.min(100, (totalTickets / denom) * 100);
  if (pct >= 10) return `${Math.round(pct)}%`;
  if (pct >= 0.1) return `${pct.toFixed(1)}%`;
  return "<0.1%";
}
