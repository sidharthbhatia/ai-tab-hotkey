# Claude Tab

A tiny macOS background app: press **Ctrl + Option + Cmd + C** in any app to open a new
Terminal tab running `claude` ([Claude Code](https://claude.com/claude-code)).
If Terminal is closed or has no visible window, it opens a new window instead.

This is a personal project, not affiliated with or endorsed by Anthropic.

## Requirements

- macOS with Terminal.app (iTerm2 and other terminals are not supported)
- Xcode Command Line Tools (`xcode-select --install`)
- `claude` available in your Terminal shell

## Install

```bash
./install.sh
```

This builds `~/Applications/Claude Tab.app` and adds a LaunchAgent so it starts at login.

Then:

1. Turn on **Claude Tab** in System Settings > Privacy & Security > Accessibility.
2. Press the shortcut, and click **Allow** if macOS asks to control Terminal or System Events.

The app is ad-hoc signed, so after rebuilding you may need to remove it from the
Accessibility list and add it again.

## Change the shortcut

Edit `kVK_ANSI_C` and the modifier mask in the `RegisterEventHotKey` call in `main.swift`,
then run `./install.sh` again.

## Uninstall

```bash
launchctl bootout "gui/$(id -u)/com.sidharthbhatia.claude-tab"
rm ~/Library/LaunchAgents/com.sidharthbhatia.claude-tab.plist
rm -r ~/Applications/"Claude Tab.app"
```

## Limitations

The new tab is opened by clicking Terminal's **Shell > New Tab** menu, so it expects
Terminal's menus to be in English.

## License

[MIT](LICENSE)
