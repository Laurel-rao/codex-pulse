# Codex Pulse

[中文](README.md) · [Download v0.1.0 ZIP](https://codeload.github.com/Laurel-rao/codex-pulse/zip/refs/tags/v0.1.0) · [MIT](LICENSE)

A 16-point, click-through status bar for Codex Desktop on macOS. It shows turns, tool calls, estimated output speed, session tokens, cache hit rate and context usage. The interface is in Chinese.

![Status bar](preview.png)

Hover over either percentage for token counts. Move away to dismiss the panel.

<img src="hover-preview.png" width="444" alt="Cache hits and estimated context usage">

## Install

Requires Codex Desktop on macOS and Xcode Command Line Tools with Git, Clang and system Python 3. Run `xcode-select --install` first if needed.

```bash
git clone --branch v0.1.0 --depth 1 https://github.com/Laurel-rao/codex-pulse.git && cd codex-pulse && bash install.sh
```

Alternatively, download the ZIP above and run `bash install.sh` from the extracted directory. The script builds locally, applies an ad hoc signature and launches `~/Applications/Codex Pulse.app`. Open the app from Finder on subsequent runs.

## Use

Start a local Codex conversation. Pulse refreshes every 1.5 seconds. Hold **Option** to drag the bar. Use the waveform menu to hide, reset or quit. Granting optional Accessibility access lets Pulse locate the composer. Otherwise it centers on the window by default.

Speed includes tool waits. Cache hit rate divides cumulative cached input by cumulative input. Context usage divides the last request's token total by the model window.

## Optional MCP plugin

With a Codex CLI that supports `codex plugin`, run `bash install.sh --plugin` from the project directory. Keep this directory for the local marketplace and reopen Codex. The plugin exposes `show_execution_bar` and `execution_metrics`.

## Privacy and compatibility

This independent community app reads desktop logs in `~/Library/Logs/com.openai.codex`, the read-only `~/.codex/state_5.sqlite` database and local JSONL files under `~/.codex/sessions`. The collector makes no network requests. MCP calls return aggregate metrics to the requesting client.

If the selected thread is unknown, Pulse may show the last active desktop thread. Check the menu for the source. Codex updates may change these internal formats. Avoid including raw logs, conversations or credentials in bug reports.

## Uninstall

Quit Pulse from the menu bar. Run `bash uninstall.sh` to move the app to Trash. If you registered the optional plugin, also run `bash uninstall.sh --plugin` to remove it and the dedicated `pulse-local` marketplace. Sessions and position preferences are preserved.
