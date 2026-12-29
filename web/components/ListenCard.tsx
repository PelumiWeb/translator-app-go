"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { replyLink, tokenFromPath, type Heard, type ListenWords } from "@/lib/listen";
import { BrickWaveform, NOTE_SHAPE } from "./Bricks";
import { ButtonLink, buttonClass, PlayBrick } from "./Glaze";
import invite from "./Invite.module.css";
import s from "./ListenCard.module.css";

type State = { at: "loading" } | { at: "ready"; heard: Heard } | { at: "ended" } | { at: "failed" };

// Fetches what the link holds, from the name that served the page
// (web/vercel.json passes it on to the server). Anything but a clear "no
// such link" can be tried again.
async function open(token: string | null): Promise<State> {
  if (!token) return { at: "ended" };
  try {
    const response = await fetch(`/v1/listen/${token}`, { cache: "no-store" });
    if (response.status === 404) return { at: "ended" };
    if (!response.ok) return { at: "failed" };
    return { at: "ready", heard: await response.json() };
  } catch {
    return { at: "failed" };
  }
}

const readToken = () => tokenFromPath(window.location.pathname);

export function ListenCard({ lang, htmlLang, words }: { lang: string; htmlLang: string; words: ListenWords }) {
  const [state, setState] = useState<State>({ at: "loading" });

  const load = useCallback(() => {
    let current = true;
    open(readToken()).then((next) => {
      if (current) setState(next);
    });
    return () => {
      current = false;
    };
  }, []);
  useEffect(load, [load]);

  function again() {
    setState({ at: "loading" });
    load();
  }

  if (state.at === "ended" || state.at === "failed") {
    const ended = state.at === "ended";
    return (
      <div role="alert" className={s.stack}>
        <h1 className={invite.heading}>{ended ? words.ended : words.failed}</h1>
        {ended ? (
          <p className={invite.lead}>{words.endedText}</p>
        ) : (
          <button type="button" className={`${buttonClass()} ${s.button}`} onClick={again}>
            {words.again}
          </button>
        )}
      </div>
    );
  }

  const heard = state.at === "ready" ? state.heard : null;
  return (
    <>
      <h1 className={invite.heading}>{words.heading}</h1>
      {heard ? (
        <Note heard={heard} htmlLang={htmlLang} words={words} onEnded={() => setState({ at: "ended" })} />
      ) : (
        <p className={`${s.card} ${s.loading}`} role="status">
          {words.loading}
        </p>
      )}
      {heard && (
        <>
          <div className={s.reply}>
            <div className={invite.actions}>
              <ButtonLink href={replyLink(lang, heard.handle)}>{words.reply}</ButtonLink>
            </div>
            <p className={s.replyText}>{words.replyText}</p>
          </div>
          <Report words={words} />
        </>
      )}
    </>
  );
}

// Who said it, the play brick, and the words in the listener's language.
// Nothing plays until it is pressed.
function Note({
  heard,
  htmlLang,
  words,
  onEnded,
}: {
  heard: Heard;
  htmlLang: string;
  words: ListenWords;
  onEnded: () => void;
}) {
  const audio = useRef<HTMLAudioElement>(null);
  const [playing, setPlaying] = useState(false);
  const [progress, setProgress] = useState(0);
  const [failed, setFailed] = useState(false);
  const until = new Date(heard.expires_at).toLocaleDateString(htmlLang, { day: "numeric", month: "long", year: "numeric" });

  async function toggle() {
    const element = audio.current;
    if (!element) return;
    if (playing) {
      element.pause();
      return;
    }
    // After a failure the element has to fetch it afresh.
    if (failed) element.load();
    setFailed(false);
    try {
      await element.play();
    } catch (error) {
      // Paused again before it began, which is not a failure.
      if (error instanceof DOMException && error.name === "AbortError") return;
      // It may have been stopped since the page opened.
      const now = await open(readToken());
      if (now.at === "ended") onEnded();
      else setFailed(true);
    }
  }

  return (
    <div className={s.card}>
      <p className={s.from}>
        <span className={s.fromLabel}>{words.from}</span> <bdi className={s.name}>{heard.name}</bdi>{" "}
        {heard.handle && (
          <bdi dir="ltr" className={s.handle}>
            @{heard.handle}
          </bdi>
        )}
      </p>
      <div className={s.player}>
        <button type="button" className={s.play} onClick={toggle} aria-label={playing ? words.pause : words.play}>
          <PlayBrick playing={playing} />
        </button>
        <BrickWaveform shape={NOTE_SHAPE} played={Math.ceil(progress * NOTE_SHAPE.length)} />
      </div>
      {failed && (
        <p role="alert" className={s.problem}>
          {words.failed}. {words.again}
        </p>
      )}
      <p className={s.words} lang={heard.lang} dir="auto">
        {heard.text}
      </p>
      <p className={s.until}>{words.until.replace("{date}", until)}</p>
      <audio
        ref={audio}
        src={`/v1/listen/${readToken()}/audio`}
        preload="none"
        onPlay={() => setPlaying(true)}
        onPause={() => setPlaying(false)}
        onTimeUpdate={(e) => setProgress(e.currentTarget.currentTime / (e.currentTarget.duration || 1))}
        onEnded={() => {
          setPlaying(false);
          setProgress(0);
        }}
      />
    </div>
  );
}

function Report({ words }: { words: ListenWords }) {
  const [sent, setSent] = useState<"no" | "sending" | "yes" | "failed">("no");

  async function report() {
    setSent("sending");
    try {
      const response = await fetch(`/v1/listen/${readToken()}/report`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: "{}",
      });
      setSent(response.ok ? "yes" : "failed");
    } catch {
      setSent("failed");
    }
  }

  if (sent === "yes") {
    return (
      <p role="status" className={s.reported}>
        <strong>{words.reported}</strong> {words.reportedText}
      </p>
    );
  }
  return (
    <div>
      <button type="button" className={s.report} onClick={report} disabled={sent === "sending"}>
        {words.report}
      </button>
      {sent === "failed" && (
        <p role="alert" className={s.reported}>
          {words.reportFailed}
        </p>
      )}
    </div>
  );
}
