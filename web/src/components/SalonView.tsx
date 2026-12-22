import React from "react";
import {
  ZOO_CONFIG,
  formatAnml,
  formatCountdown,
  formatErthEquivalent,
  formatOdds,
  toBigIntSafe,
  type CaretakerStatus,
  type RoundSnapshot,
  type TicketRecord,
} from "../chain/lcd";
import { TOTAL_BADGES, steppedTier, type EscalatorTier } from "../data/badges";
import type { ConnectedWallet } from "../wallet/earthProvider";

interface SalonViewProps {
  round: RoundSnapshot;
  myTickets: TicketRecord[];
  oneAnmlUerth: bigint | null;
  caretaker: CaretakerStatus | null;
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
}

export const SalonView: React.FC<SalonViewProps> = ({
  round,
  myTickets,
  oneAnmlUerth,
  caretaker,
  wallet,
  hasProvider,
  nowSec,
  quantity,
  onQuantityChange,
  previewTierIdx,
  onPreviewTierChange,
  isSubmitting,
  isSettling,
  onConnect,
  onBuyTickets,
  onSettleRound,
  onOpenAllBadges,
}) => {
  const ownedCount = myTickets.length;
  const nextTicketIndex = Math.min(TOTAL_BADGES, ownedCount + 1);
  const basePriceUanml = toBigIntSafe(round.base_price_uanml) || 1_000_000n;
  const maxQty = Math.max(1, Math.min(3, TOTAL_BADGES - ownedCount));
  const clampedQty = Math.min(Math.max(1, quantity), maxQty);

  // Next 4 upcoming badges in the ticket shop (slides forward as you unlock).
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
  const totalBurnUanml = selectedTiers.reduce((acc, t) => acc + t.burnUanml, 0n);
  const selectedMaxIdx = selectedTiers[selectedTiers.length - 1]?.ticketIndex ?? nextTicketIndex;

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

  const insufficientAnml =
    Boolean(wallet) && totalUanml > 0n && wallet!.shieldedAnmlUanml < totalUanml;

  const previewTier =
    escalatorTiers.find((t) => t.ticketIndex === previewTierIdx) ?? escalatorTiers[0];

  const ctaLabel = (() => {
    if (!wallet) return hasProvider ? "Connect Earth Wallet" : "Open in Earth Wallet";
    if (isSubmitting) return "Confirming in Earth Wallet…";
    if (ownedCount >= TOTAL_BADGES) return "All 50 Badges Unlocked";
    if (totalUanml === 0n) return "Claim Free Ticket #1 · Sovereign";
    if (clampedQty === 1) {
      return `Buy Ticket #${selectedTiers[0].ticketIndex} · ${formatAnml(totalUanml)} ANML`;
    }
    return `Buy ${clampedQty} Tickets · ${formatAnml(totalUanml)} ANML`;
  })();

  return (
    <>
      {/* Hero Grand Jackpot Baize Card */}
      <section className="baize-card">
        <div className="baize-top-row">
          <span className="eyebrow">Weekly Private Lottery</span>
          <span className="round-chip">Round #{round.round_id}</span>
        </div>

        <div className="jackpot-hero">
          <div className="jackpot-label">Grand Jackpot</div>
          <div>
            <span className="jackpot-amount">{formatAnml(grandJackpot)}</span>
            <span className="jackpot-unit">ANML</span>
          </div>
          {oneAnmlUerth ? (
            <div className="jackpot-sub">
              ≈ {formatErthEquivalent(grandJackpot, oneAnmlUerth)} ERTH at Pool 1 spot
            </div>
          ) : null}
          {caretakerHourlyAnml > 0 ? (
            <div className="caretaker-ticker">
              <span>✦</span>
              <span>
                +{caretakerHourlyAnml >= 1 ? caretakerHourlyAnml.toFixed(2) : caretakerHourlyAnml.toFixed(4)} ANML/hr from Caretaker
              </span>
            </div>
          ) : null}
        </div>

        <div className="gold-rule" />

        <div className="countdown-strip" aria-label="Draw countdown">
          <div className="countdown-cell">
            <div className="countdown-num">{String(cd.days).padStart(2, "0")}</div>
            <div className="countdown-lbl">Days</div>
          </div>
          <div className="countdown-cell">
            <div className="countdown-num">{String(cd.hours).padStart(2, "0")}</div>
            <div className="countdown-lbl">Hours</div>
          </div>
          <div className="countdown-cell">
            <div className="countdown-num">{String(cd.minutes).padStart(2, "0")}</div>
            <div className="countdown-lbl">Min</div>
          </div>
          <div className="countdown-cell">
            <div className="countdown-num">{String(cd.seconds).padStart(2, "0")}</div>
            <div className="countdown-lbl">Sec</div>
          </div>
        </div>

        <div className="meta-trio">
          <div className="meta-pill">
            <div className="meta-pill-val meta-pill-val--emerald">
              {ownedCount === 0 ? "FREE" : `${ownedCount} Held`}
            </div>
            <div className="meta-pill-lbl">
              {ownedCount === 0 ? "Ticket #1" : "Your Stubs"}
            </div>
          </div>
          <div className="meta-pill">
            <div className="meta-pill-val">
              {round.unique_humans} / {round.total_tickets}
            </div>
            <div className="meta-pill-lbl">Humans / Tix</div>
          </div>
          <div className="meta-pill">
            <div className="meta-pill-val">
              {formatOdds(ownedCount, round.total_tickets, ownedCount === 0 ? clampedQty : 0)}
            </div>
            <div className="meta-pill-lbl">
              {ownedCount === 0 ? "Est. Odds" : "Win Odds"}
            </div>
          </div>
        </div>
      </section>

      {/* Guaranteed Mini Prizes Card */}
      <section className="salon-card">
        <div className="card-header">
          <span className="card-title">Guaranteed Weekly Prizes</span>
          <span className="card-subtitle">Paid every draw</span>
        </div>
        <div className="mini-pool-row">
          <div className="mini-pool-amount">
            {formatAnml(guaranteedPool)}
            <span>ANML</span>
          </div>
          <span className="card-subtitle">10% burned · 70% jackpot · 20% minis</span>
        </div>
        <div className="split-bar">
          <div className="split-bar-main" />
          <div className="split-bar-minis" />
        </div>
        <div className="split-legend">
          <span>60% Top Weekly Winner</span>
          <span>40% Mini Winners</span>
        </div>
      </section>

      {/* Next-4-Badges Escalator & Ticket Entry */}
      <section className="salon-card salon-card--gold">
        <div className="card-header">
          <span className="card-title">Next Badges</span>
          <button type="button" className="card-subtitle" onClick={onOpenAllBadges}>
            All 50 Badges →
          </button>
        </div>

        <div className="escalator-rail">
          {escalatorTiers.map((tier) => {
            const isIncluded =
              ownedCount < TOTAL_BADGES &&
              tier.ticketIndex >= nextTicketIndex &&
              tier.ticketIndex <= selectedMaxIdx;
            const isSelected = previewTier.ticketIndex === tier.ticketIndex;
            return (
              <button
                key={tier.ticketIndex}
                type="button"
                className={`badge-tile ${isSelected ? "badge-tile--selected" : ""} ${
                  isIncluded ? "badge-tile--included" : ""
                }`}
                onClick={() => onPreviewTierChange(tier.ticketIndex)}
              >
                <span className="badge-tile-tier">#{tier.ticketIndex}</span>
                <div className="badge-img-wrap">
                  <img
                    src={tier.badge.imageUrl}
                    alt={tier.badge.name}
                    className="badge-img"
                    loading="lazy"
                  />
                </div>
                <div className="badge-tile-name">{tier.badge.name}</div>
                <div
                  className={`badge-tile-price ${
                    tier.priceUanml === 0n ? "badge-tile-price--free" : ""
                  }`}
                >
                  {tier.priceUanml === 0n ? "FREE" : `${formatAnml(tier.priceUanml)} ANML`}
                </div>
              </button>
            );
          })}
        </div>

        {isReadyToSettle ? (
          <button
            type="button"
            className="emerald-cta"
            disabled={isSettling || !wallet}
            onClick={wallet ? onSettleRound : onConnect}
          >
            {isSettling ? "Fetching drand Quicknet Beacon…" : `Settle Round #${round.round_id}`}
          </button>
        ) : isLockdown ? (
          <button type="button" className="ghost-cta" disabled>
            Betting Locked · Awaiting drand Draw
          </button>
        ) : (
          <>
            {ownedCount < TOTAL_BADGES ? (
              <div className="buy-summary-row">
                <div>
                  <div className="eyebrow" style={{ marginBottom: 4 }}>
                    Tickets (Max 3 / Tx)
                  </div>
                  <div className="qty-stepper">
                    <button
                      type="button"
                      className="qty-btn"
                      disabled={clampedQty <= 1}
                      onClick={() => onQuantityChange(clampedQty - 1)}
                      aria-label="Decrease quantity"
                    >
                      −
                    </button>
                    <span className="qty-val">{clampedQty}</span>
                    <button
                      type="button"
                      className="qty-btn"
                      disabled={clampedQty >= maxQty}
                      onClick={() => onQuantityChange(clampedQty + 1)}
                      aria-label="Increase quantity"
                    >
                      +
                    </button>
                  </div>
                </div>

                <div className="buy-cost-block">
                  <div className="buy-cost-main">
                    {totalUanml === 0n ? "FREE" : `${formatAnml(totalUanml)} ANML`}
                  </div>
                  <div className="buy-cost-sub">
                    {totalBurnUanml > 0n
                      ? `${formatAnml(totalBurnUanml)} ANML burned → ERTH`
                      : "Verified human free entry"}
                  </div>
                </div>
              </div>
            ) : null}

            <button
              type="button"
              className="gold-cta"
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
              {insufficientAnml
                ? `Need ${formatAnml(totalUanml)} Shielded ANML`
                : ctaLabel}
            </button>

            <div className="privacy-footnote">
              100% anonymous entry · Zero-knowledge passport proof · Blind shielded payout note
            </div>
          </>
        )}
      </section>
    </>
  );
};
