import React, { useState } from "react";
import {
  ZOO_CONFIG,
  formatAnml,
  formatErth,
  formatErthWhole,
  toBigIntSafe,
  type CaretakerStatus,
  type LedgerStats,
} from "../chain/lcd";
import type { ConnectedWallet } from "../wallet/earthProvider";

interface MenuModalProps {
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
  onClose: () => void;
}

export const MenuModal: React.FC<MenuModalProps> = ({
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
  onClose,
}) => {
  const [copiedContract, setCopiedContract] = useState(false);

  const ledgerPending = toBigIntSafe(ledger.caretaker_pending_uerth);
  const livePending = caretaker?.pendingUerth ?? 0n;
  const pendingUerth = livePending > ledgerPending ? livePending : ledgerPending;
  const pendingAnmlEst =
    pendingUerth > 0n && oneAnmlUerth && oneAnmlUerth > 0n
      ? Number(pendingUerth) / Number(oneAnmlUerth)
      : null;

  const copyContract = () => {
    void navigator.clipboard?.writeText(ZOO_CONFIG.contractAddress);
    setCopiedContract(true);
    window.setTimeout(() => setCopiedContract(false), 1600);
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-sheet" onClick={(e) => e.stopPropagation()}>
        <div className="sheet-grabber-bar" />
        <div className="modal-header">
          <div className="modal-title">Menu</div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        <div className="modal-body">
          {/* Wallet Card */}
          <section className="menu-card">
            <div className="menu-card-top">
              <div className="menu-card-label">
                <span className={`status-dot ${wallet ? "status-dot--live" : ""}`} />
                <span>{wallet ? (wallet.handle ? `@${wallet.handle}` : "Earth Wallet") : "Wallet"}</span>
              </div>
              {wallet ? (
                <div className="menu-inline-actions">
                  <button type="button" className="chip-btn" onClick={onSyncWallet}>
                    ↻ Sync
                  </button>
                  <button type="button" className="chip-btn chip-btn--danger" onClick={onDisconnect}>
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
                    <img src="/anml-logo.png" alt="ANML" className="menu-anml-icon" />
                    <span>{formatAnml(wallet.shieldedAnmlUanml)}</span>
                  </div>
                  <div className="menu-bal-unit">ANML</div>
                </div>
                <div className="menu-bal-sep" />
                <div className="menu-bal-box">
                  <div className="menu-bal-val">{formatErth(wallet.shieldedErthUerth)}</div>
                  <div className="menu-bal-unit">ERTH</div>
                </div>
              </div>
            ) : (
              <div className="menu-hint">
                {hasProvider
                  ? "Connect Earth Wallet for shielded entries and Vault stubs."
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
                    ? `Pending · ≈ ${pendingAnmlEst.toFixed(2)} ANML`
                    : "Pending rewards"}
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

          {/* Protocol Ledger & Provably Fair */}
          <section className="menu-card">
            <div className="menu-card-top">
              <span className="card-title">Protocol Ledger</span>
              <span className="card-subtitle">drand Quicknet</span>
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

            <button type="button" className="menu-row-btn" style={{ marginTop: 10 }} onClick={copyContract}>
              <span className="mono-code" style={{ fontSize: 11 }}>
                {ZOO_CONFIG.contractAddress.slice(0, 14)}…{ZOO_CONFIG.contractAddress.slice(-8)}
              </span>
              <span className="card-subtitle">{copiedContract ? "Copied ✓" : "Copy"}</span>
            </button>
          </section>
        </div>
      </div>
    </div>
  );
};
