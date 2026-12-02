# Shinar's website

A Next.js project, exported as plain files (ADR 0028). Its home page tells a
voice note's journey, in the Glaze design, light only (ADR 0037; the rules
are in `docs/design/glaze/README.md`, "The website").

| Command | What it does |
| --- | --- |
| `make web-dev` | run it on http://localhost:3100, reloading as files change |
| `make web-build` | build it into `web/out/`, checking the types |
| `make web-preview` | build it and serve `web/out/` on http://localhost:3100, as a host would |

Each installs the packages first when `package-lock.json` has changed. Node
20.9 or later is needed.

## Where things are

- `app/`: the home page, its layout, the Glaze tokens (`globals.css`), the
  icon; `privacy/`, `terms/` and `support/`, the pages the stores ask for
  (ADR 0032); `og.png/`, the picture a link to the site shows, drawn while
  building (it fetches Funnel Display and Funnel Sans from Google Fonts then,
  as `next/font` does)
- `components/`: Glaze's parts (`Glaze`: buttons, chips, the language pair,
  avatars, the play brick, the ID tile; `Lockup`: the mark; `Bricks`: sound
  as bricks; `Icons`), the hero's crossing (`HeroCrossing`), the
  walkthrough (`Walkthrough`), who it's for, the ways to talk, the
  questions, the waitlist, the sample player, the header and footer, the
  layout of the text pages; `SeenGate`, which holds a loop that ends until
  it is in view; `MotionProvider`, round every page, which sets up Motion
  (ADR 0028, addendum)
- `lib/site.ts`: the name, written only here until its trademark check is
  done (ADR 0021); the site's address; the copy, the design's labels
  included; the journey's stages
- `lib/glaze.ts`: the tokens again, for the preview picture, which cannot
  read CSS
- `lib/useClock.ts`: the clock of the two motion moments, which runs only
  while one plays, is on screen and the tab is in view
- `lib/motion.ts`: the easing and duration for Motion's animations;
  `lib/motion-features.ts`, Motion's features, loaded after the page is shown

## Motion

Two moments move on their own: the hero's crossing and the walkthrough.
Each is a count on `useClock`, from which every part is worked out, with CSS
transitions carrying each change; each has a pause button. CSS keyframes
play the small loops (the sign-up's rings, the voice tile's wave, the
recording's bricks); Motion (`framer-motion`) animates what changes with
the page's state (an answer sliding open, the waitlist's choice and its
thanks). Use its `m` components (`m.div`, not `motion.div`: the provider is
`strict`, so the full `motion` component fails rather than loading every
feature up front), and import from `framer-motion`, not `motion/react`,
which would bring all of Motion into the first load.

Reduce Motion: one rule in `globals.css` stops every CSS animation and
transition, the hero shows its finished card and the walkthrough its last
step, and Motion keeps only fades.

## The sample in the hero

"Hear Rosa say hello" plays two files, one after the other, and appears only
when both exist when the site is built:

- `public/sample/original.mp3`: Rosa saying hello, in Spanish
- `public/sample/translated.mp3`: the same words in English, in her voice,
  as Shinar delivered them

Use real output from Shinar, from a person who agreed to be heard on the
site. Never imitate a known person's voice.

## Hosting

On Vercel (ADR 0031), as a project made from this repository with its Root
Directory set to `web`; Vercel finds Next.js and builds it on each push to
`main`. `vercel.json` passes `/v1/waitlist` on to Shinar's server, so the
waitlist form posts to the name that served the page and needs no CORS. It
is the only path passed on: the site needs nothing else from the server.
