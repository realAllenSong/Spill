#!/bin/bash
# Renders background.html to the pictures the disk image uses (run again after changing it).
set -euo pipefail
cd "$(dirname "$0")"
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
profile=$(mktemp -d); trap 'rm -rf "$profile"' EXIT
for scale in 1 2; do
    "$chrome" --headless=new --user-data-dir="$profile" --hide-scrollbars --force-device-scale-factor=$scale --window-size=560,460 \
        --screenshot="$PWD/bg$scale.png" "file://$PWD/background.html" 2>/dev/null
done
tiffutil -cathidpicheck bg1.png bg2.png -out background.tiff
rm bg1.png bg2.png
