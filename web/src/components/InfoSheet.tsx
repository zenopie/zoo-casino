import React, { useState } from "react";
import {
  ZOO_CONFIG,
  formatAnml,
  formatErth,
  formatErthWhole,
  formatJackpotHitRate,
  toBigIntSafe,
  type CaretakerStatus,
  type LedgerStats,
  type RoundSnapshot,
} from "../chain/lcd";

export type InfoSheetKind = "caretaker" | "math" | "fair";

interface InfoSheetProps {
  kind: InfoSheetKind;
  round: RoundSnapshot;
  jackpotOddsDenom: number;
  ledger: LedgerStats;
  caretaker: CaretakerStatus | null;
  oneAnmlUerth: bigint | null;
  isWalletConnected: boolean;
  isSweeping: boolean;
  onClaimCaretaker: () => void;
  onVoteCaretaker: () => void;
  onConnect: () => void;
  onSwitchKind: (kind: InfoSheetKind) => void;
  onClose: () => void;
}

export const InfoSheet: React.FC<InfoSheetProps> = ({
  kind,
  round,
  jackpotOddsDenom,
  ledger,
  caretaker,
  oneAnmlUerth,
  isWalletConnected,
  isSweeping,
  onClaimCaretaker,
  onVoteCaretaker,
  onConnect,
  onSwitchKind,
  onClose,
}) => {
  const [copiedKey, setCopiedKey] = useState<string | null>(null);

  const ledgerPending = toBigIntSafe(ledger.caretaker_pending_uerth);
  const livePending = caretaker?.pendingUerth ?? 0n;
  const pendingUerth = livePending > ledgerPending ? livePending : ledgerPending;
  const pendingAnmlEst =
    pendingUerth > 0n && oneAnmlUerth && oneAnmlUerth > 0n
      ? Number(pendingUerth) / Number(oneAnmlUerth)
      : null;

  const caretakerHourlyAnml =
    caretaker && caretaker.hourlyErth > 0 && oneAnmlUerth && oneAnmlUerth > 0n
      ? caretaker.hourlyErth / (Number(oneAnmlUerth) / 1_000_000)
      : 0;
  const caretakerRateLabel =
    caretakerHourlyAnml <= 0
      ? "+0 ANML/hr"
      : caretakerHourlyAnml >= 10
        ? `+${caretakerHourlyAnml.toFixed(1)} ANML/hr`
        : `+${caretakerHourlyAnml.toFixed(2)} ANML/hr`;

  const guaranteedPool = toBigIntSafe(round.guaranteed_pool_uanml);
  const miniSlots = Math.min(5, Math.max(0, round.total_tickets - 1));
  const miniTotal = miniSlots > 0 ? (guaranteedPool * 40n) / 100n : 0n;
  const perMini = miniSlots > 0 ? miniTotal / BigInt(miniSlots) : 0n;
  const mainMini = guaranteedPool - perMini * BigInt(miniSlots);
  const hitRateText = formatJackpotHitRate(round.total_tickets, jackpotOddsDenom);
  const basePriceUanml = toBigIntSafe(round.base_price_uanml) || 1_000_000n;

  const drandUrl = `${ZOO_CONFIG.drandQuicknetBase}/public/${round.target_drand_round}`;
  const drawDateStr =
    round.ends_at > 0
      ? new Date(round.ends_at * 1000).toLocaleString(undefined, {
          month: "short",
          day: "numeric",
          hour: "2-digit",
          minute: "2-digit",
        })
      : "—";

  const copyText = (key: string, value: string) => {
    void navigator.clipboard?.writeText(value);
    setCopiedKey(key);
    window.setTimeout(() => setCopiedKey(null), 1600);
  };

  const sheetTitle =
    kind === "caretaker"
      ? "Caretaker Patronage"
      : kind === "math"
        ? "Lottery Math"
        : "Provably Fair";

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="salon-sheet salon-sheet--scroll" onClick={(e) => e.stopPropagation()}>
        <div className="sheet-grabber-bar" />

        <div className="salon-sheet-top">
          <div className="wallet-identity">
            <span className="status-dot status-dot--live" />
            <span className="wallet-identity-name">{sheetTitle}</span>
          </div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        <div className="salon-sheet-scroll">
          {kind === "caretaker" ? (
            <div className="wallet-sheet-body">
              <div className="wallet-hero-bal" style={{ paddingBottom: 16 }}>
                <div className="wallet-hero-kicker">PENDING TO SWEEP</div>
                <div className="wallet-hero-num-row">
                  <span className="wallet-hero-num">{formatErth(pendingUerth)}</span>
                  <span className="minis-hero-unit">ERTH</span>
                </div>
                <div className="minis-hero-erth">
                  {pendingAnmlEst !== null ? `≈ ${pendingAnmlEst.toFixed(2)} ANML · ` : ""}
                  {(caretaker?.voteSharePercent ?? 0).toFixed(1)}% share ·{" "}
                  <span style={{ color: "var(--emerald-bright)" }}>{caretakerRateLabel}</span>
                </div>
              </div>

              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">Allocation split</span>
                <span className="wallet-ledger-val wallet-ledger-val--gold">
                  80% Jackpot · 20% Minis
                </span>
              </div>
              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">All-time Caretaker inflow</span>
                <span className="wallet-ledger-val">
                  {formatAnml(ledger.total_caretaker_received_uanml)} ANML
                </span>
              </div>
              <div className="salon-hairline" />

              <p className="minis-footnote">
                Verified humans direct daily ERTH emissions to Zoo Casino via Earth Network's
                Caretaker Fund. Claiming swaps pending ERTH atomically into ANML prizes.
              </p>

              <div className="wallet-sheet-actions">
                <button
                  type="button"
                  className="gold-cta"
                  style={{ marginTop: 0, borderRadius: 999 }}
                  disabled={isSweeping || pendingUerth === 0n}
                  onClick={isWalletConnected ? onClaimCaretaker : onConnect}
                >
                  {isSweeping
                    ? "Sweeping to Jackpot…"
                    : pendingUerth === 0n
                      ? "No Pending Rewards Yet"
                      : "Claim & Sweep to Jackpot"}
                </button>
                <button
                  type="button"
                  className="ghost-cta"
                  style={{ borderRadius: 999 }}
                  onClick={onVoteCaretaker}
                >
                  Vote for Zoo Casino (Option #{ZOO_CONFIG.caretakerOptionId}) →
                </button>
              </div>
            </div>
          ) : kind === "math" ? (
            <div className="wallet-sheet-body">
              <div className="wallet-hero-bal" style={{ paddingBottom: 16 }}>
                <div className="wallet-hero-kicker">ROUND #{round.round_id} · HIT PROBABILITY</div>
                <div className="wallet-hero-num-row">
                  <span className="wallet-hero-num">{hitRateText}</span>
                </div>
                <div className="minis-hero-erth">
                  {round.total_tickets.toLocaleString()} / {jackpotOddsDenom.toLocaleString()} ·
                  zero house edge · 100% rollover
                </div>
              </div>

              <div className="math-split-bar" style={{ marginBottom: 14 }} aria-label="70% Jackpot, 20% Minis, 10% Burn">
                <div className="math-split-seg math-split-seg--jp" style={{ flex: 7 }} />
                <div className="math-split-seg math-split-seg--mini" style={{ flex: 2 }} />
                <div className="math-split-seg math-split-seg--burn" style={{ flex: 1 }} />
              </div>

              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">Grand Jackpot</span>
                <span className="wallet-ledger-val wallet-ledger-val--gold">
                  70% tickets · 80% Caretaker
                </span>
              </div>
              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">Weekly Minis</span>
                <span className="wallet-ledger-val" style={{ color: "var(--emerald-bright)" }}>
                  20% tickets · 20% Caretaker
                </span>
              </div>
              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">ERTH Burn</span>
                <span className="wallet-ledger-val">10% swapped & burned</span>
              </div>
              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <div>
                  <div className="wallet-ledger-key" style={{ color: "var(--ivory)" }}>
                    Stepped Escalator Pricing
                  </div>
                  <div className="minis-row-sub">
                    #1 FREE · #n = (n − 1) × {formatAnml(basePriceUanml)} ANML
                  </div>
                </div>
                <span className="wallet-ledger-val">Up to 50 / human</span>
              </div>
              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <div>
                  <div className="wallet-ledger-key" style={{ color: "var(--ivory)" }}>
                    Guaranteed Minis ({formatAnml(guaranteedPool)} ANML)
                  </div>
                  <div className="minis-row-sub">
                    60% Salon ({formatAnml(mainMini)}) · 40% Lucky (
                    {miniSlots > 0 ? `${miniSlots} × ${formatAnml(perMini)}` : "up to 5"})
                  </div>
                </div>
                <span className="wallet-ledger-val" style={{ color: "var(--emerald-bright)" }}>
                  Every round
                </span>
              </div>
              <div className="salon-hairline" />

              <div className="salon-code-strip" style={{ marginTop: 14 }}>
                <code>P(hit) = total_tickets / max(1,000, verified_humans)</code>
              </div>

              <div className="minis-footer-row">
                <button
                  type="button"
                  className="salon-text-link"
                  onClick={() => onSwitchKind("fair")}
                >
                  Provably Fair & Ledger →
                </button>
              </div>
            </div>
          ) : (
            <div className="wallet-sheet-body">
              <div className="wallet-hero-bal" style={{ paddingBottom: 16 }}>
                <div className="wallet-hero-kicker">DRAND QUICKNET · BLS12-381 BEACON</div>
                <div className="wallet-hero-num-row">
                  <span className="wallet-hero-num" style={{ fontSize: 38 }}>
                    #{round.target_drand_round}
                  </span>
                </div>
                <div className="minis-hero-erth">
                  Draws {drawDateStr} · locks {ZOO_CONFIG.bettingLockWindowSeconds}s beforehand
                </div>
              </div>

              <div className="salon-hairline" />
              <div className="salon-code-strip" style={{ margin: "12px 0" }}>
                <code>seed = verify_bls_quicknet(round, sig)</code>
                <code>hit  = uniform(seed, "zoo-jackpot-hit", r, denom)</code>
                <code>jp   = uniform(seed, "zoo-jackpot-winner", r, N)</code>
                <code>main = uniform(seed, "zoo-weekly-main", r, N)</code>
                <code>mini = uniform(seed, "zoo-weekly-mini", i, N)</code>
              </div>

              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">Privacy</span>
                <span className="wallet-ledger-val">1-proof UltraHonk ZK</span>
              </div>
              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">ERTH Burned · ANML Paid</span>
                <span className="wallet-ledger-val">
                  {formatErthWhole(ledger.total_erth_burned_uerth)} ·{" "}
                  {formatAnml(ledger.total_prizes_paid_uanml)}
                </span>
              </div>
              <div className="salon-hairline" />
              <div className="wallet-ledger-row">
                <span className="wallet-ledger-key">All-Time Tickets</span>
                <span className="wallet-ledger-val">
                  {ledger.total_tickets_sold.toLocaleString()}
                </span>
              </div>
              <div className="salon-hairline" />
              <button
                type="button"
                className="wallet-ledger-row wallet-ledger-row--btn"
                onClick={() => copyText("contract", ZOO_CONFIG.contractAddress)}
              >
                <span className="mono-code">
                  code_id 4 · {ZOO_CONFIG.contractAddress.slice(0, 12)}…
                  {ZOO_CONFIG.contractAddress.slice(-6)}
                </span>
                <span className="wallet-ledger-val wallet-ledger-val--gold">
                  {copiedKey === "contract" ? "Copied ✓" : "Copy"}
                </span>
              </button>
              <div className="salon-hairline" />

              <div className="minis-footer-row" style={{ display: "flex", justifyContent: "center", gap: 20 }}>
                <a
                  href={drandUrl}
                  target="_blank"
                  rel="noreferrer"
                  className="salon-text-link"
                >
                  Verify on api.drand.sh ↗
                </a>
                <button
                  type="button"
                  className="salon-text-link"
                  onClick={() => onSwitchKind("math")}
                >
                  Lottery Math →
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
