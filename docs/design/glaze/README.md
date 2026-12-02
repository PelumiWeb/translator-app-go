# Glaze: Shinar's design

Glaze is cobalt glaze, gold and white, after the glazed brick of the plain of
Shinar. It replaced Pearl in the iPhone app on 2026-12-02 (ADR 0036). Android
and the website are still Pearl until they are moved (milestone 22 for
Android; the website when the owner asks).

The designs are on the owner's canvas, page "Glaze":
https://claude.ai/artifact/DbnJDtRR9Xcg8RR88kVuMb. Seven screens: Chats,
Conversation, Recording, Face to face, Add someone, Your voice, and
Conversation at night. Screenshots of the iPhone app built to them, in light,
dark and the largest text size, are in `docs/glaze/`.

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
