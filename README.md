# Núcleo Bar — Monolith Dynamic Island for Omarchy

A standalone Omarchy-styled **Dynamic Island** bar (`kind: "bar"`).

The centered capsule **is** the entire bar — clicking it smoothly morphs into a 4-view interactive Command Deck without ever revealing a traditional full-width horizontal bar or shifting Hyprland windows.

## Features

- **Monolith Capsule**:
  - Architectural 4-corner precision reticles (`┌ ┐ └ ┘`) and a 2 px live bottom MPRIS progress line.
  - **Magnetic Detached Satellite Pill**: splits cleanly beside the compact capsule whenever Screen Recording (`● REC MM:SS`), the built-in Focus Timer (`󰔟 MM:SS`), or a High CPU/GPU Load alert (`󰓅 CPU/GPU %`) is active.
  - **Instant PipeWire Volume & Auto-OSD**: zero-latency PipeWire binding triggers the inline Dynamic Island volume bar automatically even on hardware media keys.
  - **Hover Peek Media Controls**: hovering active media smoothly slides out inline `⏮ ⏸ ⏭` controls (with 190 ms hold stability); left-click toggles Play/Pause and middle-click skips.
  - **Live Pinned Plugins & Dynamic Indicators**: automatically discovers and mounts your third-party bar plugins right inside the capsule with floating tooltips, active-panel marks, and DND/Mute micro-indicators.
  - **Smart Multi-Monitor Mode**: full Dynamic Island on the primary monitor (stable across mouse focus switches), sleek minimalist capsule on secondary monitors (toggleable in 1 click).
- **4-View Expanded Command Deck** (`Tab` / `Shift+Tab` to cycle, `/` for `⌘ CMD`):
  - **`◈ DECK`**: Workspaces + layout toggle + pop window, Media Studio with live spectrum visualizer & clean PipeWire output sink switcher, dual Volume & Night Warmth (`2800K–6500K`) sliders, 6 quick Omarchy toggles, and a live clickable 4-cell CPU/GPU/RAM/NET telemetry ribbon.
  - **`⬡ PLUGINS`**: 2-column plugin cards with live zero-subprocess telemetry subtitles (Núcleo, Claudito, Mouse, RGB Keyboard, Mini Screen, Display, Peripherals), 1-click `●/○` (or right-click) capsule pinning persisted to `~/.local/state/corico.nucleo-bar/prefs.json` + balanced Omarchy Bar Widgets shelf (works on secondary monitors too).
  - **`◎ FLOW`**: Unified Focus Timer (wall-clock synced via `~/.local/state/corico.keyboard/pomodoro.json` across the Detached Satellite Pill, Akko keyboard RGB strips, and USB mini screen), 4 quick Omarchy captures (`Region`, `OCR`, `Video`, `QR`), and a deduplicated live Notifications feed with persistent Clear.
  - **`⌘ CMD`**: Integrated Command Palette to search and run plugins, widgets, workspaces, toggles, captures, Hyprland reload, and timers right from the island.

## Installation (Omarchy)

```bash
git clone https://github.com/coricogit/nucleo-bar.git ~/.config/omarchy/plugins/corico.nucleo-bar
```

Set `"id": "corico.nucleo-bar"` under `"bar"` in `~/.config/omarchy/shell.json`, then restart the shell:

```bash
omarchy restart shell
```

## IPC Commands

```bash
omarchy-shell corico.nucleo-bar toggle
omarchy-shell corico.nucleo-bar expand
omarchy-shell corico.nucleo-bar plugins
omarchy-shell corico.nucleo-bar flow
omarchy-shell corico.nucleo-bar cmd
omarchy-shell corico.nucleo-bar collapse
```

## License

MIT
