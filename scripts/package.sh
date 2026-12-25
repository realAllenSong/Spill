#!/bin/sh
# Builds the release files, signed with your Developer ID, optionally notarized:
#   dist/Spill-<version>.dmg   the first download (a double-click installs it)
#   dist/Spill-<version>.zip   what updates and Homebrew use
#
#   scripts/package.sh                 signed, not notarized (other Macs will warn)
#   NOTARIZE=1 scripts/package.sh      also submits to Apple and staples the tickets
#
# Notarizing needs a notarytool keychain profile you create once (it asks for your Apple ID app password,
# so you do it yourself):
#   xcrun notarytool store-credentials ThunderTalk-notary --apple-id <id> --team-id <team>
# Override the name with NOTARY_PROFILE. Nothing here publishes anything: the files land in dist/ and the zip's
# sha256 is written into packaging/homebrew/spill.rb. Attaching them to a GitHub release is your call.
# Run through the memory queue:  ~/.rosetta/bin/rosetta guard run --max-gb 6 --timeout 1800 -- scripts/package.sh
set -eu
cd "$(dirname "$0")/.."
export SPILL_RELEASE=1
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
PROFILE="${NOTARY_PROFILE:-ThunderTalk-notary}"
APP=build/Spill.app
ZIP="dist/Spill-$VERSION.zip"
DMG="dist/Spill-$VERSION.dmg"

scripts/build-app.sh
if [ "${NOTARIZE:-0}" = "1" ]; then
  codesign -dvv "$APP" 2>&1 | grep -q "Developer ID Application" || { echo "error: notarizing needs a Developer ID signature" >&2; exit 1; }
  mkdir -p dist
  ditto -c -k --norsrc --keepParent "$APP" dist/Spill-notarize.zip
  xcrun notarytool submit dist/Spill-notarize.zip --keychain-profile "$PROFILE" --wait
  rm -f dist/Spill-notarize.zip
  xcrun stapler staple "$APP"
  spctl --assess --type execute --verbose "$APP"
fi
mkdir -p dist
rm -f "$ZIP"
ditto -c -k --norsrc --keepParent "$APP" "$ZIP"
scripts/dmg.sh "$APP" "$DMG"
codesign --force --timestamp --sign "$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application.*\)/\1/p')" "$DMG"
if [ "${NOTARIZE:-0}" = "1" ]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose "$DMG"
fi
SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
# Keep the Homebrew cask in step with the zip.
sed -i '' -E "s/^( *version )\".*\"/\1\"$VERSION\"/; s/^( *sha256 )\".*\"/\1\"$SHA\"/" packaging/homebrew/spill.rb
echo "$ZIP"
echo "sha256 $SHA"
