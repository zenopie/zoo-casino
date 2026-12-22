import React from "react";
import { formatAnml } from "../chain/lcd";
import { badgeForTier } from "../data/badges";

export interface AcquiredEvent {
  roundId: number;
  highestTicketIndex: number;
  count: number;
  paidUanml: bigint;
  txHash: string;
}

interface TicketAcquiredModalProps {
  event: AcquiredEvent;
  onClose: () => void;
  onViewVault: () => void;
}

export const TicketAcquiredModal: React.FC<TicketAcquiredModalProps> = ({
  event,
  onClose,
  onViewVault,
}) => {
  const badge = badgeForTier(event.highestTicketIndex);
  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-sheet" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div className="modal-title">Entry Sealed</div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>
        <div className="modal-body" style={{ alignItems: "center", textAlign: "center" }}>
          <div className="eyebrow">Round #{event.roundId} · Anonymous Entry Confirmed</div>
          <img
            src={badge.imageUrl}
            alt={badge.name}
            style={{
              width: 112,
              height: 112,
              objectFit: "contain",
              filter: "drop-shadow(0 12px 22px rgba(0,0,0,0.8))",
              margin: "6px 0",
            }}
          />
          <div style={{ fontFamily: "var(--font-serif)", fontSize: 24, fontWeight: 600 }}>
            {badge.name}
          </div>
          <div className="card-subtitle">
            {event.count === 1
              ? `Ticket #${event.highestTicketIndex}`
              : `${event.count} Tickets up to #${event.highestTicketIndex}`}{" "}
            · {event.paidUanml === 0n ? "FREE" : `${formatAnml(event.paidUanml)} ANML`}
          </div>
          {event.txHash ? (
            <div className="mono-code" style={{ maxWidth: 320 }}>
              TX {event.txHash.slice(0, 14)}…{event.txHash.slice(-10)}
            </div>
          ) : null}
          <button type="button" className="gold-cta" onClick={onViewVault}>
            View Stubs in The Vault
          </button>
        </div>
      </div>
    </div>
  );
};
