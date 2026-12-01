# Tab Hotkey for Claude Code

Press **Control + Option + Command + C** in any Mac app to open a new Terminal tab running
[Claude Code](https://claude.com/claude-code). If Terminal is closed or has no visible window,
it opens a new window instead.

A personal project, shared because it works for me. **Not affiliated with or endorsed by
Anthropic.** "Claude" and "Claude Code" are Anthropic's names.

## Install

You need macOS 13 or newer and Claude Code already installed. Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/sidharthbhatia/tab-hotkey-for-claude-code/main/install.sh | bash
```

A setup window opens. Then:

1. Turn on the app under **Accessibility** (needed to click Terminal's "New Tab" menu).
2. Click **Allow Terminal Control** and allow both prompts.
3. Press the shortcut.

macOS requires you to grant these yourself; no installer can do it for you.

### What the command does

It downloads the latest release from this repository, puts the app in `~/Applications` and opens
it. No `sudo`. Read [install.sh](install.sh) first if you like; you should with any such command.

The app is ad-hoc signed and not notarized by Apple. If you prefer, build it yourself (below).

## Using it

A terminal icon sits in the menu bar, with **Setup**, **Start at Login** (on by default),
**Uninstall** and **Quit**.

To update, run the install command again. You will need to grant the permissions again.

## Uninstall

Choose **Uninstall…** from the menu bar icon.

## Build from source

Needs Xcode Command Line Tools (`xcode-select --install`).

```bash
./build.sh
```

The app is written to `dist/`. Move it to `~/Applications` and open it. To change the shortcut,
edit the `RegisterEventHotKey` call and the on-screen text in `main.swift`.

## Limitations

- Terminal.app only (not iTerm2 or other terminals).
- Terminal's menus must be in English.
- Tested on Apple Silicon. The Intel build compiles but has not been tried on an Intel Mac.

## License

[MIT](LICENSE)
