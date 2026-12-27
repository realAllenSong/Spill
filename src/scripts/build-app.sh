#!/bin/sh
# Builds build/Spill.app (release) and signs it with a stable identity so macOS keeps the
# Accessibility and Screen Recording grants across rebuilds. Run through the guard queue:
#   ~/.rosetta/bin/rosetta guard run --max-gb 6 --timeout 1800 -- scripts/build-app.sh
set -eu
cd "$(dirname "$0")/.."
python3 scripts/whats-new.py
swift build -c release --product Spill
APP=build/Spill.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Spill "$APP/Contents/MacOS/Spill"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/WhatsNew.json "$APP/Contents/Resources/"
cp -R Resources/en.lproj Resources/zh-Hans.lproj "$APP/Contents/Resources/"
# Sign with the Developer ID that releases use whenever it is installed, also day to day: macOS ties the
# Accessibility and Screen Recording grants to the signature, so a build installed in /Applications must carry
# the same one as the releases, or the grants stop matching when either replaces the other. Without a
# Developer ID, an Apple Development certificate (stable too); without either, ad-hoc. SPILL_RELEASE=1 (see
# scripts/package.sh) insists on Developer ID.
find_identity() { security find-identity -v -p codesigning 2>/dev/null | awk -F'"' -v kind="$1" 'index($0, kind){print $2; exit}'; }
IDENTITY="${SPILL_SIGN_IDENTITY:-$(find_identity "Developer ID Application")}"
[ -z "$IDENTITY" ] && [ "${SPILL_RELEASE:-0}" != "1" ] && IDENTITY="$(find_identity "Apple Development")"
if [ -n "$IDENTITY" ]; then
  # Notarization needs the hardened runtime and a secure timestamp; day-to-day builds skip the timestamp.
  TS="--timestamp=none"; [ "${SPILL_RELEASE:-0}" = "1" ] && TS="--timestamp"
  codesign --force --options runtime $TS --sign "$IDENTITY" "$APP"
else
  echo "warning: no Developer ID or Apple Development identity; ad-hoc signing (permissions reset on every rebuild)" >&2
  codesign --force --sign - "$APP"
fi
codesign --verify --verbose=1 "$APP"
echo "built $APP"
