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
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-end" }}>
        <div>
          <div className="eyebrow">Private Holdings</div>
          <h1
            style={{
              margin: "4px 0 0",
              fontFamily: "var(--font-serif)",
              fontSize: 26,
              fontWeight: 600,
            }}
          >
            The Vault
          </h1>
        </div>
        <button type="button" className="round-chip" onClick={onRefresh}>
          {isScanningTickets ? "Scanning…" : "↻ Rescan"}
        </button>
      </div>

      {/* Current & All-Time Highest Badges */}
      <div className="badge-pair">
        <div className="badge-showcase-card">
          <span className="eyebrow" style={{ fontSize: 9 }}>
            Round #{round.round_id} Badge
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
            <div className="empty-state" style={{ padding: "26px 4px" }}>
              Claim your free Sovereign ticket to unlock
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
            <div className="empty-state" style={{ padding: "26px 4px" }}>
              50 collector medallions to unlock
            </div>
          )}
        </div>
      </div>

      <button type="button" className="ghost-cta" onClick={onOpenAllBadges}>
        Explore All 50 Animal Badges ({effectiveHighest}/50)
      </button>

      {/* Active Round Stubs */}
      <section className="salon-card salon-card--gold">
        <div className="card-header">
          <span className="card-title">Round #{round.round_id} Stubs</span>
          <span className="card-subtitle">
            {wallet
              ? wallet.fvk || wallet.ivk
                ? "FVK Trial-Decrypted"
                : "Viewing Key Needed"
              : "Not Connected"}
          </span>
        </div>

        {!wallet ? (
          <div className="empty-state">
            <p style={{ margin: "0 0 12px" }}>
              Connect Earth Wallet with your read-only viewing key to decrypt your anonymous
              tickets directly from the chain.
            </p>
            <button type="button" className="gold-cta" style={{ marginTop: 0 }} onClick={onConnect}>
              Connect Earth Wallet
            </button>
          </div>
        ) : myTickets.length === 0 ? (
          <div className="empty-state">
            {isScanningTickets
              ? "Decrypting encrypted round tickets locally with your viewing key…"
              : `No tickets found for Round #${round.round_id} yet.`}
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
                      Stub #{t.ticket_id} · {isFree ? "Free Entry" : `${formatAnml(t.paid_uanml)} ANML`}
                    </div>
                  </div>
                  <span className="ticket-stub-badge">{b.roman}</span>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Recent Settled Draws */}
      <section className="salon-card">
        <div className="card-header">
          <span className="card-title">Recent Settlements</span>
          <span className="card-subtitle">drand Quicknet</span>
        </div>
        {recentDraws.length === 0 ? (
          <div className="empty-state">
            Round #{round.round_id} is the first active draw on earth-3.
          </div>
        ) : (
          <div className="stub-list">
            {recentDraws.map((draw) => (
              <div key={draw.round_id} className="ticket-stub">
                <div className="ticket-stub-info">
                  <div className="ticket-stub-title">
                    Round #{draw.round_id} · {draw.jackpot_won ? "Jackpot Won" : "Rolled Over"}
                  </div>
                  <div className="ticket-stub-sub">
                    {draw.total_tickets} tickets · {draw.unique_humans} humans · drand #
                    {draw.target_drand_round}
                  </div>
                </div>
                <span className="ticket-stub-badge">
                  {formatAnml(draw.grand_jackpot_uanml)} ANML
                </span>
              </div>
            ))}
          </div>
        )}
      </section>
    </>
  );
};
