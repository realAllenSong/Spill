#!/bin/sh
# Redraws the app icon from the code in Sources/Spill/Art.swift:
#   assets/icon.png (README, site) and Resources/AppIcon.icns (the app bundle).
# Needs a built binary: swift build --product Spill
set -eu
cd "$(dirname "$0")/.."
BIN=".build/debug/Spill"
[ -x "$BIN" ] || BIN=".build/release/Spill"
TMP="$(mktemp -d)"
"$BIN" art icon assets/icon.png >/dev/null
"$BIN" art iconset "$TMP/AppIcon.iconset" >/dev/null
iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
rm -rf "$TMP"
echo "wrote assets/icon.png and Resources/AppIcon.icns"
