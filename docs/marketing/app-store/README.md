# App Store pictures

What to upload to App Store Connect, drawn on 2026-12-31 to Apple's sizes of
that day. The people in them are made up.

| File | Where it goes | Size |
| --- | --- | --- |
| `screenshots-6.3/1` to `6` | App Previews and Screenshots, the 6.1" or 6.3" iPhone slot, in this order | 1206 x 2622 |
| `screenshots/1` to `6` | the same pictures for the 6.9" iPhone slot; Apple scales them for smaller iPhones | 1320 x 2868 |
| `app-preview.mp4` | the same place, before the screenshots | 886 x 1920, 29.4 s, silent |
| `header.png` | Header | 3840 x 1646 (21:9) |
| `search-results.png` | Search Results | 3840 x 2560 (3:2) |

The words and the notes in the header and the search image are inside Apple's
safe areas. Neither shows a price, an address or an award, which Apple refuses.

## Changing them

Words, colours and layout are in `source/art.html`; `source/render.sh` draws
the pictures again and checks their sizes. The clips and times of the preview
are at the top of `source/preview.swift`.

## Taking the screens again

The screens are the app's own, run from a throwaway copy with a stand-in
microphone and a small server that tells Rosa's story (`source/capture/`).
Nothing in it is part of the app.

1. Copy `ios/` to a temporary folder and run
   `python3 source/capture/prepare.py <copy>`. It stops if the app has changed
   where it matters.
2. Build the copy for the simulator with `BACKEND_URL=http://localhost:8099`,
   and run `python3 source/capture/server.py`. Restart it before each
   recording of `preview`, which adds a message.
3. On an iPhone 17 Pro Max simulator set to United States formats, set the
   clock with `simctl status_bar ... override --time 9:41`.
4. Start the app with `SIMCTL_CHILD_SHOT=<scene>`: `chats`, `roomplay`,
   `record`, `face`, `voice` or `add` for a screenshot, saved in
   `source/screens/`; `preview` and `facepreview` for `simctl io recordVideo`,
   as `v1.mov` and `v2.mov`. `source/frames.swift` shows what is where in a
   recording, for the times in `preview.swift`.
5. Draw the cards `art.html#card-1` to `#card-4` at 886 x 1920, then run
   `preview.swift`.
