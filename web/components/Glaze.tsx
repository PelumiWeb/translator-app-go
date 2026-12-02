import type { ReactNode } from "react";
import { ENGLISH, type Language } from "@/lib/site";
import { PauseGlyph, PlayGlyph, QrIcon, SwapIcon } from "./Icons";
import s from "./Glaze.module.css";

// Glaze's small parts, shared by the sections: buttons, chips, the language
// pair, avatar tiles, the play brick and the ID tile.

type ButtonVariant = "gold" | "outline";
type ButtonSize = "regular" | "nav";

// For a <button> that looks like one: the waitlist's submit.
export function buttonClass(variant: ButtonVariant = "gold", size: ButtonSize = "regular"): string {
  return `${s.button} ${s[variant]}${size === "nav" ? ` ${s.nav}` : ""}`;
}

// A link that looks like a button: gold, or outlined on glaze.
export function ButtonLink({
  href,
  variant = "gold",
  size = "regular",
  children,
}: {
  href: string;
  variant?: ButtonVariant;
  size?: ButtonSize;
  children: ReactNode;
}) {
  return (
    <a href={href} className={buttonClass(variant, size)}>
      {children}
    </a>
  );
}

type ChipTone = "white" | "surface" | "gold" | "glaze";

export function Chip({
  tone,
  size = "small",
  lang,
  children,
}: {
  tone: ChipTone;
  size?: "small" | "large";
  lang?: string;
  children: ReactNode;
}) {
  return (
    <span className={`${s.chip} ${s[tone]} ${s[size]}`} lang={lang}>
      {children}
    </span>
  );
}

// Someone's language beside English: theirs in gold, English in glaze.
export function LanguagePair({ language }: { language: Language }) {
  return (
    <span className={s.pair}>
      <Chip tone="gold" size="large" lang={language.lang}>
        {language.name}
      </Chip>
      <span className={s.swap}>
        <SwapIcon />
      </span>
      <Chip tone="glaze" size="large" lang={ENGLISH.lang}>
        {ENGLISH.name}
      </Chip>
    </span>
  );
}

// A person's initial on a tile: glaze with a white letter, or the reverse.
export function Avatar({ letter, tone = "glaze" }: { letter: string; tone?: "glaze" | "white" }) {
  return (
    <span className={`${s.avatar} ${tone === "glaze" ? s.avatarGlaze : s.avatarWhite}`} aria-hidden="true">
      {letter}
    </span>
  );
}

// A note's play button: an ink brick with a gold glyph.
export function PlayBrick({ playing = false, size = "regular" }: { playing?: boolean; size?: "regular" | "small" }) {
  const glyph = size === "regular" ? 18 : 16;
  return (
    <span className={`${s.playBrick} ${s[`play-${size}`]}`} aria-hidden="true">
      {playing ? <PauseGlyph size={glyph} /> : <PlayGlyph size={glyph} />}
    </span>
  );
}

// An ID as Add someone shows it, and its QR code beside it.
export function IdTile({ id }: { id: string }) {
  return (
    <span className={s.idRow} aria-hidden="true">
      <span className={s.idTile}>{id}</span>
      <span className={s.qrTile}>
        <QrIcon />
      </span>
    </span>
  );
}
