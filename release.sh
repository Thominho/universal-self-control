#!/bin/bash
# For the maintainer: a signed and notarized download, for Apple silicon and Intel.
#   ./release.sh PROFILE      sign, notarize, zip into dist/
#   ./release.sh --sign-only  everything except notarization, to try it out
#
# Needs a "Developer ID Application" certificate, and once:
#   xcrun notarytool store-credentials PROFILE
set -euo pipefail
cd "$(dirname "$0")"
[ $# -eq 1 ] || { sed -n '2,7p' "$0" | cut -c3-; exit 2; }
CERT="$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')"
[ -n "$CERT" ] || { echo "No Developer ID Application certificate in the keychain." >&2; exit 1; }
APP="dist/Universal Self-Control.app"; ZIP="dist/Universal-Self-Control-$(cat VERSION).zip"
rm -rf dist; ./build.sh dist arm64 x86_64
codesign --force --options runtime --timestamp --sign "$CERT" "$APP"
codesign --verify --strict --verbose=1 "$APP"
ditto -c -k --keepParent "$APP" "$ZIP"
if [ "$1" != --sign-only ]; then
  xcrun notarytool submit "$ZIP" --keychain-profile "$1" --wait
  xcrun stapler staple "$APP"
  spctl --assess --type execute --verbose "$APP"
  rm "$ZIP"; ditto -c -k --keepParent "$APP" "$ZIP"
fi
shasum -a 256 "$ZIP"
