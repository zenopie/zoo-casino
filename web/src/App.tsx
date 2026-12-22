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
import { GamesView } from "./components/GamesView";
import { MenuModal } from "./components/MenuModal";
import { SalonView } from "./components/SalonView";
import { TicketAcquiredModal, type AcquiredEvent } from "./components/TicketAcquiredModal";
import { VaultView } from "./components/VaultView";

type Tab = "lottery" | "games" | "vault";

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
  // Default view is Weekly Lottery (per user preference).
  const [tab, setTab] = useState<Tab>("lottery");
  const [hasProvider, setHasProvider] = useState<boolean>(() => Boolean(getEarthProvider()));
  const [wallet, setWallet] = useState<ConnectedWallet | null>(null);

  const [round, setRound] = useState<RoundSnapshot>(emptyRound);
  const [ledger, setLedger] = useState<LedgerStats>(emptyLedger);
  const [recentDraws, setRecentDraws] = useState<RoundSnapshot[]>([]);
  const [oneAnmlUerth, setOneAnmlUerth] = useState<bigint | null>(null);
  const [caretaker, setCaretaker] = useState<CaretakerStatus | null>(null);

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
  const [menuSection, setMenuSection] = useState<"patronage" | "ledger" | "wallet" | null>(null);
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
        const w = walletOverride !== undefined ? walletOverride : wallet;
        await scanMyTickets(state.round, w);
      } catch (err) {
        setToast({
          kind: "error",
          text: err instanceof Error ? `Node sync failed: ${err.message}` : "Unable to reach earth-3 LCD.",
        });
      }
    },
    [wallet, scanMyTickets],
  );

  // Live 1s countdown ticker
  useEffect(() => {
    const id = window.setInterval(() => setNowSec(Math.floor(Date.now() / 1000)), 1000);
    return () => window.clearInterval(id);
  }, []);

  // Detect `window.earth` + auto-restore session if already granted for zoo.casino
  useEffect(() => {
    let active = true;
    const initProvider = async () => {
      const present = Boolean(getEarthProvider());
      if (active) setHasProvider(present);
      const restored = present ? await restoreEarthSession() : null;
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
      setMenuSection("wallet");
      return;
    }
    try {
      const connected = await connectEarthWallet();
      setWallet(connected);
      setToast({ kind: "info", text: "Connected to Earth Wallet." });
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
    setMenuSection(null);
    setToast({ kind: "info", text: "Disconnected from Earth Wallet." });
  };

  const handleBuyTickets = async (tiers: EscalatorTier[], totalUanml: bigint) => {
    if (!wallet) {
      await handleConnect();
      return;
    }
    if (!wallet.registered) {
      setToast({
        kind: "error",
        text: "Register your passport in Earth Wallet first to claim or buy tickets.",
      });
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

      // Refresh chain state & decrypt newly minted tickets from round_tickets.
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
      setToast({
        kind: "info",
        text: `Caretaker rewards swept into prize pool (${res.txHash.slice(0, 10)}…).`,
      });
      setMenuSection(null);
      await refreshChain();
    } catch (err) {
      setToast({
        kind: "error",
        text: err instanceof Error ? err.message : "Sweep cancelled.",
      });
    } finally {
      setIsSweeping(false);
    }
  };

  const handleVoteCaretaker = async () => {
    const provider = getEarthProvider();
    if (provider?.voteCaretaker) {
      try {
        await provider.voteCaretaker({ optionId: ZOO_CONFIG.caretakerOptionId });
        setMenuSection(null);
        return;
      } catch {
        // fall through
      }
    }
    setToast({
      kind: "info",
      text: `Allocate Caretaker votes to Option #${ZOO_CONFIG.caretakerOptionId} (Zoo Casino) in Earth Wallet's Vote tab.`,
    });
  };

  const handleSettleRound = async () => {
    setIsSettling(true);
    setToast(null);
    try {
      const sig = await fetchDrandQuicknetSignature(round.target_drand_round);
      const res = await executeSettleRound(round.round_id, round.target_drand_round, sig);
      setToast({
        kind: "info",
        text: `Round #${round.round_id} settled (${res.txHash.slice(0, 10)}…).`,
      });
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
      {/* Slim Salon Header */}
      <header className="top-bar">
        <button
          type="button"
          className="brand-mark"
          onClick={() => setTab("lottery")}
        >
          <img src="/zoo-logo.png" alt="Zoo Casino" className="brand-logo" />
          <div>
            <div className="brand-title">ZOO CASINO</div>
            <div className="brand-sub">Salon Privé · earth-3</div>
          </div>
        </button>

        <button
          type="button"
          className={`wallet-pill ${wallet ? "wallet-pill--connected" : ""}`}
          onClick={() => (wallet ? setMenuSection("wallet") : void handleConnect())}
        >
          {wallet ? (
            <>
              <span className="wallet-dot" />
              <span className="wallet-pill-bal">{formatAnml(wallet.shieldedAnmlUanml)} ANML</span>
            </>
          ) : (
            <span>{hasProvider ? "Connect" : "Wallet"}</span>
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

        {!hasProvider && !wallet ? (
          <div className="toast-banner toast-banner--info">
            <span>
              Open <strong>zoo.casino</strong> inside <strong>Earth Wallet</strong> (Apps tab) for
              seamless zero-switch shielded tickets.
            </span>
          </div>
        ) : null}

        {tab === "lottery" ? (
          <SalonView
            round={round}
            myTickets={myTickets}
            oneAnmlUerth={oneAnmlUerth}
            caretaker={caretaker}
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
          />
        ) : null}

        {tab === "games" ? (
          <GamesView round={round} onSelectLottery={() => setTab("lottery")} />
        ) : null}

        {tab === "vault" ? (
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
        ) : null}
      </main>

      {/* Native-feeling Bottom Tab Bar */}
      <nav className="bottom-nav" aria-label="Salon navigation">
        <button
          type="button"
          className={`nav-item ${tab === "lottery" || tab === "games" ? "nav-item--active" : ""}`}
          onClick={() => setTab((prev) => (prev === "lottery" ? "games" : "lottery"))}
        >
          <svg width="21" height="21" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
            <rect x="3" y="3" width="7" height="7" rx="1.5" />
            <rect x="14" y="3" width="7" height="7" rx="1.5" />
            <rect x="3" y="14" width="7" height="7" rx="1.5" />
            <rect x="14" y="14" width="7" height="7" rx="1.5" />
          </svg>
          <span>{tab === "games" ? "Lottery" : "Games"}</span>
        </button>

        <button
          type="button"
          className={`nav-item ${tab === "vault" ? "nav-item--active" : ""}`}
          onClick={() => setTab("vault")}
        >
          <svg width="21" height="21" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
            <path d="M12 2L3 7v6c0 5 3.8 9.2 9 10 5.2-.8 9-5 9-10V7l-9-5z" />
            <circle cx="12" cy="12" r="2.5" />
          </svg>
          <span>Vault</span>
          {myTickets.length > 0 ? <span className="nav-badge">{myTickets.length}</span> : null}
        </button>

        <button
          type="button"
          className={`nav-item ${menuSection ? "nav-item--active" : ""}`}
          onClick={() => setMenuSection("patronage")}
        >
          <svg width="21" height="21" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
            <line x1="4" y1="7" x2="20" y2="7" />
            <line x1="4" y1="12" x2="20" y2="12" />
            <line x1="4" y1="17" x2="20" y2="17" />
          </svg>
          <span>Menu</span>
        </button>
      </nav>

      {showAllBadges ? (
        <AllBadgesModal highestTier={highestTier} onClose={() => setShowAllBadges(false)} />
      ) : null}

      {menuSection ? (
        <MenuModal
          initialSection={menuSection}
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
          onClose={() => setMenuSection(null)}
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
