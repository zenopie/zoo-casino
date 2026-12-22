import React from "react";

interface AnmlGoldMarkProps {
  size?: number;
  className?: string;
}

/** Crisp brushed-champagne-gold double-barred ANML monogram matching the Zoo Casino mark. */
export const AnmlGoldMark: React.FC<AnmlGoldMarkProps> = ({ size = 14, className = "" }) => (
  <svg
    width={size}
    height={size}
    viewBox="0 0 24 24"
    fill="none"
    aria-hidden="true"
    className={className}
    style={{ flexShrink: 0, display: "inline-block", verticalAlign: "middle" }}
  >
    <defs>
      <linearGradient id="anmlGoldGrad" x1="4" y1="2" x2="20" y2="22" gradientUnits="userSpaceOnUse">
        <stop offset="0%" stopColor="#FFF5D9" />
        <stop offset="52%" stopColor="#DFB96B" />
        <stop offset="100%" stopColor="#9A7634" />
      </linearGradient>
    </defs>
    <path
      d="M12 3.2L5.6 20.5M12 3.2L18.4 20.5M3.5 12.2H20.5M3.5 15.8H20.5"
      stroke="url(#anmlGoldGrad)"
      strokeWidth="2.1"
      strokeLinecap="round"
      strokeLinejoin="round"
    />
  </svg>
);
