import { ENGLISH, ROSA, SPANISH, WAYS } from "@/lib/site";
import { BrickWaveform, TILE_SHAPE } from "./Bricks";
import { PlayBrick } from "./Glaze";
import { SeenGate } from "./SeenGate";
import s from "./Ways.module.css";

// The three ways to talk, each with a glimpse of its screen: her voice note
// (gold passes along its bricks four times once it is in view), her text
// message, and the interpreter's two halves. Rosa's words, as everywhere on
// the page. The glimpses are pictures: the buttons in them do nothing.
export function Ways() {
  return (
    <section className={s.ways} aria-labelledby="ways-title">
      <div className="container">
        <div className={s.intro}>
          <h2 id="ways-title" className="title-2">
            {WAYS.title}
          </h2>
          <p className={s.line}>{WAYS.line}</p>
        </div>
        <ul className={s.tiles}>
          <li className={`${s.tile} ${s.voice}`}>
            <div className={s.words}>
              <h3 className={s.title}>{WAYS.voice.title}</h3>
              <p className={s.text}>{WAYS.voice.text}</p>
            </div>
            <SeenGate className={s.note}>
              <div className={s.player} aria-hidden="true">
                <PlayBrick />
                <BrickWaveform shape={TILE_SHAPE} wave />
                <span className={s.duration}>{ROSA.duration}</span>
              </div>
              <p className={s.said}>{ROSA.englishShort}</p>
              <p className={s.meta} aria-hidden="true">
                <span>In her voice</span>
                <span className={s.link}>Show original</span>
              </p>
            </SeenGate>
          </li>

          <li className={`${s.tile} ${s.textTile}`}>
            <div className={s.words}>
              <h3 className={s.title}>{WAYS.text.title}</h3>
              <p className={s.text}>{WAYS.text.text}</p>
            </div>
            <div className={s.message}>
              <p className={s.messageText}>{ROSA.englishPhrases[0]}</p>
              <p className={s.actions} aria-hidden="true">
                <span>Hear it in her voice</span>
                <span>Show original</span>
              </p>
            </div>
          </li>

          <li className={`${s.tile} ${s.interpreter}`}>
            <div className={s.interpreterWords}>
              <h3 className={s.title}>{WAYS.interpreter.title}</h3>
              <p className={s.text}>{WAYS.interpreter.text}</p>
            </div>
            <div className={`${s.half} ${s.goldHalf}`} lang={SPANISH.lang}>
              <span className={s.halfLabel}>{SPANISH.name}</span>
              <p className={s.halfLine}>{ROSA.spanishShort}</p>
            </div>
            <div className={`${s.half} ${s.glazeHalf}`} lang={ENGLISH.lang}>
              <span className={s.halfLabel}>{ENGLISH.name}</span>
              <p className={s.halfLine}>{ROSA.englishShort}</p>
            </div>
          </li>
        </ul>
      </div>
    </section>
  );
}
