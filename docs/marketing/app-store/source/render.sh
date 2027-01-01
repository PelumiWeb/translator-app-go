#!/bin/bash
# Draws the App Store's pictures from art.html with headless Chrome, at the sizes Apple asks for (2026-12-31), and
# checks each one's size and that it has no transparency, which App Store Connect refuses.
set -euo pipefail
cd "$(dirname "$0")"
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
profiles=$(mktemp -d); trap 'rm -rf "$profiles"' EXIT
draw() { # name, width, height, file
    "$chrome" --headless --hide-scrollbars --allow-file-access-from-files --force-device-scale-factor=1 --virtual-time-budget=4000 \
        --user-data-dir="$profiles/$1" --window-size="$2,$3" --screenshot="$PWD/../$4" "file://$PWD/art.html#$1" 2>/dev/null
    local got; got=$(sips -g pixelWidth -g pixelHeight -g hasAlpha "../$4" | awk '/: /{printf "%s ", $2}')
    [[ $got == "$2 $3 no " ]] || { echo "$4: wanted $2 $3 without alpha, got $got" >&2; exit 1; }
    echo "$4  $2 x $3"
}
for shot in 1-hear-them 2-talk 3-face-to-face 4-your-voice 5-add-someone 6-chats; do
    echo "$shot 1320 2868 screenshots/$shot.png"
done > "$profiles/list"
echo "header 3840 1646 header.png
search 3840 2560 search-results.png" >> "$profiles/list"
# Four at a time, each Chrome with a profile of its own.
export -f draw; export chrome profiles
xargs -P 4 -L 1 bash -c 'set -euo pipefail; draw "$@"' _ < "$profiles/list"

# The same six for App Store Connect's 6.1" and 6.3" slot. The shape differs by under 2 pixels in height, so they are
# scaled, not drawn again.
mkdir -p ../screenshots-6.3
for big in ../screenshots/*.png; do
    small="../screenshots-6.3/$(basename "$big")"
    sips -z 2622 1206 "$big" --out "$small" >/dev/null
    got=$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$small" | awk '/: /{printf "%s ", $2}')
    [[ $got == "1206 2622 no " ]] || { echo "$small: wanted 1206 2622 without alpha, got $got" >&2; exit 1; }
    echo "${small#../}  1206 x 2622"
done
