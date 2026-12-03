"use client";

import { useEffect, useSyncExternalStore, type ReactNode } from "react";
import { idFromPath, languageFor, withName, type InviteLanguage } from "@/lib/invite";
import { WORDMARK } from "@/lib/site";
import { ButtonLink } from "./Glaze";
import s from "./Invite.module.css";

// The parts of the invitation page that need the inviter's ID. The page is
// built once per language, with nobody's ID in it; Vercel serves it for
// every /i/<language>/<ID> (web/vercel.json), and the ID is read here, from
// the address, in the visitor's browser. It is sent nowhere.

const unchanging = () => () => {};

function useInviterId(): string | null {
  return useSyncExternalStore(unchanging, () => idFromPath(window.location.pathname), () => null);
}

function useOnIPhone(): boolean {
  return useSyncExternalStore(unchanging, () => /iPhone|iPad|iPod/.test(navigator.userAgent), () => false);
}

// Who invited: their ID on a white tile. The row keeps its height before the
// ID is read, so nothing below it moves.
export function InvitedBy({ label }: { label: string }) {
  const id = useInviterId();
  return (
    <p className={id ? s.from : `${s.from} ${s.hidden}`} aria-hidden={id ? undefined : true}>
      <span className={s.fromLabel}>{label}</span>
      <bdi dir="ltr" className={s.fromId}>
        {id ? `@${id}` : " "}
      </bdi>
    </p>
  );
}

// For someone who has the app already: it opens on Add <ID>, through the
// app's own link. Only on an iPhone, and only with an ID. A link to the
// page from a chat opens the app by itself (Universal Links); one tapped on
// the page itself does not, which is why this button is here.
export function OpenInApp({ label }: { label: string }) {
  const id = useInviterId();
  const onIPhone = useOnIPhone();
  if (!id || !onIPhone) return null;
  return (
    <ButtonLink href={`${WORDMARK}://add/${id}`} variant="outline">
      {label}
    </ButtonLink>
  );
}

// The last step: open the invitation again, or type the ID in Add someone;
// without an ID, ask for it.
export function LastStep({ withId, without, add }: { withId: string; without: string; add: string }) {
  const id = useInviterId();
  return <span className={s.stepText}>{fill(id ? withId : without, id, add)}</span>;
}

function fill(text: string, id: string | null, add: string): ReactNode[] {
  return text.split(/(\{id\}|\{add\})/).map((part, i) => {
    if (part === "{id}") {
      return (
        <bdi key={i} dir="ltr" className={s.stepId}>
          @{id}
        </bdi>
      );
    }
    if (part === "{add}") return <strong key={i}>{add}</strong>;
    return withName(part);
  });
}

// The same invitation in another language, for a listener the inviter
// guessed wrong for. Each name in its own language.
export function LanguageLinks({ current, languages }: { current: string; languages: InviteLanguage[] }) {
  const id = useInviterId();
  return (
    <ul className={s.languages}>
      {languages.map((language) => (
        <li key={language.tag}>
          <a
            href={id ? `/i/${language.tag}/${id}` : `/i/${language.tag}`}
            lang={language.htmlLang}
            hrefLang={language.htmlLang}
            className={s.language}
            aria-current={language.tag === current ? "page" : undefined}
          >
            {language.name}
          </a>
        </li>
      ))}
    </ul>
  );
}

// A QR code's /add/<ID> has no language: it moves on to the invitation in
// the first of the browser's languages that there is one in, English if
// none. Until then, or without scripts, the page shows it in English.
export function FollowBrowserLanguage() {
  useEffect(() => {
    const id = idFromPath(window.location.pathname);
    if (id) window.location.replace(`/i/${languageFor(navigator.languages)}/${id}`);
  }, []);
  return null;
}
