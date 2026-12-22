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
import type { ConnectedWallet } from "../wallet/earthProvider";
import { AnmlGoldMark } from "./AnmlGoldMark";

export type MenuTab = "wallet" | "math" | "fair";

interface MenuModalProps {
  initialTab: MenuTab;
  round: RoundSnapshot;
  jackpotOddsDenom: number;
  myTicketCount: number;
  highestTier: number;
  ledger: LedgerStats;
  caretaker: CaretakerStatus | null;
  oneAnmlUerth: bigint | null;
  wallet: ConnectedWallet | null;
  hasProvider: boolean;
  isSweeping: boolean;
  onClaimCaretaker: () => void;
  onVoteCaretaker: () => void;
  onConnect: () => void;
  onSyncWallet: () => void;
  onDisconnect: () => void;
  onOpenAllBadges: () => void;
  onOpenVault: () => void;
  onClose: () => void;
}

export const MenuModal: React.FC<MenuModalProps> = ({
  initialTab,
  round,
  jackpotOddsDenom,
  myTicketCount,
  highestTier,
  ledger,
  caretaker,
  oneAnmlUerth,
  wallet,
  hasProvider,
  isSweeping,
  onClaimCaretaker,
  onVoteCaretaker,
  onConnect,
  onSyncWallet,
  onDisconnect,
  onOpenAllBadges,
  onOpenVault,
  onClose,
}) => {
  const [activeTab, setActiveTab] = useState<MenuTab>(initialTab);
  const [copiedKey, setCopiedKey] = useState<string | null>(null);

  const ledgerPending = toBigIntSafe(ledger.caretaker_pending_uerth);
  const livePending = caretaker?.pendingUerth ?? 0n;
  const pendingUerth = livePending > ledgerPending ? livePending : ledgerPending;
  const pendingAnmlEst =
    pendingUerth > 0n && oneAnmlUerth && oneAnmlUerth > 0n
      ? Number(pendingUerth) / Number(oneAnmlUerth)
      : null;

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
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-sheet modal-sheet--tall" onClick={(e) => e.stopPropagation()}>
        <div className="sheet-grabber-bar" />
        <div className="modal-header">
          <div className="modal-title-row">
            <span className="brand-logo-mask brand-logo-mask--sm" aria-hidden="true" />
            <div className="modal-title">Zoo Casino</div>
          </div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        {/* 3-Tab Full Hamburger Navigation */}
        <div className="menu-tabs-wrap">
          <div className="segmented" role="tablist">
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === "wallet"}
              className={`segmented-btn ${activeTab === "wallet" ? "segmented-btn--active" : ""}`}
              onClick={() => setActiveTab("wallet")}
            >
              Wallet
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === "math"}
              className={`segmented-btn ${activeTab === "math" ? "segmented-btn--active" : ""}`}
              onClick={() => setActiveTab("math")}
            >
              Lottery Math
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === "fair"}
              className={`segmented-btn ${activeTab === "fair" ? "segmented-btn--active" : ""}`}
              onClick={() => setActiveTab("fair")}
            >
              Provably Fair
            </button>
          </div>
        </div>

        <div className="modal-body">
          {activeTab === "wallet" ? (
            <>
              {/* Wallet Card */}
              <section className="menu-card">
                <div className="menu-card-top">
                  <div className="menu-card-label">
                    <span className={`status-dot ${wallet ? "status-dot--live" : ""}`} />
                    <span>
                      {wallet ? (wallet.handle ? `@${wallet.handle}` : "Earth Wallet") : "Wallet"}
                    </span>
                  </div>
                  {wallet ? (
                    <div className="menu-inline-actions">
                      <button type="button" className="chip-btn" onClick={onSyncWallet}>
                        ↻ Sync
                      </button>
                      <button
                        type="button"
                        className="chip-btn chip-btn--danger"
                        onClick={onDisconnect}
                      >
                        Unlink
                      </button>
                    </div>
                  ) : (
                    <button type="button" className="chip-btn chip-btn--gold" onClick={onConnect}>
                      {hasProvider ? "Connect" : "Retry"}
                    </button>
                  )}
                </div>

                {wallet ? (
                  <div className="menu-bal-row">
                    <div className="menu-bal-box">
                      <div className="menu-bal-val menu-bal-val--icon">
                        <AnmlGoldMark size={15} />
                        <span>{formatAnml(wallet.shieldedAnmlUanml)}</span>
                      </div>
                      <div className="menu-bal-unit">SHIELDED ANML</div>
                    </div>
                    <div className="menu-bal-sep" />
                    <div className="menu-bal-box">
                      <div className="menu-bal-val">{formatErth(wallet.shieldedErthUerth)}</div>
                      <div className="menu-bal-unit">SHIELDED ERTH</div>
                    </div>
                  </div>
                ) : (
                  <div className="menu-hint">
                    {hasProvider
                      ? "Connect Earth Wallet for shielded entries, Vault stubs, and private payouts."
                      : "Open inside Earth Wallet's Apps tab or Chrome extension."}
                  </div>
                )}
              </section>

              {/* Caretaker Patronage Card */}
              <section className="menu-card menu-card--gold">
                <div className="menu-card-top">
                  <span className="card-title">Caretaker Subsidy</span>
                  <span className="menu-share-pill">
                    {(caretaker?.voteSharePercent ?? 0).toFixed(1)}% share
                  </span>
                </div>

                <div className="menu-pending-row">
                  <div>
                    <div className="menu-pending-val">{formatErth(pendingUerth)} ERTH</div>
                    <div className="menu-pending-sub">
                      {pendingAnmlEst !== null
                        ? `Pending · ≈ ${pendingAnmlEst.toFixed(2)} ANML (80% JP · 20% Minis)`
                        : "Pending rewards · 80% JP · 20% Minis"}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="menu-claim-btn"
                    disabled={isSweeping || pendingUerth === 0n}
                    onClick={wallet ? onClaimCaretaker : onConnect}
                  >
                    {isSweeping ? "Sweeping…" : "Claim"}
                  </button>
                </div>

                <button type="button" className="menu-row-btn" onClick={onVoteCaretaker}>
                  <span>Vote for Zoo Casino (Option #{ZOO_CONFIG.caretakerOptionId})</span>
                  <span className="menu-chevron">→</span>
                </button>
              </section>

              {/* Quick Salon Navigation */}
              <section className="menu-card">
                <div className="menu-card-top" style={{ marginBottom: 8 }}>
                  <span className="card-title">Collection & Shortcuts</span>
                </div>
                <div className="menu-stack">
                  <button type="button" className="menu-row-btn" onClick={onOpenAllBadges}>
                    <span>All 50 Animal Medallions</span>
                    <span className="menu-row-meta">{highestTier}/50 →</span>
                  </button>
                  <button type="button" className="menu-row-btn" onClick={onOpenVault}>
                    <span>My Round #{round.round_id} Vault Stubs</span>
                    <span className="menu-row-meta">{myTicketCount} held →</span>
                  </button>
                  <button
                    type="button"
                    className="menu-row-btn"
                    onClick={() => setActiveTab("math")}
                  >
                    <span>Lottery Math & Prize Splits</span>
                    <span className="menu-row-meta">{hitRateText} hit →</span>
                  </button>
                  <button
                    type="button"
                    className="menu-row-btn"
                    onClick={() => setActiveTab("fair")}
                  >
                    <span>Provably Fair · drand Quicknet</span>
                    <span className="menu-row-meta">#{round.target_drand_round} →</span>
                  </button>
                </div>
              </section>
            </>
          ) : activeTab === "math" ? (
            <>
              {/* Ticket Revenue & Caretaker Split */}
              <section className="menu-card menu-card--gold">
                <div className="menu-card-top">
                  <span className="card-title">Where Every ANML Goes</span>
                  <span className="every-round-pill">ZERO HOUSE EDGE</span>
                </div>

                <div className="math-split-bar" aria-label="70% Jackpot, 20% Minis, 10% Burn">
                  <div className="math-split-seg math-split-seg--jp" style={{ flex: 7 }} />
                  <div className="math-split-seg math-split-seg--mini" style={{ flex: 2 }} />
                  <div className="math-split-seg math-split-seg--burn" style={{ flex: 1 }} />
                </div>

                <div className="math-legend">
                  <div className="math-row">
                    <span className="math-dot math-dot--jp" />
                    <span className="math-key">Grand Jackpot</span>
                    <span className="math-val">70% of tickets · 80% of Caretaker</span>
                  </div>
                  <div className="math-row">
                    <span className="math-dot math-dot--mini" />
                    <span className="math-key">Weekly Minis</span>
                    <span className="math-val">20% of tickets · 20% of Caretaker</span>
                  </div>
                  <div className="math-row">
                    <span className="math-dot math-dot--burn" />
                    <span className="math-key">ERTH Burn</span>
                    <span className="math-val">10% swapped to ERTH & burned</span>
                  </div>
                </div>
              </section>

              {/* Grand Jackpot Odds */}
              <section className="menu-card">
                <div className="menu-card-top">
                  <span className="card-title">Grand Jackpot Odds</span>
                  <span className="menu-share-pill">{hitRateText} live</span>
                </div>

                <div className="formula-box">
                  <code>P(hit) = total_tickets / max(1,000, verified_humans)</code>
                  <div className="formula-live">
                    Round #{round.round_id}:{" "}
                    <strong>
                      {round.total_tickets.toLocaleString()} / {jackpotOddsDenom.toLocaleString()} ={" "}
                      {hitRateText}
                    </strong>
                  </div>
                </div>

                <p className="menu-prose">
                  If the Grand Jackpot does not hit, <strong>100% rolls over</strong> to next week's
                  Grand Jackpot. Every ticket has equal weight, including your free Ticket #1.
                </p>
              </section>

              {/* Guaranteed Weekly Minis */}
              <section className="menu-card">
                <div className="menu-card-top">
                  <span className="card-title">Guaranteed Weekly Minis</span>
                  <span className="card-subtitle">
                    {formatAnml(guaranteedPool)} ANML pool
                  </span>
                </div>

                <div className="stat-grid">
                  <div className="stat-box">
                    <div className="stat-box-val" style={{ color: "var(--gold-light)" }}>
                      {formatAnml(mainMini)} ANML
                    </div>
                    <div className="stat-box-lbl">Salon Prize (60%)</div>
                  </div>
                  <div className="stat-box">
                    <div className="stat-box-val" style={{ color: "var(--emerald-bright)" }}>
                      {miniSlots > 0 ? `${formatAnml(perMini)} ANML` : "—"}
                    </div>
                    <div className="stat-box-lbl">
                      {miniSlots > 0 ? `${miniSlots} Lucky Minis (40%)` : "Up to 5 Lucky Minis"}
                    </div>
                  </div>
                </div>

                <p className="menu-prose" style={{ marginTop: 10 }}>
                  Paid out <strong>every single round</strong> whenever at least 1 ticket enters:
                  60% to 1 Salon Grand Prize ticket and 40% split equally across up to 5 distinct
                  Lucky Human tickets.
                </p>
              </section>

              {/* Stepped Escalator Pricing */}
              <section className="menu-card">
                <div className="menu-card-top">
                  <span className="card-title">Stepped Escalator Pricing</span>
                  <span className="card-subtitle">Max 50 / human</span>
                </div>

                <div className="formula-box">
                  <code>
                    Ticket #1 = FREE · Ticket #n = (n − 1) × {formatAnml(basePriceUanml)} ANML
                  </code>
                </div>

                <div className="tier-sample-grid">
                  <div className="tier-sample">
                    <span>#1 Sovereign</span>
                    <strong style={{ color: "var(--emerald-bright)" }}>FREE</strong>
                  </div>
                  <div className="tier-sample">
                    <span>#2 Hare</span>
                    <strong>1 ANML</strong>
                  </div>
                  <div className="tier-sample">
                    <span>#10 Wolf</span>
                    <strong>9 ANML</strong>
                  </div>
                  <div className="tier-sample">
                    <span>#50 Dragon</span>
                    <strong>49 ANML</strong>
                  </div>
                </div>

                <p className="menu-prose" style={{ marginTop: 10 }}>
                  Anti-whale quadratic cost curve: buying all 50 medallions costs{" "}
                  <strong>1,225 ANML</strong> total and executes in{" "}
                  <strong>1 single ZK proof</strong>.
                </p>
              </section>
            </>
          ) : (
            <>
              {/* drand Quicknet Randomness */}
              <section className="menu-card menu-card--gold">
                <div className="menu-card-top">
                  <span className="card-title">drand Quicknet Beacon</span>
                  <span className="every-round-pill">BLS12-381</span>
                </div>

                <div className="stat-grid">
                  <div className="stat-box">
                    <div className="stat-box-val">#{round.target_drand_round}</div>
                    <div className="stat-box-lbl">Target Beacon</div>
                  </div>
                  <div className="stat-box">
                    <div className="stat-box-val">{drawDateStr}</div>
                    <div className="stat-box-lbl">Draw Time</div>
                  </div>
                </div>

                <p className="menu-prose" style={{ marginTop: 10 }}>
                  Round #{round.round_id} commits to future League of Entropy{" "}
                  <strong>drand Quicknet</strong> round{" "}
                  <code>#{round.target_drand_round}</code> at creation. Ticket sales lock{" "}
                  <strong>{ZOO_CONFIG.bettingLockWindowSeconds} seconds</strong> before settlement
                  so nobody can front-run the beacon.
                </p>

                <div className="menu-stack" style={{ marginTop: 10 }}>
                  <a
                    href={drandUrl}
                    target="_blank"
                    rel="noreferrer"
                    className="menu-row-btn"
                    style={{ textDecoration: "none" }}
                  >
                    <span>Verify Beacon on api.drand.sh</span>
                    <span className="menu-chevron">↗</span>
                  </a>
                  <button
                    type="button"
                    className="menu-row-btn"
                    onClick={() => copyText("drand", String(round.target_drand_round))}
                  >
                    <span className="mono-code">
                      Quicknet round #{round.target_drand_round}
                    </span>
                    <span className="card-subtitle">
                      {copiedKey === "drand" ? "Copied ✓" : "Copy"}
                    </span>
                  </button>
                </div>
              </section>

              {/* Deterministic Winner Derivation */}
              <section className="menu-card">
                <div className="menu-card-top">
                  <span className="card-title">On-Chain Winner Derivation</span>
                  <span className="card-subtitle">SHA-256</span>
                </div>

                <div className="formula-box">
                  <code>seed = verify_bls_quicknet(round, sig)</code>
                  <code>hit  = uniform(seed, "zoo-jackpot-hit", r, denom)</code>
                  <code>jp   = uniform(seed, "zoo-jackpot-winner", r, N)</code>
                  <code>main = uniform(seed, "zoo-weekly-main", r, N)</code>
                  <code>mini = uniform(seed, "zoo-weekly-mini", i, N)</code>
                </div>

                <p className="menu-prose">
                  Settlement is permissionless — anyone can submit the signed drand beacon once the
                  timer expires. Every draw can be independently recomputed from public chain state.
                </p>
              </section>

              {/* Zero-Knowledge Privacy */}
              <section className="menu-card">
                <div className="menu-card-top">
                  <span className="card-title">Zero-Knowledge Privacy</span>
                  <span className="card-subtitle">UltraHonk</span>
                </div>
                <p className="menu-prose">
                  Entries attach <strong>1 UltraHonk membership proof</strong> scoped to{" "}
                  <code>zoo:round:{round.round_id}</code>, proving verified humanity without linking
                  your wallet address. Winnings mint directly into your{" "}
                  <strong>shielded ANML note commitment</strong>.
                </p>
              </section>

              {/* Protocol Ledger & Contract */}
              <section className="menu-card">
                <div className="menu-card-top">
                  <span className="card-title">Protocol Ledger</span>
                  <span className="card-subtitle">code_id 4 · earth-3</span>
                </div>

                <div className="stat-grid">
                  <div className="stat-box">
                    <div className="stat-box-val">
                      {formatErthWhole(ledger.total_erth_burned_uerth)}
                    </div>
                    <div className="stat-box-lbl">ERTH Burned</div>
                  </div>
                  <div className="stat-box">
                    <div className="stat-box-val">
                      {formatAnml(ledger.total_prizes_paid_uanml)}
                    </div>
                    <div className="stat-box-lbl">ANML Paid</div>
                  </div>
                  <div className="stat-box">
                    <div className="stat-box-val">{ledger.total_tickets_sold.toLocaleString()}</div>
                    <div className="stat-box-lbl">Total Tickets</div>
                  </div>
                  <div className="stat-box">
                    <div className="stat-box-val">
                      {formatAnml(ledger.total_caretaker_received_uanml)}
                    </div>
                    <div className="stat-box-lbl">Caretaker ANML</div>
                  </div>
                </div>

                <button
                  type="button"
                  className="menu-row-btn"
                  style={{ marginTop: 10 }}
                  onClick={() => copyText("contract", ZOO_CONFIG.contractAddress)}
                >
                  <span className="mono-code" style={{ fontSize: 11 }}>
                    {ZOO_CONFIG.contractAddress.slice(0, 14)}…
                    {ZOO_CONFIG.contractAddress.slice(-8)}
                  </span>
                  <span className="card-subtitle">
                    {copiedKey === "contract" ? "Copied ✓" : "Copy"}
                  </span>
                </button>
              </section>
            </>
          )}
        </div>
      </div>
    </div>
  );
};
