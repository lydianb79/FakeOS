#!/bin/zsh
# Packages the existing dist/FakeOS.app as dist/FakeOS.dmg (build-app.sh runs this at the end).
#   SIGN_IDENTITY="..."  sign the disk image with this Developer ID Application identity
#   NOTARY_PROFILE=...   also notarize and staple it, using this `notarytool store-credentials` profile
set -e
cd "${0:h}"
APP=dist/FakeOS.app
DMG=dist/FakeOS.dmg
SIGN_IDENTITY=${SIGN_IDENTITY:-}
NOTARY_PROFILE=${NOTARY_PROFILE:-}
if [[ -n "$NOTARY_PROFILE" && -z "$SIGN_IDENTITY" ]]; then
  echo "NOTARY_PROFILE needs SIGN_IDENTITY: only Developer ID builds can be notarized" >&2
  exit 1
fi
[[ -d "$APP" ]] || { echo "$APP not found: run ./build-app.sh first" >&2; exit 1; }
STAGE=$(mktemp -d)
chmod 755 "$STAGE"   # becomes the volume root; mktemp makes it owner-only
ditto "$APP" "$STAGE/FakeOS.app"
ln -s /Applications "$STAGE/Applications"
# Background: drawn in code, with 1x and 2x versions merged into one Retina TIFF.
WORK=$(mktemp -d)
swift dmg/background.swift "$WORK"
mkdir "$STAGE/.background"
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$WORK/raw.tiff" 2>/dev/null
tiffutil -lzw "$WORK/raw.tiff" -out "$STAGE/.background/background.tiff" 2>/dev/null

# Lay out the window on a writable image, then compress that into the final one.
VOLUME="/Volumes/Fake OS"
[[ ! -e "$VOLUME" ]] || { echo "Eject \"Fake OS\" in Finder first: its name is needed for the layout" >&2; exit 1; }
hdiutil create -volname "Fake OS" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov -quiet "$WORK/rw.dmg"
hdiutil attach "$WORK/rw.dmg" -readwrite -noverify -nobrowse -quiet
trap 'hdiutil detach "$VOLUME" -force -quiet 2>/dev/null || true' EXIT
swift dmg/layout.swift "$VOLUME"
rm -rf "$VOLUME/.fseventsd"
sync
for _ in {1..10}; do hdiutil detach "$VOLUME" -quiet && break; sleep 1; done
[[ ! -e "$VOLUME" ]] || { echo "Could not eject \"Fake OS\"" >&2; exit 1; }
trap - EXIT
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -ov -quiet -o "$DMG"
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi
if [[ -n "$NOTARY_PROFILE" ]]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait --timeout 30m
  xcrun stapler staple "$DMG"   # fails, and stops the script, unless Apple accepted the image
fi
echo "Built $DMG"
