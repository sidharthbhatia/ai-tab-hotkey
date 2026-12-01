#!/bin/bash
# Make the `claude` or `copilot` command work in Terminal.
# The app runs this only after you agree. It installs with the vendor's official installer
# if needed, then adds ~/.local/bin to PATH if Terminal still cannot find the command.
set -euo pipefail

main() {
    local tool="${1:-}" url
    case "$tool" in
        claude)  url="https://claude.ai/install.sh" ;;
        copilot) url="https://gh.io/copilot-install" ;;
        *) echo "Usage: setup-cli.sh claude|copilot" >&2; exit 2 ;;
    esac
    local shell="${SHELL:-/bin/zsh}" binary="$HOME/.local/bin/$tool"

    found() { "$shell" -ilc "command -v $tool" </dev/null >/dev/null 2>&1; }

    if found; then
        echo "\"$tool\" already works. Nothing to do."
        return
    fi

    if [ ! -x "$binary" ]; then
        tmp="$(mktemp -d)"
        trap 'rm -rf "$tmp"' EXIT
        echo "Running the official installer from $url"
        curl -fsSL "$url" -o "$tmp/install.sh"
        bash "$tmp/install.sh"
    fi

    if ! found; then
        [ -x "$binary" ] || { echo "The installer did not create $binary. See its messages above." >&2; exit 1; }
        local rc line='export PATH="$HOME/.local/bin:$PATH"'
        case "$(basename "$shell")" in
            zsh) rc="${ZDOTDIR:-$HOME}/.zshrc" ;;
            bash)
                rc="$HOME/.bash_profile"
                if [ ! -f "$rc" ]; then
                    if [ -f "$HOME/.bash_login" ]; then rc="$HOME/.bash_login"
                    elif [ -f "$HOME/.profile" ]; then rc="$HOME/.profile"
                    fi
                fi ;;
            fish) rc="$HOME/.config/fish/config.fish"; line='fish_add_path "$HOME/.local/bin"' ;;
            *) echo "Add $HOME/.local/bin to your PATH to use \"$tool\"." >&2; exit 1 ;;
        esac
        mkdir -p "$(dirname "$rc")"
        if [ -f "$rc" ]; then cp -p "$rc" "$rc.ai-tab-hotkey.bak"; fi
        printf '\n# Added by AI Tab Hotkey\n%s\n' "$line" >> "$rc"
        echo "Added ~/.local/bin to your PATH in $rc"
    fi

    if found; then
        echo
        echo "Done. \"$tool\" is ready. Go back to the AI Tab Hotkey window."
        echo "You may be asked to sign in the first time you use it."
    else
        echo "Terminal still cannot find \"$tool\". Open a new window and check." >&2
        exit 1
    fi
}

main "$@"
