// All 50 sculpted collector animal medallions across 5 escalating eras.
// Mirrors zoo-casino/ios/ZooCasino/Theme/ArtDecoOrnaments.swift 1:1.

export type BadgeEraId = 1 | 2 | 3 | 4 | 5;

export interface BadgeEraMeta {
  id: BadgeEraId;
  roman: string;
  name: string;
  subtitle: string;
  metal: string;
  rangeLabel: string;
  accent: string;
  glow: string;
}

export const BADGE_ERAS: Record<BadgeEraId, BadgeEraMeta> = {
  1: {
    id: 1,
    roman: "I",
    name: "Sovereign & Menagerie",
    subtitle: "Satin Pewter",
    metal: "SATIN PEWTER",
    rangeLabel: "Tiers 1–10 · FREE to 9 ANML",
    accent: "#B8C2CE",
    glow: "rgba(61, 158, 124, 0.25)",
  },
  2: {
    id: 2,
    roman: "II",
    name: "Silver & Gemstone",
    subtitle: "Antique Bronze",
    metal: "ANTIQUE BRONZE",
    rangeLabel: "Tiers 11–20 · 10 to 19 ANML",
    accent: "#D9A06F",
    glow: "rgba(201, 139, 85, 0.26)",
  },
  3: {
    id: 3,
    roman: "III",
    name: "Gold Guild",
    subtitle: "Platinum & 24K Gold",
    metal: "PLATINUM & 24K GOLD",
    rangeLabel: "Tiers 21–30 · 20 to 29 ANML",
    accent: "#E8CF92",
    glow: "rgba(223, 196, 132, 0.34)",
  },
  4: {
    id: 4,
    roman: "IV",
    name: "Imperial Starburst",
    subtitle: "24K Gold & Obsidian",
    metal: "24K GOLD & OBSIDIAN",
    rangeLabel: "Tiers 31–40 · 30 to 39 ANML",
    accent: "#F0C968",
    glow: "rgba(232, 189, 88, 0.42)",
  },
  5: {
    id: 5,
    roman: "V",
    name: "Apex Crown & Prism",
    subtitle: "Grand Gold & Emerald",
    metal: "GRAND GOLD & EMERALD",
    rangeLabel: "Tiers 41–50 · 40 to 49 ANML",
    accent: "#6EE0B8",
    glow: "rgba(78, 196, 150, 0.48)",
  },
};

const BADGE_NAMES: readonly string[] = [
  // Era I (1–10)
  "Sovereign", "Hare", "Tortoise", "Fox", "Viper",
  "Badger", "Wild Boar", "Koi", "Jackal", "Bighorn Ram",
  // Era II (11–20)
  "Stag", "Wolf", "Hawk", "Owl", "Cobra",
  "Puma", "Wolverine", "Falcon", "Panther", "Ibex",
  // Era III (21–30)
  "Cheetah", "Bluefin Tuna", "Condor", "Bison", "Manta",
  "Marlin", "Sea Turtle", "Tiger", "Grizzly", "Lion",
  // Era IV (31–40)
  "Golden Eagle", "Moose", "Scorpion", "Monkey", "Buffalo",
  "Walrus", "Polar Bear", "Silverback", "Rhino", "Hippo",
  // Era V (41–50)
  "Elephant", "Great White", "Sperm Whale", "Octopus", "Giant Squid",
  "Albatross", "Harpy Eagle", "Mammoth", "Orca", "Blue Whale",
];

export const TOTAL_BADGES = BADGE_NAMES.length;

export interface ZooBadge {
  tier: number;
  name: string;
  roman: string;
  era: BadgeEraId;
  metal: string;
  accent: string;
  glow: string;
  imageUrl: string;
}

export function romanNumeral(n: number): string {
  const table: [number, string][] = [
    [50, "L"], [40, "XL"], [10, "X"], [9, "IX"],
    [5, "V"], [4, "IV"], [1, "I"],
  ];
  let rem = Math.max(1, n);
  let out = "";
  for (const [val, sym] of table) {
    while (rem >= val) {
      out += sym;
      rem -= val;
    }
  }
  return out;
}

export const ALL_BADGES: readonly ZooBadge[] = BADGE_NAMES.map((name, idx) => {
  const tier = idx + 1;
  const era = (Math.floor(idx / 10) + 1) as BadgeEraId;
  const eraMeta = BADGE_ERAS[era];
  const pad = String(tier).padStart(2, "0");
  return {
    tier,
    name,
    roman: romanNumeral(tier),
    era,
    metal: eraMeta.metal,
    accent: tier === 1 ? "#3D9E7C" : eraMeta.accent,
    glow: tier === 1 ? "rgba(61, 158, 124, 0.30)" : eraMeta.glow,
    imageUrl: `/badges/badge_${pad}.png`,
  };
});

export function badgeForTier(tier: number): ZooBadge {
  const clamped = Math.max(1, Math.min(TOTAL_BADGES, Math.floor(tier)));
  return ALL_BADGES[clamped - 1];
}

export interface EscalatorTier {
  ticketIndex: number;
  anmlMultipleBps: number;
  priceUanml: bigint;
  burnBps: number;
  burnUanml: bigint;
  owned: boolean;
  isNextToBuy: boolean;
  badge: ZooBadge;
}

/**
 * Weekly Lottery linear pricing:
 * Ticket #1 is FREE (0 ANML), then Ticket #k = (k - 1) * basePriceUanml.
 * Paid tickets burn 10% (1_000 bps), 70% Grand Jackpot, 20% Mini Prizes.
 */
export function steppedTier(
  basePriceUanml: bigint,
  ticketIndex: number,
  ownedCount: number,
): EscalatorTier {
  const isFree = ticketIndex <= 1;
  const mult = isFree ? 0n : BigInt(ticketIndex - 1);
  const priceUanml = isFree ? 0n : basePriceUanml * mult;
  const burnBps = isFree ? 0 : 1_000;
  const burnUanml = (priceUanml * BigInt(burnBps)) / 10_000n;
  const nextIndex = Math.min(TOTAL_BADGES, ownedCount + 1);
  return {
    ticketIndex,
    anmlMultipleBps: isFree ? 0 : Number(mult) * 10_000,
    priceUanml,
    burnBps,
    burnUanml,
    owned: ticketIndex <= ownedCount,
    isNextToBuy: ticketIndex === nextIndex && ticketIndex > ownedCount,
    badge: badgeForTier(ticketIndex),
  };
}
