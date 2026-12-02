"use client";

import { useEffect, useRef, useState } from "react";
import { ROSA, STAGES, type Stage, WALKTHROUGH } from "@/lib/site";
import { prefersReducedMotion, useClock } from "@/lib/useClock";
import { BrickProgress, BrickWaveform, LevelBricks, NOTE_SHAPE, SecondBricks } from "./Bricks";
import { Avatar, PlayBrick } from "./Glaze";
import { MicIcon, PauseGlyph, PlayGlyph } from "./Icons";
import { Mark } from "./Lockup";
import s from "./Walkthrough.module.css";

// The page's second moment: a voice note's seven steps, from Rosa's phone in
// Madrid to her grandson's in Lagos. A step every 3.2 s; clicking a step goes
// to it and pauses, and the button under the phone pauses and plays. It
// pauses off screen and in a hidden tab. The section's ground follows the
// step: gold while she speaks, pale while the note travels, glaze once it
// reaches him. Reduce Motion rests on the last step.

const STEP_MS = 3200;
const LAST = STAGES.length - 1;

type Ground = "gold" | "pale" | "glaze";

function ground(step: number): Ground {
  if (step < 2) return "gold";
  if (step < 5) return "pale";
  return "glaze";
}

// The step whose words take the most room. An invisible copy of the list,
// with that step open, sits under the real one, so the list keeps its
// tallest height whichever step is open and nothing below it moves.
const TALLEST = STAGES.reduce(
  (best, stage, i) => (stage.body.length + stage.time.length > STAGES[best].body.length + STAGES[best].time.length ? i : best),
  0,
);

const ENGLISH = ROSA.englishPhrases.join(" ");
const SECONDS_RECORDED = Number(WALKTHROUGH.recorded.split(":")[1]);

export function Walkthrough() {
  const [step, setStep] = useState(0);
  const [playing, setPlaying] = useState(true);
  const root = useRef<HTMLElement>(null);
  const restart = useClock(root, playing, STEP_MS, () => setStep((now) => (now + 1) % STAGES.length));

  useEffect(() => {
    if (prefersReducedMotion()) {
      setStep(LAST);
      setPlaying(false);
    }
  }, []);

  function pick(i: number) {
    setStep(i);
    setPlaying(false);
    restart();
  }

  return (
    <section
      ref={root}
      id="how"
      className={s.how}
      data-ground={ground(step)}
      data-running={playing}
      aria-labelledby="how-title"
    >
      <div className="container">
        <div className={s.intro}>
          <h2 id="how-title" className="title-2">
            {WALKTHROUGH.title}
          </h2>
          <p className={s.line}>{WALKTHROUGH.line}</p>
        </div>

        <div className={s.layout}>
          <div className={s.steps}>
            <ol className={s.list}>
              {STAGES.map((stage, i) => (
                <li key={stage.title}>
                  <button
                    type="button"
                    className={s.step}
                    data-state={i < step ? "done" : i === step ? "on" : "todo"}
                    aria-current={i === step ? "step" : undefined}
                    onClick={() => pick(i)}
                  >
                    <StepContent stage={stage} number={i + 1} open={i === step} />
                  </button>
                </li>
              ))}
            </ol>
            <ol className={`${s.list} ${s.ghost}`} aria-hidden="true">
              {STAGES.map((stage, i) => (
                <li key={stage.title}>
                  <span className={s.step}>
                    <StepContent stage={stage} number={i + 1} open={i === TALLEST} />
                  </span>
                </li>
              ))}
            </ol>
          </div>

          <div className={s.phoneColumn}>
            <div className={s.phone} aria-hidden="true">
              <div className={s.screen}>
                <Screen step={step} />
              </div>
            </div>
            <button type="button" className={s.toggle} onClick={() => setPlaying((on) => !on)}>
              {playing ? <PauseGlyph size={14} /> : <PlayGlyph size={14} />}
              {playing ? WALKTHROUGH.pause : WALKTHROUGH.play}
            </button>
          </div>
        </div>
      </div>
    </section>
  );
}

function StepContent({ stage, number, open }: { stage: Stage; number: number; open: boolean }) {
  return (
    <>
      <span className={s.number}>{number}</span>
      <span className={s.words}>
        <span className={s.title}>{stage.title}</span>
        {open && (
          <>
            <span className={s.body}>{stage.body}</span>
            <span className={s.chips}>
              <span className={s.time}>{stage.time}</span>
              <span className={s.place}>{stage.place}</span>
            </span>
          </>
        )}
      </span>
    </>
  );
}

// The phone's screen at each step: Rosa's conversation with him for the
// first five, then his lock screen, then his conversation with her.
function Screen({ step }: { step: number }) {
  if (step === 5) {
    return (
      <div key="lock" className={`${s.scene} ${s.lock}`}>
        <div className={s.notification}>
          <span className={s.appIcon}>
            <Mark width={26} />
          </span>
          <span className={s.notificationText}>
            <span className={s.notificationTop}>
              <span>{WALKTHROUGH.notification.title}</span>
              <span className={s.now}>{WALKTHROUGH.notification.time}</span>
            </span>
            <span className={s.notificationBody}>{WALKTHROUGH.notification.body}</span>
          </span>
        </div>
      </div>
    );
  }

  if (step === 6) {
    const [said, unsaid] = ENGLISH.split("garden");
    return (
      <div key="hers" className={s.scene}>
        <Header letter={ROSA.name.charAt(0)} {...WALKTHROUGH.her} />
        <div className={s.foot}>
          <div className={s.theirs}>
            <div className={s.playRow}>
              <PlayBrick playing size="small" />
              <BrickWaveform shape={NOTE_SHAPE.slice(0, 16)} played={9} size="small" />
            </div>
            <p className={s.heard}>
              {said}
              <span className={s.saying}>garden</span>
              <span className={s.unsaid}>{unsaid}</span>
            </p>
            <span className={s.meta}>{WALKTHROUGH.playing}</span>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className={s.scene}>
      <Header letter={WALKTHROUGH.him.name.charAt(0)} {...WALKTHROUGH.him} />
      {step === 0 && (
        <div key="recording" className={`${s.part} ${s.sheetWrap}`}>
          <div className={s.sheet}>
            <span className={s.live}>
              <span className={s.liveDot} data-loop="" />
              {WALKTHROUGH.listening}
            </span>
            <span className={s.timer}>{WALKTHROUGH.recorded}</span>
            <SecondBricks lit={SECONDS_RECORDED} />
            <span data-loop="">
              <LevelBricks />
            </span>
            <span className={s.mic}>
              <MicIcon />
            </span>
          </div>
        </div>
      )}
      {step === 1 && (
        <div key="writing" className={`${s.part} ${s.writing}`}>
          <span className={s.writingLabel}>
            <span className={s.writingDot} data-loop="" />
            {WALKTHROUGH.writing}
          </span>
          <p className={s.transcript} lang="es">
            {ROSA.spanish}
            <span className={s.caret} data-loop="" />
          </p>
        </div>
      )}
      {step >= 2 && (
        <div key="sent" className={`${s.part} ${s.foot}`}>
          <div className={s.mine}>
            {step <= 3 && (
              <p className={step === 3 ? s.originalSmall : s.original} lang="es">
                {ROSA.spanish}
              </p>
            )}
            {step >= 3 && <p className={s.translated}>{ENGLISH}</p>}
            <div className={s.mineStatus}>
              <BrickProgress lit={step} tone="onGlaze" />
              <span>{step === 2 ? WALKTHROUGH.sending : step === 3 ? WALKTHROUGH.translating : WALKTHROUGH.preparing}</span>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function Header({ letter, name, line }: { letter: string; name: string; line: string }) {
  return (
    <div className={s.header}>
      <Avatar letter={letter} tone="white" />
      <span className={s.headerText}>
        <span className={s.headerName}>{name}</span>
        <span className={s.headerLine}>{line}</span>
      </span>
    </div>
  );
}
