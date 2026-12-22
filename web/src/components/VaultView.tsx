import React from "react";
import { formatAnml, type RoundSnapshot, type TicketRecord } from "../chain/lcd";
import { badgeForTier } from "../data/badges";
import type { ConnectedWallet } from "../wallet/earthProvider";

interface VaultViewProps {
  round: RoundSnapshot;
  myTickets: TicketRecord[];
  recentDraws: RoundSnapshot[];
  highestTier: number;
  wallet: ConnectedWallet | null;
  isScanningTickets: boolean;
  onConnect: () => void;
  onOpenAllBadges: () => void;
  onRefresh: () => void;
}

export const VaultView: React.FC<VaultViewProps> = ({
  round,
  myTickets,
  recentDraws,
  highestTier,
  wallet,
  isScanningTickets,
  onConnect,
  onOpenAllBadges,
  onRefresh,
}) => {
  const currentTier = myTickets.reduce((m, t) => Math.max(m, t.ticket_index), 0);
  const effectiveHighest = Math.max(currentTier, highestTier);

  const currentBadge = currentTier > 0 ? badgeForTier(currentTier) : null;
  const highestBadge = effectiveHighest > 0 ? badgeForTier(effectiveHighest) : null;

  return (
    <>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <h1
          style={{
            margin: 0,
            fontFamily: "var(--font-serif)",
            fontSize: 25,
            fontWeight: 600,
          }}
        >
          Vault
        </h1>
        <button type="button" className="round-chip" onClick={onRefresh}>
          {isScanningTickets ? "Scanning…" : "↻ Refresh"}
        </button>
      </div>

      {/* Current & All-Time Highest Badges */}
      <div className="badge-pair">
        <div className="badge-showcase-card">
          <span className="eyebrow" style={{ fontSize: 9 }}>
            Round #{round.round_id}
          </span>
          {currentBadge ? (
            <>
              <img
                src={currentBadge.imageUrl}
                alt={currentBadge.name}
                className="badge-showcase-img"
              />
              <div className="badge-showcase-name">{currentBadge.name}</div>
              <div className="badge-showcase-meta">
                Tier {currentBadge.roman} · #{currentBadge.tier}
              </div>
            </>
          ) : (
            <div className="empty-state" style={{ padding: "24px 4px" }}>
              No badge yet
            </div>
          )}
        </div>

        <div className="badge-showcase-card">
          <span className="eyebrow" style={{ fontSize: 9 }}>
            Highest Ever
          </span>
          {highestBadge ? (
            <>
              <img
                src={highestBadge.imageUrl}
                alt={highestBadge.name}
                className="badge-showcase-img"
              />
              <div className="badge-showcase-name">{highestBadge.name}</div>
              <div className="badge-showcase-meta">
                Tier {highestBadge.roman} · #{highestBadge.tier}
              </div>
            </>
          ) : (
            <div className="empty-state" style={{ padding: "24px 4px" }}>
              0 / 50 unlocked
            </div>
          )}
        </div>
      </div>

      <button type="button" className="ghost-cta" onClick={onOpenAllBadges}>
        All 50 Badges ({effectiveHighest}/50)
      </button>

      {/* Active Round Stubs */}
      <section className="salon-card salon-card--gold">
        <div className="card-header">
          <span className="card-title">Round #{round.round_id} Tickets</span>
          <span className="card-subtitle">
            {myTickets.length > 0 ? `${myTickets.length} held` : ""}
          </span>
        </div>

        {!wallet ? (
          <div className="empty-state">
            <button type="button" className="gold-cta" style={{ marginTop: 0 }} onClick={onConnect}>
              Connect Earth Wallet
            </button>
          </div>
        ) : myTickets.length === 0 ? (
          <div className="empty-state">
            {isScanningTickets ? "Scanning tickets…" : "No tickets in this round yet."}
          </div>
        ) : (
          <div className="stub-list">
            {myTickets.map((t) => {
              const b = badgeForTier(t.ticket_index);
              const isFree = t.paid_uanml === "0";
              return (
                <div key={t.ticket_id} className="ticket-stub">
                  <img src={b.imageUrl} alt={b.name} className="ticket-stub-img" />
                  <div className="ticket-stub-info">
                    <div className="ticket-stub-title">
                      #{t.ticket_index} · {b.name}
                    </div>
                    <div className="ticket-stub-sub">
                      {isFree ? "Free" : `${formatAnml(t.paid_uanml)} ANML`}
                    </div>
                  </div>
                  <span className="ticket-stub-badge">{b.roman}</span>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Past Draws (only shown once settled draws exist) */}
      {recentDraws.length > 0 ? (
        <section className="salon-card">
          <div className="card-header">
            <span className="card-title">Past Draws</span>
          </div>
          <div className="stub-list">
            {recentDraws.map((draw) => (
              <div key={draw.round_id} className="ticket-stub">
                <div className="ticket-stub-info">
                  <div className="ticket-stub-title">
                    Round #{draw.round_id} · {draw.jackpot_won ? "Won" : "Rolled"}
                  </div>
                  <div className="ticket-stub-sub">
                    {draw.total_tickets} tix · {draw.unique_humans} players
                  </div>
                </div>
                <span className="ticket-stub-badge">
                  {formatAnml(draw.grand_jackpot_uanml)} ANML
                </span>
              </div>
            ))}
          </div>
        </section>
      ) : null}
    </>
  );
};
