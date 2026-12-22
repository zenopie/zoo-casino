import React from "react";
import { formatAnml, formatErth, type RoundSnapshot } from "../chain/lcd";
import type { ConnectedWallet } from "../wallet/earthProvider";
import { AnmlGoldMark } from "./AnmlGoldMark";

interface WalletModalProps {
  round: RoundSnapshot;
  myTicketCount: number;
  wallet: ConnectedWallet | null;
  hasProvider: boolean;
  onConnect: () => void;
  onSyncWallet: () => void;
  onDisconnect: () => void;
  onOpenVault: () => void;
  onClose: () => void;
}

export const WalletModal: React.FC<WalletModalProps> = ({
  round,
  myTicketCount,
  wallet,
  hasProvider,
  onConnect,
  onSyncWallet,
  onDisconnect,
  onOpenVault,
  onClose,
}) => {
  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="salon-sheet" onClick={(e) => e.stopPropagation()}>
        <div className="sheet-grabber-bar" />

        <div className="salon-sheet-top">
          <div className="wallet-identity">
            <span className={`status-dot ${wallet ? "status-dot--live" : ""}`} />
            <span className="wallet-identity-name">
              {wallet ? (wallet.handle ? `@${wallet.handle}` : "Earth Wallet") : "Earth Wallet"}
            </span>
          </div>
          <button type="button" className="modal-close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        {wallet ? (
          <div className="wallet-sheet-body">
            {/* Hero Shielded ANML Balance — Zero Box, Pure Typography */}
            <div className="wallet-hero-bal">
              <div className="wallet-hero-kicker">SHIELDED ANML</div>
              <div className="wallet-hero-num-row">
                <AnmlGoldMark size={22} />
                <span className="wallet-hero-num">{formatAnml(wallet.shieldedAnmlUanml)}</span>
              </div>
            </div>

            {/* Quiet Hairline Ledger Rows */}
            <div className="salon-hairline" />
            <div className="wallet-ledger-row">
              <span className="wallet-ledger-key">Shielded ERTH</span>
              <span className="wallet-ledger-val">{formatErth(wallet.shieldedErthUerth)} ERTH</span>
            </div>
            <div className="salon-hairline" />
            <button type="button" className="wallet-ledger-row wallet-ledger-row--btn" onClick={onOpenVault}>
              <span className="wallet-ledger-key">Round #{round.round_id} Stubs</span>
              <span className="wallet-ledger-val wallet-ledger-val--gold">
                {myTicketCount} held ›
              </span>
            </button>
            <div className="salon-hairline" />

            <div className="wallet-sheet-actions">
              <button type="button" className="ghost-cta" style={{ borderRadius: 999 }} onClick={onSyncWallet}>
                ↻ Refresh Shielded Balances
              </button>
              <button type="button" className="wallet-unlink-btn" onClick={onDisconnect}>
                Disconnect Wallet
              </button>
            </div>
          </div>
        ) : (
          <div className="wallet-sheet-body">
            <div className="wallet-hero-bal">
              <div className="wallet-hero-kicker">PRIVATE SALON ACCESS</div>
              <div className="wallet-empty-title">Connect Earth Wallet</div>
              <p className="wallet-empty-sub">
                {hasProvider
                  ? "Link your shielded viewing key to view balances, hold anonymous tickets, and receive private payouts."
                  : "Open zoo.erth.network inside Earth Wallet's Apps tab or the Earth Wallet browser extension."}
              </p>
            </div>

            <div className="wallet-sheet-actions">
              <button
                type="button"
                className="gold-cta"
                style={{ marginTop: 0, borderRadius: 999 }}
                onClick={onConnect}
              >
                {hasProvider ? "Connect Earth Wallet" : "Retry Connection"}
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
