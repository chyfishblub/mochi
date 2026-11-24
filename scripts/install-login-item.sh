#!/bin/bash
# Makes Mochi start when you log in (and restart if it ever crashes).
# Undo with: scripts/install-login-item.sh --remove
set -euo pipefail
LABEL="local.mochi.duck"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
APP="$(cd "$(dirname "$0")/.." && pwd)/build/Mochi.app/Contents/MacOS/Mochi"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
if [ "${1:-}" = "--remove" ]; then
  rm -f "$PLIST"; echo "Mochi will no longer start at login."; exit 0
fi

mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key><array><string>$APP</string></array>
    <key>RunAtLoad</key><true/>
    <!-- Restart after a crash, but stay quit if you choose Quit Mochi. -->
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
    <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST
pkill -x Mochi 2>/dev/null || true
sleep 0.5
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Mochi will start at login."
