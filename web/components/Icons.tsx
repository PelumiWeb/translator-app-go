// The few glyphs the page draws, in the design's own shapes: filled play and
// pause, as in the app; outlined microphone, swap and QR code, after Tabler's
// style (stroke 2, round ends). Each takes its colour from the text.

type IconProps = { size?: number };

export function PlayGlyph({ size = 18 }: IconProps) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true" focusable="false">
      <path d="M8 5.6v12.8a1 1 0 0 0 1.52.86l10.3-6.4a1 1 0 0 0 0-1.72L9.52 4.74A1 1 0 0 0 8 5.6z" fill="currentColor" />
    </svg>
  );
}

export function PauseGlyph({ size = 18 }: IconProps) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true" focusable="false">
      <rect x="6" y="5" width="4.5" height="14" rx="1" fill="currentColor" />
      <rect x="13.5" y="5" width="4.5" height="14" rx="1" fill="currentColor" />
    </svg>
  );
}

function Outline({ size, strokeWidth = 2, children }: IconProps & { strokeWidth?: number; children: React.ReactNode }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={strokeWidth}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      {children}
    </svg>
  );
}

export function MicIcon({ size = 30 }: IconProps) {
  return (
    <Outline size={size} strokeWidth={2.1}>
      <rect x="9" y="3" width="6" height="11" rx="3" />
      <path d="M5.5 11a6.5 6.5 0 0 0 13 0" />
      <path d="M12 17.5V21" />
    </Outline>
  );
}

// Between the two languages of a pair: each way.
export function SwapIcon({ size = 20 }: IconProps) {
  return (
    <Outline size={size}>
      <path d="M4 8h15l-3.5-3.5M20 16H5l3.5 3.5" />
    </Outline>
  );
}

export function QrIcon({ size = 24 }: IconProps) {
  return (
    <Outline size={size} strokeWidth={1.8}>
      <rect x="4" y="4" width="6" height="6" rx="1" />
      <rect x="14" y="4" width="6" height="6" rx="1" />
      <rect x="4" y="14" width="6" height="6" rx="1" />
      <path d="M7 7v.01M17 7v.01M7 17v.01M14 14h3M20 14v.01M14 14v3M14 20h3M17 17h3M20 17v3" />
    </Outline>
  );
}
