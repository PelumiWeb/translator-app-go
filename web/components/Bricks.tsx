import type { CSSProperties } from "react";
import s from "./Bricks.module.css";

// Sound, drawn as bricks (Glaze, "Shape: the brick"). A fixed shape, since
// the page has no real audio.

// The hero's note, and the start of the one playing on his phone.
export const NOTE_SHAPE = [2, 3, 4, 2, 5, 3, 2, 4, 5, 3, 2, 4, 3, 5, 2, 3, 4, 2];
// The voice tile's note.
export const TILE_SHAPE = [2, 3, 5, 3, 2, 4, 5, 3, 2, 3, 4, 2, 5, 4, 3, 2, 4, 3, 2, 4, 3, 2];

// A waveform: columns of one to five bricks, 7 by 5 (6 by 4 small), 2 apart.
// The first `played` columns are gold. With `wave`, gold passes along it four
// times, a column every 90 ms.
export function BrickWaveform({
  shape,
  played = 0,
  size = "regular",
  wave = false,
}: {
  shape: number[];
  played?: number;
  size?: "regular" | "small";
  wave?: boolean;
}) {
  return (
    <span className={`${s.waveform} ${size === "small" ? s.small : ""} ${wave ? s.wave : ""}`} aria-hidden="true">
      {shape.map((count, column) => (
        <span key={column} className={s.column} style={{ "--d": `${column * 0.09}s` } as CSSProperties}>
          {Array.from({ length: count }, (_, brick) => (
            <span key={brick} className={s.brick} data-played={column < played} />
          ))}
        </span>
      ))}
    </span>
  );
}

// A note on its way lays five bricks.
export function BrickProgress({ lit, tone = "light" }: { lit: number; tone?: "light" | "onGlaze" }) {
  return (
    <span className={`${s.progress} ${tone === "onGlaze" ? s.onGlaze : ""}`} aria-hidden="true">
      {[0, 1, 2, 3, 4].map((i) => (
        <span key={i} className={s.step} data-lit={i < lit} />
      ))}
    </span>
  );
}

// A recording counts thirty bricks, one a second.
export function SecondBricks({ lit }: { lit: number }) {
  return (
    <span className={s.seconds} aria-hidden="true">
      {Array.from({ length: 30 }, (_, i) => (
        <span key={i} className={s.second} data-lit={i < lit} />
      ))}
    </span>
  );
}

// Each column's own pace, between 0.7 and 1.2 s, and where in it it starts.
const LEVEL_PACES = [0.9, 0.7, 1.1, 0.8, 1.2, 0.75, 1, 0.85, 0.95, 0.7, 1.15, 0.8, 1.05, 0.9, 0.72, 1.1];

// The microphone's level: sixteen columns of five bricks, each revealed from
// the bottom and back, at its own pace.
export function LevelBricks() {
  return (
    <span className={s.levels} aria-hidden="true">
      {LEVEL_PACES.map((pace, i) => (
        <span
          key={i}
          className={s.level}
          style={{ "--pace": `${pace}s`, "--start": `${-((i * 0.37) % 1).toFixed(2)}s` } as CSSProperties}
        >
          {[0, 1, 2, 3, 4].map((brick) => (
            <span key={brick} className={s.levelBrick} />
          ))}
        </span>
      ))}
    </span>
  );
}
