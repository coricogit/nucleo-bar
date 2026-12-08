import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Núcleo Bar v5.0 — MONOLITH // OXIDE Unified Command Center for Omarchy.
// Standalone `kind: "bar"` plugin fusing Monolith Split HUD (A) + Cyber-Oxide
// Precision Rail (C): switchable Precision Rail / Monolith top bar (zero hover
// jumps, scale+opacity expansion), 5-view Command Deck (DECK · PLUGINS · FLOW ·
// HW · CMD) with persistent left context rail, One-Click Modes, live telemetry
// sparklines, PipeWire audio & mic mute, Superwhisper live satellite, clipboard
// peek, Color Picker, and direct hardware controls.
Scope {
  id: barRoot

  // ---------- Omarchy `kind: "bar"` contract properties ----------
  property string omarchyPath: ""
  property var shell: null
  property var manifest: null
  property var barWidgetRegistry: null
  property var pluginRegistry: null
  property var barConfig: ({})

  readonly property string home: Quickshell.env("HOME")
  readonly property string runtimeRoot: Quickshell.env("XDG_RUNTIME_DIR") || ("/run/user/" + (Quickshell.env("UID") || "1000"))
  readonly property string stateRoot: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
  readonly property string stateDir: stateRoot + "/corico.nucleo-bar"
  readonly property string prefsPath: stateDir + "/prefs.json"
  readonly property string kbStateDir: stateRoot + "/corico.keyboard"
  readonly property string pomoPath: kbStateDir + "/pomodoro.json"
  readonly property string fontFamily: Style.font.family
  readonly property string position: {
    var p = barConfig && barConfig.position ? String(barConfig.position) : "top"
    return (p === "bottom") ? "bottom" : "top"
  }
  // Bar background look: "opaque" | "glassy" | "none" (transparent).
  // Reads Omarchy's shell.json barConfig.background natively, with optimistic
  // local state while `omarchy-bar background <look>` commits & syncs Hyprland blur.
  property string _barBackgroundOverride: ""
  property string _glassSyncedLook: ""
  readonly property string barBackground: {
    if (_barBackgroundOverride !== "") return _barBackgroundOverride
    var cfg = barConfig || ({})
    var b = cfg.background ? String(cfg.background) : (cfg.transparent === false ? "opaque" : "none")
    if (b === "opaque" || b === "glassy" || b === "none") return b
    return "opaque"
  }
  function _syncGlassForConfig() {
    var cfg = barConfig || ({})
    var b = cfg.background ? String(cfg.background) : (cfg.transparent === false ? "opaque" : "none")
    if (b !== "opaque" && b !== "glassy" && b !== "none") b = "opaque"
    if (_barBackgroundOverride !== "" && _barBackgroundOverride === b) _barBackgroundOverride = ""
    if (b !== _glassSyncedLook) {
      _glassSyncedLook = b
      Quickshell.execDetached(["omarchy-bar", "sync-glass"])
    }
  }
  function setBarBackground(look) {
    var next = (look === "glassy" || look === "none") ? look : "opaque"
    if (barBackground === next) return
    _barBackgroundOverride = next
    _glassSyncedLook = next
    Quickshell.execDetached(["omarchy-bar", "background", next])
    var labelKey = next === "glassy" ? "bg.glassy" : (next === "none" ? "bg.transparent" : "bg.opaque")
    triggerFlash("󰂵", barStrings.t(labelKey), false, 1600)
  }
  function cycleBarBackground() {
    var order = ["none", "glassy", "opaque"]
    var idx = order.indexOf(barBackground)
    setBarBackground(order[(idx + 1) % order.length])
  }
  readonly property bool barHidden: userHidden
  readonly property int compactHeight: Math.max(Style.space(32), Style.bar.sizeHorizontal + Style.space(4))
  readonly property int edgeMargin: Math.max(4, Style.space(6))
  readonly property int barSize: userHidden ? 0 : (compactHeight + edgeMargin * 2)
  readonly property var screenBarSizes: {
    var out = ({})
    var list = Quickshell.screens || []
    for (var i = 0; i < list.length; i++) out[list[i].name] = barSize
    return out
  }
  function drawn() { return true }

  Commons.Translations { id: barStrings; directory: Qt.resolvedUrl("i18n") }

  // ---------- Persistent User Preferences (Pinned Plugins + Multi-Monitor + Bar Style + Cleared Notifs) ----------
  property var pinnedOverrides: ({})
  property bool secondaryMinimal: true
  property string barStyle: "rail"       // "rail" (Precision Rail C) | "monolith" (Centered Monolith A)
  property double notifsClearedAt: 0

  FileView {
    id: prefsFile
    path: barRoot.prefsPath
    printErrors: false
    onLoaded: {
      try {
        var parsed = JSON.parse(text() || "{}")
        if (parsed && typeof parsed === "object") {
          if (parsed.pinnedOverrides && typeof parsed.pinnedOverrides === "object")
            barRoot.pinnedOverrides = parsed.pinnedOverrides
          if (typeof parsed.secondaryMinimal === "boolean")
            barRoot.secondaryMinimal = parsed.secondaryMinimal
          if (parsed.barStyle === "rail" || parsed.barStyle === "monolith")
            barRoot.barStyle = parsed.barStyle
          if (typeof parsed.notifsClearedAt === "number")
            barRoot.notifsClearedAt = parsed.notifsClearedAt
        }
      } catch (e) {}
      barRoot.syncWidgetLists()
      notifHistoryFile.reload()
    }
    onLoadFailed: barRoot.syncWidgetLists()
  }

  // Serialized preference writer (prevents concurrent os.replace races on rapid toggles)
  property string _pendingPrefsPayload: ""
  Process {
    id: prefsWriter
    onExited: {
      if (barRoot._pendingPrefsPayload !== "") {
        var nextPayload = barRoot._pendingPrefsPayload
        barRoot._pendingPrefsPayload = ""
        barRoot._writePrefsNow(nextPayload)
      }
    }
  }
  function _writePrefsNow(payload) {
    prefsWriter.command = [
      "python3", "-B", "-c",
      "import os, sys, tempfile; p = sys.argv[1]; os.makedirs(os.path.dirname(p), exist_ok=True); "
      + "fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p)); os.write(fd, sys.argv[2].encode()); os.close(fd); os.replace(tmp, p)",
      prefsPath, payload
    ]
    prefsWriter.running = true
  }
  function savePrefs() {
    var payload = JSON.stringify({
      pinnedOverrides: pinnedOverrides,
      secondaryMinimal: secondaryMinimal,
      barStyle: barStyle,
      notifsClearedAt: notifsClearedAt
    }, null, 2)
    if (prefsWriter.running) _pendingPrefsPayload = payload
    else _writePrefsNow(payload)
  }

  function setBarStyle(style) {
    var next = style === "monolith" ? "monolith" : "rail"
    if (barStyle === next) return
    barStyle = next
    savePrefs()
    triggerFlash("󰕰", next === "rail" ? barStrings.t("bar.styleRail") : barStrings.t("bar.styleMonolith"), false, 1600)
  }
  function toggleBarStyle() {
    setBarStyle(barStyle === "rail" ? "monolith" : "rail")
  }

  function togglePluginPin(id) {
    var key = String(id || "")
    if (!key) return
    var currentlyOnCompact = false
    for (var i = 0; i < compactUserPlugins.length; i++) {
      if (compactUserPlugins[i].id === key) { currentlyOnCompact = true; break }
    }
    var next = Object.assign({}, pinnedOverrides)
    next[key] = !currentlyOnCompact
    pinnedOverrides = next
    savePrefs()
    syncWidgetLists()
    var name = widgetDisplayName(key)
    triggerFlash(next[key] ? "●" : "○",
      (next[key] ? barStrings.t("flash.pinned") : barStrings.t("flash.unpinned")).arg(name),
      false, 1700)
  }

  function toggleSecondaryMinimal() {
    secondaryMinimal = !secondaryMinimal
    savePrefs()
    triggerFlash("󰍺", secondaryMinimal ? barStrings.t("monitor.smart") : barStrings.t("monitor.all"), false, 1600)
  }

  // Stable primary screen selection for smart multi-monitor mode:
  // Locks onto the initial focused (or first connected) monitor and ONLY changes if
  // that monitor disconnects — so moving the mouse between DP-1 and DP-3 NEVER
  // destroys & recreates WidgetSlots (eliminates WidgetButton hideTooltip TypeErrors
  // and superwhisper duplicate IpcHandler warnings!).
  property string _lockedPrimaryScreen: ""
  function _ensurePrimaryScreen() {
    var screens = Quickshell.screens || []
    if (screens.length === 0) { _lockedPrimaryScreen = ""; return }
    if (_lockedPrimaryScreen !== "") {
      for (var i = 0; i < screens.length; i++) {
        if (String(screens[i].name) === _lockedPrimaryScreen) return
      }
    }
    var fm = Hyprland.focusedMonitor
    if (fm && fm.name) {
      for (var j = 0; j < screens.length; j++) {
        if (String(screens[j].name) === String(fm.name)) {
          _lockedPrimaryScreen = String(fm.name)
          return
        }
      }
    }
    _lockedPrimaryScreen = String(screens[0].name)
  }
  readonly property string primaryScreenName: {
    var screens = Quickshell.screens || []
    if (_lockedPrimaryScreen !== "") {
      for (var i = 0; i < screens.length; i++) {
        if (String(screens[i].name) === _lockedPrimaryScreen) return _lockedPrimaryScreen
      }
    }
    return screens.length > 0 ? String(screens[0].name) : ""
  }
  function isFullIslandScreen(screenName) {
    var screens = Quickshell.screens || []
    if (!secondaryMinimal || screens.length <= 1) return true
    return String(screenName || "") === primaryScreenName
  }

  // ---------- Respect `omarchy toggle bar` + `omarchy.bar syncHidden` IPC ----------
  property bool userHidden: false
  Process {
    id: hiddenProbe
    running: true
    command: ["bash", "-c", "[[ -f \"$1/omarchy/toggles/bar-off\" ]] && echo yes || echo no", "_", barRoot.stateRoot]
    stdout: SplitParser { onRead: function(line) { barRoot.userHidden = String(line).trim() === "yes" } }
  }
  FileView {
    path: barRoot.stateRoot + "/omarchy/toggles"
    watchChanges: true
    printErrors: false
    onFileChanged: hiddenProbe.running = true
  }
  ShellIpc {
    target: "omarchy.bar"
    function syncHidden(): void { hiddenProbe.running = false; hiddenProbe.running = true }
  }

  // ---------- Omarchy monitor -> workspace block map ----------
  property var monitorBlocks: ({})
  function readMonitorBlocks(text) {
    var next = ({})
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    barRoot.monitorBlocks = next
  }
  FileView {
    path: barRoot.stateRoot + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: barRoot.readMonitorBlocks(text())
    onLoadFailed: barRoot.readMonitorBlocks("")
  }

  // ---------- Ephemeral Dynamic Island Activity Flash ----------
  property bool flashActive: false
  property string flashIcon: ""
  property string flashText: ""
  property bool flashUrgent: false

  Timer {
    id: activityFlashTimer
    interval: 1800
    onTriggered: barRoot.flashActive = false
  }

  function triggerFlash(icon, text, urgent, durationMs) {
    if (!text) return
    volumeFlash = false
    flashIcon = String(icon || "")
    flashText = String(text)
    flashUrgent = !!urgent
    flashActive = true
    activityFlashTimer.interval = durationMs || 1800
    activityFlashTimer.restart()
  }

  // Keyboard layout switch Live Flash (Hyprland `activelayout` event)
  property string _lastLayout: ""
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name !== "activelayout") return
      var data = event.data ? String(event.data) : ""
      var comma = data.indexOf(",")
      var layoutName = (comma >= 0 ? data.slice(comma + 1) : data).trim()
      if (!layoutName) return
      var shortCode = layoutName.slice(0, 2).toUpperCase()
      if (layoutName.toLowerCase().indexOf("spanish") >= 0) shortCode = "ES"
      else if (layoutName.toLowerCase().indexOf("english") >= 0) shortCode = "US"
      if (barRoot._lastLayout !== "" && barRoot._lastLayout !== layoutName) {
        barRoot.triggerFlash("󰌌", shortCode + " · " + layoutName, false, 1500)
      }
      barRoot._lastLayout = layoutName
    }
  }

  // ---------- Unified Focus Timer (Pomodoro synced across Núcleo Bar, Keyboard RGB & Mini Screen) ----------
  property bool pomoRunning: false
  property string pomoPhase: "focus"     // "focus" | "break"
  property int pomoRound: 1
  property double pomoEndsAt: 0          // wall-clock unix seconds (immune to suspend drift)
  property int pomoPresetSec: 25 * 60
  property int pomoSeconds: 25 * 60
  property string _pendingPomoPayload: ""
  property bool _pendingPomoClear: false

  Process {
    id: pomoWriter
    onExited: {
      if (barRoot._pendingPomoClear) {
        barRoot._pendingPomoClear = false
        barRoot._pendingPomoPayload = ""
        barRoot._unlinkPomoNow()
      } else if (barRoot._pendingPomoPayload !== "") {
        var next = barRoot._pendingPomoPayload
        barRoot._pendingPomoPayload = ""
        barRoot._writePomoNow(next)
      }
    }
  }
  function _writePomoNow(payload) {
    pomoWriter.command = [
      "python3", "-B", "-c",
      "import os, sys, tempfile; p = sys.argv[1]; os.makedirs(os.path.dirname(p), exist_ok=True); "
      + "fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p), prefix='.pomodoro.', suffix='.tmp'); "
      + "os.write(fd, sys.argv[2].encode()); os.close(fd); os.replace(tmp, p)",
      pomoPath, payload
    ]
    pomoWriter.running = true
  }
  function _unlinkPomoNow() {
    pomoWriter.command = [
      "python3", "-B", "-c",
      "import os, sys\ntry:\n os.unlink(sys.argv[1])\nexcept FileNotFoundError:\n pass",
      pomoPath
    ]
    pomoWriter.running = true
  }
  function _syncPomoFile(active, startedAt, endsAt, phase, round) {
    if (!active) {
      if (pomoWriter.running) { _pendingPomoClear = true; _pendingPomoPayload = "" }
      else _unlinkPomoNow()
      return
    }
    var payload = JSON.stringify({
      phase: phase || "focus",
      round: Math.max(1, Number(round) || 1),
      startedAt: startedAt,
      endsAt: endsAt
    }, null, 2)
    if (pomoWriter.running) { _pendingPomoClear = false; _pendingPomoPayload = payload }
    else _writePomoNow(payload)
  }

  function loadSharedPomodoro(rawText) {
    var s = String(rawText || "").trim()
    if (!s) {
      if (pomoRunning && pomoEndsAt > 0) {
        pomoRunning = false
        pomoEndsAt = 0
        pomoSeconds = pomoPresetSec
        pomoFinishGrace.stop()
      }
      return
    }
    try {
      var d = JSON.parse(s)
      if (!d || (d.phase !== "focus" && d.phase !== "break")) return
      var ends = Number(d.endsAt) || 0
      var now = Date.now() / 1000
      if (ends <= now) {
        if (pomoRunning) {
          pomoRunning = false
          pomoEndsAt = 0
          pomoSeconds = 0
        }
        return
      }
      var phaseChanged = pomoRunning && pomoPhase !== d.phase
      pomoPhase = d.phase
      pomoRound = Math.max(1, Number(d.round) || 1)
      pomoEndsAt = ends
      pomoSeconds = Math.max(1, Math.ceil(ends - now))
      pomoRunning = true
      pomoFinishGrace.stop()
      if (phaseChanged) {
        triggerFlash(pomoPhase === "break" ? "󰅶" : "󰔟",
          barStrings.t(pomoPhase === "break" ? "flow.break" : "flow.focus").arg(Commons.I18n.formatNumber(pomoRound, 0)),
          false, 2200)
      }
    } catch (e) {}
  }

  FileView {
    id: pomoFile
    path: barRoot.pomoPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: barRoot.loadSharedPomodoro(text())
    onLoadFailed: barRoot.loadSharedPomodoro("")
  }

  function _startPomoDuration(sec, phase, round) {
    var now = Date.now() / 1000
    pomoPhase = phase || "focus"
    pomoRound = Math.max(1, round || 1)
    pomoSeconds = Math.max(1, Math.round(sec))
    pomoEndsAt = now + pomoSeconds
    pomoRunning = true
    pomoFinishGrace.stop()
    _syncPomoFile(true, now, pomoEndsAt, pomoPhase, pomoRound)
  }

  function togglePomo() {
    if (pomoRunning) {
      pomoRunning = false
      pomoEndsAt = 0
      pomoFinishGrace.stop()
      _syncPomoFile(false)
    } else {
      var sec = pomoSeconds > 0 ? pomoSeconds : pomoPresetSec
      _startPomoDuration(sec, pomoPhase, pomoRound)
      triggerFlash("󰔟", barStrings.t("flash.timerStart"), false, 1400)
    }
  }
  function setPomoMinutes(mins) {
    pomoPresetSec = Math.max(60, mins * 60)
    pomoSeconds = pomoPresetSec
    pomoPhase = mins <= 10 ? "break" : "focus"
    pomoRunning = false
    pomoEndsAt = 0
    pomoFinishGrace.stop()
    _syncPomoFile(false)
  }
  function startPomoMinutes(mins) {
    pomoPresetSec = Math.max(60, mins * 60)
    var phase = mins <= 10 ? "break" : "focus"
    _startPomoDuration(pomoPresetSec, phase, phase === "focus" ? 1 : pomoRound)
    collapseAll()
    triggerFlash(phase === "break" ? "󰅶" : "󰔟", barStrings.t("flash.timerStart"), false, 1400)
  }
  function skipPomo() {
    if (!pomoRunning) return
    if (pomoPhase === "focus") {
      _startPomoDuration(5 * 60, "break", pomoRound)
      triggerFlash("󰅶", barStrings.t("flow.break").arg(Commons.I18n.formatNumber(pomoRound, 0)), false, 1800)
    } else {
      _startPomoDuration(25 * 60, "focus", pomoRound + 1)
      triggerFlash("󰔟", barStrings.t("flow.focus").arg(Commons.I18n.formatNumber(pomoRound, 0)), false, 1800)
    }
  }
  function resetPomo() {
    pomoRunning = false
    pomoEndsAt = 0
    pomoPhase = "focus"
    pomoRound = 1
    pomoSeconds = pomoPresetSec
    pomoFinishGrace.stop()
    _syncPomoFile(false)
  }

  // Wait briefly after hitting 0 so corico.keyboard/ambient.py can advance focus->break
  // without firing a duplicate notification; if still at 0, finish locally.
  Timer {
    id: pomoFinishGrace
    interval: 1800
    onTriggered: {
      if (barRoot.pomoRunning && barRoot.pomoSeconds <= 0) {
        barRoot.pomoRunning = false
        barRoot.pomoEndsAt = 0
        barRoot._syncPomoFile(false)
        barRoot.triggerFlash("󰔟", barStrings.t("flash.timerDone"), false, 3500)
        Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Núcleo Bar", "-g", "󰔟", barStrings.t("flash.timerDone")])
      }
    }
  }

  Timer {
    interval: 1000
    running: barRoot.pomoRunning
    repeat: true
    onTriggered: {
      var now = Date.now() / 1000
      var left = barRoot.pomoEndsAt > 0 ? Math.max(0, Math.ceil(barRoot.pomoEndsAt - now)) : Math.max(0, barRoot.pomoSeconds - 1)
      barRoot.pomoSeconds = left
      if (left <= 0 && !pomoFinishGrace.running) {
        pomoFile.reload()
        pomoFinishGrace.start()
      }
    }
  }

  // ---------- Quick Control Toggles & Night Warmth Slider ----------
  property bool dndActive: false
  property bool stayAwakeActive: false
  property bool nightLightActive: false
  property int nightTempK: 6500
  property bool recordingActive: false
  property int recordingSeconds: 0

  function refreshControlStates() {
    if (!dndProbe.running) dndProbe.running = true
    if (!stayAwakeProbe.running) stayAwakeProbe.running = true
    if (!nightLightProbe.running) nightLightProbe.running = true
    if (!recProbe.running) recProbe.running = true
  }

  Process {
    id: dndProbe
    command: ["omarchy-shell", "notifications", "isDnd"]
    stdout: StdioCollector { onStreamFinished: barRoot.dndActive = text.trim() === "on" }
  }
  Process {
    id: stayAwakeProbe
    command: ["omarchy-toggle-idle", "--status"]
    stdout: StdioCollector {
      onStreamFinished: { try { barRoot.stayAwakeActive = JSON.parse(text).enabled === true } catch (e) {} }
    }
  }
  Process {
    id: nightLightProbe
    command: ["omarchy-toggle-nightlight", "--status"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var j = JSON.parse(text)
          barRoot.nightLightActive = j.enabled === true
          if (j.temperature && Number(j.temperature) >= 2000) barRoot.nightTempK = Math.round(Number(j.temperature))
          else barRoot.nightTempK = barRoot.nightLightActive ? 4000 : 6500
        } catch (e) {}
      }
    }
  }
  Process {
    id: recProbe
    command: ["omarchy-capture-screenrecording", "--status"]
    onExited: function(exitCode) {
      var active = exitCode === 0
      if (active && !barRoot.recordingActive) barRoot.recordingSeconds = 0
      if (!active) barRoot.recordingSeconds = 0
      barRoot.recordingActive = active
    }
  }

  Timer {
    interval: 1000
    running: barRoot.recordingActive
    repeat: true
    onTriggered: barRoot.recordingSeconds += 1
  }

  Timer {
    interval: 4000
    running: !barRoot.userHidden
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      if (!recProbe.running) recProbe.running = true
      if (barRoot.expandedScreen !== "") barRoot.refreshControlStates()
    }
  }

  FileView {
    path: barRoot.stateRoot + "/omarchy/indicators"
    watchChanges: true
    printErrors: false
    onFileChanged: barRoot.refreshControlStates()
  }

  // Debounced Night Warmth application (prevents 60-240Hz bash fork storm while dragging slider)
  property int _pendingNightK: -1
  Timer {
    id: nightWarmthDebounce
    interval: 120
    onTriggered: {
      if (barRoot._pendingNightK < 0) return
      var kelvin = barRoot._pendingNightK
      barRoot._pendingNightK = -1
      if (kelvin >= 6350) {
        Quickshell.execDetached(["bash", "-lc", "hyprctl hyprsunset identity >/dev/null 2>&1; omarchy-shell -q nightlight refresh"])
      } else {
        Quickshell.execDetached(["bash", "-lc", "pgrep -x hyprsunset >/dev/null || (setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & sleep 0.3); hyprctl hyprsunset temperature " + kelvin + " >/dev/null 2>&1; omarchy-shell -q nightlight refresh"])
      }
    }
  }

  function setNightWarmthPct(pct) {
    var num = Number(pct)
    if (isNaN(num)) return
    var clamped = Math.max(0, Math.min(100, Math.round(num)))
    var kelvin = Math.round(6500 - (clamped / 100) * 3700)
    if (kelvin >= 6350) {
      nightTempK = 6500
      nightLightActive = false
      _pendingNightK = 6500
    } else {
      nightTempK = kelvin
      nightLightActive = kelvin < 6000
      _pendingNightK = kelvin
    }
    nightWarmthDebounce.restart()
  }

  function toggleDnd() {
    dndActive = !dndActive
    Quickshell.execDetached(["omarchy-toggle-notification-silencing"])
    triggerFlash("󰂛", dndActive ? barStrings.t("flash.dndOn") : barStrings.t("flash.dndOff"), dndActive, 1600)
    controlSyncDelay.restart()
  }
  function toggleStayAwake() {
    stayAwakeActive = !stayAwakeActive
    Quickshell.execDetached(["omarchy-toggle-idle"])
    triggerFlash("", stayAwakeActive ? barStrings.t("flash.awakeOn") : barStrings.t("flash.awakeOff"), false, 1600)
    controlSyncDelay.restart()
  }
  function toggleNightLight() {
    nightLightActive = !nightLightActive
    nightTempK = nightLightActive ? 4000 : 6500
    Quickshell.execDetached(["omarchy-toggle-nightlight"])
    triggerFlash("󰔎", nightLightActive ? barStrings.t("flash.nightOn") : barStrings.t("flash.nightOff"), false, 1600)
    controlSyncDelay.restart()
  }
  function startOrStopRecording() {
    collapseAll()
    if (recordingActive) {
      Quickshell.execDetached(["omarchy-capture-screenrecording", "--stop-recording"])
      recordingActive = false
      recordingSeconds = 0
    } else {
      Quickshell.execDetached(["omarchy-capture-screenrecording"])
    }
    controlSyncDelay.restart()
  }
  function stopRecording() {
    Quickshell.execDetached(["omarchy-capture-screenrecording", "--stop-recording"])
    recordingActive = false
    recordingSeconds = 0
    controlSyncDelay.restart()
  }
  function openClipboard() {
    collapseAll()
    if (shell && typeof shell.toggle === "function" && shell.toggle("omarchy.clipboard"))
      return
    Quickshell.execDetached(["omarchy-menu-clipboard"])
  }
  function runColorPicker() {
    collapseAll()
    Quickshell.execDetached(["bash", "-lc", "c=$(hyprpicker -a 2>/dev/null); [ -n \"$c\" ] && omarchy-notification-send --app-name 'Núcleo Bar' -g '󰈊' \"$c\""])
  }
  function openOmarchyMenu() {
    collapseAll()
    if (shell && typeof shell.toggle === "function" && shell.toggle("omarchy.menu", JSON.stringify({ menu: "root" })))
      return
    Quickshell.execDetached(["omarchy-shell", "shell", "toggle", "omarchy.menu", "{\"menu\":\"root\"}"])
  }
  function lockSession() { collapseAll(); Quickshell.execDetached(["omarchy-system-lock"]) }
  function popActiveWindow() { collapseAll(); Quickshell.execDetached(["omarchy-hyprland-window-pop"]) }
  function runCapture(cmd) { collapseAll(); Quickshell.execDetached([cmd]) }
  function reloadHyprland() {
    collapseAll()
    Quickshell.execDetached(["hyprctl", "reload"])
    triggerFlash("󰑓", barStrings.t("flash.reloaded"), false, 1600)
  }

  // ---------- Recent Clipboard Peek (zero-subprocess watch on Omarchy clipboard-history.json) ----------
  property var recentClipboard: []

  function loadClipboardHistory(rawText) {
    try {
      var arr = JSON.parse(rawText || "[]")
      if (!Array.isArray(arr)) { recentClipboard = []; return }
      var out = []
      for (var i = 0; i < arr.length && out.length < 3; i++) {
        var it = arr[i]
        if (!it || it.type !== "text" || !it.text) continue
        var full = String(it.text)
        var preview = full.replace(/\s+/g, " ").trim()
        if (!preview) continue
        if (preview.length > 72) preview = preview.slice(0, 71) + "…"
        out.push({ preview: preview, text: full })
      }
      recentClipboard = out
    } catch (e) {
      recentClipboard = []
    }
  }

  FileView {
    id: clipboardHistoryFile
    path: barRoot.stateRoot + "/omarchy/clipboard-history.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: barRoot.loadClipboardHistory(text())
    onLoadFailed: barRoot.recentClipboard = []
  }

  function copyClipboardText(txt) {
    var s = String(txt || "")
    if (!s) return
    Quickshell.execDetached(["wl-copy", "--", s])
    triggerFlash("󰅌", barStrings.t("flash.copied"), false, 1400)
  }

  // ---------- Power Profile, Turbo/Game Mode & One-Click Modes Orchestrator ----------
  property string powerProfile: "balanced"
  property bool turboActive: false
  property string activeMode: ""        // "" | "deep" | "gaming" | "call" | "chill"

  readonly property string nucleoScript: home + "/.config/omarchy/plugins/corico.nucleo/nucleo.py"
  readonly property string mouseScript: home + "/.config/omarchy/plugins/corico.mouse/mousectl.py"
  readonly property string kbScript: home + "/.config/omarchy/plugins/corico.keyboard/kbctl.py"
  readonly property string monitorScript: home + "/.config/omarchy/plugins/corico.monitor/displayctl.py"
  readonly property string miniTool: home + "/.local/bin/minipantalla"
  readonly property string miniFacesDir: home + "/.cache/corico.minipantalla/esferas"

  Process {
    id: powerProbe
    command: ["powerprofilesctl", "get"]
    stdout: StdioCollector {
      onStreamFinished: {
        var p = text.trim()
        if (p === "performance" || p === "balanced" || p === "power-saver") barRoot.powerProfile = p
      }
    }
  }

  function setPowerProfile(prof) {
    if (prof !== "performance" && prof !== "balanced" && prof !== "power-saver") return
    powerProfile = prof
    Quickshell.execDetached(["powerprofilesctl", "set", prof])
    triggerFlash("󱐋", barStrings.t("power." + prof), false, 1500)
  }

  function cyclePowerProfile() {
    var order = ["performance", "balanced", "power-saver"]
    var next = order[(order.indexOf(powerProfile) + 1) % order.length]
    setPowerProfile(next)
  }

  function setTurboMode(on) {
    turboActive = !!on
    Quickshell.execDetached(["python3", "-B", nucleoScript, "turbo", on ? "60" : "0"])
    if (on) setPowerProfile("performance")
  }

  function toggleTurboMode() {
    setTurboMode(!turboActive)
    triggerFlash("󰊗", turboActive ? barStrings.t("flash.gameOn") : barStrings.t("flash.gameOff"), false, 1600)
  }

  function applyMode(modeId) {
    var m = String(modeId || "")
    if (activeMode === m) {
      activeMode = ""
      if (m === "gaming" && turboActive) setTurboMode(false)
      if (m === "deep" && dndActive) toggleDnd()
      triggerFlash("◈", barStrings.t("mode.standard"), false, 1500)
      return
    }
    activeMode = m
    if (m === "deep") {
      if (!pomoRunning) _startPomoDuration(25 * 60, "focus", 1)
      if (!dndActive) {
        dndActive = true
        Quickshell.execDetached(["omarchy-toggle-notification-silencing"])
      }
      if (turboActive) setTurboMode(false)
      setPowerProfile("balanced")
      setMiniFace("pomodoro", true)
      triggerFlash("󰔟", barStrings.t("mode.deepActive"), false, 2000)
    } else if (m === "gaming") {
      if (pomoRunning) resetPomo()
      setTurboMode(true)
      if (!stayAwakeActive) {
        stayAwakeActive = true
        Quickshell.execDetached(["omarchy-toggle-idle"])
      }
      if (nightLightActive || nightTempK < 6350) setNightWarmthPct(0)
      setMiniFace("nucleo", true)
      triggerFlash("󰊗", barStrings.t("mode.gamingActive"), false, 2000)
    } else if (m === "call") {
      if (micMuted) toggleMicMute()
      if (!dndActive) {
        dndActive = true
        Quickshell.execDetached(["omarchy-toggle-notification-silencing"])
      }
      triggerFlash("󰍬", barStrings.t("mode.callActive"), false, 2000)
    } else if (m === "chill") {
      if (turboActive) setTurboMode(false)
      setPowerProfile("balanced")
      setNightWarmthPct(78) // ~3600K warm night
      setKbThemeSync(true)
      triggerFlash("󰔎", barStrings.t("mode.chillActive"), false, 2000)
    }
    controlSyncDelay.restart()
  }

  // ---------- Superwhisper Live Event Stream (zero polling; drives Satellite Pill + Deck card) ----------
  property bool voiceAvailable: false
  property string voicePhase: "idle"
  property string voiceTooltip: ""
  readonly property bool voiceActive: voicePhase === "recording" || voicePhase === "transcribing" || voicePhase === "processing" || voicePhase === "listening"

  Process {
    id: voiceStream
    running: !barRoot.userHidden
    command: ["superwhisper", "status", "--bar", "--follow"]
    stdout: SplitParser {
      onRead: function(line) {
        var s = String(line || "").trim()
        if (!s || s.charAt(0) !== "{") return
        try {
          var d = JSON.parse(s)
          barRoot.voiceAvailable = true
          var ph = String(d.alt || d["class"] || "idle").toLowerCase()
          barRoot.voicePhase = ph
          barRoot.voiceTooltip = String(d.tooltip || "")
        } catch (e) {}
      }
    }
    onExited: {
      barRoot.voicePhase = "idle"
    }
  }

  function toggleVoiceDictation() {
    Quickshell.execDetached(["superwhisper", "record"])
    triggerFlash("󰍬", voiceActive ? barStrings.t("voice.stopping") : barStrings.t("voice.starting"), false, 1400)
  }

  Timer {
    id: controlSyncDelay
    interval: 600
    onTriggered: barRoot.refreshControlStates()
  }

  // ---------- Recent Omarchy Notifications Feed (deduplicated + persistent Clear) ----------
  property var recentNotifications: []

  function loadNotifications(rawText) {
    try {
      var arr = JSON.parse(rawText || "[]")
      if (!Array.isArray(arr)) { recentNotifications = []; return }
      var sorted = arr.slice().sort(function(a, b) { return (Number(b.ts) || 0) - (Number(a.ts) || 0) })
      var out = []
      var bySig = ({})
      for (var i = 0; i < sorted.length; i++) {
        var it = sorted[i]
        if (!it || (!it.summary && !it.body)) continue
        var ts = Number(it.ts) || 0
        if (notifsClearedAt > 0 && ts > 0 && ts <= notifsClearedAt) continue
        var app = String(it.app || it.source || "Omarchy")
        var summary = String(it.summary || "").trim()
        var body = String(it.body || "").trim()
        var sig = app + "|" + summary + "|" + body
        if (bySig[sig] !== undefined) {
          out[bySig[sig]].count += 1
          continue
        }
        if (out.length >= 5) continue
        bySig[sig] = out.length
        out.push({ app: app, summary: summary, body: body, ts: ts, count: 1 })
      }
      recentNotifications = out
    } catch (e) {
      recentNotifications = []
    }
  }

  FileView {
    id: notifHistoryFile
    path: barRoot.stateRoot + "/omarchy/notifications/history.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: barRoot.loadNotifications(text())
    onLoadFailed: barRoot.recentNotifications = []
  }

  function clearNotifications() {
    notifsClearedAt = Date.now() / 1000
    savePrefs()
    Quickshell.execDetached(["omarchy-shell", "notifications", "dismissAll"])
    recentNotifications = []
  }

  // ---------- Shared Telemetry (consumes corico.nucleo/reading.json when active; zero duplicate nvidia-smi!) ----------
  property var nucleoReading: null
  property double nucleoReadingAt: 0
  function hasFreshNucleo() {
    return !!nucleoReading && (Date.now() / 1000 - nucleoReadingAt) <= 15
  }

  function _formatNetBps(bps) {
    if (bps >= 1024 * 1024) return (bps / (1024 * 1024)).toFixed(1) + " MB/s"
    return Math.round(bps / 1024) + " KB/s"
  }

  function ingestNucleoReading(rawText) {
    var s = String(rawText || "").trim()
    if (!s) return
    try {
      var r = JSON.parse(s)
      if (!r || typeof r !== "object" || typeof r.cpu !== "number") return
      var ts = Number(r.t) || (Date.now() / 1000)
      if ((Date.now() / 1000) - ts > 30) return
      nucleoReading = r
      nucleoReadingAt = ts
      cpuPct = Math.max(0, Math.min(100, Math.round(r.cpu)))
      if (typeof r.cpuTemp === "number" && r.cpuTemp > 0) cpuTempC = Math.round(r.cpuTemp)
      if (r.ram && typeof r.ram === "object") {
        if (typeof r.ram.pct === "number") ramPct = Math.max(0, Math.min(100, Math.round(r.ram.pct)))
        if (typeof r.ram.used === "number") ramUsedText = (r.ram.used / (1024 * 1024 * 1024)).toFixed(1) + "G"
      }
      if (r.gpu && typeof r.gpu === "object" && typeof r.gpu.util === "number") {
        gpuPct = Math.max(0, Math.min(100, Math.round(r.gpu.util)))
        if (typeof r.gpu.temp === "number") gpuTempC = Math.max(0, Math.round(r.gpu.temp))
      } else {
        gpuPct = -1
      }
      if (r.net && typeof r.net === "object") {
        var bps = Math.max(0, (Number(r.net.down) || 0) + (Number(r.net.up) || 0))
        netSpeedText = _formatNetBps(bps)
        netActivityFrac = bps < 1024 ? 0.04 : Math.max(0.06, Math.min(1.0, Math.log(1 + bps / 1024) / Math.log(32000)))
      }
      if (r.powerProfile && (r.powerProfile === "performance" || r.powerProfile === "balanced" || r.powerProfile === "power-saver")) {
        powerProfile = String(r.powerProfile)
      }
      turboActive = !!(r.turboUntil && Number(r.turboUntil) > (Date.now() / 1000))
      _pushSparkSamples()
    } catch (e) {}
  }

  FileView {
    id: nucleoDirWatch
    path: barRoot.runtimeRoot + "/corico.nucleo"
    watchChanges: true
    printErrors: false
    onFileChanged: nucleoReadingFile.reload()
  }
  FileView {
    id: nucleoReadingFile
    path: barRoot.runtimeRoot + "/corico.nucleo/reading.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: barRoot.ingestNucleoReading(text())
  }

  // ---------- Zero-subprocess Live Plugin Card State Watchers ----------
  property var _clauditoView: null
  property int _clauditoFivePct: -1
  property int _clauditoWeekPct: -1
  property int _mousePct: -1
  property bool _mouseCharging: false
  property int _mouseRuleCount: 0
  property bool _kbOn: true
  property string _kbMode: ""
  property string _kbColor: ""
  property bool _kbThemeSync: true
  property int _kbIntensity: 80
  property string _miniResPath: ""
  property string _monitorGameScene: ""
  property var monitorScenes: []
  property bool mouseConnected: false
  property var mouseStages: []
  property int mouseActiveStage: 0

  readonly property string miniFaceName: {
    if (!_miniResPath) return ""
    var base = _miniResPath.split("/").pop() || ""
    return base.replace(/\.[^.]+$/, "")
  }
  readonly property string miniFaceLabel: {
    if (!miniFaceName) return barStrings.t("hw.custom")
    var fKey = "face." + miniFaceName
    var lbl = barStrings.t(fKey)
    return lbl === fKey ? miniFaceName : lbl
  }

  FileView {
    path: barRoot.runtimeRoot + "/claudito"
    watchChanges: true; printErrors: false
    onFileChanged: { clauditoViewFile.reload(); clauditoStatusFile.reload() }
  }
  FileView {
    id: clauditoViewFile
    path: barRoot.runtimeRoot + "/claudito/view.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var v = JSON.parse(text())
        barRoot._clauditoView = v && typeof v === "object" ? v : null
      } catch (e) { barRoot._clauditoView = null }
    }
    onLoadFailed: barRoot._clauditoView = null
  }
  FileView {
    id: clauditoStatusFile
    path: barRoot.runtimeRoot + "/claudito/statusline.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var d = JSON.parse(text())
        var rl = d && d.rate_limits ? d.rate_limits : null
        var fh = rl && rl.five_hour ? rl.five_hour : null
        var sd = rl && rl.seven_day ? rl.seven_day : null
        var now = Date.now() / 1000
        barRoot._clauditoFivePct = fh && typeof fh.used_percentage === "number"
          ? ((fh.resets_at && fh.resets_at <= now) ? 0 : Math.round(fh.used_percentage)) : -1
        barRoot._clauditoWeekPct = sd && typeof sd.used_percentage === "number"
          ? ((sd.resets_at && sd.resets_at <= now) ? 0 : Math.round(sd.used_percentage)) : -1
      } catch (e) {}
    }
  }

  FileView {
    id: mouseBattWatch
    path: barRoot.stateRoot + "/corico.mouse/battery.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var raw = JSON.parse(text())
        var s = raw && Array.isArray(raw.samples) ? raw.samples : []
        if (s.length > 0 && Array.isArray(s[s.length - 1]) && s[s.length - 1].length >= 3) {
          barRoot._mousePct = Math.max(0, Math.min(100, Math.round(Number(s[s.length - 1][1]))))
          barRoot._mouseCharging = s[s.length - 1][2] === true
        }
      } catch (e) {}
    }
  }
  FileView {
    id: mouseRulesWatch
    path: barRoot.stateRoot + "/corico.mouse/dpi-rules.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var raw = JSON.parse(text())
        var r = raw && raw.rules && typeof raw.rules === "object" ? raw.rules : {}
        barRoot._mouseRuleCount = Object.keys(r).length
      } catch (e) { barRoot._mouseRuleCount = 0 }
    }
  }

  FileView {
    id: kbDirWatch
    path: barRoot.kbStateDir
    watchChanges: true; printErrors: false
    onFileChanged: { pomoFile.reload(); kbPowerFile.reload(); kbLastFile.reload(); kbThemeFile.reload(); kbIntensityFile.reload() }
  }
  FileView {
    id: kbPowerFile
    path: barRoot.kbStateDir + "/power.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { var d = JSON.parse(text()); barRoot._kbOn = !(d && d.on === false) } catch (e) {} }
  }
  FileView {
    id: kbLastFile
    path: barRoot.kbStateDir + "/last.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var d = JSON.parse(text())
        if (d && typeof d === "object") {
          barRoot._kbMode = String(d.mode || "").slice(0, 20)
          barRoot._kbColor = String(d.color || "").replace(/^#/, "").toUpperCase().slice(0, 6)
        }
      } catch (e) {}
    }
  }
  FileView {
    id: kbThemeFile
    path: barRoot.kbStateDir + "/theme.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { var d = JSON.parse(text()); barRoot._kbThemeSync = !(d && d.sync === false) } catch (e) {} }
  }
  FileView {
    id: kbIntensityFile
    path: barRoot.kbStateDir + "/intensity.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var d = JSON.parse(text())
        if (d && typeof d.intensity === "number") barRoot._kbIntensity = Math.max(0, Math.min(100, Math.round(d.intensity)))
      } catch (e) {}
    }
  }

  FileView {
    id: miniIniFile
    path: barRoot.home + "/.config/AppotechLCD/settings.ini"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var m = String(text() || "").match(/^\s*ResPath\s*=\s*(.*)$/m)
      barRoot._miniResPath = m ? m[1].trim() : ""
    }
  }

  FileView {
    id: monitorGameFile
    path: barRoot.stateRoot + "/corico.monitor/game.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var d = JSON.parse(text())
        barRoot._monitorGameScene = (d && d.active === true && d.scene) ? String(d.scene).slice(0, 24) : ""
      } catch (e) { barRoot._monitorGameScene = "" }
    }
  }
  FileView {
    id: monitorScenesFile
    path: barRoot.stateRoot + "/corico.monitor/scenes.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var d = JSON.parse(text() || "{}")
        if (Array.isArray(d)) barRoot.monitorScenes = d.map(function(s) { return s && s.name ? String(s.name) : "" }).filter(Boolean).slice(0, 6)
        else if (d && typeof d === "object") barRoot.monitorScenes = Object.keys(d).slice(0, 6)
        else barRoot.monitorScenes = []
      } catch (e) { barRoot.monitorScenes = [] }
    }
    onLoadFailed: barRoot.monitorScenes = []
  }

  // ---------- Direct Hardware Controls (Mouse, Akko RGB, Mini Screen, Monitors) ----------
  Process {
    id: mouseStateProc
    command: ["python3", "-B", barRoot.mouseScript, "state"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          barRoot.mouseConnected = d.connected !== false
          if (typeof d.battery === "number") barRoot._mousePct = Math.max(0, Math.min(100, Math.round(d.battery)))
          if (typeof d.charging === "boolean") barRoot._mouseCharging = d.charging
          if (Array.isArray(d.stages)) barRoot.mouseStages = d.stages
          else if (Array.isArray(d.dpiStages)) barRoot.mouseStages = d.dpiStages
          if (typeof d.activeStage === "number") barRoot.mouseActiveStage = d.activeStage
          else if (typeof d.active_stage === "number") barRoot.mouseActiveStage = d.active_stage
        } catch (e) {}
      }
    }
  }
  function refreshMouseState() {
    if (!mouseStateProc.running) mouseStateProc.running = true
  }
  function setMouseStage(idx) {
    mouseActiveStage = idx
    Quickshell.execDetached(["python3", "-B", mouseScript, "active-stage", String(idx)])
    var dpi = (mouseStages && mouseStages[idx]) ? String(mouseStages[idx]) : String(idx + 1)
    triggerFlash("󰍽", "DPI " + dpi, false, 1400)
  }

  function toggleKbPower() {
    _kbOn = !_kbOn
    Quickshell.execDetached(["python3", "-B", kbScript, _kbOn ? "on" : "off"])
    triggerFlash("󰌌", _kbOn ? "RGB ON" : barStrings.t("live.off"), false, 1400)
  }
  function setKbThemeSync(silent) {
    _kbOn = true
    _kbThemeSync = true
    Quickshell.execDetached(["python3", "-B", kbScript, "theme-sync", "on"])
    if (!silent) triggerFlash("󰌌", "RGB · " + barStrings.t("live.theme"), false, 1400)
  }
  function setKbMode(modeName) {
    _kbOn = true
    _kbMode = modeName
    Quickshell.execDetached(["python3", "-B", kbScript, "mode", modeName])
    triggerFlash("󰌌", modeName, false, 1400)
  }
  property int _pendingKbInt: -1
  Timer {
    id: kbIntDebounce
    interval: 140
    onTriggered: {
      if (barRoot._pendingKbInt < 0) return
      var v = barRoot._pendingKbInt
      barRoot._pendingKbInt = -1
      Quickshell.execDetached(["python3", "-B", barRoot.kbScript, "intensity", String(v)])
    }
  }
  function setKbIntensity(val) {
    var clamped = Math.max(0, Math.min(100, Math.round(val)))
    _kbIntensity = clamped
    _pendingKbInt = clamped
    kbIntDebounce.restart()
  }

  function setMiniFace(faceName, silent) {
    var f = String(faceName || "").trim()
    if (!f) return
    var path = miniFacesDir + "/" + f + ".png"
    _miniResPath = path
    Quickshell.execDetached(["bash", "-lc", "[ -f \"$2\" ] && [ -x \"$1\" ] && \"$1\" poner \"$2\" --fit cover >/dev/null 2>&1 || true", "_", miniTool, path])
    if (!silent) {
      var fKey = "face." + f
      var lbl = barStrings.t(fKey)
      triggerFlash("󰋩", barStrings.t("live.face").arg(lbl === fKey ? f : lbl), false, 1500)
    }
  }

  function applyMonitorScene(sceneName) {
    var s = String(sceneName || "").trim()
    if (!s) return
    Quickshell.execDetached(["python3", "-B", monitorScript, "scene-apply", s])
    triggerFlash("󰍹", s, false, 1600)
  }

  // ---------- Live Telemetry (CPU, GPU, RAM + GB, Temps, Net RX/TX — standalone fallback when corico.nucleo isn't running) ----------
  property int cpuPct: 0
  property int ramPct: 0
  property string ramUsedText: "0G"
  property int cpuTempC: 0
  property int gpuPct: -1
  property int gpuTempC: 0
  property string netSpeedText: "0 KB/s"
  property real netActivityFrac: 0.04
  property var cpuHistory: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  property var gpuHistory: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  property var ramHistory: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  property var netHistory: [4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4]
  function _appendRing(arr, val) {
    var next = (arr || []).slice(-19)
    next.push(val)
    return next
  }
  function _pushSparkSamples() {
    cpuHistory = _appendRing(cpuHistory, cpuPct)
    if (gpuPct >= 0) gpuHistory = _appendRing(gpuHistory, gpuPct)
    ramHistory = _appendRing(ramHistory, ramPct)
    netHistory = _appendRing(netHistory, Math.round(netActivityFrac * 100))
  }
  property real _prevBusy: -1
  property real _prevTotal: -1
  property real _prevRxBytes: -1
  property real _prevNetMs: 0
  property string _cpuTempPath: ""

  FileView { id: statFile; path: "/proc/stat"; preload: false; blockAllReads: true; printErrors: false }
  FileView { id: memFile; path: "/proc/meminfo"; preload: false; blockAllReads: true; printErrors: false }
  FileView { id: netFile; path: "/proc/net/dev"; preload: false; blockAllReads: true; printErrors: false }
  FileView { id: cpuTempFile; path: barRoot._cpuTempPath; preload: false; blockAllReads: true; printErrors: false }

  Process {
    id: findTempProc
    running: true
    command: ["bash", "-c", "for d in /sys/class/hwmon/hwmon*; do n=$(cat \"$d/name\" 2>/dev/null); if [[ \"$n\" == k10temp || \"$n\" == coretemp || \"$n\" == zenpower ]]; then [ -r \"$d/temp1_input\" ] && echo \"$d/temp1_input\" && exit 0; fi; done"]
    stdout: StdioCollector {
      onStreamFinished: {
        var p = text.trim()
        if (p) barRoot._cpuTempPath = p
      }
    }
  }

  property bool _gpuAvailable: true
  Process {
    id: gpuProbe
    command: ["nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu", "--format=csv,noheader,nounits"]
    stdout: StdioCollector {
      onStreamFinished: {
        var parts = text.trim().split(",")
        if (parts.length >= 2) {
          var u = parseInt(parts[0], 10)
          var t = parseInt(parts[1], 10)
          if (!isNaN(u)) barRoot.gpuPct = Math.max(0, Math.min(100, u))
          if (!isNaN(t)) barRoot.gpuTempC = Math.max(0, t)
        }
      }
    }
    onExited: function(code) { if (code !== 0) { barRoot._gpuAvailable = false; barRoot.gpuPct = -1 } }
  }

  function sampleSystem() {
    if (hasFreshNucleo()) return
    statFile.reload()
    var st = statFile.text()
    if (st) {
      var first = st.split("\n")[0] || ""
      if (first.indexOf("cpu ") === 0) {
        var parts = first.trim().split(/\s+/)
        var nums = []
        for (var i = 1; i < parts.length && i <= 8; i++) nums.push(Number(parts[i]) || 0)
        if (nums.length >= 4) {
          var idle = nums[3] + (nums.length > 4 ? nums[4] : 0)
          var total = 0
          for (var j = 0; j < nums.length; j++) total += nums[j]
          var busy = total - idle
          if (_prevTotal >= 0 && total > _prevTotal) {
            barRoot.cpuPct = Math.max(0, Math.min(100, Math.round(100 * (busy - _prevBusy) / (total - _prevTotal))))
          }
          _prevBusy = busy
          _prevTotal = total
        }
      }
    }

    memFile.reload()
    var mt = memFile.text()
    if (mt) {
      var lines = mt.split("\n")
      var totalKb = 0, availKb = 0
      for (var k = 0; k < lines.length; k++) {
        if (lines[k].indexOf("MemTotal:") === 0) totalKb = Number(lines[k].split(/\s+/)[1]) || 0
        else if (lines[k].indexOf("MemAvailable:") === 0) availKb = Number(lines[k].split(/\s+/)[1]) || 0
      }
      if (totalKb > 0) {
        var usedKb = Math.max(0, totalKb - availKb)
        barRoot.ramPct = Math.max(0, Math.min(100, Math.round(100 * usedKb / totalKb)))
        barRoot.ramUsedText = (usedKb / (1024 * 1024)).toFixed(1) + "G"
      }
    }

    if (_cpuTempPath) {
      cpuTempFile.reload()
      var rawT = parseInt(cpuTempFile.text().trim(), 10)
      if (!isNaN(rawT) && rawT > 0) barRoot.cpuTempC = Math.round(rawT / 1000)
    }

    netFile.reload()
    var nt = netFile.text()
    if (nt) {
      var nlines = nt.split("\n")
      var rxSum = 0
      for (var r = 2; r < nlines.length; r++) {
        var ln = nlines[r].trim()
        if (!ln || ln.indexOf("lo:") === 0) continue
        var colon = ln.indexOf(":")
        if (colon < 0) continue
        var cols = ln.slice(colon + 1).trim().split(/\s+/)
        if (cols.length >= 9) rxSum += (Number(cols[0]) || 0) + (Number(cols[8]) || 0)
      }
      var nowMs = Date.now()
      if (_prevRxBytes >= 0 && nowMs > _prevNetMs) {
        var bps = Math.max(0, (rxSum - _prevRxBytes) / ((nowMs - _prevNetMs) / 1000))
        if (bps >= 1024 * 1024) barRoot.netSpeedText = (bps / (1024 * 1024)).toFixed(1) + " MB/s"
        else barRoot.netSpeedText = Math.round(bps / 1024) + " KB/s"
        barRoot.netActivityFrac = bps < 1024 ? 0.04 : Math.max(0.06, Math.min(1.0, Math.log(1 + bps / 1024) / Math.log(32000)))
      }
      _prevRxBytes = rxSum
      _prevNetMs = nowMs
    }

    // Keep polling GPU while expanded OR while GPU alert pill is active (prevents stuck red GPU pill!)
    if (_gpuAvailable && (expandedScreen !== "" || gpuPct >= 85) && !gpuProbe.running) gpuProbe.running = true
    _pushSparkSamples()
  }

  Timer {
    interval: 2500
    running: !barRoot.userHidden
    repeat: true
    triggeredOnStart: true
    onTriggered: barRoot.sampleSystem()
  }

  // ---------- Instant PipeWire Audio Volume + Mic Mute + Clean Sink Switcher ----------
  property int _wpctlVolumePct: 50
  property bool _wpctlVolumeMuted: false
  property bool _wpctlMicMuted: false
  property bool volumeFlash: false
  property bool _volReady: false

  readonly property var defaultSink: Pipewire.defaultAudioSink
  readonly property bool hasPwSinkAudio: !!(defaultSink && defaultSink.audio)
  readonly property int volumePct: hasPwSinkAudio
    ? Math.max(0, Math.min(150, Math.round((defaultSink.audio.volume || 0) * 100)))
    : _wpctlVolumePct
  readonly property bool volumeMuted: hasPwSinkAudio
    ? !!defaultSink.audio.muted
    : _wpctlVolumeMuted

  readonly property var defaultSource: Pipewire.defaultAudioSource
  readonly property bool hasPwSourceAudio: !!(defaultSource && defaultSource.audio)
  readonly property bool micMuted: hasPwSourceAudio
    ? !!defaultSource.audio.muted
    : _wpctlMicMuted

  function toggleMicMute() {
    if (hasPwSourceAudio) {
      defaultSource.audio.muted = !defaultSource.audio.muted
      triggerFlash(defaultSource.audio.muted ? "󰍭" : "󰍬",
        defaultSource.audio.muted ? barStrings.t("flash.micMuted") : barStrings.t("flash.micLive"),
        defaultSource.audio.muted, 1500)
    } else {
      _wpctlMicMuted = !_wpctlMicMuted
      Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])
      triggerFlash(_wpctlMicMuted ? "󰍭" : "󰍬",
        _wpctlMicMuted ? barStrings.t("flash.micMuted") : barStrings.t("flash.micLive"),
        _wpctlMicMuted, 1500)
    }
  }

  // Automatically trigger compact Dynamic Island Volume OSD when hardware keys change volume!
  onVolumePctChanged: {
    if (_volReady && expandedScreen === "") {
      flashActive = false
      volumeFlash = true
      flashTimer.restart()
    }
  }
  onVolumeMutedChanged: {
    if (_volReady && expandedScreen === "") {
      flashActive = false
      volumeFlash = true
      flashTimer.restart()
    }
  }
  Timer { id: volWarmup; interval: 1800; running: true; onTriggered: barRoot._volReady = true }

  function _cleanSinkName(raw) {
    var s = String(raw || "").trim()
    // Prefer friendly monitor/device label inside brackets if present (e.g. "GA104 ... [BenQ GW2780]" -> "BenQ GW2780")
    var br = s.match(/\[([^\]]{2,24})\]/)
    if (br && br[1]) s = br[1].trim()
    else {
      s = s.replace(/High Definition Audio Controller/gi, "")
           .replace(/Digital Stereo\s*\(([^)]+)\)/gi, "$1")
           .replace(/Digital Stereo/gi, "Digital")
           .replace(/Analog Stereo/gi, "")
           .replace(/Audio Controller/gi, "")
           .replace(/\s+/g, " ")
           .trim()
    }
    if (s.length > 18) s = s.slice(0, 17) + "…"
    return s || barStrings.t("audio.default")
  }

  readonly property var candidateSinks: {
    var nodes = Pipewire.nodes && Pipewire.nodes.values ? Pipewire.nodes.values : []
    var names = []
    for (var i = 0; i < nodes.length; i++) if (nodes[i] && nodes[i].name) names.push(String(nodes[i].name))
    var out = []
    for (var j = 0; j < nodes.length; j++) {
      var n = nodes[j]
      if (!n || !n.isSink || n.isStream || !n.audio) continue
      if (typeof AudioNodes !== "undefined" && AudioNodes.platformHides && AudioNodes.platformHides(n.name, names)) continue
      out.push(n)
    }
    return out
  }

  readonly property string sinkLabel: defaultSink
    ? _cleanSinkName(defaultSink.description || defaultSink.nickname || defaultSink.name)
    : barStrings.t("audio.default")

  PwObjectTracker {
    objects: {
      var list = barRoot.candidateSinks.slice()
      if (barRoot.defaultSink && list.indexOf(barRoot.defaultSink) < 0) list.push(barRoot.defaultSink)
      if (barRoot.defaultSource && list.indexOf(barRoot.defaultSource) < 0) list.push(barRoot.defaultSource)
      return list
    }
  }

  function selectAudioSink(sinkNode) {
    if (!sinkNode) return
    Pipewire.preferredDefaultAudioSink = sinkNode
    triggerFlash("󰓃", _cleanSinkName(sinkNode.description || sinkNode.nickname || sinkNode.name), false, 1600)
  }

  function cycleAudioSink() {
    var sinks = candidateSinks
    if (sinks.length < 2) {
      summonBarWidget("omarchy.audio")
      return
    }
    var curIdx = -1
    for (var j = 0; j < sinks.length; j++) {
      if (defaultSink && sinks[j].id === defaultSink.id) { curIdx = j; break }
    }
    var nextSink = sinks[(curIdx + 1) % sinks.length]
    if (nextSink) selectAudioSink(nextSink)
  }

  Timer { id: flashTimer; interval: 1600; onTriggered: barRoot.volumeFlash = false }

  function refreshVolume() {
    if (!hasPwSinkAudio) { volProbe.running = false; volProbe.running = true }
  }

  function setVolume(pct) {
    var next = Math.max(0, Math.min(100, Math.round(pct)))
    if (hasPwSinkAudio) {
      defaultSink.audio.muted = false
      defaultSink.audio.volume = next / 100
    } else {
      _wpctlVolumePct = next
      _wpctlVolumeMuted = false
      Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"])
      Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", String(next) + "%"])
    }
    if (expandedScreen === "") {
      flashActive = false
      volumeFlash = true
      flashTimer.restart()
    }
  }
  function stepVolume(deltaPct) { setVolume(volumePct + deltaPct) }
  function toggleMute() {
    if (hasPwSinkAudio) {
      defaultSink.audio.muted = !defaultSink.audio.muted
    } else {
      _wpctlVolumeMuted = !_wpctlVolumeMuted
      Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
    }
    if (expandedScreen === "") {
      flashActive = false
      volumeFlash = true
      flashTimer.restart()
    }
  }

  Process {
    id: volProbe
    command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
    stdout: StdioCollector {
      onStreamFinished: {
        var m = text.match(/Volume:\s*([0-9.]+)/)
        if (!m) return
        barRoot._wpctlVolumePct = Math.max(0, Math.min(150, Math.round(Number(m[1]) * 100)))
        barRoot._wpctlVolumeMuted = text.indexOf("[MUTED]") >= 0
      }
    }
  }

  Timer {
    interval: 6000
    running: !barRoot.userHidden && !barRoot.hasPwSinkAudio
    repeat: true
    triggeredOnStart: true
    onTriggered: barRoot.refreshVolume()
  }

  function _fmtMinSec(sec) {
    var s = Math.max(0, Math.floor(sec || 0))
    var m = Math.floor(s / 60)
    var r = s % 60
    return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r
  }

  function pluginLiveSubtitle(id, fallbackDesc) {
    var k = String(id || "").toLowerCase()
    var now = Date.now() / 1000
    if (k === "corico.nucleo") {
      if (hasFreshNucleo() && nucleoReading) {
        if (nucleoReading.live && typeof nucleoReading.live.seconds === "number")
          return "● " + barStrings.t("live.live").arg(_fmtMinSec(nucleoReading.live.seconds))
        if (Array.isArray(nucleoReading.over) && nucleoReading.over.length > 0) {
          var ov = nucleoReading.over[0]
          return "⚠ " + String(ov.key || "").toUpperCase() + " " + Commons.I18n.formatNumber(ov.value, 0)
        }
        if (nucleoReading.dndUntil && nucleoReading.dndUntil > now)
          return barStrings.t("live.quiet").arg(Commons.I18n.formatNumber(Math.max(1, Math.ceil((nucleoReading.dndUntil - now) / 60)), 0))
        if (nucleoReading.turboUntil && nucleoReading.turboUntil > now)
          return barStrings.t("live.turbo").arg(Commons.I18n.formatNumber(Math.max(1, Math.ceil((nucleoReading.turboUntil - now) / 60)), 0))
        var prof = nucleoReading.powerProfile ? (" · " + String(nucleoReading.powerProfile)) : ""
        return barStrings.t("cpu") + " " + Commons.I18n.formatNumber(cpuPct, 0) + "%"
          + (cpuTempC > 0 ? (" · " + Commons.I18n.formatNumber(cpuTempC, 0) + "°C") : "") + prof
      }
      return barStrings.t("cpu") + " " + Commons.I18n.formatNumber(cpuPct, 0) + "%"
        + (cpuTempC > 0 ? (" · " + Commons.I18n.formatNumber(cpuTempC, 0) + "°C") : "")
    }
    if (k === "corico.claudito") {
      var parts = []
      if (_clauditoView && _clauditoView.mode === "waiting") {
        parts.push(barStrings.t("live.waiting") + (_clauditoView.project ? (" · " + String(_clauditoView.project).slice(0, 14)) : ""))
      } else if (_clauditoView && _clauditoView.mode && _clauditoView.mode !== "sleep" && _clauditoView.mode !== "idle") {
        parts.push(String(_clauditoView.project || _clauditoView.mode).slice(0, 18))
      }
      if (_clauditoFivePct >= 0) parts.push("5h " + Commons.I18n.formatNumber(_clauditoFivePct, 0) + "%")
      if (_clauditoWeekPct >= 0 && parts.length < 2) parts.push("7d " + Commons.I18n.formatNumber(_clauditoWeekPct, 0) + "%")
      if (parts.length > 0) return parts.join(" · ")
      if (_clauditoView) return barStrings.t("live.idle")
    }
    if (k === "corico.mouse" && _mousePct >= 0) {
      var bat = (_mouseCharging ? "⚡ " : "") + Commons.I18n.formatNumber(_mousePct, 0) + "%"
      return _mouseRuleCount > 0
        ? (bat + " · " + barStrings.tn("live.rules", _mouseRuleCount).arg(Commons.I18n.formatNumber(_mouseRuleCount, 0)))
        : bat
    }
    if (k === "corico.keyboard") {
      if (pomoRunning) {
        return barStrings.t(pomoPhase === "break" ? "flow.break" : "flow.focus").arg(Commons.I18n.formatNumber(pomoRound, 0))
          + " · " + _fmtMinSec(pomoSeconds)
      }
      if (!_kbOn) return barStrings.t("live.off")
      if (_kbMode || _kbColor) {
        var col = _kbThemeSync ? barStrings.t("live.theme") : (_kbColor ? ("#" + _kbColor) : "")
        return (_kbMode ? _kbMode : "") + (_kbMode && col ? " · " : "") + col
      }
    }
    if (k === "corico.minipantalla" && _miniResPath) {
      var base = _miniResPath.split("/").pop() || ""
      var stem = base.replace(/\.[^.]+$/, "")
      if (_miniResPath.indexOf("/corico.minipantalla/esferas/") >= 0) {
        var fKey = "face." + stem
        var fLabel = barStrings.t(fKey)
        return barStrings.t("live.face").arg(fLabel === fKey ? stem : fLabel)
      }
      if (base) return base.slice(0, 26)
    }
    if (k === "corico.monitor") {
      var n = (Quickshell.screens || []).length
      var monTxt = barStrings.t("monitor.count").arg(Commons.I18n.formatNumber(n, 0))
      return _monitorGameScene ? (monTxt + " · " + barStrings.t("live.game").arg(_monitorGameScene)) : monTxt
    }
    if (k === "corico.perifericos") {
      var pParts = []
      if (_mousePct >= 0) pParts.push("󰍽 " + Commons.I18n.formatNumber(_mousePct, 0) + "%")
      pParts.push("󰌌 " + (_kbOn ? (_kbThemeSync ? barStrings.t("live.theme") : "ON") : barStrings.t("live.off")))
      pParts.push("󰍹 " + Commons.I18n.formatNumber((Quickshell.screens || []).length, 0))
      return pParts.join(" · ")
    }
    if (k === "superwhisper.panel") {
      return voiceActive ? ("󰍬 " + barStrings.t("voice.listening")) : barStrings.t("voice.ready")
    }
    return fallbackDesc || id
  }

  // ---------- Per-screen expansion + active tab state ----------
  property string expandedScreen: ""
  property string activeTab: "deck"   // "deck" | "plugins" | "flow" | "hw" | "cmd"

  function toggleExpand(screenName, tabName) {
    if (expandedScreen === screenName && !tabName) {
      expandedScreen = ""
    } else {
      closeActivePopout()
      hideTooltip(null)
      if (tabName) activeTab = tabName
      expandedScreen = screenName
      refreshVolume()
      refreshControlStates()
      sampleSystem()
      if (!hasFreshNucleo() && !powerProbe.running) powerProbe.running = true
      notifHistoryFile.reload()
      clipboardHistoryFile.reload()
      pomoFile.reload()
      nucleoReadingFile.reload()
      clauditoViewFile.reload()
      clauditoStatusFile.reload()
      mouseBattWatch.reload()
      mouseRulesWatch.reload()
      if (activeTab === "hw") refreshMouseState()
      kbPowerFile.reload()
      kbLastFile.reload()
      kbThemeFile.reload()
      kbIntensityFile.reload()
      miniIniFile.reload()
      monitorGameFile.reload()
      monitorScenesFile.reload()
    }
  }
  onActiveTabChanged: {
    if (expandedScreen !== "" && activeTab === "hw") refreshMouseState()
  }
  function collapseAll() { expandedScreen = "" }

  // ---------- Dynamic Plugin & Widget Discovery ----------
  readonly property var nativeBuiltins: ({
    "omarchy.workspaces": true,
    "omarchy.clock": true,
    "omarchy.media": true,
    "omarchy.menu": true,
    "omarchy.spacer": true,
    "omarchy.active-window": true,
    "omarchy.microphone": true
  })
  readonly property var compactStatusIds: ({
    "omarchy.indicators": true,
    "omarchy.system-update": true
  })
  readonly property var infoWidgetIds: ({
    "omarchy.elsewhen": true,
    "omarchy.weather": true,
    "omarchy.keyboard-layout": true,
    "omarchy.agents": true
  })

  readonly property string clockFormat: {
    var s = settingsFor("omarchy.clock")
    return s && s.format ? String(s.format) : ""
  }
  readonly property string clockFormatAlt: {
    var s = settingsFor("omarchy.clock")
    return s && s.formatAlt ? String(s.formatAlt) : ""
  }

  function _extractEntry(entry) {
    if (typeof entry === "string") return { id: entry, settings: ({}) }
    if (!entry || typeof entry !== "object" || typeof entry.id !== "string") return null
    var copy = ({})
    for (var k in entry) {
      if (k !== "id") copy[k] = entry[k]
    }
    return { id: entry.id, settings: copy }
  }

  property var layoutEntries: []
  property var compactStatusWidgets: []
  property var compactUserPlugins: []
  property var expandedInfoWidgets: []
  property var expandedControlWidgets: []
  property var expandedSystemWidgets: []
  property var allUserPlugins: []

  property string _sigLayout: ""
  property string _sigCompactStatus: ""
  property string _sigCompactUser: ""
  property string _sigExpandedInfo: ""
  property string _sigExpandedCtrl: ""
  property string _sigExpandedSys: ""
  property string _sigAllUser: ""

  function syncWidgetLists() {
    var all = []
    var seen = ({})
    var inLayoutUser = ({})
    var layoutSettings = ({})
    var layout = barConfig && barConfig.layout ? barConfig.layout : null
    if (layout) {
      var sections = ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
      for (var s = 0; s < sections.length; s++) {
        var list = layout[sections[s]]
        if (!Array.isArray(list)) continue
        for (var i = 0; i < list.length; i++) {
          var item = _extractEntry(list[i])
          if (!item || !item.id || seen[item.id]) continue
          if (barWidgetRegistry && barWidgetRegistry.widgets && !barWidgetRegistry.widgets[item.id]) continue
          seen[item.id] = true
          all.push(item)
          layoutSettings[item.id] = item.settings
          if (item.id.indexOf("omarchy.") !== 0) inLayoutUser[item.id] = true
        }
      }
    }

    var cStatus = []
    var eInfo = []
    var eCtrl = []
    var eSys = []
    for (var j = 0; j < all.length; j++) {
      var id = all[j].id
      if (compactStatusIds[id]) cStatus.push(all[j])
      else if (id.indexOf("omarchy.") === 0 && !nativeBuiltins[id]) {
        eSys.push(all[j])
        if (infoWidgetIds[id]) eInfo.push(all[j])
        else eCtrl.push(all[j])
      }
    }

    var userIds = []
    var seenUser = ({})
    for (var u = 0; u < all.length; u++) {
      var uid = all[u].id
      if (uid.indexOf("omarchy.") === 0 || uid === "corico.nucleo-bar" || seenUser[uid]) continue
      seenUser[uid] = true
      userIds.push(uid)
    }
    if (barWidgetRegistry && barWidgetRegistry.widgets) {
      var keys = Object.keys(barWidgetRegistry.widgets).sort()
      for (var k = 0; k < keys.length; k++) {
        var kid = keys[k]
        if (seenUser[kid] || kid.indexOf("omarchy.") === 0 || kid === "corico.nucleo-bar") continue
        var meta = barWidgetRegistry.metadataFor ? barWidgetRegistry.metadataFor(kid) : null
        if (meta && meta.firstParty === true) continue
        seenUser[kid] = true
        userIds.push(kid)
      }
    }

    var cUser = []
    var aUser = []
    for (var p = 0; p < userIds.length; p++) {
      var pid = userIds[p]
      var override = pinnedOverrides[pid]
      var onCompact = override !== undefined ? !!override : !!inLayoutUser[pid]
      var st = layoutSettings[pid] || ({})
      if (onCompact) cUser.push({ id: pid, settings: st })
      aUser.push({
        id: pid,
        name: widgetDisplayName(pid),
        description: widgetDescription(pid),
        glyph: pluginGlyph(pid),
        onCompact: onCompact,
        settings: st
      })
    }

    var sAll = JSON.stringify(all)
    if (sAll !== _sigLayout) { _sigLayout = sAll; layoutEntries = all }
    var sCS = JSON.stringify(cStatus)
    if (sCS !== _sigCompactStatus) { _sigCompactStatus = sCS; compactStatusWidgets = cStatus }
    var sCU = JSON.stringify(cUser)
    if (sCU !== _sigCompactUser) { _sigCompactUser = sCU; compactUserPlugins = cUser }
    var sEI = JSON.stringify(eInfo)
    if (sEI !== _sigExpandedInfo) { _sigExpandedInfo = sEI; expandedInfoWidgets = eInfo }
    var sEC = JSON.stringify(eCtrl)
    if (sEC !== _sigExpandedCtrl) { _sigExpandedCtrl = sEC; expandedControlWidgets = eCtrl }
    var sES = JSON.stringify(eSys)
    if (sES !== _sigExpandedSys) { _sigExpandedSys = sES; expandedSystemWidgets = eSys }
    var sAU = JSON.stringify(aUser)
    if (sAU !== _sigAllUser) { _sigAllUser = sAU; allUserPlugins = aUser }
  }

  function pluginGlyph(id) {
    var k = String(id || "").toLowerCase()
    if (k.indexOf("claudito") >= 0) return "󰚩"
    if (k.indexOf("nucleo") >= 0) return "󰓅"
    if (k.indexOf("perifericos") >= 0) return "󰾰"
    if (k.indexOf("superwhisper") >= 0) return "󰍬"
    if (k.indexOf("keyboard") >= 0) return "󰌌"
    if (k.indexOf("mouse") >= 0) return "󰍽"
    if (k.indexOf("minipantalla") >= 0) return "󰋩"
    if (k.indexOf("monitor") >= 0) return "󰍹"
    return "󰐱"
  }

  Component.onCompleted: {
    _ensurePrimaryScreen()
    Qt.callLater(syncWidgetLists)
    Qt.callLater(refreshControlStates)
    Qt.callLater(_syncGlassForConfig)
  }
  onBarConfigChanged: {
    Qt.callLater(syncWidgetLists)
    Qt.callLater(_syncGlassForConfig)
  }
  onBarWidgetRegistryChanged: Qt.callLater(syncWidgetLists)

  Connections {
    target: barRoot.barWidgetRegistry
    function onRevisionChanged() { Qt.callLater(barRoot.syncWidgetLists) }
  }

  function widgetDisplayName(id) {
    var meta = barWidgetRegistry && typeof barWidgetRegistry.metadataFor === "function"
      ? barWidgetRegistry.metadataFor(id) : null
    if (meta) {
      if (meta.displayName) return String(meta.displayName)
      if (meta.name) return String(meta.name)
    }
    var parts = String(id || "").split(".")
    var tail = parts.length > 1 ? parts[parts.length - 1] : String(id || "")
    return tail.length > 0 ? tail.charAt(0).toUpperCase() + tail.slice(1) : String(id || "")
  }

  function widgetDescription(id) {
    var meta = barWidgetRegistry && typeof barWidgetRegistry.metadataFor === "function"
      ? barWidgetRegistry.metadataFor(id) : null
    return meta && meta.description ? String(meta.description) : ""
  }

  function settingsFor(id) {
    for (var i = 0; i < layoutEntries.length; i++) {
      if (layoutEntries[i].id === id) return layoutEntries[i].settings
    }
    return ({})
  }

  // ---------- Tooltip state ----------
  property string tooltipText: ""
  property string tooltipScreen: ""
  property var tooltipTarget: null

  function showTooltip(target, text) {
    var clean = String(text || "").trim()
    if (!clean || !target) { hideTooltip(target); return }
    var win = target.QsWindow ? target.QsWindow.window : null
    var scr = win && win.screen ? String(win.screen.name) : focusedScreenName()
    tooltipTarget = target
    tooltipScreen = scr
    tooltipText = clean
  }
  function hideTooltip(target) {
    if (!target || tooltipTarget === target) {
      tooltipTarget = null
      tooltipText = ""
      tooltipScreen = ""
    }
  }

  // ---------- Complete PluginBarApi + Popout + Click-Target Coordinator ----------
  property var activePopout: null
  property var lastPopoutCard: null
  property var clickTargets: []
  property var widgetInstances: ({})
  property var onDemandWidgets: ({})
  property var screenAnchors: ({})
  property var _apis: ({})

  function focusedScreenName() {
    var fm = Hyprland.focusedMonitor
    if (fm && fm.name) return String(fm.name)
    var list = Quickshell.screens || []
    return list.length > 0 ? String(list[0].name) : ""
  }
  function registerAnchor(screenName, item) {
    var next = Object.assign({}, screenAnchors)
    next[screenName] = item
    screenAnchors = next
  }
  function unregisterAnchor(screenName, item) {
    if (screenAnchors[screenName] === item) {
      var next = Object.assign({}, screenAnchors)
      delete next[screenName]
      screenAnchors = next
    }
    if (onDemandWidgets[screenName]) {
      var nd = Object.assign({}, onDemandWidgets)
      delete nd[screenName]
      onDemandWidgets = nd
    }
    if (expandedScreen === screenName) expandedScreen = ""
    if (tooltipScreen === screenName) hideTooltip(null)
    _ensurePrimaryScreen()
  }
  function registerWidgetInstance(screenName, widgetId, item) {
    if (!screenName || !widgetId || !item) return
    var next = Object.assign({}, widgetInstances)
    var per = Object.assign({}, next[screenName] || ({}))
    per[widgetId] = item
    next[screenName] = per
    widgetInstances = next
  }
  function unregisterWidgetInstance(screenName, widgetId, item) {
    if (activePopout === item) activePopout = null
    if (!widgetInstances[screenName] || widgetInstances[screenName][widgetId] !== item) return
    var next = Object.assign({}, widgetInstances)
    var per = Object.assign({}, next[screenName])
    delete per[widgetId]
    next[screenName] = per
    widgetInstances = next
  }
  function registerClickTarget(target) {
    if (!target || clickTargets.indexOf(target) >= 0) return
    clickTargets = clickTargets.concat([target])
  }
  function unregisterClickTarget(target) {
    var idx = clickTargets.indexOf(target)
    if (idx < 0) return
    var copy = clickTargets.slice()
    copy.splice(idx, 1)
    clickTargets = copy
  }
  function moduleWidgets(id) {
    var key = String(id || "")
    var out = []
    for (var s in widgetInstances) if (widgetInstances[s] && widgetInstances[s][key]) out.push(widgetInstances[s][key])
    for (var s2 in onDemandWidgets) if (onDemandWidgets[s2] && onDemandWidgets[s2][key]) out.push(onDemandWidgets[s2][key])
    return out
  }
  function closeActivePopout() {
    if (activePopout && typeof activePopout.close === "function") {
      try { activePopout.close() } catch (e) {}
    }
    activePopout = null
  }
  function _cycleOrder() {
    var out = []
    for (var i = 0; i < compactUserPlugins.length; i++) out.push(compactUserPlugins[i].id)
    for (var j = 0; j < expandedSystemWidgets.length; j++) out.push(expandedSystemWidgets[j].id)
    return out
  }
  function switchPanelFrom(owner, direction) {
    var scr = focusedScreenName()
    var order = _cycleOrder()
    if (order.length < 2) return false
    var currentIdx = -1
    for (var i = 0; i < order.length; i++) {
      if (_findWidgetForScreen(scr, order[i]) === owner) { currentIdx = i; break }
    }
    if (currentIdx < 0) return false
    var step = direction < 0 ? -1 : 1
    for (var tries = 1; tries < order.length; tries++) {
      var nextId = order[(currentIdx + step * tries + order.length) % order.length]
      var candidate = _findWidgetForScreen(scr, nextId)
      if (candidate && (typeof candidate.open === "function" || typeof candidate.toggle === "function")) {
        if (owner && typeof owner.closeForPopoutSwitch === "function") owner.closeForPopoutSwitch()
        else if (owner && typeof owner.close === "function") owner.close()
        if (typeof candidate.open === "function") candidate.open()
        else candidate.toggle()
        return true
      }
    }
    return false
  }
  function apiFor(widgetId) {
    var key = String(widgetId || "")
    if (_apis[key]) return _apis[key]
    var api = barApiComp.createObject(barRoot, {
      pluginId: key,
      moduleName: key,
      shell: barRoot.shell && typeof barRoot.shell.pluginShellForBarEntry === "function"
        ? barRoot.shell.pluginShellForBarEntry(key, key)
        : barRoot.shell
    })
    if (!api) return null
    var next = Object.assign({}, _apis)
    next[key] = api
    _apis = next
    return api
  }

  Component {
    id: barApiComp
    PluginBarApi {
      foreground: Commons.Color.popups.text
      barForeground: Commons.Color.popups.text
      background: Commons.Color.popups.background
      urgent: Commons.Color.urgent.hslSaturation > 0.15 ? Commons.Color.urgent : "#e5484d"
      fontFamily: barRoot.fontFamily
      position: barRoot.position
      vertical: false
      barHidden: barRoot.barHidden
      barSize: barRoot.compactHeight + barRoot.edgeMargin
      sessionLocked: !!(barRoot.shell && barRoot.shell.sessionLocked)
      transparent: barRoot.barBackground === "none"
      activePopout: barRoot.activePopout
      clickTargets: barRoot.clickTargets
      layoutConfig: barRoot.barConfig && barRoot.barConfig.layout ? barRoot.barConfig.layout : ({})
      _showTooltip: function(target, text) { barRoot.showTooltip(target, text) }
      _hideTooltip: function(target) { barRoot.hideTooltip(target) }
      _registerClickTarget: function(target) { barRoot.registerClickTarget(target) }
      _unregisterClickTarget: function(target) { barRoot.unregisterClickTarget(target) }
      _requestPopout: function(owner) {
        if (barRoot.activePopout && barRoot.activePopout !== owner) {
          try {
            if (typeof barRoot.activePopout.closeForPopoutSwitch === "function") barRoot.activePopout.closeForPopoutSwitch()
            else if (typeof barRoot.activePopout.close === "function") barRoot.activePopout.close()
          } catch (e) {}
        }
        barRoot.hideTooltip(null)
        barRoot.activePopout = owner
        Qt.callLater(function() { barRoot.expandedScreen = "" })
      }
      _releasePopout: function(owner) { if (barRoot.activePopout === owner) barRoot.activePopout = null }
      _notePopoutCard: function(card) { barRoot.lastPopoutCard = card }
      _popoutCardFor: function(owner) { return barRoot.lastPopoutCard }
      _switchPanelFrom: function(owner, direction) { return barRoot.switchPanelFrom(owner, direction) }
      _targetBelongsToWindow: function(target, window) {
        if (!target || !window || !target.QsWindow) return false
        return target.QsWindow.window === window
      }
      _moduleWidgets: function(requestedId) { return barRoot.moduleWidgets(requestedId) }
      _run: function(cmd) { if (cmd) Quickshell.execDetached(["bash", "-lc", cmd]) }
    }
  }

  function _findWidgetForScreen(screenName, id, allowFallback) {
    var key = String(id || "")
    if (screenName && widgetInstances[screenName] && widgetInstances[screenName][key]) return widgetInstances[screenName][key]
    if (screenName && onDemandWidgets[screenName] && onDemandWidgets[screenName][key]) return onDemandWidgets[screenName][key]
    if (allowFallback === false) return null
    for (var s in widgetInstances) if (widgetInstances[s] && widgetInstances[s][key]) return widgetInstances[s][key]
    for (var s2 in onDemandWidgets) if (onDemandWidgets[s2] && onDemandWidgets[s2][key]) return onDemandWidgets[s2][key]
    return null
  }

  function ensureWidgetOnScreen(screenName, id) {
    var key = String(id || "")
    var scr = screenName || focusedScreenName()
    // Strictly look up on the requested screen first so secondary-monitor clicks open on THAT monitor!
    var existing = _findWidgetForScreen(scr, key, false)
    if (existing) return existing
    if (!barWidgetRegistry || !barWidgetRegistry.widgets || !barWidgetRegistry.widgets[key]) return null
    var entry = barWidgetRegistry.widgets[key]
    var comp = entry ? entry.component : null
    var anchor = screenAnchors[scr]
    if (!anchor) {
      var ak = Object.keys(screenAnchors)
      anchor = ak.length > 0 ? screenAnchors[ak[0]] : null
    }
    if (!comp || !anchor) return null
    var api = apiFor(key)
    var obj = comp.createObject(anchor, {
      visible: false,
      width: 1,
      height: 1
    })
    if (!obj) return null
    if ("bar" in obj) obj.bar = api
    if ("moduleName" in obj) obj.moduleName = key
    if ("settings" in obj) obj.settings = settingsFor(key)
    var next = Object.assign({}, onDemandWidgets)
    var per = Object.assign({}, next[scr] || ({}))
    per[key] = obj
    next[scr] = per
    onDemandWidgets = next
    return obj
  }

  function _ipcTargetForPlugin(id) {
    var k = String(id || "")
    if (k === "corico.monitor") return "omarchy.monitor"
    if (k === "superwhisper.panel") return "superwhisper"
    return k
  }

  function summonBarWidget(id, screenName) {
    var scr = screenName || focusedScreenName()
    var w = ensureWidgetOnScreen(scr, id)
    if (w) {
      hideTooltip(null)
      collapseAll()
      if (typeof w.open === "function") { w.open(); return true }
      if (typeof w.toggle === "function") { w.toggle(); return true }
    }
    // Fallback for installed plugins not placed in shell.json's bar.layout (component === null):
    // open them directly via their registered Omarchy Shell IPC target!
    var target = _ipcTargetForPlugin(id)
    if (target) {
      hideTooltip(null)
      collapseAll()
      Quickshell.execDetached(["omarchy-shell", target, "toggle"])
      return true
    }
    return false
  }

  function hideBarWidget(id) {
    var list = moduleWidgets(id)
    var closed = false
    for (var i = 0; i < list.length; i++) {
      if (list[i] && typeof list[i].close === "function") { list[i].close(); closed = true }
    }
    return closed
  }

  function isBarWidgetOpen(id) {
    var list = moduleWidgets(id)
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].opened === true) return true
    }
    return false
  }

  function hasWidget(id) {
    return !!(barWidgetRegistry && typeof barWidgetRegistry.has === "function" && barWidgetRegistry.has(id))
  }

  // ---------- IPC: `omarchy-shell corico.nucleo-bar toggle|expand|collapse|cmd|flow|plugins|hw|toggleBarStyle` ----------
  ShellIpc {
    target: "corico.nucleo-bar"
    function toggle(): void {
      if (barRoot.expandedScreen !== "") barRoot.collapseAll()
      else {
        var name = barRoot.focusedScreenName()
        if (name) barRoot.toggleExpand(name)
      }
    }
    function expand(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "deck")
    }
    function plugins(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "plugins")
    }
    function flow(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "flow")
    }
    function hw(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "hw")
    }
    function cmd(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "cmd")
    }
    function toggleBarStyle(): void { barRoot.toggleBarStyle() }
    function setBackground(look: string): void { barRoot.setBarBackground(look) }
    function cycleBackground(): void { barRoot.cycleBarBackground() }
    function mode(name: string): void { barRoot.applyMode(name) }
    function collapse(): void { barRoot.collapseAll() }
  }

  // ---------- Per-screen Monolith Dynamic Island ----------
  Variants {
    model: Quickshell.screens
    Island {
      required property var modelData
      targetScreen: modelData
      host: barRoot
      strings: barStrings
    }
  }
}
