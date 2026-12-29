import { INVITE } from "@/lib/invite";
import { listenPage } from "@/lib/listen";
import { InviteFooter } from "./InviteFooter";
import { ListenCard } from "./ListenCard";
import { SiteHeader } from "./SiteHeader";
import invite from "./Invite.module.css";

// Something a person said, for someone without the app to hear in their own
// language and in the speaker's voice (ADR 0042). Everything on the page is
// in the listener's language, as on the invitation.
export function Listen({ lang }: { lang: string }) {
  const { words, htmlLang, dir } = listenPage(lang);
  return (
    <div lang={htmlLang} dir={dir}>
      <SiteHeader links={false} />
      <main>
        <section className={invite.slab}>
          <div className={`container ${invite.slabInner}`}>
            <ListenCard lang={lang} htmlLang={htmlLang} words={words} />
          </div>
        </section>
      </main>
      <InviteFooter words={INVITE[lang]} />
    </div>
  );
}
