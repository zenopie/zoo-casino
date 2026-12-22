import React from "react";
import { ALL_BADGES, BADGE_ERAS, type BadgeEraId } from "../data/badges";

interface AllBadgesModalProps {
  highestTier: number;
  onClose: () => void;
}

const ERA_IDS: BadgeEraId[] = [1, 2, 3, 4, 5];

export const AllBadgesModal: React.FC<AllBadgesModalProps> = ({ highestTier, onClose }) => {
  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-sheet" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div>
            <div className="modal-title">All 50 Animal Badges</div>
            <div className="card-subtitle">
              {highestTier} of 50 unlocked · Tier 1 FREE, then +1 ANML each
            </div>
          </div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        <div className="modal-body">
          {ERA_IDS.map((eraId) => {
            const meta = BADGE_ERAS[eraId];
            const badges = ALL_BADGES.filter((b) => b.era === eraId);
            return (
              <section key={eraId}>
                <div className="era-section-header">
                  <span className="eyebrow" style={{ color: meta.accent }}>
                    Era {meta.roman} · {meta.name}
                  </span>
                  <span className="card-subtitle" style={{ fontSize: 10.5 }}>
                    {meta.subtitle}
                  </span>
                </div>
                <div className="era-grid">
                  {badges.map((b) => {
                    const unlocked = b.tier <= highestTier;
                    const priceText = b.tier === 1 ? "FREE" : `${b.tier - 1}`;
                    return (
                      <div
                        key={b.tier}
                        className={`era-cell ${unlocked ? "era-cell--unlocked" : ""}`}
                        title={`#${b.tier} ${b.name} (${b.tier === 1 ? "FREE" : `${b.tier - 1} ANML`})`}
                      >
                        <img
                          src={b.imageUrl}
                          alt={b.name}
                          className={unlocked ? "" : "badge-img--locked"}
                          loading="lazy"
                        />
                        <div className="era-cell-name">{b.name}</div>
                        <div className="era-cell-price">
                          {b.tier === 1 ? "FREE" : `${priceText} ANML`}
                        </div>
                      </div>
                    );
                  })}
                </div>
              </section>
            );
          })}
        </div>
      </div>
    </div>
  );
};
