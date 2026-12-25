#!/bin/bash
# The first download: a disk image whose window holds one thing, Spill. A double-click puts it in Applications and
# opens it (Sources/Spill/Installer.swift). Updates and Homebrew use the zip.
#   scripts/dmg.sh <Spill.app> <out.dmg>
set -euo pipefail
app="$(cd "$(dirname "${1:?Spill.app}")" && pwd)/$(basename "$1")"; out="${2:?out.dmg}"
[[ $out == /* ]] || out="$PWD/$out"
cd "$(dirname "$0")/.."
rm -f "$out"
uv tool run --from 'dmgbuild==1.6.5' dmgbuild -s scripts/dmg/settings.py -D app="$app" -D background="$PWD/scripts/dmg/background.tiff" \
    -D icon="$app/Contents/Resources/AppIcon.icns" "Spill" "$out" > /dev/null
# The app on it must still be exactly what was signed (a Finder flag set on it breaks its seal).
mount=$(mktemp -d); hdiutil attach -nobrowse -noautoopen -readonly -mountpoint "$mount" "$out" > /dev/null
codesign --verify --deep --strict "$mount/Spill.app" && ok=1 || ok=0
hdiutil detach "$mount" -quiet; rmdir "$mount" 2>/dev/null || true
[[ $ok == 1 ]] || { echo "The app on the disk image fails its signature check." >&2; exit 1; }
echo "$out"
