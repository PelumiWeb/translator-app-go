# ADR 0036: The Glaze design on the iPhone

Status: accepted, 2026-12-02. Replaces ADR 0019 on the iPhone; Android keeps
Pearl until milestone 22.

## Context

On 2026-12-02 the owner chose a new look for Shinar from three directions on
their Claude Design canvas: "Glaze", cobalt glaze, gold and white, after the
glazed brick of the plain of Shinar. They designed seven screens (Chats, a
conversation, recording, face to face, adding someone, your voice, and the
conversation at night), wrote its rules (`docs/design/glaze/README.md`), and
asked for it to be built. The task they wrote was for a React Native app; this
one is native, so it was built in SwiftUI with the same tokens, type and
shapes.

Since 2026-11-21 new phone work is built on the iPhone only, until milestone
22.

## Decision

**Tokens and type in two files.** `Palette` holds Glaze's tokens, light and
dark, and five the designs draw without naming (`onGold`, `field`,
`slabTile`, `playBrick`, `onPlayBrick`). `TextRole` holds the type scale in
Funnel Display and Funnel Sans, bundled under the SIL Open Font License, with
each role's line height and tracking; `.textRole(.body)` sets one. No
component writes a hex or a font name. IBM Plex is gone from the app.

**Light and dark, following the phone.** Pearl was dark whatever the phone's
setting, since only dark was designed (ADR 0019). Glaze designs both, so
`UIUserInterfaceStyle` is gone from Info.plist, and the launch screen has a
colour and a mark for each.

**Bricks for sound.** Waveforms are columns of one to five bricks
(`BrickWaveform`), a note on its way lays five bricks (`BrickProgress`), a
recording counts thirty bricks, one a second (`SecondBricks`), and the
microphone raises 24 columns of bricks (`LevelBricks`). The waveform of a
message still comes from its ID, as before: no levels reach the phone.

**The microphone's level, from Core.** `Recording` gained `level`, the
loudness of the last buffer on a decibel scale, 0 to 1, read as the screen
redraws; `NoteRecorder.level` passes it on while recording. The one change
under `Core/`. Pearl's rings were to follow the level "later"; the level
bricks do now.

**Words lit as they are heard.** `LitTranscript` colours the spoken words in
ink, the rest muted, and underlines the word being spoken in gold, each word
fading in over 250 ms (none with Reduce Motion), through a `TextRenderer`
(iOS 18). No word timings reach the phone, so each word takes its share of
the clip by its length in characters, from when the clip started (`spokenWord`,
tested).

**The system's navigation, coloured.** The tab bar is the system's, so iOS 26
draws it in glass; its tabs are now Chats, Face to face and You. A
conversation keeps the system's navigation bar, in glaze, so the back swipe
works, and the slab continues under it. Chats, You and Add someone draw their
own slab.

**Each designed screen, honest to what the app does.** Where a design shows
something the app does not do, the screen shows what it does, in Glaze:

- *Codes:* the design shows an 8-character code in tiles. People add each
  other by their chosen ID (`@rosa`), so Add someone shows the ID, Share my
  code and the QR code, and the field for theirs. The line under the title
  says only what is true: nobody can search for you by name.
- *Face to face:* the design has two speakers, each with a button, the other
  person's half in their language. The interpreter is one way: the user
  speaks, and the translation is said in their voice. So the gold half, turned
  to face the other person, shows the translation; the glaze half shows what
  was said, the record brick and its status; the languages sit on the seam.
  A second speaker would need their own voice, or the phone's, and is a
  feature, not a look.
- *Recording:* the design writes the words down as they are said. The app
  writes them down after the note ends, so the sheet has no live transcript.
  It keeps pause and stop (to listen before sending), which the owner asked
  for on 2026-11-18, beside the design's Cancel, Send and Start over.
- *Your voice:* there is no setting to speak one's own text messages (ADR
  0027: the listener asks for the voice). The privacy lines say what the
  server keeps: the recording, nothing made from it.
- *Your voice* is the You tab: the slab carries the voice, and the profile,
  plan, privacy, advanced settings and account follow in grouped cards.

**Large text.** Rows that do not fit stack, as iOS lists do: chat rows, the
language pair, the recording sheet's controls, the face-to-face pill. The
recording sheet and the face-to-face half scroll when even that is not
enough.

## Consequences

- The iPhone and Android look different until milestone 22, which now
  includes Glaze on Android (Tabler icons there).
- The website is still Pearl, dark only. CLAUDE.md said it is built "from the
  same tokens as the apps"; it now matches Android's, not the iPhone's, until
  the owner asks for the site in Glaze.
- The app icon is still Pearl's petrol and mint: a Glaze icon is the owner's
  choice (made on 2026-12-30: ADR 0045). The launch mark and the in-app mark are drawn in Glaze's gold and
  blue.
- The words "Profile", "Interpreter" and "Rooms" left the iPhone's tabs.
  Three sentences that pointed to Profile or Settings now point to the You
  tab, in all 21 languages.
- About 200 KB of fonts, in place of Plex's 400 KB.
- Verified on the simulator through the real screens with stub data, in
  light, dark and the largest text size (`docs/glaze/`), not yet on an
  iPhone or with live messages playing.
