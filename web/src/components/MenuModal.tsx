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

export type MenuView = "index" | "caretaker" | "math" | "fair";

interface MenuModalProps {
  initialView: MenuView;
  isInWalletBrowser: boolean;
  round: RoundSnapshot;
  jackpotOddsDenom: number;
  highestTier: number;
  ledger: LedgerStats;
  caretaker: CaretakerStatus | null;
  oneAnmlUerth: bigint | null;
  isWalletConnected: boolean;
  isSweeping: boolean;
  onClaimCaretaker: () => void;
  onVoteCaretaker: () => void;
  onConnect: () => void;
  onOpenAllBadges: () => void;
  onClose: () => void;
}

export const MenuModal: React.FC<MenuModalProps> = ({
  initialView,
  isInWalletBrowser,
  round,
  jackpotOddsDenom,
  highestTier,
  ledger,
  caretaker,
  oneAnmlUerth,
  isWalletConnected,
  isSweeping,
  onClaimCaretaker,
  onVoteCaretaker,
  onConnect,
  onOpenAllBadges,
  onClose,
}) => {
  const [view, setView] = useState<MenuView>(initialView);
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

  return (
    <div className="salon-menu-overlay" role="dialog" aria-modal="true" aria-label="Salon Menu">
      <div className="salon-menu-shell">
        {/* Top Editorial Header */}
        <header className={`salon-menu-header ${isInWalletBrowser ? "salon-menu-header--mini-capsule" : ""}`}>
          {view === "index" ? (
            <div className="salon-menu-brand">
              <span className="brand-logo-mask brand-logo-mask--sm" aria-hidden="true" />
              <span className="brand-title" style={{ fontSize: 14 }}>
                SALON PRIVÉ
              </span>
            </div>
          ) : (
            <button type="button" className="salon-back-btn" onClick={() => setView("index")}>
              ‹ Menu
            </button>
          )}

          <button type="button" className="salon-close-btn" onClick={onClose} aria-label="Close menu">
            ✕
          </button>
        </header>

        <div className="salon-menu-scroll">
          {view === "index" ? (
            <div className="salon-index">
              <nav className="salon-chapter-list" aria-label="Menu chapters">
                <button
                  type="button"
                  className="salon-chapter-row"
                  onClick={() => setView("caretaker")}
                >
                  <span className="salon-chapter-num">01</span>
                  <div className="salon-chapter-text">
                    <div className="salon-chapter-title">Caretaker Patronage</div>
                    <div className="salon-chapter-sub">
                      <span className="salon-accent-emerald">{caretakerRateLabel}</span>
                      {" · "}
                      {(caretaker?.voteSharePercent ?? 0).toFixed(0)}% vote share
                    </div>
                  </div>
                  <span className="salon-chapter-arrow">→</span>
                </button>

                <div className="salon-hairline" />

                <button
                  type="button"
                  className="salon-chapter-row"
                  onClick={() => setView("math")}
                >
                  <span className="salon-chapter-num">02</span>
                  <div className="salon-chapter-text">
                    <div className="salon-chapter-title">Lottery Math</div>
                    <div className="salon-chapter-sub">
                      70 / 20 / 10 split · {hitRateText} live odds
                    </div>
                  </div>
                  <span className="salon-chapter-arrow">→</span>
                </button>

                <div className="salon-hairline" />

                <button
                  type="button"
                  className="salon-chapter-row"
                  onClick={() => setView("fair")}
                >
                  <span className="salon-chapter-num">03</span>
                  <div className="salon-chapter-text">
                    <div className="salon-chapter-title">Provably Fair</div>
                    <div className="salon-chapter-sub">
                      drand Quicknet #{round.target_drand_round} · UltraHonk ZK
                    </div>
                  </div>
                  <span className="salon-chapter-arrow">→</span>
                </button>

                <div className="salon-hairline" />

                <button
                  type="button"
                  className="salon-chapter-row"
                  onClick={onOpenAllBadges}
                >
                  <span className="salon-chapter-num">04</span>
                  <div className="salon-chapter-text">
                    <div className="salon-chapter-title">The 50 Medallions</div>
                    <div className="salon-chapter-sub">
                      {highestTier} of 50 unlocked · stepped collector eras
                    </div>
                  </div>
                  <span className="salon-chapter-arrow">→</span>
                </button>
              </nav>

              {/* Quiet Protocol Ledger Footer — Zero Box */}
              <footer className="salon-ledger-footer">
                <div className="salon-ledger-kicker">EARTH-3 PROTOCOL LEDGER</div>
                <div className="salon-ledger-grid">
                  <div>
                    <div className="salon-ledger-val">
                      {formatErthWhole(ledger.total_erth_burned_uerth)}
                    </div>
                    <div className="salon-ledger-lbl">ERTH Burned</div>
                  </div>
                  <div>
                    <div className="salon-ledger-val">
                      {formatAnml(ledger.total_prizes_paid_uanml)}
                    </div>
                    <div className="salon-ledger-lbl">ANML Paid</div>
                  </div>
                  <div>
                    <div className="salon-ledger-val">
                      {ledger.total_tickets_sold.toLocaleString()}
                    </div>
                    <div className="salon-ledger-lbl">Tickets</div>
                  </div>
                </div>

                <button
                  type="button"
                  className="salon-contract-copy"
                  onClick={() => copyText("contract", ZOO_CONFIG.contractAddress)}
                >
                  <span className="mono-code">
                    code_id 4 · {ZOO_CONFIG.contractAddress.slice(0, 14)}…
                    {ZOO_CONFIG.contractAddress.slice(-8)}
                  </span>
                  <span className="salon-copy-tag">
                    {copiedKey === "contract" ? "Copied ✓" : "Copy"}
                  </span>
                </button>
              </footer>
            </div>
          ) : view === "caretaker" ? (
            <div className="salon-chapter-view">
              <div className="salon-view-kicker">01 · PROTOCOL FUNDING</div>
              <h1 className="salon-view-title">Caretaker Patronage</h1>
              <p className="salon-view-lead">
                Verified humans direct daily ERTH emissions to Zoo Casino via Earth Network's
                Caretaker Fund. Every claimed reward swaps atomically into ANML —{" "}
                <strong>80% to the Grand Jackpot</strong> and{" "}
                <strong>20% to Guaranteed Weekly Minis</strong>.
              </p>

              <div className="salon-hero-metric">
                <div className="salon-hero-metric-lbl">PENDING TO SWEEP</div>
                <div className="salon-hero-metric-val">{formatErth(pendingUerth)} ERTH</div>
                <div className="salon-hero-metric-sub">
                  {pendingAnmlEst !== null ? `≈ ${pendingAnmlEst.toFixed(2)} ANML · ` : ""}
                  {(caretaker?.voteSharePercent ?? 0).toFixed(1)}% Caretaker share ·{" "}
                  {caretakerRateLabel}
                </div>
              </div>

              <div className="salon-view-actions">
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

              <div className="salon-hairline" />
              <div className="salon-kv-row">
                <span>All-Time Caretaker Inflow</span>
                <strong>{formatAnml(ledger.total_caretaker_received_uanml)} ANML</strong>
              </div>
            </div>
          ) : view === "math" ? (
            <div className="salon-chapter-view">
              <div className="salon-view-kicker">02 · ZERO HOUSE EDGE</div>
              <h1 className="salon-view-title">Lottery Math</h1>

              {/* Pool Split */}
              <div className="salon-section">
                <div className="salon-section-lbl">WHERE EVERY PAID TICKET GOES</div>
                <div className="math-split-bar" aria-label="70% Jackpot, 20% Minis, 10% Burn">
                  <div className="math-split-seg math-split-seg--jp" style={{ flex: 7 }} />
                  <div className="math-split-seg math-split-seg--mini" style={{ flex: 2 }} />
                  <div className="math-split-seg math-split-seg--burn" style={{ flex: 1 }} />
                </div>
                <div className="math-legend">
                  <div className="math-row">
                    <span className="math-dot math-dot--jp" />
                    <span className="math-key">Grand Jackpot</span>
                    <span className="math-val">70% tickets · 80% Caretaker</span>
                  </div>
                  <div className="math-row">
                    <span className="math-dot math-dot--mini" />
                    <span className="math-key">Weekly Minis</span>
                    <span className="math-val">20% tickets · 20% Caretaker</span>
                  </div>
                  <div className="math-row">
                    <span className="math-dot math-dot--burn" />
                    <span className="math-key">ERTH Burn</span>
                    <span className="math-val">10% swapped to ERTH & burned</span>
                  </div>
                </div>
              </div>

              <div className="salon-hairline" />

              {/* Grand Jackpot Odds */}
              <div className="salon-section">
                <div className="salon-section-lbl">GRAND JACKPOT HIT PROBABILITY</div>
                <div className="salon-code-strip">
                  <code>P(hit) = total_tickets / max(1,000, verified_humans)</code>
                  <div className="salon-code-live">
                    Round #{round.round_id}:{" "}
                    <strong>
                      {round.total_tickets.toLocaleString()} / {jackpotOddsDenom.toLocaleString()} ={" "}
                      {hitRateText}
                    </strong>
                  </div>
                </div>
                <p className="salon-view-prose">
                  Unclaimed Grand Jackpots roll over <strong>100%</strong> into next week. Every
                  ticket — including your free Ticket #1 — has equal weight.
                </p>
              </div>

              <div className="salon-hairline" />

              {/* Guaranteed Weekly Minis */}
              <div className="salon-section">
                <div className="salon-section-lbl">
                  GUARANTEED WEEKLY MINIS · {formatAnml(guaranteedPool)} ANML POOL
                </div>
                <div className="salon-kv-row">
                  <span>Salon Grand Prize (60%)</span>
                  <strong style={{ color: "var(--gold-light)" }}>{formatAnml(mainMini)} ANML</strong>
                </div>
                <div className="salon-kv-row">
                  <span>
                    {miniSlots > 0 ? `${miniSlots} Lucky Humans (40% split)` : "Up to 5 Lucky Humans (40%)"}
                  </span>
                  <strong style={{ color: "var(--emerald-bright)" }}>
                    {miniSlots > 0 ? `${formatAnml(perMini)} ANML ea` : "—"}
                  </strong>
                </div>
                <p className="salon-view-prose">
                  Paid out every round whenever at least one ticket enters — never rolls over.
                </p>
              </div>

              <div className="salon-hairline" />

              {/* Stepped Escalator Pricing */}
              <div className="salon-section">
                <div className="salon-section-lbl">STEPPED ESCALATOR PRICING</div>
                <div className="salon-code-strip">
                  <code>
                    Ticket #1 = FREE · Ticket #n = (n − 1) × {formatAnml(basePriceUanml)} ANML
                  </code>
                </div>
                <div className="salon-kv-row">
                  <span>#1 Sovereign</span>
                  <strong style={{ color: "var(--emerald-bright)" }}>FREE</strong>
                </div>
                <div className="salon-kv-row">
                  <span>#2 Hare · #10 Wolf · #50 Dragon</span>
                  <strong>1 · 9 · 49 ANML</strong>
                </div>
                <p className="salon-view-prose">
                  Max 50 tickets per verified human (<strong>1,225 ANML</strong> total), all
                  purchasable in <strong>1 single UltraHonk proof</strong>.
                </p>
              </div>
            </div>
          ) : (
            <div className="salon-chapter-view">
              <div className="salon-view-kicker">03 · CRYPTOGRAPHIC AUDIT</div>
              <h1 className="salon-view-title">Provably Fair</h1>

              {/* drand Quicknet */}
              <div className="salon-section">
                <div className="salon-section-lbl">DRAND QUICKNET BLS12-381 BEACON</div>
                <div className="salon-kv-row">
                  <span>Target Beacon Round</span>
                  <strong style={{ color: "var(--gold-light)" }}>#{round.target_drand_round}</strong>
                </div>
                <div className="salon-kv-row">
                  <span>Scheduled Draw</span>
                  <strong>{drawDateStr}</strong>
                </div>
                <div className="salon-kv-row">
                  <span>Pre-Draw Lock Window</span>
                  <strong>{ZOO_CONFIG.bettingLockWindowSeconds} seconds</strong>
                </div>
                <p className="salon-view-prose">
                  Each round commits to a future League of Entropy beacon at creation and locks
                  entries {ZOO_CONFIG.bettingLockWindowSeconds}s beforehand so nobody can front-run
                  randomness. Settlement is completely permissionless.
                </p>
                <div className="salon-inline-links">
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
                    onClick={() => copyText("drand", String(round.target_drand_round))}
                  >
                    {copiedKey === "drand" ? "Round Copied ✓" : "Copy Beacon #"}
                  </button>
                </div>
              </div>

              <div className="salon-hairline" />

              {/* Deterministic Derivation */}
              <div className="salon-section">
                <div className="salon-section-lbl">ON-CHAIN SHA-256 DERIVATION</div>
                <div className="salon-code-strip">
                  <code>seed = verify_bls_quicknet(round, sig)</code>
                  <code>hit  = uniform(seed, "zoo-jackpot-hit", r, denom)</code>
                  <code>jp   = uniform(seed, "zoo-jackpot-winner", r, N)</code>
                  <code>main = uniform(seed, "zoo-weekly-main", r, N)</code>
                  <code>mini = uniform(seed, "zoo-weekly-mini", i, N)</code>
                </div>
              </div>

              <div className="salon-hairline" />

              {/* Privacy */}
              <div className="salon-section">
                <div className="salon-section-lbl">ZERO-KNOWLEDGE PRIVACY</div>
                <p className="salon-view-prose">
                  Your entry attaches <strong>1 UltraHonk membership proof</strong> scoped to{" "}
                  <code>zoo:round:{round.round_id}</code>, proving verified humanity without linking
                  your wallet. Winnings mint directly into your shielded ANML note commitment.
                </p>
              </div>

              <div className="salon-hairline" />

              {/* Contract */}
              <div className="salon-section">
                <div className="salon-section-lbl">CONTRACT · EARTH-3 · CODE_ID 4</div>
                <button
                  type="button"
                  className="salon-contract-copy"
                  style={{ marginTop: 4 }}
                  onClick={() => copyText("contract-fair", ZOO_CONFIG.contractAddress)}
                >
                  <span className="mono-code">{ZOO_CONFIG.contractAddress}</span>
                  <span className="salon-copy-tag">
                    {copiedKey === "contract-fair" ? "Copied ✓" : "Copy"}
                  </span>
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
