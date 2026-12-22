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
import { TOTAL_BADGES, steppedTier, type EscalatorTier } from "../data/badges";
import type { ConnectedWallet } from "../wallet/earthProvider";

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
  onOpenMenu: () => void;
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
  onOpenMenu,
}) => {
  const ownedCount = myTickets.length;
  const nextTicketIndex = Math.min(TOTAL_BADGES, ownedCount + 1);
  const basePriceUanml = toBigIntSafe(round.base_price_uanml) || 1_000_000n;
  const maxQty = Math.max(1, Math.min(3, TOTAL_BADGES - ownedCount));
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

  const grandJackpot = toBigIntSafe(round.grand_jackpot_uanml);
  const guaranteedPool = toBigIntSafe(round.guaranteed_pool_uanml);
  const cd = formatCountdown(round.ends_at, nowSec);
  const roundDuration = Math.max(1, round.ends_at - round.started_at);
  const elapsedPct = Math.max(2, Math.min(100, ((nowSec - round.started_at) / roundDuration) * 100));

  const isBettingOpen =
    !round.settled && nowSec + ZOO_CONFIG.bettingLockWindowSeconds < round.ends_at;
  const isLockdown = !round.settled && !isBettingOpen && nowSec < round.ends_at;
  const isReadyToSettle = !round.settled && nowSec >= round.ends_at;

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

  const miniCount = Math.min(5, Math.max(0, round.total_tickets > 0 ? round.total_tickets - 1 : 5));
  const mainShare = miniCount === 0 ? guaranteedPool : (guaranteedPool * 60n) / 100n;
  const miniTotal = miniCount === 0 ? 0n : (guaranteedPool * 40n) / 100n;
  const perMini = miniCount > 0 ? miniTotal / BigInt(miniCount) : 0n;

  const insufficientAnml =
    Boolean(wallet) && totalUanml > 0n && wallet!.shieldedAnmlUanml < totalUanml;

  const hitRateText = formatJackpotHitRate(round.total_tickets, jackpotOddsDenom);

  const ctaLabel = (() => {
    if (!wallet) return hasProvider ? "Connect Earth Wallet" : "Open in Earth Wallet";
    if (isSubmitting) return "Confirming…";
    if (ownedCount >= TOTAL_BADGES) return "All 50 Badges Unlocked";
    if (totalUanml === 0n) return "Claim Free Ticket";
    if (clampedQty === 1) {
      return `Buy Ticket #${selectedTiers[0].ticketIndex} · ${formatAnml(totalUanml)} ANML`;
    }
    return `Buy ${clampedQty} Tickets · ${formatAnml(totalUanml)} ANML`;
  })();

  return (
    <>
      {/* Hero Grand Jackpot Baize Card — Art Deco stepped brass frame & weave */}
      <section className="baize-card">
        <div className="baize-weave" aria-hidden="true" />
        <svg
          className="deco-frame"
          viewBox="0 0 360 250"
          preserveAspectRatio="none"
          aria-hidden="true"
        >
          <path
            d="M 14 1 L 346 1 L 346 7 L 353 7 L 353 14 L 359 14 L 359 236 L 353 236 L 353 243 L 346 243 L 346 249 L 14 249 L 14 243 L 7 243 L 7 236 L 1 236 L 1 14 L 7 14 L 7 7 L 14 7 Z"
            fill="none"
            stroke="rgba(214, 177, 104, 0.52)"
            strokeWidth="0.9"
            vectorEffect="non-scaling-stroke"
          />
          <rect
            x="6"
            y="6"
            width="348"
            height="238"
            rx="4"
            fill="none"
            stroke="rgba(214, 177, 104, 0.2)"
            strokeWidth="0.6"
            vectorEffect="non-scaling-stroke"
          />
        </svg>

        <div className="baize-inner">
          <div className="baize-top-row">
            <span className="round-kicker">ROUND {round.round_id}</span>
            <span className="shielded-pill">
              <span className="shielded-dot" />
              SHIELDED
            </span>
          </div>

          <div className="jackpot-hero">
            <div className="jackpot-halo" aria-hidden="true" />
            <div className="jackpot-amount-row">
              <span className="jackpot-amount">{formatAnml(grandJackpot)}</span>
              <span className="jackpot-unit">ANML</span>
            </div>
            <div className="jackpot-sub">
              {oneAnmlUerth && grandJackpot > 0n
                ? `≈ ${formatErthEquivalent(grandJackpot, oneAnmlUerth)} ERTH  ·  +${formatAnml(guaranteedPool)} ANML Minis`
                : `+${formatAnml(guaranteedPool)} ANML Mini Pool`}
            </div>
          </div>

          {/* Hairline gold divider with centered brass diamond */}
          <div className="salon-divider" aria-hidden="true">
            <span className="salon-divider-line" />
            <span className="salon-divider-diamond" />
            <span className="salon-divider-line" />
          </div>

          {/* Clean Horological Countdown & Caretaker Footer Row */}
          <div className="baize-footer-row">
            <div>
              <div className="baize-footer-kicker">CLOSES IN</div>
              <div className="baize-countdown">
                <span>{String(cd.days).padStart(2, "0")}</span>
                <span className="baize-cd-u">d</span>
                <span className="baize-cd-sep">:</span>
                <span>{String(cd.hours).padStart(2, "0")}</span>
                <span className="baize-cd-u">h</span>
                <span className="baize-cd-sep">:</span>
                <span>{String(cd.minutes).padStart(2, "0")}</span>
                <span className="baize-cd-u">m</span>
                <span className="baize-cd-sep">:</span>
                <span>{String(cd.seconds).padStart(2, "0")}</span>
                <span className="baize-cd-u">s</span>
              </div>
            </div>

            <button
              type="button"
              className="baize-caretaker-btn"
              onClick={onOpenMenu}
            >
              <div className="baize-footer-kicker">CARETAKER ›</div>
              <div className="baize-caretaker">{caretakerRateLabel}</div>
            </button>
          </div>

          <div className="baize-progress" aria-hidden="true">
            <div className="baize-progress-fill" style={{ width: `${elapsedPct}%` }} />
          </div>
        </div>
      </section>

      {/* 3-Tile Round Metrics Strip (matches iOS SalonScreen) */}
      <section className="metrics-strip">
        <div className="metric-tile">
          <div className="metric-lbl">{ownedCount === 0 ? "TICKET #1" : "YOUR TIX"}</div>
          <div className="metric-val metric-val--emerald">
            {ownedCount === 0 ? "FREE" : `${ownedCount}`}
          </div>
          <div className="metric-sub">{ownedCount === 0 ? "1 per human" : "held"}</div>
        </div>

        <div className="metric-tile">
          <div className="metric-lbl">PLAYERS</div>
          <div className="metric-val">{round.unique_humans}</div>
          <div className="metric-sub">{round.total_tickets} tickets</div>
        </div>

        <div className="metric-tile">
          <div className="metric-lbl">HIT ODDS</div>
          <div className="metric-val metric-val--gold">{hitRateText}</div>
          <div className="metric-sub">jackpot</div>
        </div>
      </section>

      {/* Mini Prizes Split Card (matches iOS SalonScreen) */}
      <section className="salon-card">
        <div className="card-header" style={{ marginBottom: 12 }}>
          <span className="card-title">MINI PRIZES</span>
          <span className="every-round-pill">EVERY ROUND</span>
        </div>
        <div className="mini-split-grid">
          <div>
            <div className="metric-lbl">MAIN · 60%</div>
            <div className="mini-split-val mini-split-val--gold">
              {formatAnml(mainShare)} ANML
            </div>
          </div>
          <div className="mini-split-rule" />
          <div>
            <div className="metric-lbl">{Math.max(1, miniCount)} MINIS · 40%</div>
            <div className="mini-split-val">{formatAnml(perMini)} ANML ea</div>
          </div>
        </div>
        <div className="mini-split-bar" aria-hidden="true">
          <span className="mini-split-bar-main" />
          <span className="mini-split-bar-minis" />
        </div>
      </section>

      {/* Horizontal Escalator Plaques + Buy Panel (matches iOS SalonScreen) */}
      <section className="escalator-section">
        <div className="card-header" style={{ paddingInline: 2 }}>
          <span className="card-title">TICKETS · +1 ANML PER STEP</span>
          <button type="button" className="all-badges-link" onClick={onOpenAllBadges}>
            All 50 →
          </button>
        </div>

        <div className="plaque-rail">
          {escalatorTiers.map((tier) => {
            const inBundle =
              !tier.owned &&
              ownedCount < TOTAL_BADGES &&
              tier.ticketIndex >= nextTicketIndex &&
              tier.ticketIndex <= selectedMaxIdx;
            const isFree = tier.priceUanml === 0n;
            const tagText = tier.owned
              ? "HELD"
              : inBundle
                ? isFree
                  ? "FREE"
                  : tier.isNextToBuy && clampedQty === 1
                    ? "NEXT"
                    : "IN BAG"
                : null;

            return (
              <button
                key={tier.ticketIndex}
                type="button"
                className={`plaque-card ${inBundle ? "plaque-card--selected" : ""}`}
                onClick={() => {
                  onPreviewTierChange(tier.ticketIndex);
                  if (!tier.owned) {
                    const desired = Math.max(1, tier.ticketIndex - ownedCount);
                    onQuantityChange(Math.min(maxQty, desired));
                  }
                }}
              >
                <div className="plaque-top">
                  <div className="plaque-crest-wrap">
                    <span
                      className="plaque-aura"
                      style={{ background: tier.badge.glow }}
                      aria-hidden="true"
                    />
                    <img
                      src={tier.badge.imageUrl}
                      alt={tier.badge.name}
                      className="plaque-crest"
                      loading="lazy"
                    />
                  </div>
                  {tagText ? (
                    <span
                      className={`plaque-tag ${
                        tier.owned
                          ? "plaque-tag--held"
                          : isFree
                            ? "plaque-tag--free"
                            : "plaque-tag--gold"
                      }`}
                    >
                      {tagText}
                    </span>
                  ) : null}
                </div>

                <div className="plaque-name">{tier.badge.name}</div>
                <div className={`plaque-price ${isFree ? "plaque-price--free" : ""}`}>
                  {isFree ? "FREE" : `${formatAnml(tier.priceUanml)} ANML`}
                </div>
                <div className="plaque-idx">Ticket #{tier.ticketIndex}</div>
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
            {isSettling ? "Settling…" : `Settle Round #${round.round_id}`}
          </button>
        ) : isLockdown ? (
          <button type="button" className="ghost-cta" disabled>
            Awaiting Draw
          </button>
        ) : (
          <div className="acquire-panel">
            {ownedCount < TOTAL_BADGES ? (
              <div className="buy-summary-row" style={{ marginTop: 0 }}>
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

                <div className="buy-cost-block">
                  <div className="buy-cost-main">
                    {totalUanml === 0n ? "FREE" : `${formatAnml(totalUanml)} ANML`}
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
              {insufficientAnml ? `Need ${formatAnml(totalUanml)} ANML` : ctaLabel}
            </button>
          </div>
        )}
      </section>
    </>
  );
};
