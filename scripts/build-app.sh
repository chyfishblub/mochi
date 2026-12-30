#!/bin/bash
# Builds build/Mochi.app from the Swift package (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP=build/Mochi.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/*.wav Resources/*.png "$APP/Contents/Resources/"
cp .build/release/Mochi "$APP/Contents/MacOS/Mochi"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Mochi</string>
    <key>CFBundleIdentifier</key><string>local.mochi.duck</string>
    <key>CFBundleExecutable</key><string>Mochi</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSAppleEventsUsageDescription</key><string>Mochi looks at your tab titles to spot unread messages, and jumps to the tab when you click its bubble. Nothing leaves your Mac.</string>
    <key>NSCalendarsFullAccessUsageDescription</key><string>Mochi shows today's events and tells you before they start. It never changes your calendar, and nothing leaves your Mac.</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"
