import { existsSync } from "node:fs";
import { join } from "node:path";
import type { CSSProperties } from "react";
import { Faq } from "@/components/Faq";
import { ButtonLink } from "@/components/Glaze";
import { HeroCrossing } from "@/components/HeroCrossing";
import { MarkWithRings } from "@/components/Lockup";
import { SamplePlayer } from "@/components/SamplePlayer";
import { SeenGate } from "@/components/SeenGate";
import { SiteFooter } from "@/components/SiteFooter";
import { SiteHeader } from "@/components/SiteHeader";
import { Walkthrough } from "@/components/Walkthrough";
import { Waitlist } from "@/components/Waitlist";
import { Ways } from "@/components/Ways";
import { Who } from "@/components/Who";
import { APP_NAME, HERO_NOTE, PROMISE, PROMISE_LINE, SAMPLE, WAITLIST } from "@/lib/site";
import s from "./page.module.css";

// The page is rendered once, at build time, so this looks at the files then.
function hasSample(): boolean {
  return [SAMPLE.original, SAMPLE.translated].every((file) => existsSync(join(process.cwd(), "public", file)));
}

const VOICE_BLOCKS = [
  {
    title: "What we keep",
    text: "The recording you make when you join, on our server, with the date you agreed.",
  },
  {
    title: "What it’s for",
    text: "Only to speak your own words, when someone plays a message you sent. It is never given to other people.",
  },
  {
    title: "Delete it any time",
    text: "In Profile, under Your voice. Your messages then use the phone’s voice. Delete your account, and your voice goes with it.",
  },
];

// The hero enters once: each part rises 16 and fades in, 0, 120, 200 and
// 280 ms apart.
const enter = (ms: number) => ({ "--delay": `${ms}ms` }) as CSSProperties;

export default function Home() {
  return (
    <>
      <SiteHeader />

      <main>
        <section className={s.hero} aria-labelledby="promise">
          <div className={`container ${s.heroInner}`}>
            <div className={s.heroText}>
              <h1 id="promise" className={`${s.promise} ${s.enter}`}>
                {PROMISE}
              </h1>
              <p className={`${s.lead} ${s.enter}`} style={enter(120)}>
                {PROMISE_LINE}
              </p>
              {hasSample() && (
                <div className={s.enter} style={enter(160)}>
                  <SamplePlayer original={SAMPLE.original} translated={SAMPLE.translated} />
                </div>
              )}
              <div className={`${s.actions} ${s.enter}`} style={enter(200)}>
                <ButtonLink href="#join">Try it first</ButtonLink>
                <ButtonLink href="#how" variant="outline">
                  See how it works
                </ButtonLink>
              </div>
              <p className={`${s.note} ${s.enter}`} style={enter(280)}>
                {HERO_NOTE}
              </p>
            </div>
            <HeroCrossing />
          </div>
        </section>

        <Who />

        <Walkthrough />

        <Ways />

        <section className={s.voice} aria-labelledby="voice-title">
          <div className={s.voiceSlab}>
            <div className={`container ${s.voiceInner}`}>
              <h2 id="voice-title" className={s.statement}>
                Your voice stays yours.
              </h2>
              <p className={s.voiceLead}>
                To speak your words in your voice, {APP_NAME} keeps a recording of it, only with your agreement. This
                is exactly what that means.
              </p>
              <ul className={s.blocks}>
                {VOICE_BLOCKS.map((block) => (
                  <li key={block.title} className={s.block}>
                    <span className={s.blockBrick} aria-hidden="true" />
                    <h3 className={s.blockTitle}>{block.title}</h3>
                    <p className={s.blockText}>{block.text}</p>
                  </li>
                ))}
              </ul>
              <p className={s.noVoice}>
                Rather not record your voice? You can still talk: people hear your messages in their phone’s voice.
              </p>
            </div>
          </div>
        </section>

        <section id="faq" className={s.faq} aria-labelledby="faq-title">
          <div className={`container ${s.faqInner}`}>
            <h2 id="faq-title" className={`title-2 ${s.faqTitle}`}>
              Questions
            </h2>
            <div className={s.faqList}>
              <Faq />
            </div>
          </div>
        </section>

        <section id="join" className={s.join} aria-labelledby="join-title">
          <div className={`container ${s.joinInner}`}>
            <div className={s.joinText}>
              <SeenGate>
                <MarkWithRings />
              </SeenGate>
              <h2 id="join-title" className={s.joinTitle}>
                {WAITLIST.title}
              </h2>
              <p className={s.joinLine}>{WAITLIST.line}</p>
              <ol className={s.steps}>
                {WAITLIST.steps.map((step, i) => (
                  <li key={step} className={s.stepItem}>
                    <span className={s.stepNumber} aria-hidden="true">
                      {i + 1}
                    </span>
                    <span className={s.stepText}>{step}</span>
                  </li>
                ))}
              </ol>
            </div>
            <Waitlist />
          </div>
        </section>
      </main>

      <SiteFooter />
    </>
  );
}
