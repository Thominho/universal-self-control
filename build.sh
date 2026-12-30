#!/bin/bash
# Builds "Universal Self-Control.app" into a folder and runs its self-test.
#   ./build.sh FOLDER [arm64] [x86_64]     default: the architecture of this Mac
set -euo pipefail
[ $# -ge 1 ] || { sed -n '2,3p' "$0" | cut -c3-; exit 2; }
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"; shift
cd "$(dirname "$0")"
[ $# -gt 0 ] || set -- "$(uname -m)"
APP="$OUT/Universal Self-Control.app"; EXE="$APP/Contents/MacOS/universal-self-control"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

PIDS=()
for arch in "$@"; do swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" Sources/*.swift -o "$TMP/$arch" & PIDS+=($!); done
for p in "${PIDS[@]}"; do wait "$p"; done
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
lipo -create "${@/#/$TMP/}" -output "$EXE"
cat >"$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.thominho.universal-self-control</string>
  <key>CFBundleName</key><string>Universal Self-Control</string>
  <key>CFBundleExecutable</key><string>universal-self-control</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$(cat VERSION)</string>
  <key>CFBundleVersion</key><string>$(cat VERSION)</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>NSAudioCaptureUsageDescription</key><string>Plays this Mac's sound on your other Mac. Only when you pick it under Sound in the menu, and nothing is stored.</string>
  <key>NSLocalNetworkUsageDescription</key><string>Finds your other Mac, so that one can play the sound of the other.</string>
  <key>NSBonjourServices</key><array><string>_uselfcontrol._tcp</string></array>
</dict></plist>
PLIST
# macOS shows its permission questions in the language of the system, not in the one from the menu.
mkdir -p "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/cs.lproj"
cat >"$APP/Contents/Resources/cs.lproj/InfoPlist.strings" <<'STRINGS'
"NSAudioCaptureUsageDescription" = "Hraje zvuk tohoto Macu na tvém druhém Macu. Jen když si to v nabídce Zvuk vybereš, a nic se neukládá.";
"NSLocalNetworkUsageDescription" = "Najde tvůj druhý Mac, aby jeden mohl hrát zvuk toho druhého.";
STRINGS
codesign --force --sign - "$APP" 2>/dev/null
"$EXE" --selftest >"$TMP/test.txt" || { cat "$TMP/test.txt"; exit 1; }
