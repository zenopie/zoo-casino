import React from "react";
import {
  formatAnml,
  formatErthEquivalent,
  toBigIntSafe,
  type RoundSnapshot,
} from "../chain/lcd";

interface MinisModalProps {
  round: RoundSnapshot;
  oneAnmlUerth: bigint | null;
  onOpenMath: () => void;
  onClose: () => void;
}

export const MinisModal: React.FC<MinisModalProps> = ({
  round,
  oneAnmlUerth,
  onOpenMath,
  onClose,
}) => {
  const guaranteedPool = toBigIntSafe(round.guaranteed_pool_uanml);
  const miniSlots = Math.min(5, Math.max(0, round.total_tickets - 1));
  const miniTotal = miniSlots > 0 ? (guaranteedPool * 40n) / 100n : 0n;
  const perMini = miniSlots > 0 ? miniTotal / BigInt(miniSlots) : 0n;
  const mainMini = guaranteedPool - perMini * BigInt(miniSlots);

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="salon-sheet" onClick={(e) => e.stopPropagation()}>
        <div className="sheet-grabber-bar" />

        <div className="salon-sheet-top">
          <div className="wallet-identity">
            <span className="status-dot status-dot--live" />
            <span className="wallet-identity-name">Guaranteed Minis</span>
          </div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        <div className="wallet-sheet-body">
          <div className="wallet-hero-bal" style={{ paddingBottom: 16 }}>
            <div className="wallet-hero-kicker">ROUND #{round.round_id} · PAID EVERY WEEK</div>
            <div className="wallet-hero-num-row">
              <span className="wallet-hero-num">{formatAnml(guaranteedPool)}</span>
              <span className="minis-hero-unit">ANML</span>
            </div>
            {oneAnmlUerth && guaranteedPool > 0n ? (
              <div className="minis-hero-erth">
                ≈ {formatErthEquivalent(guaranteedPool, oneAnmlUerth)} ERTH · never rolls over
              </div>
            ) : (
              <div className="minis-hero-erth">Paid out every round · never rolls over</div>
            )}
          </div>

          <div className="math-split-bar" style={{ marginBottom: 14 }} aria-label="60% Salon Prize, 40% Lucky Minis">
            <div className="math-split-seg math-split-seg--jp" style={{ flex: 6 }} />
            <div className="math-split-seg math-split-seg--mini" style={{ flex: 4 }} />
          </div>

          <div className="salon-hairline" />
          <div className="wallet-ledger-row">
            <div>
              <div className="wallet-ledger-key" style={{ color: "var(--ivory)" }}>
                Salon Grand Prize · 60%
              </div>
              <div className="minis-row-sub">1 guaranteed winning ticket</div>
            </div>
            <span className="wallet-ledger-val wallet-ledger-val--gold">
              {formatAnml(mainMini)} ANML
            </span>
          </div>

          <div className="salon-hairline" />
          <div className="wallet-ledger-row">
            <div>
              <div className="wallet-ledger-key" style={{ color: "var(--ivory)" }}>
                Lucky Human Minis · 40%
              </div>
              <div className="minis-row-sub">
                {miniSlots > 0
                  ? `${miniSlots} distinct ${miniSlots === 1 ? "ticket" : "tickets"} now (scales up to 5)`
                  : "Up to 5 distinct winning tickets"}
              </div>
            </div>
            <span className="wallet-ledger-val" style={{ color: "var(--emerald-bright)" }}>
              {miniSlots > 0 ? `${formatAnml(perMini)} ANML ea` : "—"}
            </span>
          </div>

          <div className="salon-hairline" />
          <div className="wallet-ledger-row">
            <span className="wallet-ledger-key">Funded by</span>
            <span className="wallet-ledger-val">20% tickets · 20% Caretaker</span>
          </div>

          <div className="salon-hairline" />
          <p className="minis-footnote">
            Every ticket — including your free <strong>#1 Sovereign</strong> — has equal odds, and
            winning a Mini never disqualifies you from the Grand Jackpot.
          </p>

          <div className="minis-footer-row">
            <button type="button" className="salon-text-link" onClick={onOpenMath}>
              View Full Lottery Math →
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};
