#!/bin/bash
# Builds Universal Self-Control on this Mac, puts it in ~/Applications and opens it.
#   ./install.sh             English menu (default)
#   ./install.sh --lang cs   Czech menu / české menu
set -euo pipefail
cd "$(dirname "$0")"
ID="io.github.thominho.universal-self-control"
NAME="Universal Self-Control"
LANG_CODE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lang) LANG_CODE="${2:-}"; shift; case "$LANG_CODE" in en|cs) ;; *) echo "Languages: en, cs" >&2; exit 2 ;; esac ;;
    -h|--help) sed -n '2,4p' "$0" | cut -c3-; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
# Without --lang, keep the language already chosen in the menu.
SHOWN="${LANG_CODE:-$(defaults read "$ID" language 2>/dev/null || echo en)}"
say() { if [ "$SHOWN" = cs ]; then echo "$2"; else echo "$1"; fi; }

[ "$(uname)" = Darwin ] || { say "This is for macOS only." "Tohle je jen pro macOS."; exit 1; }
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ] || { say "macOS 13 or later is needed." "Je potřeba macOS 13 nebo novější."; exit 1; }
if ! xcode-select -p >/dev/null 2>&1; then
  say "Apple's command line tools are missing. Run: xcode-select --install" "Chybí nástroje pro příkazový řádek. Spusť: xcode-select --install"; exit 1
fi

NEW="$(mktemp -d)"; trap 'rm -rf "$NEW"' EXIT
say "Building…" "Sestavuju…"
./build.sh "$NEW"

# Quit a running copy. Its helper turns the built-in keyboard and trackpad back on first.
RUNNING="$NAME.app/Contents/MacOS/universal-self-control"
pkill -f "$RUNNING" 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -f "$RUNNING" >/dev/null || break; sleep 0.5; done

mkdir -p "$HOME/Applications"; rm -rf "$HOME/Applications/$NAME.app"; cp -R "$NEW/$NAME.app" "$HOME/Applications/"
if [ -n "$LANG_CODE" ]; then defaults write "$ID" language "$LANG_CODE"; fi
# macOS ties the permission of a home-made build to that exact build, so the old one is worthless.
tccutil reset Accessibility "$ID" >/dev/null 2>&1 || true
tccutil reset AudioCapture "$ID" >/dev/null 2>&1 || true
open "$HOME/Applications/$NAME.app"
say "Done. Look for the arrows in the menu bar and pick a mode." "Hotovo. V horní liště najdi šipky a vyber režim."
say "The first time you pick \"This Mac only\", macOS asks for Accessibility." "Při prvním výběru „Jen tento Mac“ si macOS řekne o Zpřístupnění."
