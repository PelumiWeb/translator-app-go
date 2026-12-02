"use client";

import { type CSSProperties, Fragment, useEffect, useRef, useState } from "react";
import { CROSSING, ENGLISH, ROSA, SPANISH } from "@/lib/site";
import { prefersReducedMotion, useClock } from "@/lib/useClock";
import { BrickProgress, BrickWaveform, NOTE_SHAPE } from "./Bricks";
import { Avatar, Chip, PlayBrick } from "./Glaze";
import { PauseGlyph, PlayGlyph } from "./Icons";
import s from "./HeroCrossing.module.css";

// The hero's moment: Rosa's note crosses from her gold card to the white
// card on her grandson's phone. A clock `t` counts ticks of 100 ms from 0 to
// 118, then starts again; everything on the cards is worked out from it, and
// CSS transitions carry each change (docs/design/glaze/website.md, "The hero
// crossing"):
//   3 to 15   her Spanish words arrive, one every 200 ms
//   20 to 26  each word becomes a brick its own size
//   30        the bricks fly to his card; translating, then from 44 preparing
//             her voice, with a progress brick every 500 ms from 32
//   38        the English words appear as pale bricks
//   58 to 98  it plays: a word every 500 ms turns from brick to text,
//             underlined while it is said, and the waveform turns gold
//   98 to 118 the finished card holds
// It pauses on its button, off screen, and in a hidden tab. Reduce Motion
// shows the finished card, still, with her Spanish on her card, until the
// button plays it.

const LAST_TICK = 118;
const FINISHED = 100;
const ARRIVE = 3;
const BRICK = 20;
const FLY = 30;
const LANDED = 41;
const ENGLISH_SHOWN = 38;
const PREPARING = 44;
const PLAY = 58;
const PLAYED = 98;
// The first progress brick is laid at 32, then one every 5 ticks.
const FIRST_BRICK = 32;
const BRICK_TICKS = 5;
// Ticks the note takes to play, and between two of its words.
const PLAY_TICKS = 40;
const WORD_TICKS = 5;

const SPANISH_WORDS = ROSA.spanishShort.split(" ");
const ENGLISH_WORDS = ROSA.englishShort.split(" ");
const [minutes, seconds] = ROSA.duration.split(":").map(Number);
const NOTE_SECONDS = (minutes ?? 0) * 60 + (seconds ?? 0);

// Where each brick leaves Rosa's card from, roughly over her words: left,
// top, width. Each lands on his card, 136 to the right and 284 down.
const FLIGHTS = [
  [26, 85, 62],
  [96, 85, 40],
  [144, 85, 116],
  [272, 85, 44],
  [26, 125, 104],
  [138, 125, 150],
] as const;

function status(t: number): string {
  if (t < FLY) return CROSSING.recording;
  if (t < PREPARING) return CROSSING.translating;
  if (t < PLAY) return CROSSING.preparing;
  return CROSSING.playing;
}

// The note's time as his card shows it: its length, then where it is.
function noteTime(t: number): string {
  if (t < PLAY) return ROSA.duration;
  const at = Math.min(NOTE_SECONDS, Math.round(((t - PLAY) / PLAY_TICKS) * NOTE_SECONDS));
  return `0:${String(at).padStart(2, "0")} / ${ROSA.duration}`;
}

export function HeroCrossing() {
  const [t, setT] = useState(0);
  const [playing, setPlaying] = useState(true);
  // Reduce Motion's still picture: both cards full.
  const [still, setStill] = useState(false);
  const root = useRef<HTMLDivElement>(null);

  useClock(root, playing, 100, () => setT((now) => (now >= LAST_TICK ? 0 : now + 1)));

  useEffect(() => {
    if (prefersReducedMotion()) {
      setT(FINISHED);
      setPlaying(false);
      setStill(true);
    }
  }, []);

  const spoken = t < PLAY ? -1 : Math.floor((t - PLAY) / WORD_TICKS);
  const played = t < PLAY ? 0 : Math.min(NOTE_SHAPE.length, Math.round(((t - PLAY) / PLAY_TICKS) * NOTE_SHAPE.length));
  const laid = [0, 1, 2, 3, 4].filter((j) => t >= FIRST_BRICK + BRICK_TICKS * j).length;

  return (
    <div ref={root} className={s.crossing} role="group" aria-label={CROSSING.label}>
      <p className="visually-hidden">{CROSSING.description}</p>

      <div className={s.stage} aria-hidden="true">
        <div className={s.her}>
          <div className={s.head}>
            <Avatar letter={ROSA.name.charAt(0)} />
            <span className={s.name}>{CROSSING.her}</span>
            <span className={s.end}>
              <Chip tone="white" lang={SPANISH.lang}>
                {SPANISH.name}
              </Chip>
            </span>
          </div>
          <p className={s.line} lang={SPANISH.lang}>
            {SPANISH_WORDS.map((word, k) => (
              <Fragment key={k}>
                <span
                  className={s.es}
                  data-shown={still || (t >= ARRIVE + 2 * k && t < FLY)}
                  data-brick={!still && t >= BRICK + k}
                >
                  {word}
                </span>
                {k < SPANISH_WORDS.length - 1 && " "}
              </Fragment>
            ))}
          </p>
        </div>

        {FLIGHTS.map(([left, top, width], k) => (
          <span
            key={k}
            className={s.flight}
            data-flying={t >= FLY && t < LANDED}
            data-left={t >= FLY}
            style={{ left, top, width, "--delay": `${k * 70}ms`, "--x": `${136 + k * 3}px` } as CSSProperties}
          />
        ))}

        <div className={s.his}>
          <div className={s.head}>
            <Avatar letter={ROSA.name.charAt(0)} />
            <span className={s.who}>
              <span className={s.name}>{ROSA.name}</span>
              <span className={s.where}>{CROSSING.him}</span>
            </span>
            <span className={s.end}>
              <Chip tone="surface" lang={ENGLISH.lang}>
                {ENGLISH.name}
              </Chip>
            </span>
          </div>
          <div className={s.player}>
            <PlayBrick />
            <BrickWaveform shape={NOTE_SHAPE} played={played} />
            <span className={s.time}>{noteTime(t)}</span>
          </div>
          <p className={s.line}>
            {ENGLISH_WORDS.map((word, k) => (
              <Fragment key={k}>
                <span
                  className={s.en}
                  data-shown={t >= ENGLISH_SHOWN}
                  data-spoken={k <= spoken}
                  data-current={k === spoken && t < PLAYED}
                >
                  {word}
                </span>
                {k < ENGLISH_WORDS.length - 1 && " "}
              </Fragment>
            ))}
          </p>
          <div className={s.status}>
            {t >= FLY && t < PLAY && <BrickProgress lit={laid} />}
            <span>{status(t)}</span>
          </div>
        </div>
      </div>

      <button
        type="button"
        className={s.pause}
        onClick={() => {
          setPlaying((on) => !on);
          setStill(false);
        }}
        aria-label={playing ? CROSSING.pause : CROSSING.play}
      >
        {playing ? <PauseGlyph size={16} /> : <PlayGlyph size={16} />}
      </button>
    </div>
  );
}
