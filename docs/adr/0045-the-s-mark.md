# ADR 0045: The S mark, on the iPhone first

Status: accepted, 2026-12-30. Settles the icon ADR 0036 left open, on the
iPhone.

## Context

The app icon was still Pearl's petrol and mint, and the mark two overlapping
circles on a line. On 2026-12-30 the owner handed over a new mark, an S laid
in ten bricks, with its icons, a splash screen and a first-launch intro
(`docs/design/glaze/mark/HANDOFF.md`). The handoff is written for a React
Native app and covers iOS and Android, not the website.

## Decision

**Built natively, on the iPhone only.** New phone work is iPhone only until
milestone 22, and Android is still Pearl: a cobalt splash would open onto
petrol screens. The Android files wait in `docs/design/glaze/mark/assets/`.

**The icon** has the handoff's three versions, light, dark and tinted, with
the S smaller: two thirds of the height, not 86%. On the owner's home screen
the handoff's looked too tall and off centre, close to the edge above and
below and far from it at the sides. `ios/scripts/render-icon.swift` draws
them from the mark's geometry.

**The launch screen** is the S and the name on glaze, by day and at night, as
a picture named in `UILaunchScreen`. The name is in that picture and in the
icon's design, so ADR 0021's "written once" no longer covers the launch
screen: a new name needs a new picture.

**The cover** (`LaunchCover`) draws the same picture from the mark's geometry
(`MarkBrick`), then fades, or the first time lays the bricks. The window is
dark while the intro plays, for white status bar text on glaze.

**The mark at night.** The handoff gives colours for cobalt and for light
grounds. On the night ground the mark is gold over `#FCE7B5`, the handoff's
colours for the dark icon.

**The two circles stay as an illustration** (`TwoVoices`) on the welcome and
the empty Chats screen, as the handoff asks. They are no longer the logo.

## Consequences

- `render-icon.swift` replaces `render-brand.swift`, which drew the old icon
  and launch mark. The launch screen's pictures are the handoff's.
- The Play Store and Android launcher files in the handoff still have the
  taller S: to be drawn again in milestone 22.
- Until milestone 22 Android keeps the old mark, and the website keeps it
  until the owner asks for it there.
