# Shinar website: design rules (Glaze)

The site uses Glaze, the app's system: cobalt glaze, gold and white, after the glazed brick of the plain of Shinar. The site is the louder version, with bigger slabs of colour, bigger type and two motion moments.
Design source: `docs/glaze/Website.dc.html`. `docs/glaze/glaze-website.md` explains how to read it.

## Skills

- Taste Skill (`npx skills add Leonxlnx/taste-skill`) and Impeccable (`npx impeccable install`) are installed in this repo. Use them for every UI change.
- Where they disagree with this file, this file wins on palette, type, copy and the two motion moments. Their rules win on everything else: hover layer, focus, contrast, performance, responsive checks.

## Tokens (no raw hex in components)

| Token | Value | Use |
|---|---|---|
| `glaze` | `#1A4BB0` | Hero, sign-up slab, walkthrough steps 6 and 7, voice-notes tile |
| `ink` | `#0D2A6B` | Text on white, surface and gold; footer ground |
| `ink2` | `#4A5878` | Secondary text on white and surface |
| `inkMuted` | `#5A6989` | Words not yet spoken |
| `surface` | `#EEF2FA` | Use-case rows, text tile, walkthrough steps 3 to 5 |
| `surfaceStrong` | `#DCE5F6` | English word-bricks before they're spoken; secondary text on glaze |
| `line` / `lineSoft` | `#CCD6EA` / `#DCE3F0` | Inputs and code tiles / FAQ dividers |
| `gold` | `#F2B23A` | Buttons, Rosa's side, the "Your voice" slab, played bricks, current-word underline |
| `goldText` / `goldLabel` | `#3E2F05` / `#5C4508` | Body text on gold / labels and inactive steps on gold |
| `brickIdle` | `#C3CFE6` | Unplayed bricks |
| `lens` | `#FCE7B5` | The overlap in the logo mark |

Gold is never text on white or on glaze. Text on gold uses `ink`, `goldText` or `goldLabel`.

## Type

- **Funnel Display 700:** h1 `clamp(46px, 5.4vw, 78px)`, line-height 0.96, tracking -0.035em. Section h2 `clamp(38px, 4.6vw, 66px)`, 1, -0.03em. Statement h2s ("Your voice stays yours.", "Try it first") `clamp(44px, 7vw, 104px)` and `clamp(44px, 6vw, 88px)`, 0.95. h3 26 to 34px.
- **Funnel Display 500:** the spoken lines in the demos, 24 to 30px.
- **Funnel Sans:** lead `clamp(18px, 1.6vw, 22px)` / 1.45, body 18px / 1.5, small 14 to 15px, labels 600.
- Load through the framework's font loader with latin and latin-ext, `display: swap`. IBM Plex is removed.

## Layout

- Container max-width 1280px, side padding `clamp(20px, 5vw, 64px)`. Left and right edges equal on every section.
- Section padding `clamp(80px, 10vw, 140px)` top and bottom. Each section is one or two screens tall at 1440 × 900.
- Radii: slabs 48 (hero bottom, the gold section inset 8 to 20px from the viewport, sign-up top), cards 28 to 32, chips 7 to 10, buttons 16 (56px tall; nav button 48px, radius 14).
- Check at 1440, 1024, 768, 390 and 320.

## Motion

- One easing everywhere, kept from the current site: `cubic-bezier(0.22, 0.61, 0.36, 1)`.
- The hero enters once on load: rise 16px and fade over 0.9s, staggered 0, 120, 200 and 280ms (h1, lead, buttons, note).
- Hover: buttons rise 2px and press to 1px at scale 0.98; cards rise 2px. Nothing tilts.
- Two moments only: the hero crossing and the walkthrough. Each has a visible pause button and pauses when off-screen or when the tab is hidden.
- Decorative loops end: the sign-up rings play 3 times, the voice tile's wave 4 times.
- Animate only transform, opacity, clip-path and colour. No scroll-jacking, no parallax, no fade-in on every section.
- With `prefers-reduced-motion`, nothing moves: the hero shows its finished card, the walkthrough rests on step 7.

## Components and libraries

- Tailwind with the tokens in the theme (CSS variables if the repo isn't on Tailwind).
- shadcn/ui on Radix: Accordion (FAQ, single, collapsible, first item open), ToggleGroup (iPhone or Android), Button, Input, Label. Restyle every one to Glaze; no stock shadcn look.
- Sonner for the form's result toasts, shown only after the server answers.
- Tabler Icons for interface icons.
- Not on this site: Mantine and daisyUI (they compete with shadcn), cmdk, Vaul, Tremor, Recharts, Magic UI effects.
- Storybook is optional, for BrickWaveform, WordBricks and PhoneFrame.

## Copy

- Every word of the current site's copy stays, including the 11 FAQ answers and the privacy note. Don't rewrite it.
- New interface labels come from the design source ("Rosa is recording", "Pause the walkthrough" and so on).
- No em dashes, no "seamless" or "elevate". Buttons are a verb and an object.
