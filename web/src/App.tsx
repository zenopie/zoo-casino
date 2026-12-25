import React, { useCallback, useEffect, useState } from "react";
import {
  ZOO_CONFIG,
  emptyLedger,
  emptyRound,
  fetchDrandQuicknetSignature,
  fetchLiveChainState,
  formatAnml,
  scanOwnedRoundTickets,
  type CaretakerStatus,
  type LedgerStats,
  type RoundSnapshot,
  type TicketRecord,
} from "./chain/lcd";
import { AnmlGoldMark } from "./components/AnmlGoldMark";
import { decodeAnyViewingKey } from "./crypto/earthCrypto";
import type { EscalatorTier } from "./data/badges";
import {
  connectEarthWallet,
  disconnectEarthWallet,
  executePrivateEnterRound,
  executeSettleRound,
  executeSweepCaretaker,
  getEarthProvider,
  restoreEarthSession,
  syncEarthWallet,
  type ConnectedWallet,
} from "./wallet/earthProvider";
import { AllBadgesModal } from "./components/AllBadgesModal";
import { InfoSheet, type InfoSheetKind } from "./components/InfoSheet";
import { MinisModal } from "./components/MinisModal";
import { SalonView } from "./components/SalonView";
import { TicketAcquiredModal, type AcquiredEvent } from "./components/TicketAcquiredModal";
import { VaultView } from "./components/VaultView";
import { WalletModal } from "./components/WalletModal";

type Tab = "lottery" | "vault";

const HIGHEST_TIER_KEY = "zoo.casino.web.highestTier.v1";

function loadHighestTier(): number {
  try {
    const raw = localStorage.getItem(HIGHEST_TIER_KEY);
    return raw ? Math.max(0, parseInt(raw, 10) || 0) : 0;
  } catch {
    return 0;
  }
}

function saveHighestTier(tier: number): void {
  try {
    localStorage.setItem(HIGHEST_TIER_KEY, String(tier));
  } catch {
    // ignore storage quota errors
  }
}

function isUserCancelMessage(msg: string): boolean {
  const m = msg.trim().toLowerCase();
  return (
    m.includes("declined") ||
    m.includes("cancelled") ||
    m.includes("canceled") ||
    m.includes("user rejected") ||
    m.includes("rejected by user") ||
    m.includes("user denied")
  );
}

function isPreTxWalletError(msg: string): boolean {
  const m = msg.trim().toLowerCase();
  return (
    m.includes("not installed") ||
    m.includes("not connected") ||
    m.includes("not granted") ||
    m.includes("unlock") ||
    m.includes("locked") ||
    m.includes("decode") ||
    m.includes("already pending") ||
    m.includes("already in progress") ||
    m.includes("register your passport")
  );
}

export const App: React.FC = () => {
  const [tab, setTab] = useState<Tab>("lottery");
  const [hasProvider, setHasProvider] = useState<boolean>(() => Boolean(getEarthProvider()));
  const [isInWalletBrowser, setIsInWalletBrowser] = useState<boolean>(() =>
    Boolean(getEarthProvider()?.isInWalletBrowser),
  );
  const [wallet, setWallet] = useState<ConnectedWallet | null>(null);

  const [round, setRound] = useState<RoundSnapshot>(emptyRound);
  const [ledger, setLedger] = useState<LedgerStats>(emptyLedger);
  const [recentDraws, setRecentDraws] = useState<RoundSnapshot[]>([]);
  const [oneAnmlUerth, setOneAnmlUerth] = useState<bigint | null>(null);
  const [caretaker, setCaretaker] = useState<CaretakerStatus | null>(null);
  const [jackpotOddsDenom, setJackpotOddsDenom] = useState<number>(1_000);

  const [myTickets, setMyTickets] = useState<TicketRecord[]>([]);
  const [highestTier, setHighestTier] = useState<number>(loadHighestTier);
  const [isScanningTickets, setIsScanningTickets] = useState(false);

  const [quantity, setQuantity] = useState(1);
  const [previewTierIdx, setPreviewTierIdx] = useState(1);
  const [nowSec, setNowSec] = useState(() => Math.floor(Date.now() / 1000));

  const [isSubmitting, setIsSubmitting] = useState(false);
  const [isSweeping, setIsSweeping] = useState(false);
  const [isSettling, setIsSettling] = useState(false);

  const [showAllBadges, setShowAllBadges] = useState(false);
  const [showWallet, setShowWallet] = useState(false);
  const [showMinis, setShowMinis] = useState(false);
  const [infoSheet, setInfoSheet] = useState<InfoSheetKind | null>(null);
  const [acquiredEvent, setAcquiredEvent] = useState<AcquiredEvent | null>(null);
  const [toast, setToast] = useState<{ kind: "info" | "error"; text: string } | null>(null);

  const recordHighest = useCallback((tier: number) => {
    setHighestTier((prev) => {
      if (tier > prev) {
        saveHighestTier(tier);
        return tier;
      }
      return prev;
    });
  }, []);

  const scanMyTickets = useCallback(
    async (activeRound: RoundSnapshot, activeWallet: ConnectedWallet | null) => {
      if (!activeWallet || activeRound.total_tickets === 0) {
        setMyTickets([]);
        return;
      }
      const vk = decodeAnyViewingKey(activeWallet.fvk, activeWallet.ivk);
      if (!vk) return;
      setIsScanningTickets(true);
      try {
        const found = await scanOwnedRoundTickets(activeRound.round_id, vk.ek, vk.ownerPk);
        setMyTickets(found);
        const maxIdx = found.reduce((m, t) => Math.max(m, t.ticket_index), 0);
        if (maxIdx > 0) recordHighest(maxIdx);
        setPreviewTierIdx(Math.min(50, found.length + 1));
      } finally {
        setIsScanningTickets(false);
      }
    },
    [recordHighest],
  );

  const refreshChain = useCallback(
    async (walletOverride?: ConnectedWallet | null) => {
      try {
        const state = await fetchLiveChainState();
        setRound(state.round);
        setLedger(state.ledger);
        setRecentDraws(state.draws);
        setOneAnmlUerth(state.oneAnmlUerth);
        setCaretaker(state.caretaker);
        setJackpotOddsDenom(state.jackpotOddsDenom);
        const w = walletOverride !== undefined ? walletOverride : wallet;
        await scanMyTickets(state.round, w);
      } catch (err) {
        setToast({
          kind: "error",
          text: err instanceof Error ? err.message : "Unable to reach earth-4 LCD.",
        });
      }
    },
    [wallet, scanMyTickets],
  );

  useEffect(() => {
    const id = window.setInterval(() => setNowSec(Math.floor(Date.now() / 1000)), 1000);
    return () => window.clearInterval(id);
  }, []);

  useEffect(() => {
    if (!toast) return;
    if (toast.kind === "info") {
      const id = window.setTimeout(() => setToast(null), 4500);
      return () => window.clearTimeout(id);
    }
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") setToast(null);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [toast]);

  useEffect(() => {
    let active = true;
    const initProvider = async () => {
      const p = getEarthProvider();
      if (active) {
        setHasProvider(Boolean(p));
        setIsInWalletBrowser(Boolean(p?.isInWalletBrowser));
      }
      const restored = p ? await restoreEarthSession() : null;
      if (!active) return;
      if (restored) setWallet(restored);
      await refreshChain(restored);
    };

    void initProvider();

    const onInitialized = () => {
      void initProvider();
    };
    window.addEventListener("earth#initialized", onInitialized);

    const provider = getEarthProvider();
    const onAccountChanged = () => {
      void initProvider();
    };
    const onDisconnect = () => {
      if (!active) return;
      setWallet(null);
      setMyTickets([]);
    };
    provider?.on?.("accountsChanged", onAccountChanged);
    provider?.on?.("accountChanged", onAccountChanged);
    provider?.on?.("disconnect", onDisconnect);

    return () => {
      active = false;
      window.removeEventListener("earth#initialized", onInitialized);
      provider?.off?.("accountsChanged", onAccountChanged);
      provider?.off?.("accountChanged", onAccountChanged);
      provider?.off?.("disconnect", onDisconnect);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const handleConnect = async () => {
    if (!getEarthProvider()) {
      setHasProvider(false);
      setShowWallet(true);
      return;
    }
    try {
      const connected = await connectEarthWallet();
      setWallet(connected);
      setToast({ kind: "info", text: "Connected." });
      await refreshChain(connected);
    } catch (err) {
      const msg = err instanceof Error ? err.message : "";
      if (!msg || isUserCancelMessage(msg)) return;
      setToast({ kind: "error", text: msg });
    }
  };

  const handleSyncWallet = async () => {
    try {
      const synced = await syncEarthWallet();
      if (synced) {
        setWallet(synced);
        setToast({ kind: "info", text: "Balances refreshed." });
        await refreshChain(synced);
      }
    } catch (err) {
      setToast({ kind: "error", text: err instanceof Error ? err.message : "Sync failed." });
    }
  };

  const handleDisconnect = async () => {
    await disconnectEarthWallet();
    setWallet(null);
    setMyTickets([]);
    setShowWallet(false);
    setToast({ kind: "info", text: "Disconnected." });
  };

  const handleBuyTickets = async (tiers: EscalatorTier[], totalUanml: bigint) => {
    if (!wallet) {
      await handleConnect();
      return;
    }
    if (!wallet.registered) {
      setToast({ kind: "error", text: "Register your passport in Earth Wallet first." });
      return;
    }
    setIsSubmitting(true);
    setToast(null);
    try {
      const res = await executePrivateEnterRound({
        wallet,
        roundId: round.round_id,
        roundStartedAt: round.started_at,
        tiers,
        totalAmountUanml: totalUanml,
      });

      const updatedWallet: ConnectedWallet = {
        ...wallet,
        shieldedErthUerth: res.shieldedErthUerth ?? wallet.shieldedErthUerth,
        shieldedAnmlUanml: res.shieldedAnmlUanml ?? wallet.shieldedAnmlUanml,
      };
      setWallet(updatedWallet);

      const highestNew = tiers[tiers.length - 1].ticketIndex;
      recordHighest(highestNew);
      setQuantity(1);
      setAcquiredEvent({
        roundId: round.round_id,
        highestTicketIndex: highestNew,
        count: tiers.length,
        paidUanml: totalUanml,
        txHash: res.txHash,
      });

      await refreshChain(updatedWallet);
    } catch (err) {
      const msg = err instanceof Error ? err.message : "";
      if (!msg || isUserCancelMessage(msg)) return;
      // Inside Earth Wallet's in-wallet browser, TxResultSheet already displayed on-chain/proving failures.
      if (isInWalletBrowser && !isPreTxWalletError(msg)) return;
      setToast({ kind: "error", text: msg });
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleClaimCaretaker = async () => {
    setIsSweeping(true);
    setToast(null);
    try {
      const res = await executeSweepCaretaker();
      setToast({ kind: "info", text: `Claimed (${res.txHash.slice(0, 10)}…).` });
      setInfoSheet(null);
      await refreshChain();
    } catch (err) {
      const msg = err instanceof Error ? err.message : "";
      if (!msg || isUserCancelMessage(msg)) return;
      if (isInWalletBrowser && !isPreTxWalletError(msg)) return;
      setToast({ kind: "error", text: msg });
    } finally {
      setIsSweeping(false);
    }
  };

  const handleVoteCaretaker = async () => {
    const provider = getEarthProvider();
    if (provider?.voteCaretaker) {
      try {
        await provider.voteCaretaker({ optionId: ZOO_CONFIG.caretakerOptionId });
        setInfoSheet(null);
        return;
      } catch {
        // fall through
      }
    } else if (provider?.setCaretaker) {
      try {
        await provider.setCaretaker({
          percentages: [{ optionId: ZOO_CONFIG.caretakerOptionId, percent: 100 }],
        });
        setInfoSheet(null);
        setToast({ kind: "info", text: "Caretaker vote submitted." });
        await refreshChain();
        return;
      } catch (err) {
        const msg = err instanceof Error ? err.message : "";
        if (!msg || isUserCancelMessage(msg)) return;
        setToast({ kind: "error", text: msg });
        return;
      }
    }
    setToast({
      kind: "info",
      text: `Vote Option #${ZOO_CONFIG.caretakerOptionId} in Earth Wallet's Govern tab.`,
    });
  };

  const handleSettleRound = async () => {
    setIsSettling(true);
    setToast(null);
    try {
      let sig: string;
      try {
        sig = await fetchDrandQuicknetSignature(round.target_drand_round);
      } catch (err) {
        setToast({
          kind: "error",
          text: err instanceof Error ? err.message : "drand beacon not ready yet.",
        });
        return;
      }
      const res = await executeSettleRound(round.round_id, round.target_drand_round, sig);
      setToast({ kind: "info", text: `Round settled (${res.txHash.slice(0, 10)}…).` });
      await refreshChain();
    } catch (err) {
      const msg = err instanceof Error ? err.message : "";
      if (!msg || isUserCancelMessage(msg)) return;
      if (isInWalletBrowser && !isPreTxWalletError(msg)) return;
      setToast({ kind: "error", text: msg });
    } finally {
      setIsSettling(false);
    }
  };

  return (
    <div className={`app-shell ${isInWalletBrowser ? "app-shell--mobile" : ""}`}>
      {/* Pure Salon Header — mobile keeps minimal wordmark; desktop expands with clean nav & wallet trigger */}
      <header className={`top-bar ${isInWalletBrowser ? "top-bar--mini-capsule" : ""}`}>
        <div className="top-bar-inner">
          <button type="button" className="brand-mark" onClick={() => setTab("lottery")}>
            <span className="brand-logo-mask" aria-hidden="true" />
            <span className="brand-title">ZOO CASINO</span>
          </button>

          <nav className="desktop-nav" aria-label="Primary navigation">
            <button
              type="button"
              className={`desktop-nav-btn ${tab === "lottery" ? "desktop-nav-btn--active" : ""}`}
              onClick={() => setTab("lottery")}
            >
              LOTTERY
            </button>
            <button
              type="button"
              className={`desktop-nav-btn ${tab === "vault" ? "desktop-nav-btn--active" : ""}`}
              onClick={() => setTab("vault")}
            >
              VAULT{myTickets.length > 0 ? ` (${myTickets.length})` : ""}
            </button>
            <button
              type="button"
              className="desktop-nav-btn"
              onClick={() => setShowAllBadges(true)}
            >
              MEDALLIONS
            </button>
            <button
              type="button"
              className="desktop-nav-btn"
              onClick={() => setInfoSheet("fair")}
            >
              PROVABLY FAIR
            </button>
          </nav>

          <button
            type="button"
            className="desktop-wallet-btn"
            onClick={() => (wallet ? setShowWallet(true) : void handleConnect())}
          >
            <AnmlGoldMark size={14} />
            {wallet ? (
              <>
                <span className="desktop-wallet-val">{formatAnml(wallet.shieldedAnmlUanml)}</span>
                <span className="desktop-wallet-unit">ANML</span>
              </>
            ) : (
              <span className="desktop-wallet-connect">
                {hasProvider ? "Connect Wallet" : "Get Earth Wallet"}
              </span>
            )}
          </button>
        </div>
      </header>

      <main className="main-content">
        {tab === "lottery" ? (
          <SalonView
            round={round}
            myTickets={myTickets}
            oneAnmlUerth={oneAnmlUerth}
            caretaker={caretaker}
            jackpotOddsDenom={jackpotOddsDenom}
            wallet={wallet}
            hasProvider={hasProvider}
            nowSec={nowSec}
            quantity={quantity}
            onQuantityChange={setQuantity}
            previewTierIdx={previewTierIdx}
            onPreviewTierChange={setPreviewTierIdx}
            isSubmitting={isSubmitting}
            isSettling={isSettling}
            onConnect={() => void handleConnect()}
            onBuyTickets={(tiers, total) => void handleBuyTickets(tiers, total)}
            onSettleRound={() => void handleSettleRound()}
            onOpenAllBadges={() => setShowAllBadges(true)}
            onOpenWallet={() => setShowWallet(true)}
            onOpenMinis={() => setShowMinis(true)}
            onOpenInfo={(kind) => setInfoSheet(kind)}
          />
        ) : (
          <VaultView
            round={round}
            myTickets={myTickets}
            recentDraws={recentDraws}
            highestTier={highestTier}
            wallet={wallet}
            isScanningTickets={isScanningTickets}
            onConnect={() => void handleConnect()}
            onOpenAllBadges={() => setShowAllBadges(true)}
            onRefresh={() => void refreshChain()}
          />
        )}
      </main>

      {/* Bottom Tab Bar: Lottery · Vault (clean 2-tab bar matching iOS) */}
      <nav className="bottom-nav bottom-nav--two" aria-label="Navigation">
        <button
          type="button"
          className={`nav-item ${tab === "lottery" ? "nav-item--active" : ""}`}
          onClick={() => {
            setInfoSheet(null);
            setShowWallet(false);
            setShowMinis(false);
            setTab("lottery");
          }}
        >
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
            <path d="M2 9a3 3 0 0 1 0 6v2a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-2a3 3 0 0 1 0-6V7a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2Z" />
            <path d="M13 5v2" />
            <path d="M13 17v2" />
            <path d="M13 11v2" />
          </svg>
          <span>LOTTERY</span>
        </button>

        <button
          type="button"
          className={`nav-item ${tab === "vault" ? "nav-item--active" : ""}`}
          onClick={() => {
            setInfoSheet(null);
            setShowWallet(false);
            setShowMinis(false);
            setTab("vault");
          }}
        >
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
            <path d="M12 2L3 7v6c0 5 3.8 9.2 9 10 5.2-.8 9-5 9-10V7l-9-5z" />
            <circle cx="12" cy="12" r="2.5" />
          </svg>
          <span>VAULT</span>
          {myTickets.length > 0 ? <span className="nav-badge">{myTickets.length}</span> : null}
        </button>
      </nav>

      {showAllBadges ? (
        <AllBadgesModal highestTier={highestTier} onClose={() => setShowAllBadges(false)} />
      ) : null}

      {showMinis ? (
        <MinisModal
          round={round}
          oneAnmlUerth={oneAnmlUerth}
          onOpenMath={() => {
            setShowMinis(false);
            setInfoSheet("math");
          }}
          onClose={() => setShowMinis(false)}
        />
      ) : null}

      {showWallet ? (
        <WalletModal
          round={round}
          myTicketCount={myTickets.length}
          wallet={wallet}
          hasProvider={hasProvider}
          onConnect={() => void handleConnect()}
          onSyncWallet={() => void handleSyncWallet()}
          onDisconnect={() => void handleDisconnect()}
          onOpenVault={() => {
            setShowWallet(false);
            setTab("vault");
          }}
          onClose={() => setShowWallet(false)}
        />
      ) : null}

      {infoSheet ? (
        <InfoSheet
          kind={infoSheet}
          round={round}
          jackpotOddsDenom={jackpotOddsDenom}
          ledger={ledger}
          caretaker={caretaker}
          oneAnmlUerth={oneAnmlUerth}
          isWalletConnected={Boolean(wallet)}
          isSweeping={isSweeping}
          onClaimCaretaker={() => void handleClaimCaretaker()}
          onVoteCaretaker={() => void handleVoteCaretaker()}
          onConnect={() => {
            setInfoSheet(null);
            void handleConnect();
          }}
          onSwitchKind={(next) => setInfoSheet(next)}
          onClose={() => setInfoSheet(null)}
        />
      ) : null}

      {acquiredEvent ? (
        <TicketAcquiredModal
          event={acquiredEvent}
          onClose={() => setAcquiredEvent(null)}
          onViewVault={() => {
            setAcquiredEvent(null);
            setTab("vault");
          }}
        />
      ) : null}

      {toast?.kind === "info" ? (
        <div className="toast-floating" role="status" aria-live="polite">
          <span className="toast-floating-dot" aria-hidden="true" />
          <span className="toast-floating-text">{toast.text}</span>
          <button
            type="button"
            className="toast-close"
            onClick={() => setToast(null)}
            aria-label="Dismiss"
          >
            ✕
          </button>
        </div>
      ) : null}

      {toast?.kind === "error" ? (
        <div
          className="error-popup-backdrop"
          role="alertdialog"
          aria-modal="true"
          aria-labelledby="error-popup-title"
          onClick={(e) => {
            if (e.target === e.currentTarget) setToast(null);
          }}
        >
          <div className="error-popup-card">
            <div className="error-popup-icon" aria-hidden="true">
              <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <circle cx="12" cy="12" r="10" />
                <line x1="12" y1="8" x2="12" y2="12" />
                <line x1="12" y1="16" x2="12.01" y2="16" />
              </svg>
            </div>
            <h3 id="error-popup-title" className="error-popup-title">
              Action Unavailable
            </h3>
            <p className="error-popup-message">{toast.text}</p>
            <button
              type="button"
              className="error-popup-btn"
              onClick={() => setToast(null)}
              autoFocus
            >
              Dismiss
            </button>
          </div>
        </div>
      ) : null}
    </div>
  );
};
