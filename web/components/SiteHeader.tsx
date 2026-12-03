import { APP_NAME } from "@/lib/site";
import { ButtonLink } from "./Glaze";
import { Lockup } from "./Lockup";
import s from "./SiteHeader.module.css";

const LINKS = [
  { href: "/#how", label: "How it works" },
  { href: "/#faq", label: "Questions" },
];

// The same header on every page, on glaze: the top of the slab that the
// page's first part continues. Under 760 only the logo and Try it first.
// Without `links`, only the logo: the invitation page is in the listener's
// language, and the links lead to pages in English.
export function SiteHeader({ links = true }: { links?: boolean }) {
  return (
    <header className={s.header}>
      <div className={`container ${s.inner}`}>
        <a href="/" className={s.home} aria-label={links ? `${APP_NAME}, home` : APP_NAME}>
          <Lockup />
        </a>
        {links && <Nav />}
      </div>
    </header>
  );
}

function Nav() {
  return (
    <nav aria-label="On this site" className={s.nav}>
      <ul className={s.links}>
        {LINKS.map((link) => (
          <li key={link.href}>
            <a href={link.href} className={s.link}>
              {link.label}
            </a>
          </li>
        ))}
      </ul>
      <ButtonLink href="/#join" size="nav">
        Try it first
      </ButtonLink>
    </nav>
  );
}
