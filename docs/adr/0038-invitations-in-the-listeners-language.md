# ADR 0038: Invitations in the listener's language

Status: accepted, 2026-12-03

## Context

Until now, Add someone's "Share my code" sent `shinar://add/<ID>` with a line
in the sender's own language. That worked only for someone who already had
the app. For anyone else the link did nothing: most chat apps do not even
make a `shinar://` link tappable. The line was also in the wrong language.
Rosa, who speaks Spanish, would invite her grandson in Spanish.

The owner asked on 2026-12-02 for a way to invite someone to download and
use Shinar in that person's own language. The owner also decided two things:

- The invitation leads to the App Store. It is meant for when the app is
  live there (checkpoint 18.14), not to the soft launch's waitlist.
- The links wait for a domain of Shinar's own. They are not sent out on
  the Vercel address.

## Decision

**The sender chooses the listener's language.** Add someone has a "They
speak" choice above Send an invite. It offers the 21 languages the iPhone
app is written in, each by its own name. It remembers the last choice, and
starts at the sender's own language. The sender knows who they are
inviting; guessing from their phone would be wrong in exactly the case
Shinar is for.

**The message is written in that language from the app's own
translations,** whatever the phone's language. The app loads the chosen
language's folder of `Localizable.xcstrings` (`Language.appWords`), so the
invitation is translated once and checked with the rest of the app. It
says who is writing, what Shinar does for the two of them, and the
sender's ID. It names no languages, so no grammatical case or gender
depends on the listener.

**The link is the website's, so it works everywhere.**
`https://<site>/i/<language>/<ID>` opens:

- **the app, on Add <ID>,** where it is installed, through Universal Links:
  `/.well-known/apple-app-site-association` on the site and the
  Associated Domains entitlement in the app. Two paths: `/i/*/*` and
  `/add/*`.
- **otherwise, a page in that language** (`web/app/i/[lang]`). It shows
  who invited, the promise, the App Store button, what it costs to listen
  and to send, and three steps. The last step is to open the invitation
  again, or type the ID in Add someone. Each page's link preview (title and
  description) is in its language too, over a picture with no words
  (`/i/og.png`). The same invitation is offered in the other 20 languages
  at the foot of the page, for a sender who guessed wrong.

The site stays plain files (ADR 0028). It is built once per language with
nobody's ID in it. Vercel serves the page for every ID by a rewrite
(`web/vercel.json`), and the page reads the ID from the address in the
browser. Nothing is sent to the server, and the server is unchanged.

**The QR code is the same kind of link,** `https://<site>/add/<ID>`. A phone
camera opens the app where it is installed. Otherwise it opens the
invitation in the browser's language, since nobody chose one. The app
still reads the old `shinar://add/<ID>` links and codes, which testers have
shared.

**The site's address is in one place per project:** `SITE_URL` in
`web/lib/site.ts`, and the `SITE_HOST` build setting on the iPhone. The
app reads `SITE_HOST` for `Brand.website`, and the entitlement names it too.

## What was weighed and left out

- **Carrying the invitation through the install** (deferred deep linking),
  so the app opens on Add <ID> the first time without a second tap. iOS
  offers no way to do this. It needs a third-party service such as Branch
  or AppsFlyer, which is not an approved dependency and would see every
  invitation. The other way is reading the clipboard on first launch,
  which iOS asks the person about. Instead, the page's last step says to
  open the invitation again after signing up. The app keeps an ID from a
  link through sign-up, as it already did.
- **The inviter's name and voice on the page.** These need a public
  endpoint that answers, for any ID, a name and a language: a way to
  enumerate people that sign-in now prevents. The message in the chat
  already carries the name, because the sender sends it. The page shows
  only the ID from its own address.
- **A voice invitation,** a few words spoken into the listener's language
  in the sender's voice. It would show Shinar better than any words, and
  it is built from parts that exist (the interpreter and sharing, 18.17).
  But a share sheet handed both a file and a link loses one of them in
  some apps, and each invitation would cost a translation and a voice.
  It is left for later.
- **Detecting the listener's language from their browser** for every link.
  A link preview is fetched by the chat app's server, which runs no
  script, so a preview in the right language needs the language in the
  address. Only the QR code, which has no chosen language, follows the
  browser.
- **A search engine.** The pages are `noindex`, since each address names a
  person.

## Consequences

- Before it ships, the owner needs: the domain, pointed at Vercel; the
  `SITE_HOST` build setting and `SITE_URL` changed to it; Associated
  Domains switched on for the App ID, with the App Store profile made again
  and the `IOS_PROFILE` secret replaced (otherwise the TestFlight build
  fails to sign). The app's Apple ID is in `APP_STORE_ID`, read from
  Apple's StoreKit sandbox; until the app is live, Apple's page for it says
  it is not available.
- The website now has pages in 21 languages, translated by Claude. Yoruba
  and Hausa, as in the app, should be read by a native speaker before
  launch.
- Android keeps `shinar://add/<ID>` until milestone 22, which brings
  invitations, App Links (`/.well-known/assetlinks.json`) and a Google Play
  button to the page. Until then, Android's scanner refuses an iPhone's new
  QR code, since it reads only `shinar://add/`; the ID can still be typed.
