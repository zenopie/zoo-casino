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

type MenuSection = "patronage" | "ledger" | "wallet";

interface MenuModalProps {
  initialSection?: MenuSection;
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
  initialSection = "patronage",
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
  const [section, setSection] = useState<MenuSection>(initialSection);

  const ledgerPending = toBigIntSafe(ledger.caretaker_pending_uerth);
  const livePending = caretaker?.pendingUerth ?? 0n;
  const pendingUerth = livePending > ledgerPending ? livePending : ledgerPending;
  const pendingAnmlEst =
    pendingUerth > 0n && oneAnmlUerth && oneAnmlUerth > 0n
      ? Number(pendingUerth) / Number(oneAnmlUerth)
      : null;

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-sheet" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div className="modal-title">Salon Concierge</div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        <div className="modal-body">
          <div className="segmented" role="tablist">
            <button
              type="button"
              role="tab"
              aria-selected={section === "patronage"}
              className={`segmented-btn ${section === "patronage" ? "segmented-btn--active" : ""}`}
              onClick={() => setSection("patronage")}
            >
              Patronage
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={section === "ledger"}
              className={`segmented-btn ${section === "ledger" ? "segmented-btn--active" : ""}`}
              onClick={() => setSection("ledger")}
            >
              Fairness
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={section === "wallet"}
              className={`segmented-btn ${section === "wallet" ? "segmented-btn--active" : ""}`}
              onClick={() => setSection("wallet")}
            >
              Wallet
            </button>
          </div>

          {section === "patronage" ? (
            <>
              <div className="salon-card salon-card--gold">
                <div className="card-header">
                  <span className="card-title">Caretaker Stream · Option #{ZOO_CONFIG.caretakerOptionId}</span>
                  <span className="card-subtitle">Live Subsidy</span>
                </div>
                <p className="game-card-desc" style={{ marginBottom: 12 }}>
                  Earth Network Caretaker votes stream ERTH directly to Zoo Casino. Anyone can
                  permissionlessly sweep pending ERTH into ANML (80% Grand Jackpot, 20% Minis).
                </p>
                <div className="stat-grid">
                  <div className="stat-box">
                    <div className="stat-box-val">
                      {(caretaker?.voteSharePercent ?? 0).toFixed(2)}%
                    </div>
                    <div className="stat-box-lbl">Vote Share</div>
                  </div>
                  <div className="stat-box">
                    <div className="stat-box-val">
                      {formatErth(pendingUerth)} ERTH
                    </div>
                    <div className="stat-box-lbl">
                      {pendingAnmlEst !== null
                        ? `Pending (≈ ${pendingAnmlEst.toFixed(2)} ANML)`
                        : "Pending Rewards"}
                    </div>
                  </div>
                </div>

                <button
                  type="button"
                  className="gold-cta"
                  disabled={isSweeping || pendingUerth === 0n}
                  onClick={wallet ? onClaimCaretaker : onConnect}
                >
                  {isSweeping
                    ? "Sweeping in Earth Wallet…"
                    : pendingUerth === 0n
                      ? "No Pending Caretaker Rewards"
                      : "Claim Pending Rewards → Prize Pool"}
                </button>

                <button
                  type="button"
                  className="ghost-cta"
                  style={{ marginTop: 9 }}
                  onClick={onVoteCaretaker}
                >
                  Vote for Zoo Casino in Earth Wallet
                </button>
              </div>
            </>
          ) : null}

          {section === "ledger" ? (
            <>
              <div className="stat-grid">
                <div className="stat-box">
                  <div className="stat-box-val">
                    {formatErthWhole(ledger.total_erth_burned_uerth)} ERTH
                  </div>
                  <div className="stat-box-lbl">All-Time Burned</div>
                </div>
                <div className="stat-box">
                  <div className="stat-box-val">
                    {formatAnml(ledger.total_prizes_paid_uanml)} ANML
                  </div>
                  <div className="stat-box-lbl">Prizes Paid</div>
                </div>
                <div className="stat-box">
                  <div className="stat-box-val">{ledger.total_tickets_sold.toLocaleString()}</div>
                  <div className="stat-box-lbl">Tickets Sold</div>
                </div>
                <div className="stat-box">
                  <div className="stat-box-val">
                    {formatAnml(ledger.total_caretaker_received_uanml)} ANML
                  </div>
                  <div className="stat-box-lbl">Caretaker Inflow</div>
                </div>
              </div>

              <div className="salon-card">
                <div className="card-title" style={{ marginBottom: 8 }}>
                  Zero-Knowledge & Provably Fair
                </div>
                <p className="game-card-desc" style={{ marginBottom: 10 }}>
                  Every ticket proves unique human registration via an anonymous caller-isolated
                  UltraHonk membership proof bound to a fresh blind v2 payout note. Neither the
                  chain nor Zoo Casino ever learns your wallet identity.
                </p>
                <p className="game-card-desc" style={{ marginBottom: 10 }}>
                  Draws settle deterministically using League of Entropy drand Quicknet BLS12-381
                  threshold beacons verified on-chain.
                </p>
                <div className="eyebrow" style={{ marginBottom: 4 }}>
                  Live earth-3 Contract
                </div>
                <div className="mono-code">{ZOO_CONFIG.contractAddress}</div>
              </div>
            </>
          ) : null}

          {section === "wallet" ? (
            <div className="salon-card salon-card--gold">
              <div className="card-header">
                <span className="card-title">Earth Wallet Session</span>
                <span className="card-subtitle">
                  {wallet
                    ? wallet.isInWalletBrowser
                      ? "In-Wallet Browser"
                      : "Browser Extension"
                    : "Disconnected"}
                </span>
              </div>

              {wallet ? (
                <>
                  <div className="stat-grid" style={{ marginBottom: 12 }}>
                    <div className="stat-box">
                      <div className="stat-box-val">{formatAnml(wallet.shieldedAnmlUanml)} ANML</div>
                      <div className="stat-box-lbl">Shielded ANML</div>
                    </div>
                    <div className="stat-box">
                      <div className="stat-box-val">{formatErth(wallet.shieldedErthUerth)} ERTH</div>
                      <div className="stat-box-lbl">Shielded ERTH</div>
                    </div>
                  </div>
                  <div className="card-subtitle" style={{ marginBottom: 6 }}>
                    Handle: <strong>{wallet.handle ? `@${wallet.handle}` : "Shielded"}</strong> ·{" "}
                    {wallet.registered ? "Verified Human ✓" : "Passport Not Registered"}
                  </div>
                  <div className="card-subtitle" style={{ marginBottom: 12 }}>
                    Viewing Key:{" "}
                    <strong>{wallet.fvk ? "Full Viewing Key (Active)" : wallet.ivk ? "Incoming Viewing Key" : "Not Granted"}</strong>
                  </div>
                  <div style={{ display: "flex", gap: 8 }}>
                    <button type="button" className="ghost-cta" onClick={onSyncWallet}>
                      ↻ Sync Balances
                    </button>
                    <button
                      type="button"
                      className="ghost-cta"
                      style={{ borderColor: "rgba(212, 90, 104, 0.4)", color: "#e88a94" }}
                      onClick={onDisconnect}
                    >
                      Disconnect
                    </button>
                  </div>
                </>
              ) : (
                <>
                  <p className="game-card-desc" style={{ marginBottom: 12 }}>
                    {hasProvider
                      ? "Connect Earth Wallet to claim your free Sovereign ticket, buy escalating badges, and decrypt your private Vault stubs."
                      : "No Earth Wallet provider detected in this browser. Open https://zoo.casino inside Earth Wallet's Apps tab on iOS, or install the Earth Wallet Chrome extension on desktop."}
                  </p>
                  <button type="button" className="gold-cta" style={{ marginTop: 0 }} onClick={onConnect}>
                    {hasProvider ? "Connect Earth Wallet" : "Retry Wallet Detection"}
                  </button>
                </>
              )}
            </div>
          ) : null}
        </div>
      </div>
    </div>
  );
};
