# Shinar: new app icon and splash screen

Replace the old mark (two overlapping circles on a line) with the new one, an S laid in ten bricks, in the Shinar mobile app. The website is out of scope.

If the repo has `docs/glaze/glaze-redesign.md` or a `CLAUDE.md` from the Glaze redesign, this file **overrides** three parts of them: "The mark", the launch screen and the first-launch intro. Everything else in them still applies.

Work in two phases. **Stop after Phase 1 and wait for my approval.**

## Phase 1: audit, change nothing

Report:

1. Whether native projects are generated (Expo prebuild) or committed and edited by hand, and the Expo SDK or React Native version.
2. Where the app icons and splash are configured today, for iOS and Android.
3. What controls when the splash hides, what the first JS frame is, and whether a "seen the intro" flag and an intro already exist.
4. Every place the old circles mark is used, with file and line.
5. Whether `react-native-svg` and `react-native-reanimated` are already installed. Don't add a dependency without asking.
6. Your plan, with anything risky.

## Phase 2: build, after approval

Copy `assets/` to where this repo keeps brand assets. Commit after each step.

### 1. App icon

| Use | File |
|---|---|
| iOS default | `assets/ios/icon-1024.png` |
| iOS dark | `assets/ios/icon-1024-dark.png` |
| iOS tinted | `assets/ios/icon-1024-tinted.png` |
| Android adaptive foreground | `assets/android/adaptive-foreground.png` |
| Android themed (monochrome) | `assets/android/adaptive-monochrome.png` |
| Android adaptive background | colour `#F2B23A` |
| Android devices without adaptive icons | `assets/ios/icon-1024.png` |
| Play Store listing | `assets/android/play-store-512.png` |

- The iOS files are square, opaque and unrounded on purpose: iOS applies the mask. Don't round or pad them.
- The Android foreground already sits inside the safe zone. Don't scale it again.
- **Expo config:** set `ios.icon` to `{ light, dark, tinted }`, `android.adaptiveIcon` to `{ foregroundImage, monochromeImage, backgroundColor }`, and `icon` to the iOS default. Check the keys against the docs for the installed SDK.
- **Committed native projects:** replace the `AppIcon` set in the asset catalog with the three 1024 files, and regenerate the Android `mipmap` launcher icons, including the round ones and the adaptive XML.

### 2. Native splash, shown on every launch

Ground `#1A4BB0` in light and dark mode. No spinner, no gradient.

- **iOS:** the S with the wordmark, centred on the screen. `assets/ios/splash-lockup@3x.png` at 160 pt wide (160 × 280 pt). With a storyboard, use the 1x, 2x and 3x files as an image set, centred on the screen itself, not on the safe area.
- **Android 12 and up:** the S alone, because the system splash only takes an icon: `assets/android/splash-icon-288dp.png`, a 288 dp canvas with the S inside the 192 dp circle. No icon background colour.
- **`expo-splash-screen`:** use its per-platform `ios` and `android` options. Set the iOS `imageWidth` to 160. Confirm how the installed version sizes the Android icon, so the S comes out about 175 dp tall.

The transparent margins in these files do the positioning. Don't trim them.

### 3. Hand-over to JS

The first JS frame must match the native splash exactly, so nobody sees the switch. Hide the native splash only after that frame has been drawn.

Positions, in pt from the centre of the full screen:

| Element | iOS | Android |
|---|---|---|
| Centre of the 1024 mark grid, drawn at 204.8 pt | 42 above | 0, then moves to 42 above |
| Wordmark | 44 pt line box, its top 78 below | hidden, then the same place as iOS |

Wordmark: "shinar", Funnel Display 700, 36 pt, line height 44, letter spacing -0.72, white, centred. If the font could still be loading, use the outlined paths in `assets/svg/splash-lockup.svg` instead.

**Launches after the first:** no animation. Cross-fade the splash into the app in 250 ms as soon as the first screen is ready.

### 4. First-launch intro

Plays once, while the "seen the intro" flag is unset. Set the flag when it ends. Open `reference/first-launch.html` in a browser to watch it on either platform.

Draw the mark from `assets/mark.ts`, which lists the ten bricks in laying order. `out` is cubic-bezier(0.22, 0.61, 0.36, 1); `inOut` is cubic-bezier(0.65, 0, 0.35, 1).

| ms | What happens | Easing |
|---|---|---|
| 0 to 200 | Hold on the native splash frame. | none |
| 200 to 360 | All ten bricks fade to 20% opacity. iOS: the wordmark fades out. | `out` |
| 200 to 500 | Android only: the mark moves up 42 pt. | `inOut` |
| 360 to 1455 | Bricks are laid one at a time, brick `i` starting at 360 + 75 × `i` and taking 420 ms: opacity 20% to 100%, scale 0.9 to 1 about its own centre, and up 14 units on the 1024 grid (2.8 pt). | `out` |
| 1260 to 1760 | The wordmark fades in and rises 10 pt. | `out` |
| 1760 to 2010 | Cross-fade into Welcome. | `out` |

- Run it on the UI thread.
- If the first screen isn't ready by 1760 ms, hold the finished splash until it is.
- **Reduce Motion:** skip to the finished splash, then cross-fade.
- Screen readers: the splash is one image labelled "Shinar". Hide the bricks from them.

### 5. The mark inside the app

Replace every use of the old circles mark found in Phase 1.

- One `ShinarMark` component, drawn from `assets/mark.ts` with `MARK_VIEWBOX_TIGHT` (528 × 894).
- On cobalt: gold `#F2B23A` over white. On white or light grounds: cobalt `#1A4BB0` over ink `#0D2A6B`. Never put the gold and white version on a light ground.
- Header lockup, such as on Welcome: the mark 32 pt tall, a 10 pt gap, then "shinar" in Funnel Display 700 at 22 pt.
- No line under it, no container, no change to its proportions.
- Keep the two breathing voices on Welcome and on the empty Chats screen. They're an illustration of two people talking, not the logo.

## Done means

- Checked on a release build, because development builds and Expo Go don't show the real splash.
- Screenshots of the home screen icon on iOS (light, dark, tinted) and Android (normal, themed).
- A slow-motion recording of a first launch and a later launch, with no jump, resize or flash at the hand-over.
- Reduce Motion checked.
- No reference to the old mark left in the app, and its unused files deleted.
- iOS and Android both build cleanly from a fresh checkout.

## Reference

- `reference/splash-390x844@3x.png`: the approved splash.
- `reference/first-launch.html`: the intro, playable.
- `assets/svg/`: vector versions of the icon, the mark and the splash lockup.
