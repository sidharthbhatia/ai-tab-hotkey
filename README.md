# AI Tab Hotkey

Press **Control + Option + Command + C** in any Mac app to open a new Terminal tab running
[Claude Code](https://claude.com/claude-code) or
[GitHub Copilot CLI](https://github.com/github/copilot-cli), whichever you choose. If Terminal is
closed or has no visible window, it opens a new window instead.

A personal project, shared because it works for me. **Not affiliated with or endorsed by
Anthropic or GitHub.** Product names belong to their owners.

<p>
  <img src="docs/1-hero.png" width="32%" alt="Illustration: Control, Option, Command and C open a new Terminal tab running claude">
  <img src="docs/2-setup.png" width="32%" alt="Illustration of the guided setup checklist">
  <img src="docs/3-install.png" width="32%" alt="Install command, setup steps and requirements">
</p>

## Install

You need macOS 13 or newer. Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/sidharthbhatia/ai-tab-hotkey/main/install.sh | bash
```

A setup window opens:

1. Turn on the app under **Accessibility** (needed to click Terminal's "New Tab" menu).
2. Click **Allow Terminal Control** and allow both prompts.
3. Choose **Claude Code** or **GitHub Copilot CLI**. If only one is installed, it is picked for you.
4. Optionally choose the folder new sessions start in.

macOS requires you to grant permissions yourself; no installer can do it for you.

### If the command is not set up yet

The app offers to set it up, and does nothing until you agree. It opens a Terminal window that runs
the vendor's official installer (`claude.ai/install.sh` or `gh.io/copilot-install`) and, if the
command still is not found, adds `~/.local/bin` to your PATH, keeping a backup of the settings file.
See [setup-cli.sh](setup-cli.sh).

Each tool needs its own account or subscription, and asks you to sign in on first use.

### What the install command does

It downloads the latest release from this repository, puts the app in `~/Applications` and opens
it. No `sudo`. Read [install.sh](install.sh) first if you like; you should with any such command.

The app is ad-hoc signed and not notarized by Apple. If you prefer, build it yourself (below).

## Using it

A terminal icon sits in the menu bar: switch between tools, open **Setup**, toggle
**Start at Login** (on by default), **Uninstall** or **Quit AI Tab Hotkey**.

The start folder applies to tabs opened by the shortcut. If your shell has its own `claude` or
`copilot` alias or function that changes folder, that wins.

To update, run the install command again. You will need to grant the permissions again.

## Uninstall

Choose **Uninstall…** from the menu bar icon. The CLIs and any PATH line added during setup stay.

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
