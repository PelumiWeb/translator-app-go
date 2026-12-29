import { INVITE, INVITE_LANGUAGES, withName } from "@/lib/invite";
import { APP_STORE_URL } from "@/lib/site";
import { ButtonLink } from "./Glaze";
import { InviteFooter } from "./InviteFooter";
import { FollowBrowserLanguage, InvitedBy, LanguageLinks, LastStep, OpenInApp } from "./InviteParts";
import { SiteHeader } from "./SiteHeader";
import s from "./Invite.module.css";

// The invitation, in one language (ADR 0038): who invited, the promise, the
// App Store, and how to start; at the foot, the same in other languages.
// Everything on it is in that language, so the header has only the logo,
// and help, privacy and terms are named in it though they are in English.
export function Invite({ lang, followBrowser = false }: { lang: string; followBrowser?: boolean }) {
  const words = INVITE[lang];
  const htmlLang = words.htmlLang ?? lang;
  return (
    <div lang={htmlLang} dir={words.dir ?? "ltr"}>
      {followBrowser && <FollowBrowserLanguage />}
      <SiteHeader links={false} />

      <main>
        <section className={s.slab} aria-labelledby="invitation">
          <div className={`container ${s.slabInner}`}>
            <InvitedBy label={words.invitedBy} />
            <h1 id="invitation" className={s.heading}>
              {withName(words.heading)}
            </h1>
            <p className={s.lead}>{words.line}</p>
            <div className={s.actions}>
              <ButtonLink href={APP_STORE_URL}>{withName(words.get)}</ButtonLink>
              <OpenInApp label={withName(words.open)} />
            </div>
            <div className={s.notes}>
              <p>{words.platform}</p>
              <p>{words.price}</p>
            </div>
          </div>
        </section>

        <section className={`container ${s.start}`} aria-labelledby="start">
          <h2 id="start" className="title-2">
            {words.stepsTitle}
          </h2>
          <ol className={s.steps}>
            {words.steps.map((step, i) => (
              <li key={step} className={s.step}>
                <span className={s.number} aria-hidden="true">
                  {i + 1}
                </span>
                <span className={s.stepText}>{withName(step)}</span>
              </li>
            ))}
            <li className={s.step}>
              <span className={s.number} aria-hidden="true">
                {words.steps.length + 1}
              </span>
              <LastStep withId={words.stepWithId} without={words.step} add={words.addSomeone} />
            </li>
          </ol>
        </section>
      </main>

      <InviteFooter words={words}>
        <nav aria-labelledby="read-in">
          <p id="read-in" className={s.readIn}>
            {words.readIn}
          </p>
          <LanguageLinks current={lang} languages={INVITE_LANGUAGES} />
        </nav>
      </InviteFooter>
    </div>
  );
}
