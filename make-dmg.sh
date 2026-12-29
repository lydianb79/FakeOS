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
hdiutil create -volname "Fake OS" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov -quiet "$DMG"
if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi
if [[ -n "$NOTARY_PROFILE" ]]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait --timeout 30m
  xcrun stapler staple "$DMG"   # fails, and stops the script, unless Apple accepted the image
fi
echo "Built $DMG"
