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
import { MenuModal } from "./components/MenuModal";
import { SalonView } from "./components/SalonView";
import { TicketAcquiredModal, type AcquiredEvent } from "./components/TicketAcquiredModal";
import { VaultView } from "./components/VaultView";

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
  const [showMenu, setShowMenu] = useState(false);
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
          text: err instanceof Error ? err.message : "Unable to reach earth-3 LCD.",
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
    return () => {
      active = false;
      window.removeEventListener("earth#initialized", onInitialized);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const handleConnect = async () => {
    if (!getEarthProvider()) {
      setHasProvider(false);
      setShowMenu(true);
      return;
    }
    try {
      const connected = await connectEarthWallet();
      setWallet(connected);
      setToast({ kind: "info", text: "Connected." });
      await refreshChain(connected);
    } catch (err) {
      setToast({
        kind: "error",
        text: err instanceof Error ? err.message : "Connection declined.",
      });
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
    setShowMenu(false);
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
      setToast({
        kind: "error",
        text: err instanceof Error ? err.message : "Transaction cancelled.",
      });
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
      setShowMenu(false);
      await refreshChain();
    } catch (err) {
      setToast({ kind: "error", text: err instanceof Error ? err.message : "Cancelled." });
    } finally {
      setIsSweeping(false);
    }
  };

  const handleVoteCaretaker = async () => {
    const provider = getEarthProvider();
    if (provider?.voteCaretaker) {
      try {
        await provider.voteCaretaker({ optionId: ZOO_CONFIG.caretakerOptionId });
        setShowMenu(false);
        return;
      } catch {
        // fall through
      }
    }
    setToast({
      kind: "info",
      text: `Vote Option #${ZOO_CONFIG.caretakerOptionId} in Earth Wallet's Vote tab.`,
    });
  };

  const handleSettleRound = async () => {
    setIsSettling(true);
    setToast(null);
    try {
      const sig = await fetchDrandQuicknetSignature(round.target_drand_round);
      const res = await executeSettleRound(round.round_id, round.target_drand_round, sig);
      setToast({ kind: "info", text: `Round settled (${res.txHash.slice(0, 10)}…).` });
      await refreshChain();
    } catch (err) {
      setToast({
        kind: "error",
        text: err instanceof Error ? err.message : "drand beacon not ready yet.",
      });
    } finally {
      setIsSettling(false);
    }
  };

  return (
    <div className="app-shell">
      {/* Slim Salon Header — metallic gold logo + wordmark, aligned cleanly with Mini-App Capsule */}
      <header className={`top-bar ${isInWalletBrowser ? "top-bar--mini-capsule" : ""}`}>
        <button type="button" className="brand-mark" onClick={() => setTab("lottery")}>
          <span className="brand-logo-mask" aria-hidden="true" />
          <span className="brand-title">ZOO CASINO</span>
        </button>

        <button
          type="button"
          className={`balance-chip ${wallet ? "balance-chip--connected" : ""}`}
          onClick={() => (wallet ? setShowMenu(true) : void handleConnect())}
          aria-label={wallet ? "Open wallet and menu" : "Connect Earth Wallet"}
        >
          {wallet ? (
            <>
              <span className="balance-chip-dot" />
              <span className="balance-chip-val">{formatAnml(wallet.shieldedAnmlUanml)}</span>
              <span className="balance-chip-unit">ANML</span>
              <svg className="balance-chip-chev" width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round">
                <path d="M6 9l6 6 6-6" />
              </svg>
            </>
          ) : (
            <>
              <span className="balance-chip-dot balance-chip-dot--idle" />
              <span className="balance-chip-connect">Connect</span>
            </>
          )}
        </button>
      </header>

      <main className="main-content">
        {toast ? (
          <div className={`toast-banner toast-banner--${toast.kind}`} role="status">
            <span>{toast.text}</span>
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
            onOpenMenu={() => setShowMenu(true)}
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
            setShowMenu(false);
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
            setShowMenu(false);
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

      {showMenu ? (
        <MenuModal
          ledger={ledger}
          caretaker={caretaker}
          oneAnmlUerth={oneAnmlUerth}
          wallet={wallet}
          hasProvider={hasProvider}
          isSweeping={isSweeping}
          onClaimCaretaker={() => void handleClaimCaretaker()}
          onVoteCaretaker={() => void handleVoteCaretaker()}
          onConnect={() => void handleConnect()}
          onSyncWallet={() => void handleSyncWallet()}
          onDisconnect={() => void handleDisconnect()}
          onClose={() => setShowMenu(false)}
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
    </div>
  );
};
