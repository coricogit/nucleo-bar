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

## What's new in 6.4.0

- **System and Mode as widgets on your bar**: Núcleo now ships a bar widget with two faces you place in `shell.json` like any other, `{ "id": "corico.nucleo-bar", "show": "system" }` and `{ "id": "corico.nucleo-bar", "show": "mode" }`.
  - **System**: CPU with its graph, RAM and CPU temperature, turning red when the CPU runs hot. A click opens the Modes tab with the full graphs.
  - **Mode**: the active mode, tinted (◈ when none is on). A click opens the modes, a right click switches to the next one. While it is on the bar, the fixed ◈ at the start of the bar steps aside.
- Turn them on or off under Settings → On your bar; System lands first on the right and Mode right after the workspaces. They read what Núcleo already samples, so they add no processes or timers, and on any other bar they draw nothing.

## What's new in 6.3.0

- **A command center without duplicates**: what your bar already has a widget for is no longer repeated inside it. Gone are the volume and warmth sliders, the output device picker, the microphone strip, the workspaces row, the strip of Omarchy widgets, and the do-not-disturb and stay-awake buttons. What stays is what only Núcleo does: modes, quick controls, system load, focus, your devices and search.
- **Tabs that explain themselves**: Deck, Flow, Ecosistema and CMD are now Modes, Focus, Devices and Search.
- The keyboard shortcuts (M mute, V mic, D do not disturb, 1-9 workspaces…) still work while the command center is open.

## What's new in 6.2.0

- **The island lives in the center**: only the center of your bar changes. At rest it shows the clock; the volume, a new track and a notification take its place for a moment, and hovering it while music plays shows the track, its controls and its progress. The left and right of the bar stay put.
- **No more separate pill**: recording, the focus timer, dictation, Turbo and load alerts are tags right after the center, inside the bar.
- **The clock is the handle**: a click opens the command center, a right click the clock's own calendar.
- In *Bar* style the bar keeps its height and has no outline: a notification reads on one line.

## What's new in 6.1.0

- **Your bar, as you set it up**: Núcleo Bar now draws `bar.layout` from `~/.config/omarchy/shell.json` section by section, in your order, with Omarchy's own widgets (menu, workspaces, clock with your format, media, microphone, tray…). `omarchy bar put`, `move` and `set` show up on it straight away.
- **Two styles, same content**: *Island* lines your sections up in a capsule; *Bar* runs edge to edge, flush with the screen, with the center group on the exact center like Omarchy's bar. In *Bar* the satellite (recording, timer, Turbo…) sits inside the bar after the center group.
- **Double click** on empty bar space cycles the background (clear, glassy, opaque), as on Omarchy's bar; a single click still opens the command center.
- A secondary screen in minimal mode shows only the workspaces and the clock.

## What's new in 5.2.2

- **Plugins open again**: clicking a plugin anywhere in Núcleo Bar (capsule icons, PLUGINS cards, HARDWARE cards, the Deck's widget shelf, CMD) opens its panel. The registry hands widget components over wrapped, and calling `createObject()` on them threw before the IPC fallback could run, so every click did nothing. Omarchy's own panel shortcuts, which route through the bar, work again too.
- A widget that lives in both the capsule and the Deck now opens from the copy that's on screen.
- Clicking a plugin icon that isn't on the bar a second time closes its panel.
- New IPC: `omarchy-shell corico.nucleo-bar open <plugin-id>` toggles any plugin's panel on the focused monitor, handy for keybindings.

## What's new in 5.2

- **Theme-tinted modes**: the capsule border, corner reticles and mode tag take the active mode's color from your Omarchy theme (Deep = accent, Gaming = urgent, Call = foreground, Chill = warning). Secondary monitors get a lighter surface and a mode dot.
- **Native Game Turbo**: no longer depends on `corico.nucleo`. Pick 15, 30 or 60 minutes or "until off" (right-click the Game control or the pill); your previous power profile comes back when it ends, even across shell reloads. The Satellite Pill shows a countdown ring.
- **Custom modes**: `+ New mode` in the Deck. Pick a name, icon, power profile, DND, stay awake, night warmth and mini-screen face. Right-click one to edit or delete it. Up to 8.
- **Automatic modes**: Gaming when a Steam game or gamescope window opens, Call when a call app or browser uses the mic (never unmutes it for you), Chill from 22:00 to 06:00. Each one can be switched off, and changing mode by hand overrides it until its trigger ends.
- **Today in FLOW**: completed focus rounds, time in focus, and time spent in each mode, kept in `~/.local/state/corico.nucleo-bar/today.json`.
- **Temperature alert**: an Omarchy notification when the GPU stays at or above the threshold (or the CPU 10 °C above it) for 3 minutes, with a one-click switch to Balanced. Thresholds of 80, 85 or 90 °C, or off.
- **Quick commands in CMD**: `turbo 30`, `turbo off`, `noche 40` / `night 40`, `vol 50`, `foco 45` / `focus 45`.
- **Inline thresholds**: CPU and GPU readings and micro-sparklines in the rail turn urgent above 85 % / 90 °C (CPU) and 90 % / 80 °C (GPU).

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
omarchy-shell corico.nucleo-bar open corico.mouse
```

## License

MIT
