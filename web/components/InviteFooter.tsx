import type { ReactNode } from "react";
import type { InviteWords } from "@/lib/invite";
import { APP_NAME } from "@/lib/site";
import { Lockup } from "./Lockup";
import s from "./Invite.module.css";

// The foot of the pages in the listener's language: what the page adds, then
// the logo and the pages in English, named in that language.
export function InviteFooter({ words, children }: { words: InviteWords; children?: ReactNode }) {
  return (
    <footer className={s.footer}>
      <div className={`container ${s.footerInner}`}>
        {children}
        <div className={children ? `${s.footerEnd} ${s.footerRule}` : s.footerEnd}>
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
  );
}
