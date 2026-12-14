#!/bin/bash
set -euo pipefail
app="$HOME/Applications/Codex Pulse.app"
case "${1:-}" in
    --plugin)
        codex plugin remove codex-pulse@pulse-local
        codex plugin marketplace remove pulse-local
        exit 0
        ;;
    "") ;;
    *) echo "Usage: $0 [--plugin]" >&2; exit 2 ;;
esac

if [[ ! -d "$app" || -L "$app" ]] ||
   [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != local.codexpulse.status ]]; then
    echo "No matching installation at $app" >&2
    exit 1
fi
if pgrep -f "^$app/Contents/MacOS/CodexPulse" >/dev/null; then
    echo "Quit Codex Pulse from the menu bar first." >&2
    exit 1
fi
mkdir -p "$HOME/.Trash"
trash=$(mktemp -d "$HOME/.Trash/CodexPulse.XXXXXXXX")
mv "$app" "$trash/"
echo "Moved Codex Pulse to Trash."
