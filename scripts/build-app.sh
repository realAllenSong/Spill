#!/bin/sh
# Builds build/Spill.app (release) and signs it with a stable identity so macOS keeps the
# Accessibility and Screen Recording grants across rebuilds. Run through the guard queue:
#   ~/.rosetta/bin/rosetta guard run --max-gb 6 --timeout 1800 -- scripts/build-app.sh
set -eu
cd "$(dirname "$0")/.."
swift build -c release --product Spill --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --product Spill --arch arm64 --arch x86_64 --show-bin-path)"
APP=build/Spill.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Spill" "$APP/Contents/MacOS/Spill"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/en.lproj Resources/zh-Hans.lproj "$APP/Contents/Resources/"
# Day to day: an Apple Development certificate (stable designated requirement). SPILL_RELEASE=1 (see
# scripts/package.sh) uses Developer ID instead. Falls back to ad-hoc when there is neither.
KIND="Apple Development"
[ "${SPILL_RELEASE:-0}" = "1" ] && KIND="Developer ID Application"
IDENTITY="${SPILL_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' -v kind="$KIND" 'index($0, kind){print $2; exit}')}"
if [ -n "$IDENTITY" ]; then
  # Notarization needs the hardened runtime and a secure timestamp.
  case "$IDENTITY" in "Developer ID Application:"*) TS="--timestamp" ;; *) TS="--timestamp=none" ;; esac
  codesign --force --options runtime $TS --sign "$IDENTITY" "$APP"
else
  echo "warning: no Apple Development identity; ad-hoc signing (permissions reset on every rebuild)" >&2
  codesign --force --sign - "$APP"
fi
codesign --verify --verbose=1 "$APP"
echo "built $APP"
