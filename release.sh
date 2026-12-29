#!/bin/bash
# For the maintainer: a signed and notarized download, for Apple silicon and Intel.
#   ./release.sh              sign, notarize, zip into dist/
#   ./release.sh --sign-only  everything except notarization, to try it out
#
# Needs a "Developer ID Application" certificate and Xcode signed in to its Apple account.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in ""|--sign-only) ;; *) sed -n '2,6p' "$0" | cut -c3-; exit 2 ;; esac
CERT="$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')"
[ -n "$CERT" ] || { echo "No Developer ID Application certificate in the keychain." >&2; exit 1; }
APP="dist/Universal Self-Control.app"; ZIP="dist/Universal-Self-Control-$(cat VERSION).zip"
rm -rf dist; ./build.sh dist arm64 x86_64
codesign --force --options runtime --timestamp --sign "$CERT" "$APP"
codesign --verify --strict --verbose=1 "$APP"
if [ "${1:-}" != --sign-only ]; then
  # Xcode uploads an archive with the account it is signed in to, so no password is needed here.
  TEAM="$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"; VERSION="$(cat VERSION)"
  ARCHIVE=dist/app.xcarchive; PB=/usr/libexec/PlistBuddy; P=:ApplicationProperties
  mkdir -p "$ARCHIVE/Products/Applications"; cp -R "$APP" "$ARCHIVE/Products/Applications/"
  "$PB" -c "Add :ArchiveVersion integer 2" -c "Add :Name string Universal Self-Control" -c "Add :SchemeName string Universal Self-Control" \
    -c "Add $P dict" -c "Add $P:ApplicationPath string Applications/Universal Self-Control.app" -c "Add $P:CFBundleIdentifier string io.github.thominho.universal-self-control" \
    -c "Add $P:CFBundleShortVersionString string $VERSION" -c "Add $P:CFBundleVersion string $VERSION" \
    -c "Add $P:SigningIdentity string Developer ID Application" -c "Add $P:Team string $TEAM" "$ARCHIVE/Info.plist" >/dev/null
  "$PB" -c "Add :method string developer-id" -c "Add :destination string upload" -c "Add :signingStyle string manual" \
    -c "Add :signingCertificate string Developer ID Application" -c "Add :teamID string $TEAM" dist/upload.plist >/dev/null
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath dist/upload -exportOptionsPlist dist/upload.plist | tail -1
  echo "Waiting for Apple, usually a few minutes…"
  for _ in $(seq 60); do
    xcodebuild -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath dist/notarized >/dev/null 2>&1 && break
    sleep 20
  done
  [ -d "dist/notarized/Universal Self-Control.app" ] || { echo "Not notarized. See Xcode, Window, Organizer." >&2; exit 1; }
  rm -rf "$APP"; mv "dist/notarized/Universal Self-Control.app" dist/
  spctl --assess --type execute --verbose "$APP"
fi
ditto -c -k --keepParent "$APP" "$ZIP"
shasum -a 256 "$ZIP"
