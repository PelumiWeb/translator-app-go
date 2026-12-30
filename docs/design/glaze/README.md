# Glaze: Shinar's design

Glaze is cobalt glaze, gold and white, after the glazed brick of the plain of
Shinar. It replaced Pearl in the iPhone app on 2026-12-02 (ADR 0036), and on
the website the same day (ADR 0037). Android is still Pearl until milestone
22.

The designs are on the owner's canvas, page "Glaze":
https://claude.ai/artifact/DbnJDtRR9Xcg8RR88kVuMb. Seven screens: Chats,
Conversation, Recording, Face to face, Add someone, Your voice, and
Conversation at night. Screenshots of the iPhone app built to them, in light,
dark and the largest text size, are in `docs/glaze/`. The website's design,
its handoff and its timelines are in `website/`; screenshots of the built
site are in `docs/glaze/website/`.

These rules apply to every screen, designed or not.

## Tokens

Never a hex in a component. On iOS the tokens are `Palette`
(`UI/Design/Palette.swift`).

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| `ground` | `#FFFFFF` | `#0B1633` | Screen background |
| `surface` | `#EEF2FA` | `#15244A` | Their messages, cards, grouped rows, an unread chat |
| `surfaceStrong` | `#DCE5F6` | `#22335F` | A pale avatar tile, a pressed row |
| `line` | `#CCD6EA` | `#2A3B66` | Borders of fields and tiles |
| `lineSoft` | `#DCE3F0` | `#22335F` | Dividers |
| `glaze` | `#1A4BB0` | `#1A4BB0` | Header slab, primary buttons, record brick |
| `bubbleMine` | `#1A4BB0` | `#2A5FD0` | The user's messages |
| `ink` | `#0D2A6B` | `#F3F6FD` | Text |
| `ink2` | `#4A5878` | `#A9B7D6` | Secondary text, timestamps |
| `inkMuted` | `#5A6989` | `#8C9BC0` | Words not yet spoken, placeholders |
| `onGlaze` / `onGlaze2` | `#FFFFFF` / `#DCE5F6` | same | Text on glaze |
| `gold` | `#F2B23A` | `#F2B23A` | Voice and light: played bricks, the word being spoken, live dots, their half face to face |
| `goldSoft` | `#FCEBC4` | `#3A3318` | A language chip on white |
| `brickIdle` | `#C3CFE6` | `#33457A` | Bricks not yet played |
| `link` | `#1A4BB0` | `#8FB0FF` | Text buttons |
| `success` / `successSoft` | `#187A50` / `#E3F3EA` | `#5CCB94` / `#123326` | A voice that is ready |
| `danger` / `dangerSoft` | `#B23015` / `#FCE9E5` | `#FF8A70` / `#3A1A14` | Delete my voice |

Gold is a fill, never text on white: it fails contrast. Text on gold is
`#0D2A6B` in both modes.

Added on iOS for what the designs draw but the table does not name: `onGold`
(text on gold, `#0D2A6B` in both modes), `field` (what is typed into: the
ground by day, a surface at night, as the night conversation draws it),
`slabTile` (a tile on the slab: white by day, `#DCE5F6` at night), and
`playBrick` / `onPlayBrick` (a note's play button: ink with a gold glyph by
day, gold with a dark glyph at night).

## Type

- **Funnel Display** 700 for titles and names, 500 for big spoken lines and
  the timer. **Funnel Sans** 400, 500, 600 and italic 400 for everything
  else. Both from Google Fonts, under the SIL Open Font License.
- Scale: title 34/40 -0.6 · name 30/34 · section 22/28 and 20/26 · live
  transcript 32/40 · face-to-face line 30/36 · timer 56/60 tabular ·
  message transcript 21/29 (500) · body 17/23 · preview 15/20 · caption
  13/18 · micro 12/16 · tab label 11 (600).
- Dynamic Type stays on. Only the display sizes are capped, at about 1.4
  times. On iOS each size is a `TextRole`, set with `.textRole(.body)`.
- Funnel covers Latin only. Arabic, Cyrillic, Hindi, Korean and the other
  scripts, and Latin letters outside it such as Yoruba's and Vietnamese's
  dotted ones, fall back to the system font. That is expected.

## Shape: the brick

Radii: chip 7 · button and small tile 11 to 12 · avatar 14 (52 pt) or 15
(56 pt) · record brick 16 (58 pt) · send brick 24 (84 pt) · message 16, with
the sender's bottom corner at 4 · card 16 to 20 · the slab's bottom and a
sheet's top 30.

Waveforms are bricks, not bars: 7 by 5 pt, 2 pt apart, radius 1.5, one to
five to a column.

## The mark

An S laid in ten bricks, the first voice on top and the second below (ADR
0045). Its geometry, files and the first-launch intro are in `mark/`; on the
iPhone it is `ShinarMark`. The website and Android still have the two circles.

- On glaze: `gold` over white. On the ground: `markFirst` over `markSecond`,
  `#1A4BB0` over `#0D2A6B` in light and `#F2B23A` over `#FCE7B5` in dark.
  Never gold and white on a light ground.
- Beside the name: the mark 32 pt tall, a 10 pt gap, "shinar" in Funnel
  Display 700 at 22 pt. No line under it, no container.
- The two circles on the welcome and the empty Chats screen (`TwoVoices`) are
  an illustration of two people talking, not the logo.

## Behaviour

- One authored motion per screen: playback lights the words and glazes the
  bricks; recording raises the level bricks; sending lays bricks. No
  decorative loops. With Reduce Motion each is an instant change.
- Touch targets at least 44 by 44 pt. Safe areas respected; the slab runs
  under the status bar.
- Icons are SF Symbols on iOS, Tabler on Android.
- Light and dark ship together. Check both, and a large text size, before
  calling a screen done.

## Words

- A button is a verb and an object, and keeps its name through a flow.
- People's own words: "Speaks Spanish", "In Rosa's own voice", "Preparing
  your voice in Spanish". No em dashes. No "seamless", "elevate", "unleash".
- What a screen says about privacy matches what the server keeps. Change the
  words, not the facts.

## The website

The site is the louder version: bigger slabs of colour, bigger type, and two
motion moments. Its handoff is `website/` (written for another repo; ADR
0037 says what was built here and why). These rules add to the ones above.

- **Light only.** The light tokens, as CSS custom properties in
  `web/app/globals.css`, plus the site's own: `goldText` `#3E2F05` (body
  text on gold), `goldLabel` `#5C4508` (labels and inactive steps on gold),
  `lens` `#FCE7B5` (the overlap in the mark) and `shade` `#05143C` (the
  colour of shadows). `web/lib/glaze.ts` has the same values for the link
  preview picture. Gold is never text on white or on glaze.
- **Type.** Funnel Display 700: the hero `clamp(46px, 5.4vw, 78px)`, 0.96,
  -0.035em; section titles `clamp(38px, 4.6vw, 66px)`, 1, -0.03em (the
  `title-2` class); the two statements ("Your voice stays yours.", "Try it
  first") `clamp(44px, 7vw, 104px)` and `clamp(44px, 6vw, 88px)`, 0.95.
  Funnel Display 500 for the spoken lines. Funnel Sans for the rest: lead
  `clamp(18px, 1.6vw, 22px)`, body 18/1.5, small 14 to 15, labels 600.
- **Layout.** Content between the same two edges in every section: 1280
  wide at most, `clamp(20px, 5vw, 64px)` at the sides (`.container`).
  Sections `clamp(80px, 10vw, 140px)` top and bottom. Slabs radius 48,
  cards 28 to 32, chips 7 to 10, buttons 16 (56 tall; the nav's 48, radius
  14). Check at 1440, 1024, 768, 390 and 320: nothing overflows, every
  control is at least 44 tall.
- **Motion.** One easing, `cubic-bezier(0.22, 0.61, 0.36, 1)`. The hero
  enters once. Buttons rise 2 on hover and press to 1 at 0.98; cards rise 2.
  Two moments only, the hero's crossing and the walkthrough, each with a
  pause button, each pausing off screen and in a hidden tab
  (`web/lib/useClock.ts`). Loops that are only decoration end, and start
  when seen (`SeenGate`). Only transform, opacity, clip-path and colour
  move; no scroll-driven motion, no parallax, no fade-in on every section.
  Reduce Motion: nothing moves, nothing is hidden.
- **Words.** The site's copy stays as it is; new labels come from the
  design. No em dashes. Buttons are a verb and an object.
