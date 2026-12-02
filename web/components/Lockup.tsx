import { WORDMARK } from "@/lib/site";
import s from "./Lockup.module.css";

// The mark: two voices, gold and white, and the lens where they overlap. It
// sits on glaze or ink, never on white.
export function Mark({ width = 40 }: { width?: number }) {
  return (
    <svg
      viewBox="0 0 40 26"
      width={width}
      height={(width * 26) / 40}
      className={s.mark}
      aria-hidden="true"
      focusable="false"
    >
      <circle className={s.left} cx="13" cy="13" r="12" />
      <circle className={s.right} cx="27" cy="13" r="12" />
      <path className={s.lens} d="M20 3.25A12 12 0 0 1 20 22.75A12 12 0 0 1 20 3.25z" />
    </svg>
  );
}

// The mark and the wordmark, the name in lowercase.
export function Lockup({ size = "regular" }: { size?: "regular" | "small" }) {
  return (
    <span className={`${s.lockup} ${size === "small" ? s.small : ""}`}>
      <Mark />
      <span className={s.word}>{WORDMARK}</span>
    </span>
  );
}

// The sign-up's mark, larger, with a ring leaving each voice: three times
// once it is in view (SeenGate), then still.
export function MarkWithRings() {
  return (
    <span className={s.rings} aria-hidden="true">
      <span className={`${s.ring} ${s.ringLeft}`} />
      <span className={`${s.ring} ${s.ringRight}`} />
      <svg viewBox="0 0 120 80" width="120" height="80" className={s.big} focusable="false">
        <circle className={s.left} cx="40" cy="40" r="28" />
        <circle className={s.right} cx="80" cy="40" r="28" />
        <path className={s.lens} d="M60 20.4A28 28 0 0 1 60 59.6A28 28 0 0 1 60 20.4z" />
      </svg>
    </span>
  );
}
