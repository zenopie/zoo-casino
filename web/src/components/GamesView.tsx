import React from "react";
import { formatAnml, toBigIntSafe, type RoundSnapshot } from "../chain/lcd";

interface GamesViewProps {
  round: RoundSnapshot;
  onSelectLottery: () => void;
}

const DERBY_SILKS = ["#d6b168", "#3d9e7c", "#c85564", "#5c9ce6", "#b37cf0", "#e69645"];

export const GamesView: React.FC<GamesViewProps> = ({ round, onSelectLottery }) => {
  const totalPot =
    toBigIntSafe(round.grand_jackpot_uanml) + toBigIntSafe(round.guaranteed_pool_uanml);

  return (
    <>
      <div style={{ padding: "4px 2px 2px" }}>
        <div className="eyebrow">The Menagerie</div>
        <h1
          style={{
            margin: "4px 0 0",
            fontFamily: "var(--font-serif)",
            fontSize: 26,
            fontWeight: 600,
          }}
        >
          Salon Games
        </h1>
      </div>

      <button type="button" className="game-card" onClick={onSelectLottery}>
        <div className="baize-top-row">
          <span className="eyebrow" style={{ color: "var(--emerald-bright)" }}>
            ● Live on earth-3
          </span>
          <span className="round-chip">Round #{round.round_id}</span>
        </div>
        <div className="game-card-title">Weekly Private Lottery</div>
        <p className="game-card-desc">
          First ticket free for every verified human. Escalating ANML tiers unlock 50 sculpted
          animal medallions, burn ERTH, and settle provably via drand Quicknet.
        </p>
        <div className="gold-rule" />
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <div>
            <div className="eyebrow" style={{ fontSize: 9 }}>
              Current Total Pool
            </div>
            <div
              style={{
                fontFamily: "var(--font-serif)",
                fontSize: 20,
                fontWeight: 600,
                color: "var(--gold-light)",
                fontVariantNumeric: "tabular-nums",
              }}
            >
              {formatAnml(totalPot)} ANML
            </div>
          </div>
          <span className="round-chip" style={{ padding: "7px 12px" }}>
            Enter Salon →
          </span>
        </div>
      </button>

      <div className="game-card game-card--soon">
        <div className="baize-top-row">
          <span className="eyebrow" style={{ color: "var(--stone)" }}>
            Coming Soon
          </span>
          <span className="round-chip" style={{ opacity: 0.6 }}>
            6 Lanes
          </span>
        </div>
        <div className="game-card-title">Zoo Derby</div>
        <p className="game-card-desc">
          Six-lane shielded pari-mutuel animal races settled on drand Quicknet beacons with instant
          zero-knowledge ticket payouts.
        </p>
        <div className="silk-bars" aria-hidden="true">
          {DERBY_SILKS.map((color) => (
            <div key={color} className="silk-bar" style={{ background: color }} />
          ))}
        </div>
      </div>
    </>
  );
};
