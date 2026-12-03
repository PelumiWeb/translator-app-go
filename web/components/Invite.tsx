import { INVITE, INVITE_LANGUAGES, withName } from "@/lib/invite";
import { APP_NAME, APP_STORE_URL } from "@/lib/site";
import { ButtonLink } from "./Glaze";
import { FollowBrowserLanguage, InvitedBy, LanguageLinks, LastStep, OpenInApp } from "./InviteParts";
import { Lockup } from "./Lockup";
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

      <footer className={s.footer}>
        <div className={`container ${s.footerInner}`}>
          <nav aria-labelledby="read-in">
            <p id="read-in" className={s.readIn}>
              {words.readIn}
            </p>
            <LanguageLinks current={lang} languages={INVITE_LANGUAGES} />
          </nav>
          <div className={s.footerEnd}>
            <a href="/" hrefLang="en" className={s.home} aria-label={APP_NAME}>
              <Lockup size="small" />
            </a>
            <ul className={s.links}>
              {[
                { href: "/support", label: words.help },
                { href: "/privacy", label: words.privacy },
                { href: "/terms", label: words.terms },
              ].map((link) => (
                <li key={link.href}>
                  <a href={link.href} hrefLang="en" className={s.link}>
                    {link.label}
                  </a>
                </li>
              ))}
            </ul>
          </div>
        </div>
      </footer>
    </div>
  );
}
