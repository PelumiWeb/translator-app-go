# ADR 0037: The website in Glaze

Status: accepted, 2026-12-02. Replaces Pearl on the website (ADR 0028, its
"Pearl, dark only"); the site's stack, hosting and waitlist are unchanged.

## Context

On 2026-12-02 the iPhone moved to Glaze (ADR 0036), and the website stayed
Pearl "until the owner asks". The same day the owner designed the website in
Glaze on their canvas and handed it over (`docs/design/glaze/website/`):
the approved design as source, its rules, and a task with two animation
timelines. The handoff was written for a separate website repo with Tailwind
and shadcn/ui, and asked for an audit first. The owner asked for it to be
built.

## Decision

**Glaze, light only.** The iPhone's light tokens, plus the site's own
(`goldText`, `goldLabel`, `lens`, a shadow colour), as CSS custom
properties in `web/app/globals.css`, and the same values in `web/lib/glaze.ts`
for the link preview picture, which cannot read CSS. No hex in a component.
`theme-color` is glaze and `color-scheme` light. The site has no dark mode:
the design has none.

**Funnel Display and Funnel Sans,** through `next/font/google`, as Plex was:
downloaded at build time and served by the site. One variable file per
family and subset covers every weight used; latin and latin-ext. Italic is
not loaded, since nothing on the site is italic. IBM Plex is gone.

**The repo's own stack, not the handoff's libraries.** The handoff names
Tailwind, shadcn/ui on Radix (Accordion, ToggleGroup, Button, Input, Label),
Sonner, Tabler Icons, and two design skills installed with `npx` (Taste
Skill, Impeccable). None is on the approved list, ADR 0028 turned Tailwind
down, and every part they would provide already exists here without them:
the questions are the browser's own disclosures, the phone choice is a
radio group, the form's result shows in place, and the few icons are inline
SVG after Tabler's style. So they were not added; adding any of them is the
owner's call. The handoff's own fallback ("CSS variables if the repo isn't
on Tailwind") is what was built.

**Two motion moments, one clock.** The hero's crossing and the walkthrough
each run on `useClock` (`web/lib/useClock.ts`): a `requestAnimationFrame`
loop that ticks only while the moment plays, is on screen
(IntersectionObserver) and the tab is visible, and keeps its place when
paused. The hero counts ticks of 100 ms from 0 to 118 and derives every
word, brick and status from the count; CSS transitions carry each change.
The walkthrough steps every 3.2 s; a click jumps and pauses; a button
pauses and plays. Each has a visible pause button.

**The walkthrough is timed, not driven by scroll.** The handoff allows a
scroll-driven version "only if it reads better" once the timed one works.
The timed one is built; the scroll-driven one is not, so nothing on the page
moves with the scroll. An invisible copy of the step list, with its longest
step open, keeps the list at its tallest height, so nothing below it moves
as the steps change (the page is the same height at every step).

**Loops that end.** The sign-up's rings play three times and the voice
tile's wave four, each starting once half of it is in view (`SeenGate`), so
neither is over before anyone sees it. The recording's level bricks and
blinking dots belong to the walkthrough and stop when it pauses.

**Reduce Motion.** Nothing moves: one rule in `globals.css` turns off every
animation and transition. The hero shows its finished card with Rosa's
Spanish on hers (the timeline's own frame 100 leaves her card empty, which
says less), and the walkthrough rests on its last step, paused. Either can
be played with its button.

**What changed from the Pearl site.** The header is no longer fixed at the
top: the design puts it on the hero's glaze slab. The scroll reveal
(`Reveals`) is gone: the design asks for no fade-in on every section. The
hero enters once, rising 16 and fading over 0.9 s, 120 ms apart. One
question is open at a time, the first one open, each still sliding.

**Honest to what the app does,** as ADR 0036 was:

- *Codes:* the design shows an 8-character code in tiles (`7K2Q 9F4M`).
  People add each other by ID or QR code, so the tile shows an ID
  (`@mateo`) beside a QR glyph.
- *The notification* reads "Sent a voice note · 0:14", as the server words
  it, not the design's "Sent a voice note, 0:14".
- *Anchors:* the questions keep `#faq`, which the help page, ADR 0032 and
  the marketing brief link to, rather than the handoff's `#questions`.

**The copy is the site's,** word for word, with typographic apostrophes.
The new labels come from the design ("Rosa is recording", "Pause the
walkthrough", the walkthrough's two conversation headers). Two of the "made
for" pairs now name their languages, French and Portuguese, as the design
does; before, only Rosa's pair named languages.

## Alternatives considered

**Tailwind and shadcn/ui, as the handoff asks.** The handoff's components
are Tailwind-styled; restyling them to Glaze means taking on Tailwind, its
build step and Radix's packages for parts the site already has. Left for the
owner to choose, with this recommendation against.

**Motion for the two moments.** Motion animates what changes with state,
and is already on the site. But each moment is a fixed timeline over sixty
small parts; a clock and CSS transitions draw it with no animation objects,
and Motion stays where it was: the questions sliding and the waitlist.

## Consequences

- At first load the home page fetches about 200 KB of script (gzipped,
  206 KB before), 7 KB of CSS, 12 KB of HTML and 51 KB of fonts in four
  preloaded files.
- The site and the iPhone share a look again; Android keeps Pearl until
  milestone 22.
- The favicon (`web/app/icon.svg`) is still Pearl's petrol and mint, as the
  app icon is, until the owner chooses a Glaze icon for both.
- The screenshots in `docs/glaze/website/` are taken under Reduce Motion.
  Lighthouse and the handoff's two design skills were not run: they are not
  installed, and installing them is the owner's call.
