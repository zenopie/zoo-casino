import React from "react";
import {
  ZOO_CONFIG,
  formatAnml,
  formatCountdown,
  formatErthEquivalent,
  formatJackpotHitRate,
  toBigIntSafe,
  type CaretakerStatus,
  type RoundSnapshot,
  type TicketRecord,
} from "../chain/lcd";
import { TOTAL_BADGES, badgeForTier, steppedTier, type EscalatorTier } from "../data/badges";
import type { ConnectedWallet } from "../wallet/earthProvider";
import { AnmlGoldMark } from "./AnmlGoldMark";
import type { InfoSheetKind } from "./InfoSheet";

interface SalonViewProps {
  round: RoundSnapshot;
  myTickets: TicketRecord[];
  oneAnmlUerth: bigint | null;
  caretaker: CaretakerStatus | null;
  jackpotOddsDenom: number;
  wallet: ConnectedWallet | null;
  hasProvider: boolean;
  nowSec: number;
  quantity: number;
  onQuantityChange: (q: number) => void;
  previewTierIdx: number;
  onPreviewTierChange: (idx: number) => void;
  isSubmitting: boolean;
  isSettling: boolean;
  onConnect: () => void;
  onBuyTickets: (tiers: EscalatorTier[], totalUanml: bigint) => void;
  onSettleRound: () => void;
  onOpenAllBadges: () => void;
  onOpenWallet: () => void;
  onOpenMinis: () => void;
  onOpenInfo: (kind: InfoSheetKind) => void;
}

export const SalonView: React.FC<SalonViewProps> = ({
  round,
  myTickets,
  oneAnmlUerth,
  caretaker,
  jackpotOddsDenom,
  wallet,
  hasProvider,
  nowSec,
  quantity,
  onQuantityChange,
  onPreviewTierChange,
  isSubmitting,
  isSettling,
  onConnect,
  onBuyTickets,
  onSettleRound,
  onOpenAllBadges,
  onOpenWallet,
  onOpenMinis,
  onOpenInfo,
}) => {
  const ownedCount = myTickets.length;
  const nextTicketIndex = Math.min(TOTAL_BADGES, ownedCount + 1);
  const basePriceUanml = toBigIntSafe(round.base_price_uanml) || 1_000_000n;
  // Single-proof batching supports 1..=50 tickets in ONE transaction.
  const maxQty = Math.max(1, TOTAL_BADGES - ownedCount);
  const clampedQty = Math.min(Math.max(1, quantity), maxQty);

  const startIdx = ownedCount >= TOTAL_BADGES ? Math.max(1, TOTAL_BADGES - 3) : nextTicketIndex;
  const endIdx = Math.min(TOTAL_BADGES, startIdx + 3);
  const escalatorTiers: EscalatorTier[] = [];
  for (let i = startIdx; i <= endIdx; i++) {
    escalatorTiers.push(steppedTier(basePriceUanml, i, ownedCount));
  }

  const selectedTiers: EscalatorTier[] = [];
  for (let i = nextTicketIndex; i < nextTicketIndex + clampedQty && i <= TOTAL_BADGES; i++) {
    selectedTiers.push(steppedTier(basePriceUanml, i, ownedCount));
  }
  const totalUanml = selectedTiers.reduce((acc, t) => acc + t.priceUanml, 0n);
  const selectedMaxIdx = selectedTiers[selectedTiers.length - 1]?.ticketIndex ?? nextTicketIndex;
  const heroBadge = badgeForTier(ownedCount >= TOTAL_BADGES ? TOTAL_BADGES : selectedMaxIdx);

  const grandJackpot = toBigIntSafe(round.grand_jackpot_uanml);
  const guaranteedPool = toBigIntSafe(round.guaranteed_pool_uanml);
  const cd = formatCountdown(round.ends_at, nowSec);

  const isBettingOpen =
    !round.settled && nowSec + ZOO_CONFIG.bettingLockWindowSeconds < round.ends_at;
  const isLockdown = !round.settled && !isBettingOpen && nowSec < round.ends_at;
  const isReadyToSettle = !round.settled && nowSec >= round.ends_at;

  const caretakerHourlyAnml =
    caretaker && caretaker.hourlyErth > 0 && oneAnmlUerth && oneAnmlUerth > 0n
      ? caretaker.hourlyErth / (Number(oneAnmlUerth) / 1_000_000)
      : 0;

  const caretakerShort =
    caretakerHourlyAnml <= 0
      ? "+0/hr"
      : caretakerHourlyAnml >= 10
        ? `+${caretakerHourlyAnml.toFixed(1)}/hr`
        : `+${caretakerHourlyAnml.toFixed(2)}/hr`;

  const insufficientAnml =
    Boolean(wallet) && totalUanml > 0n && wallet!.shieldedAnmlUanml < totalUanml;

  const hitRateText = formatJackpotHitRate(round.total_tickets, jackpotOddsDenom);

  const stubIndexLabel =
    clampedQty === 1
      ? `#${String(nextTicketIndex).padStart(2, "0")}`
      : `#${nextTicketIndex}–${selectedMaxIdx}`;

  const stubPriceLabel = totalUanml === 0n ? "FREE" : `${formatAnml(totalUanml)} ANML`;

  const ctaLabel = (() => {
    if (!wallet) return hasProvider ? "Connect Earth Wallet" : "Open in Earth Wallet";
    if (isSubmitting) return "Confirming…";
    if (ownedCount >= TOTAL_BADGES) return "All 50 Badges Unlocked";
    if (totalUanml === 0n) return "Claim Free Ticket";
    if (clampedQty === 1) {
      return `Buy Ticket #${nextTicketIndex} · ${formatAnml(totalUanml)} ANML`;
    }
    return `Buy ${clampedQty} Tickets · ${formatAnml(totalUanml)} ANML`;
  })();

  const compactCountdown =
    cd.days > 0
      ? `${String(cd.days).padStart(2, "0")}d ${String(cd.hours).padStart(2, "0")}h ${String(cd.minutes).padStart(2, "0")}m`
      : `${String(cd.hours).padStart(2, "0")}h ${String(cd.minutes).padStart(2, "0")}m ${String(cd.seconds).padStart(2, "0")}s`;

  const sunburstRays = Array.from({ length: 17 }, (_, i) => {
    const deg = -168 + i * 9.75;
    const rad = (deg * Math.PI) / 180;
    const major = i % 2 === 0;
    const r1 = 38;
    const r2 = major ? 132 : 98;
    return {
      x1: 180 + r1 * Math.cos(rad),
      y1: 120 + r1 * Math.sin(rad),
      x2: 180 + r2 * Math.cos(rad),
      y2: 120 + r2 * Math.sin(rad),
      major,
    };
  });

  return (
    <div className="stage-screen">
      {/* Direction C: Art Deco Sunburst Crest + 3-Column Unboxed Ribbon */}
      <section className="stage-hero stage-hero--deco">
        <svg
          className="deco-sunburst"
          viewBox="0 0 360 132"
          fill="none"
          aria-hidden="true"
        >
          <defs>
            <radialGradient id="decoRayGrad" cx="50%" cy="92%" r="72%">
              <stop offset="0%" stopColor="#f2e2ba" stopOpacity="0.34" />
              <stop offset="55%" stopColor="#d6b168" stopOpacity="0.14" />
              <stop offset="100%" stopColor="#d6b168" stopOpacity="0" />
            </radialGradient>
          </defs>
          {sunburstRays.map((ray, idx) => (
            <line
              key={idx}
              x1={ray.x1}
              y1={ray.y1}
              x2={ray.x2}
              y2={ray.y2}
              stroke="url(#decoRayGrad)"
              strokeWidth={ray.major ? 1.1 : 0.75}
              strokeLinecap="round"
            />
          ))}
        </svg>

        <div className="deco-kicker-ribbon">
          <span className="deco-rule deco-rule--left" aria-hidden="true" />
          <span className="deco-diamond" aria-hidden="true" />
          <span className="stage-kicker">ROUND {round.round_id} · JACKPOT</span>
          <span className="deco-diamond" aria-hidden="true" />
          <span className="deco-rule deco-rule--right" aria-hidden="true" />
        </div>

        <div className="stage-amount-row">
          <span className="stage-amount">{formatAnml(grandJackpot)}</span>
          <span className="stage-unit">ANML</span>
        </div>

        {oneAnmlUerth && grandJackpot > 0n ? (
          <div className="deco-erth-sub">
            ≈ {formatErthEquivalent(grandJackpot, oneAnmlUerth)} ERTH
          </div>
        ) : (
          <div className="deco-erth-sub">100% rollover until hit</div>
        )}

        <div className="deco-ribbon-rule" aria-hidden="true" />

        <div className="deco-metrics-row">
          <button
            type="button"
            className="deco-metric-col deco-metric-btn"
            onClick={() => onOpenInfo("fair")}
          >
            <span className="deco-metric-lbl">CLOSES IN ›</span>
            <span className="deco-metric-val">{compactCountdown}</span>
          </button>

          <span className="deco-col-tick" aria-hidden="true" />

          <button
            type="button"
            className="deco-metric-col deco-metric-btn"
            onClick={onOpenMinis}
          >
            <span className="deco-metric-lbl">MINIS ›</span>
            <span className="deco-metric-val deco-metric-val--gold">
              +{formatAnml(guaranteedPool)} ANML
            </span>
          </button>

          <span className="deco-col-tick" aria-hidden="true" />

          <div className="deco-metric-col">
            <span className="deco-metric-lbl">ODDS · FLOW</span>
            <span className="deco-metric-val deco-metric-split">
              <button
                type="button"
                className="deco-inline-btn"
                onClick={() => onOpenInfo("math")}
              >
                {hitRateText}
              </button>
              <span className="stage-sep">·</span>
              <button
                type="button"
                className="deco-inline-btn deco-inline-btn--emerald"
                onClick={() => onOpenInfo("caretaker")}
              >
                {caretakerShort}
              </button>
            </span>
          </div>
        </div>
      </section>

      {/* Right Column on Desktop (display: contents on Mobile so layout is 100% unchanged) */}
      <div className="stage-ticket-col">
      {/* Centerpiece — Bespoke Monte Carlo Bearer Ticket with Sculpted Badge On Top */}
      <section className="ticket-stage">
        <div className="ticket-pedestal-glow" aria-hidden="true" />
        <div className="ticket-object">
          <img
            src="/zoo-ticket.webp"
            alt="Zoo Casino Lottery Ticket"
            className="ticket-art"
          />

          {/* Sculpted 3D Medallion resting right inside the brass guilloché wreath */}
          <div className="ticket-badge-bay">
            <span
              className="ticket-badge-aura"
              style={{ background: heroBadge.glow }}
              aria-hidden="true"
            />
            <img
              src={heroBadge.imageUrl}
              alt={heroBadge.name}
              className="ticket-badge-img"
            />
          </div>

          {/* Engraved right stub typography directly on the velvet ticket stub */}
          <div className="ticket-stub-overlay">
            <div className="ticket-stub-no">{stubIndexLabel}</div>
            <div
              className={`ticket-stub-price ${
                totalUanml === 0n ? "ticket-stub-price--free" : ""
              }`}
            >
              {stubPriceLabel}
            </div>
            <div className="ticket-stub-round">R{round.round_id}</div>
          </div>
        </div>

        <div className="ticket-caption">
          <div className="ticket-caption-name">{heroBadge.name}</div>
          <div className="ticket-caption-sub">
            {ownedCount >= TOTAL_BADGES
              ? "All 50 Medallions Collected"
              : clampedQty === 1
                ? `Ticket #${nextTicketIndex} · ${totalUanml === 0n ? "FREE" : `${formatAnml(totalUanml)} ANML`}`
                : `${clampedQty} Tickets (#${nextTicketIndex}–#${selectedMaxIdx}) · ${formatAnml(totalUanml)} ANML`}
          </div>
        </div>
      </section>

      {/* Unboxed Medallion Strip — Floating Coins Directly on Obsidian */}
      <section className="coin-selector">
        <div className="coin-strip">
          {escalatorTiers.map((tier) => {
            const isSelected =
              !tier.owned &&
              ownedCount < TOTAL_BADGES &&
              tier.ticketIndex >= nextTicketIndex &&
              tier.ticketIndex <= selectedMaxIdx;
            return (
              <button
                key={tier.ticketIndex}
                type="button"
                className={`coin-dot-btn ${isSelected ? "coin-dot-btn--active" : ""}`}
                onClick={() => {
                  onPreviewTierChange(tier.ticketIndex);
                  if (!tier.owned) {
                    const desired = Math.max(1, tier.ticketIndex - ownedCount);
                    onQuantityChange(Math.min(maxQty, desired));
                  }
                }}
                aria-label={`Select up to ${tier.badge.name}`}
              >
                <img
                  src={tier.badge.imageUrl}
                  alt={tier.badge.name}
                  className="coin-dot-img"
                />
                <span className="coin-dot-lbl">
                  {tier.priceUanml === 0n ? "FREE" : `${formatAnml(tier.priceUanml)}`}
                </span>
              </button>
            );
          })}
          <button
            type="button"
            className="coin-all-btn"
            onClick={onOpenAllBadges}
            aria-label="View all 50 badges"
          >
            <span>50</span>
            <small>ALL</small>
          </button>
        </div>
      </section>

      {/* Clean Bottom Action Row — Option D Quiet Brushed-Gold Balance Line + Pill CTA */}
      <section className="stage-actions">
        <button
          type="button"
          className="stage-balance-line"
          onClick={() => (wallet ? onOpenWallet() : onConnect())}
        >
          {wallet ? (
            <>
              <span className="stage-balance-lbl">Balance</span>
              <AnmlGoldMark size={13} />
              <span className="stage-balance-val">{formatAnml(wallet.shieldedAnmlUanml)}</span>
              <span className="stage-balance-unit">ANML ›</span>
            </>
          ) : (
            <>
              <AnmlGoldMark size={13} />
              <span className="stage-balance-lbl">Shielded ANML</span>
              <span className="stage-balance-unit">Connect ›</span>
            </>
          )}
        </button>

        {isReadyToSettle ? (
          <button
            type="button"
            className="emerald-cta"
            style={{ marginTop: 0, borderRadius: 999 }}
            disabled={isSettling || !wallet}
            onClick={wallet ? onSettleRound : onConnect}
          >
            {isSettling ? "Settling…" : `Settle Round #${round.round_id}`}
          </button>
        ) : isLockdown ? (
          <button type="button" className="ghost-cta" style={{ borderRadius: 999 }} disabled>
            Awaiting Draw
          </button>
        ) : (
          <div className="stage-cta-row">
            {ownedCount < TOTAL_BADGES ? (
              <div className="stage-qty-pill">
                <button
                  type="button"
                  className="stage-qty-btn"
                  disabled={clampedQty <= 1}
                  onClick={() => onQuantityChange(clampedQty - 1)}
                  aria-label="Decrease tickets"
                >
                  −
                </button>
                <span className="stage-qty-val">{clampedQty}</span>
                <button
                  type="button"
                  className="stage-qty-btn"
                  disabled={clampedQty >= maxQty}
                  onClick={() => onQuantityChange(clampedQty + 1)}
                  aria-label="Increase tickets"
                >
                  +
                </button>
              </div>
            ) : null}

            <button
              type="button"
              className="gold-cta stage-gold-cta"
              disabled={
                isSubmitting ||
                ownedCount >= TOTAL_BADGES ||
                (Boolean(wallet) && insufficientAnml)
              }
              onClick={() => {
                if (!wallet) {
                  onConnect();
                } else {
                  onBuyTickets(selectedTiers, totalUanml);
                }
              }}
            >
              {insufficientAnml ? `Need ${formatAnml(totalUanml)} ANML` : ctaLabel}
            </button>
          </div>
        )}
      </section>
      </div>
    </div>
  );
};
