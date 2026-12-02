# Task: rebuild the Shinar website in Glaze

Run this in Claude Code from the website repo, after reading `CLAUDE.md`.
In `docs/glaze/`:
- `Website.dc.html`: the approved design as source, with exact colours, sizes, copy and both animation timelines.
- `website.png` (optional): an export of the Website artboard from the design canvas.

## Reading the reference

`Website.dc.html` is a design-canvas file, not a page you can open. Read it as source:
- Styles are inline. `<helmet><style>` holds the hover classes, keyframes and the two media queries.
- `<sc-for list="{{x}}" as="y">` is a loop, `<sc-if value="{{x}}">` a condition, `{{x}}` a value.
- Values come from `renderVals()` in the `<script type="text/x-dc">` block at the end. `tick()` advances the hero clock `t` (one tick is 100 ms) and the walkthrough counter. Together they are the timeline spec.

Rebuild it in the repo's own stack. Don't port the canvas runtime or the inline-style approach.

## Rules

- Keep the URL, the anchors (`#how`, `#questions`, `#join`), metadata, analytics and the waitlist submission exactly as they work today.
- The form keeps its endpoint, payload, validation, honeypot field ("Leave this empty": visually hidden, still in the DOM) and its success and error handling.
- Phase 1 changes nothing. Stop after it and wait for approval.

## Phase 1: audit (read only)

Report:
1. Stack: framework and version, router, styling (CSS Modules, Tailwind, other), font loading, whether shadcn/ui is set up, analytics.
2. Where each current section lives, mapped to the new sections in Phase 2.
3. Today's motion: each keyframe set (breathe, ring, card, capA, capB, es, en, st1 to st3, segFill, playerRow, playerShow, dotsPlayed, partLeft, partRight, lens, rippleLeft, rippleRight, word, fade, arrive, caret, grow, appear, drop, rise, light, reveal, untilEnd, fromEnd, open) and how the walkthrough is driven (scroll, timer, sticky container). Confirm or correct this mapping:

   | Today | Becomes |
   |---|---|
   | `arrive` (60 ms word stagger) | the hero's Spanish words arriving |
   | `card`, `es`/`en`, `st1` to `st3`, `segFill`, `playerRow`, `dotsPlayed` | the hero crossing timeline |
   | `breathe`, `ring` | the recording level bricks and the sign-up rings |
   | `partLeft`, `partRight`, `rippleLeft`, `rippleRight`, `lens` | the logo mark and its rings on the sign-up |
   | the sticky phone walkthrough | the 7-step walkthrough, timed, with click to jump |

4. The waitlist form: endpoint, payload, honeypot, validation, what happens on success and on failure.
5. The plan, with risks (bundle size, hydration of the timelines, layout shift from the font swap).

## Phase 2: build (after approval)

Commit after each step. The site runs after every one.

1. **Skills.** `npx skills add Leonxlnx/taste-skill` and `npx impeccable install`. Read both. `CLAUDE.md` wins where they conflict on palette, type, copy and the two moments.
2. **Tokens and fonts** from `CLAUDE.md`. Funnel Display (500, 700) and Funnel Sans (400, 500, 600, italic 400). Remove IBM Plex. Set `theme-color` to `#1A4BB0` and `color-scheme` to light.
3. **Primitives.** Button (gold; outline on glaze), Chip, LanguagePair (gold chip, two-way arrow, glaze chip), CodeTiles, LogoMark (two circles, gold left and white right, with the lens `#FCE7B5`), PhoneFrame (340 × 680, radius 54, 10px ink bezel, white screen with radius 44, no fake status bar).
4. **Bricks.** BrickWaveform (columns of 7 × 5 bricks, 2px gaps, radius 1.5, heights from a pattern, played columns gold), BrickProgress (5 bricks, 12 × 7), SecondBricks (30 bricks, 7 lit for 0:07), LevelBricks (16 columns of 5 bricks revealed bottom-up with `clip-path`, 0.7 to 1.2 s, alternating).
5. **Sections**, top to bottom, all copy as today:
   1. **Nav and hero:** glaze slab, bottom radius 48. Nav 88px: logo, How it works, Questions, Try it first (gold, 48px). Hero: the text column (`flex: 1 1 520px`) beside the crossing (560 × 560). Spec below.
   2. **Made for people a language apart:** three surface rows (radius 28), each with a pair of chips (Español, Français, Português, each with English) beside its title and line. Then CodeTiles `7K2Q 9F4M` and the ID and code line.
   3. **How a voice note crosses the language barrier** (`#how`): spec below.
   4. **Three ways to talk:** Voice notes tile (glaze, `flex: 3`) holding a white voice card whose waveform waves gold 4 times; Text messages tile (surface, `flex: 2`); a full-width interpreter tile split into text, a gold Español half and a glaze English half.
   5. **Your voice stays yours:** gold slab inset from the viewport, the three facts each marked with an ink brick, the opt-out line in 600.
   6. **Questions** (`#questions`): Accordion, 11 items, the first open, plus and minus in a surface square.
   7. **Try it first** (`#join`): glaze slab, top radius 48. LogoMark with two rings, the three numbered steps (gold number bricks) and the form card.
   8. **Footer:** ink ground, logo, the Genesis 11 line, then Questions, Help, Privacy and Terms.
6. **Share image:** `og.png` redone in Glaze at 1200 × 630 (glaze ground, the h1, Rosa's gold card), through the framework's OG image route if it has one.
7. **Checks:** run Taste Skill's checklist and Impeccable's audit on the running site and fix what they find.

## The hero crossing

A clock `t` in ticks of 100 ms, from 0 to 118, then it loops. In the 560 × 560 container: the gold card at (0, 0), 400 wide; the white card at (140, 228), 420 wide; the pause button at (140, 512).

| `t` | What happens |
|---|---|
| 3 to 15 | The Spanish words of "Ven en agosto, el jardín estará lleno." arrive one every 200 ms (rise 10px and fade in) |
| 20 to 26 | Each word becomes a brick its own size, one every 100 ms: text transparent, ink fill, radius 6 |
| 30 | The Spanish bricks vanish. Six ink bricks fly from the gold card to the white card: translate (136px, 284px), 0.8 s, 70 ms apart, gone by 41 |
| 38 | The English words appear as pale bricks (`#DCE5F6`) |
| 30 to 58 | Status "Translating into English", then from 44 "Preparing her voice in English". Five progress bricks turn gold at 32, 37, 42, 47 and 52 |
| 58 to 98 | Playback: every 500 ms one English word turns from brick to text, with a 4px gold underline on the current word. The waveform turns gold left to right and the time counts to 0:14. Status "In her voice" |
| 98 to 118 | The finished card holds |

Before 30 the status reads "Rosa is recording". One client component drives the clock with `requestAnimationFrame`. It pauses on the button, when off-screen (IntersectionObserver) and when the tab is hidden.

## The walkthrough

- Seven steps with today's copy. The active step shows its description, its time chip (as today) and a city chip: Madrid for steps 1 to 5, Lagos for 6 and 7.
- The section's ground follows the step: gold for 1 and 2, surface for 3 to 5, glaze for 6 and 7, crossfading over 0.7 s. Text colours for each ground are in the `TH` object in the reference.
- Steps advance every 3.2 s. Clicking a step jumps to it and pauses. A pause and play button sits under the phone.
- The phone screen per step:
  1. Recording: "Listening", 0:07, SecondBricks, LevelBricks, the gold mic brick.
  2. The Spanish transcript with a gold caret and "Writing down what she said".
  3. Her glaze bubble with "Sending" and 2 of 5 bricks.
  4. The Spanish, smaller, above the English, with "Translating into English" and 3 of 5 bricks.
  5. English only, with "Preparing her voice in English" and 4 of 5 bricks.
  6. His lock screen with the notification: Rosa, now, "Sent a voice note, 0:14".
  7. His conversation with the note playing and "garden" underlined.
- Steps 1 to 5 are on Rosa's phone (header: Mateo, Hears English). Steps 6 and 7 are on his.
- Only once the timed version works, and only if it reads better: drive the steps by scroll inside this section (sticky phone), keeping click and pause. No scroll-jacking anywhere else.

## Responsive

- Under 760px: the nav keeps only the logo and Try it first, the hero crossing scales to 0.6 from its top left, the phone scales to 0.88, and every split stacks with the text first.
- Nothing overflows at 320px. Every control is at least 44px tall.

## Done means

- Screenshots at 1440, 1024, 768, 390 and 320 in `docs/glaze/screens/`.
- Taste Skill's checklist is clean and Impeccable's audit shows nothing above minor.
- With reduced motion on, nothing moves and nothing is hidden.
- Lighthouse performance and accessibility at 95 or above on mobile.
- The waitlist form submits to the same endpoint and shows its result only after the server answers.
- A short list of anything that couldn't match the design, and why.
