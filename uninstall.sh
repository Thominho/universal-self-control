#!/bin/bash
# Removes Universal Self-Control and everything it set.
set -uo pipefail
ID="io.github.thominho.universal-self-control"
NAME="Universal Self-Control"
SHOWN="$(defaults read "$ID" language 2>/dev/null || echo en)"
RUNNING="$NAME.app/Contents/MacOS/universal-self-control"
for d in "$HOME/Applications" /Applications; do [ -x "$d/$RUNNING" ] && "$d/$RUNNING" --clean-up; done

pkill -f "$RUNNING" 2>/dev/null
# The helper turns the built-in keyboard and trackpad back on before it ends.
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -f "$RUNNING" >/dev/null || break; sleep 0.5; done
if [ "$(defaults read "$ID" disabledUniversalControl 2>/dev/null || echo 0)" = 1 ]; then
  defaults -currentHost delete com.apple.universalcontrol Disable 2>/dev/null
  launchctl kickstart -k "gui/$(id -u)/com.apple.ensemble" 2>/dev/null
fi
tccutil reset Accessibility "$ID" >/dev/null 2>&1
tccutil reset AudioCapture "$ID" >/dev/null 2>&1
for d in "$HOME/Applications" /Applications; do rm -rf "$d/$NAME.app"; done
rm -f "$HOME/Library/Caches/$ID.lock"
defaults delete "$ID" 2>/dev/null
if [ "$SHOWN" = cs ]; then echo "Odebráno. Kdyby klávesnice nebo trackpad MacBooku zůstaly vypnuté, vrátí je restart."
else echo "Removed. If the built-in keyboard or trackpad is still off, a restart brings it back."; fi
