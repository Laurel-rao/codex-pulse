#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$HOME/Applications/Codex Pulse.app"
case "${1:-}" in
    --plugin)
        test -x "$app/Contents/MacOS/CodexPulse" || { echo "Install the app first." >&2; exit 1; }
        codex plugin marketplace add "$PWD"
        codex plugin add codex-pulse@pulse-local
        exit 0
        ;;
    ""|--no-launch) ;;
    *) echo "Usage: $0 [--no-launch|--plugin]" >&2; exit 2 ;;
esac

if [[ -e "$app" || -L "$app" ]]; then
    echo "Already exists: $app. Quit and uninstall the old copy before reinstalling." >&2
    exit 1
fi
xcode-select -p >/dev/null || { echo "Run xcode-select --install first." >&2; exit 1; }
/usr/bin/python3 -I -B -c 'import sqlite3, sys; sys.exit(sys.version_info < (3, 8))'

mkdir -p "$HOME/Applications"
stage=$(mktemp -d "$HOME/Applications/.pulse.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
bundle="$stage/Codex Pulse.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp -X Info.plist "$bundle/Contents/"
cp -X plugin/pulse.py "$bundle/Contents/Resources/"
xcrun clang -fobjc-arc -Wall -O2 -framework Cocoa -framework ApplicationServices \
    Pulse.m -o "$bundle/Contents/MacOS/CodexPulse"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
mv "$bundle" "$app"
echo "Installed $app"
if [[ "${1:-}" != --no-launch ]]; then
    open -g "$app"
fi
