#!/bin/bash
# Install or update Tab Hotkey for Claude Code into ~/Applications. No sudo needed.
set -euo pipefail

# Everything is inside main() so a half-downloaded script does nothing.
main() {
    local name="Tab Hotkey for Claude Code"
    local bundle_id="com.sidharthbhatia.tab-hotkey"
    local url="https://github.com/sidharthbhatia/tab-hotkey-for-claude-code/releases/latest/download/TabHotkey.zip"
    local dest="$HOME/Applications/$name.app"

    [ "$(uname)" = "Darwin" ] || { echo "This only works on macOS." >&2; exit 1; }
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ] || { echo "macOS 13 or newer is needed." >&2; exit 1; }

    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    echo "Downloading $name..."
    curl -fsSL "$url" -o "$tmp/app.zip"
    ditto -x -k "$tmp/app.zip" "$tmp"
    [ -d "$tmp/$name.app" ] || { echo "The download does not contain the app." >&2; exit 1; }

    pkill -x tab-hotkey 2>/dev/null || true
    if [ -d "$dest" ]; then
        # A new build needs its permissions granted again; clear the stale entries.
        tccutil reset Accessibility "$bundle_id" >/dev/null 2>&1 || true
        tccutil reset AppleEvents "$bundle_id" >/dev/null 2>&1 || true
        rm -rf "$dest"
    fi
    mkdir -p "$HOME/Applications"
    mv "$tmp/$name.app" "$dest"
    open "$dest"

    echo "Installed. Follow the setup window, then press Control + Option + Command + C."
    command -v claude >/dev/null 2>&1 || [ -x "$HOME/.local/bin/claude" ] ||
        echo "Note: Claude Code may not be installed yet. See https://claude.com/claude-code"
}

main "$@"
