#!/bin/bash
# Build Claude Tab, install it to ~/Applications and start it at login.
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
LABEL="com.sidharthbhatia.claude-tab"
APP="$HOME/Applications/Claude Tab.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

mkdir -p "$APP/Contents/MacOS" "$HOME/Library/LaunchAgents"
swiftc -O "$SRC/main.swift" -o "$APP/Contents/MacOS/claude-tab"
cp "$SRC/Info.plist" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

cat > "$PLIST" <<PLIST_END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/claude-tab</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST_END

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
sleep 1
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Installed. Allow Claude Tab in System Settings > Privacy & Security > Accessibility."
