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

  // ---------- Persistent User Preferences (Pinned Plugins + Multi-Monitor + Bar Style + Cleared Notifs + CMD Freq) ----------
  property var pinnedOverrides: ({})
  property bool secondaryMinimal: true
  property bool showQuickWidgetsInBar: true
  property string barStyle: "monolith"   // "monolith" (ORBITA Dynamic Island) | "rail" (Wide Precision Pill)
  property double notifsClearedAt: 0
  property var cmdRecent: []
  property var cmdUsage: ({})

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
          if (typeof parsed.showQuickWidgetsInBar === "boolean")
            barRoot.showQuickWidgetsInBar = parsed.showQuickWidgetsInBar
          if (parsed.barStyle === "rail" || parsed.barStyle === "monolith")
            barRoot.barStyle = parsed.barStyle
          else if (parsed.barStyle === "split")
            barRoot.barStyle = "monolith"
          if (typeof parsed.notifsClearedAt === "number")
            barRoot.notifsClearedAt = parsed.notifsClearedAt
          if (Array.isArray(parsed.cmdRecent))
            barRoot.cmdRecent = parsed.cmdRecent.slice(0, 12).map(function(x) { return String(x).slice(0, 64) })
          if (parsed.cmdUsage && typeof parsed.cmdUsage === "object") {
            var cu = ({})
            var ckeys = Object.keys(parsed.cmdUsage).slice(0, 80)
            for (var ui = 0; ui < ckeys.length; ui++) {
              var ck = String(ckeys[ui]).slice(0, 64)
              var cv = Number(parsed.cmdUsage[ckeys[ui]])
              if (!isNaN(cv) && cv > 0) cu[ck] = Math.min(9999, Math.round(cv))
            }
            barRoot.cmdUsage = cu
          }
          if (Array.isArray(parsed.customModes)) {
            var cm = []
            for (var ci = 0; ci < parsed.customModes.length && cm.length < 8; ci++) {
              var c = barRoot._sanitizeCustomMode(parsed.customModes[ci])
              if (c) cm.push(c)
            }
            barRoot.customModes = cm
          }
          if (parsed.autoModes && typeof parsed.autoModes === "object") {
            var am = Object.assign({}, barRoot.autoModes)
            for (var ak in am) if (typeof parsed.autoModes[ak] === "boolean") am[ak] = parsed.autoModes[ak]
            barRoot.autoModes = am
          }
          if (typeof parsed.tempAlertC === "number" && barRoot.tempAlertSteps.indexOf(parsed.tempAlertC) >= 0)
            barRoot.tempAlertC = parsed.tempAlertC
          barRoot._restoreTurbo(parsed)
        }
      } catch (e) {}
      barRoot.syncWidgetLists()
      notifHistoryFile.reload()
      barRoot._updateChillHours()
      autoModeDebounce.restart()
    }
    onLoadFailed: { barRoot.syncWidgetLists(); barRoot._updateChillHours(); autoModeDebounce.restart() }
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
      showQuickWidgetsInBar: showQuickWidgetsInBar,
      barStyle: barStyle,
      notifsClearedAt: notifsClearedAt,
      turboOn: turboActive,
      turboUntil: turboUntil,
      turboSpanSec: turboSpanSec,
      turboMinutes: turboMinutes,
      turboPrevProfile: turboPrevProfile,
      customModes: customModes,
      autoModes: autoModes,
      tempAlertC: tempAlertC,
      cmdRecent: cmdRecent,
      cmdUsage: cmdUsage
    }, null, 2)
    if (prefsWriter.running) _pendingPrefsPayload = payload
    else _writePrefsNow(payload)
  }

  function recordCommandUse(cmdKey) {
    var k = String(cmdKey || "").slice(0, 64)
    if (!k) return
    var nextUsage = Object.assign({}, cmdUsage)
    nextUsage[k] = (Number(nextUsage[k]) || 0) + 1
    cmdUsage = nextUsage
    var rec = [k].concat((cmdRecent || []).filter(function(x) { return x !== k })).slice(0, 12)
    cmdRecent = rec
    savePrefs()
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

  function toggleQuickWidgetsInBar() {
    showQuickWidgetsInBar = !showQuickWidgetsInBar
    savePrefs()
    triggerFlash("󰖩", showQuickWidgetsInBar ? barStrings.t("bar.quickWidgetsOn") : barStrings.t("bar.quickWidgetsOff"), false, 1600)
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
  property int pomoPhaseTotalSec: 25 * 60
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
      var started = Number(d.startedAt) || 0
      var span = (started > 0 && ends > started) ? Math.round(ends - started) : (d.phase === "break" ? 5 * 60 : pomoPresetSec)
      pomoPhaseTotalSec = Math.max(60, span)
      if (d.phase === "focus") _pomoSpanSec = pomoPhaseTotalSec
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
    pomoPhaseTotalSec = pomoSeconds
    pomoEndsAt = now + pomoSeconds
    if (pomoPhase === "focus") _pomoSpanSec = pomoSeconds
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
      if (left <= 0) barRoot._countFocusRound()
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
        Quickshell.execDetached(["bash", "-c", "hyprctl hyprsunset identity >/dev/null 2>&1; omarchy-shell -q nightlight refresh"])
      } else {
        Quickshell.execDetached(["bash", "-c", "pgrep -x hyprsunset >/dev/null || (setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & for _ in 1 2 3 4 5 6; do hyprctl hyprsunset temperature \"$1\" >/dev/null 2>&1 && exit 0; sleep 0.1; done); hyprctl hyprsunset temperature \"$1\" >/dev/null 2>&1; omarchy-shell -q nightlight refresh", "_", String(kelvin)])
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
    Quickshell.execDetached(["bash", "-c", "c=$(hyprpicker -a 2>/dev/null); [ -n \"$c\" ] && omarchy-notification-send --app-name 'Núcleo Bar' -g '󰈊' \"$c\""])
  }
  function openActivityMonitor() {
    collapseAll()
    Quickshell.execDetached(["xdg-terminal-exec", "-e", "btop"])
  }
  function openNetworkPanel(screenName) {
    if (hasWidget("omarchy.network")) {
      summonBarWidget("omarchy.network", screenName)
      return
    }
    collapseAll()
    Quickshell.execDetached(["omarchy-launch-wifi"])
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

  // ---------- Game Turbo (native): performance for turboMinutes (0 = until switched off), then restore ----------
  readonly property var turboDurations: [15, 30, 60, 0]
  property int turboMinutes: 60
  property double turboUntil: 0          // epoch seconds; 0 while active = no time limit
  property int turboSpanSec: 0
  property int turboSecondsLeft: 0
  property string turboPrevProfile: ""
  readonly property real turboFrac: !turboActive ? 0
    : (turboUntil > 0 && turboSpanSec > 0 ? Math.max(0, Math.min(1, turboSecondsLeft / turboSpanSec)) : 1)

  function _validProfile(p) {
    return p === "performance" || p === "balanced" || p === "power-saver"
  }
  function turboDurationLabel(m) {
    return m > 0 ? barStrings.t("turbo.minutes").arg(Commons.I18n.formatNumber(m, 0)) : barStrings.t("turbo.untilOff")
  }
  function _tickTurbo() {
    turboSecondsLeft = turboActive && turboUntil > 0 ? Math.max(0, Math.round(turboUntil - Date.now() / 1000)) : 0
  }

  function setTurboMode(on) {
    if (on) {
      if (!turboActive && powerProfile !== "performance") turboPrevProfile = powerProfile
      turboSpanSec = turboMinutes * 60
      turboUntil = turboMinutes > 0 ? Math.round(Date.now() / 1000) + turboSpanSec : 0
      turboActive = true
      setPowerProfile("performance")
    } else {
      var prev = turboPrevProfile
      turboActive = false
      turboUntil = 0
      turboSpanSec = 0
      turboPrevProfile = ""
      if (_validProfile(prev) && powerProfile === "performance") setPowerProfile(prev)
    }
    _tickTurbo()
    turboExpiry.arm()
    savePrefs()
  }

  function setTurboMinutes(mins) {
    var m = Math.max(0, Math.min(240, Math.round(Number(mins) || 0)))
    turboMinutes = m
    if (turboActive) {
      turboSpanSec = m * 60
      turboUntil = m > 0 ? Math.round(Date.now() / 1000) + turboSpanSec : 0
      _tickTurbo()
      turboExpiry.arm()
    }
    savePrefs()
  }
  function cycleTurboMinutes() {
    var i = turboDurations.indexOf(turboMinutes)
    setTurboMinutes(turboDurations[(i + 1) % turboDurations.length])
    triggerFlash("󰊗", barStrings.t("turbo.duration").arg(turboDurationLabel(turboMinutes)), false, 1400)
  }

  function _restoreTurbo(parsed) {
    if (typeof parsed.turboMinutes === "number" && turboDurations.indexOf(parsed.turboMinutes) >= 0)
      turboMinutes = parsed.turboMinutes
    var u = Number(parsed.turboUntil) || 0
    var on = typeof parsed.turboOn === "boolean" ? parsed.turboOn : u > 0
    turboPrevProfile = _validProfile(parsed.turboPrevProfile) ? String(parsed.turboPrevProfile) : ""
    turboSpanSec = Math.max(0, Number(parsed.turboSpanSec) || turboMinutes * 60)
    if (!on) return
    turboActive = true
    if (u === 0 || u > Date.now() / 1000) {
      turboUntil = u
      _tickTurbo()
      turboExpiry.arm()
    } else {
      setTurboMode(false)     // expired while the bar was down: restore now
    }
  }

  Timer {
    id: turboExpiry
    repeat: false
    function arm() {
      stop()
      if (!barRoot.turboActive || barRoot.turboUntil <= 0) return
      interval = Math.max(1000, Math.min(2147483647, barRoot.turboUntil * 1000 - Date.now()))
      start()
    }
    onTriggered: {
      if (!barRoot.turboActive) return
      if (Date.now() / 1000 < barRoot.turboUntil - 1) { arm(); return }
      if (barRoot.activeMode === "gaming") barRoot.applyMode("", true)
      else barRoot.setTurboMode(false)
      barRoot.triggerFlash("󰊗", barStrings.t("flash.gameOff"), false, 1600)
    }
  }
  Timer {
    interval: 1000
    repeat: true
    running: barRoot.turboActive && barRoot.turboUntil > 0 && !barRoot.userHidden
    onTriggered: barRoot._tickTurbo()
  }

  function toggleTurboMode() {
    setTurboMode(!turboActive)
    triggerFlash("󰊗", turboActive ? barStrings.t("flash.gameOn") : barStrings.t("flash.gameOff"), false, 1600)
  }

  // ---------- Modes: built-in + custom, theme-tinted ----------
  readonly property var builtinModes: ["deep", "gaming", "call", "chill"]
  readonly property var miniFaces: ["reloj", "sistema", "claude", "claudito", "musica", "pomodoro", "mundo", "raton", "nucleo"]
  property var customModes: []          // [{ id, name, glyph, profile, dnd, awake, warmth, face }]
  property var _modeOwned: ({ dnd: false, awake: false, pomo: false, hasNight: false, nightK: 6500, hasProfile: false, profile: "", hasFace: false, face: "" })

  function cycleQuickMode() {
    var order = ["", "deep", "gaming", "chill"]
    var idx = order.indexOf(activeMode)
    applyMode(order[(idx + 1) % order.length])
  }

  function isCustomMode(id) { return String(id || "").indexOf("custom:") === 0 }
  function customModeById(id) {
    for (var i = 0; i < customModes.length; i++) if (customModes[i].id === id) return customModes[i]
    return null
  }
  function modeExists(id) { return builtinModes.indexOf(id) >= 0 || !!customModeById(id) }
  // Each mode borrows one of the theme's semantic colors, so the bar follows any Omarchy theme.
  function modeColor(id) {
    if (id === "gaming") return Commons.Color.urgent
    if (id === "chill") return Commons.Color.warning
    if (id === "call") return Commons.Color.foreground
    return Commons.Color.accent
  }
  function modeGlyph(id) {
    if (id === "deep") return "󰔟"
    if (id === "gaming") return "󰊗"
    if (id === "call") return "󰍬"
    if (id === "chill") return "󰔎"
    var c = customModeById(id)
    return c && c.glyph ? c.glyph : "◈"
  }
  function modeName(id) {
    if (!id) return barStrings.t("mode.standard")
    if (builtinModes.indexOf(id) >= 0) return barStrings.t("mode." + id)
    var c = customModeById(id)
    return c ? c.name : barStrings.t("mode.standard")
  }

  function _sanitizeCustomMode(d) {
    if (!d || typeof d !== "object") return null
    var name = String(d.name || "").replace(/[\r\n\t]/g, " ").trim().slice(0, 24)
    if (!name) return null
    var glyphs = ["◈", "󰕾", "󰎆", "󰈹", "󰠮", "󰄛", "󰖔", "󰋑"]
    return {
      id: isCustomMode(d.id) ? String(d.id).slice(0, 40) : ("custom:" + Date.now().toString(36)),
      name: name,
      glyph: glyphs.indexOf(d.glyph) >= 0 ? d.glyph : "◈",
      profile: _validProfile(d.profile) ? d.profile : "",
      dnd: d.dnd === true,
      awake: d.awake === true,
      warmth: typeof d.warmth === "number" && d.warmth >= 0 ? Math.max(0, Math.min(100, Math.round(d.warmth))) : -1,
      face: miniFaces.indexOf(d.face) >= 0 ? d.face : ""
    }
  }
  function saveCustomMode(def) {
    var c = _sanitizeCustomMode(def)
    if (!c) return ""
    var next = []
    var replaced = false
    for (var i = 0; i < customModes.length; i++) {
      if (customModes[i].id === c.id) { next.push(c); replaced = true }
      else next.push(customModes[i])
    }
    if (!replaced) {
      if (next.length >= 8) return ""
      next.push(c)
    }
    customModes = next
    savePrefs()
    triggerFlash(c.glyph, barStrings.t("mode.saved").arg(c.name), false, 1400)
    return c.id
  }
  function deleteCustomMode(id) {
    if (activeMode === id) applyMode("", true)
    customModes = customModes.filter(function(c) { return c.id !== id })
    savePrefs()
  }

  function _ownDnd() {
    if (dndActive) return
    dndActive = true
    Quickshell.execDetached(["omarchy-toggle-notification-silencing"])
    _modeOwned.dnd = true
  }
  function _ownAwake() {
    if (stayAwakeActive) return
    stayAwakeActive = true
    Quickshell.execDetached(["omarchy-toggle-idle"])
    _modeOwned.awake = true
  }
  // Undo only what the leaving mode switched on itself (reversible snapshot).
  function _leaveMode(m) {
    if (!m) return
    var c = isCustomMode(m) ? customModeById(m) : null
    if ((m === "gaming" || (c && c.profile === "performance")) && turboActive) setTurboMode(false)
    if (_modeOwned.dnd && dndActive) {
      dndActive = false
      Quickshell.execDetached(["omarchy-toggle-notification-silencing"])
    }
    if (_modeOwned.awake && stayAwakeActive) {
      stayAwakeActive = false
      Quickshell.execDetached(["omarchy-toggle-idle"])
    }
    if (_modeOwned.pomo && pomoRunning) resetPomo()
    if (_modeOwned.hasNight) {
      var prevPct = Math.max(0, Math.min(100, Math.round((6500 - _modeOwned.nightK) / 37)))
      setNightWarmthPct(prevPct)
    }
    if (_modeOwned.hasProfile && _validProfile(_modeOwned.profile) && powerProfile !== _modeOwned.profile) {
      setPowerProfile(_modeOwned.profile)
    }
    if (_modeOwned.hasFace && _modeOwned.face) {
      setMiniFace(_modeOwned.face, true)
    }
    _modeOwned = ({ dnd: false, awake: false, pomo: false, hasNight: false, nightK: 6500, hasProfile: false, profile: "", hasFace: false, face: "" })
  }

  function applyMode(modeId, silent) {
    var m = String(modeId || "")
    if (m !== "" && !modeExists(m)) return
    var prev = activeMode
    if (m === "" || prev === m) {
      _leaveMode(prev)
      activeMode = ""
      if (!silent) triggerFlash("◈", barStrings.t("mode.standard"), false, 1500)
      controlSyncDelay.restart()
      return
    }
    _leaveMode(prev)
    activeMode = m
    var snapNight = nightTempK
    var snapProfile = powerProfile
    var snapFace = miniFaceName
    if (m === "deep") {
      if (!pomoRunning) {
        _startPomoDuration(25 * 60, "focus", 1)
        _modeOwned.pomo = true
      }
      _ownDnd()
      if (turboActive) setTurboMode(false)
      if (snapProfile !== "balanced") { _modeOwned.hasProfile = true; _modeOwned.profile = snapProfile }
      setPowerProfile("balanced")
      if (snapFace && snapFace !== "pomodoro") { _modeOwned.hasFace = true; _modeOwned.face = snapFace }
      setMiniFace("pomodoro", true)
      if (!silent) triggerFlash("󰔟", barStrings.t("mode.deepActive"), false, 2000)
    } else if (m === "gaming") {
      if (pomoRunning) resetPomo()
      setTurboMode(true)
      _ownAwake()
      if (nightLightActive || nightTempK < 6350) {
        _modeOwned.hasNight = true
        _modeOwned.nightK = snapNight
        setNightWarmthPct(0)
      }
      if (snapFace && snapFace !== "nucleo") { _modeOwned.hasFace = true; _modeOwned.face = snapFace }
      setMiniFace("nucleo", true)
      if (!silent) triggerFlash("󰊗", barStrings.t("mode.gamingActive"), false, 2000)
    } else if (m === "call") {
      if (micMuted && !_autoApplying) toggleMicMute()   // never unmute on an automatic switch
      _ownDnd()
      if (!silent) triggerFlash("󰍬", barStrings.t("mode.callActive"), false, 2000)
    } else if (m === "chill") {
      if (turboActive) setTurboMode(false)
      if (snapProfile !== "balanced") { _modeOwned.hasProfile = true; _modeOwned.profile = snapProfile }
      setPowerProfile("balanced")
      _modeOwned.hasNight = true
      _modeOwned.nightK = snapNight
      setNightWarmthPct(78) // ~3600K warm night
      setKbThemeSync(true)
      if (!silent) triggerFlash("󰔎", barStrings.t("mode.chillActive"), false, 2000)
    } else {
      var c = customModeById(m)
      if (c.profile === "performance") setTurboMode(true)
      else if (c.profile !== "") {
        if (turboActive) setTurboMode(false)
        if (snapProfile !== c.profile) { _modeOwned.hasProfile = true; _modeOwned.profile = snapProfile }
        setPowerProfile(c.profile)
      }
      if (c.dnd) _ownDnd()
      if (c.awake) _ownAwake()
      if (c.warmth >= 0) {
        _modeOwned.hasNight = true
        _modeOwned.nightK = snapNight
        setNightWarmthPct(c.warmth)
      }
      if (c.face) {
        if (snapFace && snapFace !== c.face) { _modeOwned.hasFace = true; _modeOwned.face = snapFace }
        setMiniFace(c.face, true)
      }
      if (!silent) triggerFlash(c.glyph, barStrings.t("mode.customActive").arg(c.name), false, 2000)
    }
    controlSyncDelay.restart()
  }

  // ---------- Automatic modes (event-driven: Hyprland windows, PipeWire streams, a clock edge) ----------
  property var autoModes: ({ gaming: true, call: true, chill: false })
  readonly property int chillHour: 22
  property string autoModeSource: ""     // the mode an automatic rule switched on
  property string _autoSuppressed: ""    // a rule the user overrode; quiet until its trigger ends
  property bool chillHours: false
  property bool _autoApplying: false

  readonly property bool gameWindowOpen: {
    var tl = Hyprland.toplevels ? Hyprland.toplevels.values : []
    for (var i = 0; i < tl.length; i++) {
      var t = tl[i]
      if (!t) continue
      var app = t.wayland && t.wayland.appId ? String(t.wayland.appId)
        : (t.lastIpcObject && t.lastIpcObject.class ? String(t.lastIpcObject.class) : "")
      if (/^(steam_app_\d+|gamescope|minecraft.*|bedrock-on-linux|lutris|heroic|retroarch|prismlauncher)$/i.test(app)
          || /minecraft\.windows\.exe$/i.test(app)) return true
    }
    return false
  }
  readonly property bool callMicActive: {
    var nodes = Pipewire.nodes ? Pipewire.nodes.values : []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (!n || !n.isStream || n.isSink !== false) continue
      var p = n.ready && n.properties ? n.properties : ({})
      var app = String(p["application.name"] || p["application.process.binary"] || n.name || "")
      if (/superwhisper/i.test(app)) continue
      if (/discord|vesktop|webcord|armcord|zoom|teams|slack|signal|telegram|skype|element|jitsi|chrom|firefox|brave|zen/i.test(app)) return true
    }
    return false
  }

  function setAutoMode(key, on) {
    if (!(key in autoModes)) return
    var next = Object.assign({}, autoModes)
    next[key] = !!on
    autoModes = next
    savePrefs()
    autoModeDebounce.restart()
  }

  function _evalAutoModes() {
    var want = ""
    if (autoModes.gaming && gameWindowOpen) want = "gaming"
    else if (autoModes.call && callMicActive) want = "call"
    else if (autoModes.chill && chillHours) want = "chill"
    if (_autoSuppressed !== "" && _autoSuppressed !== want) _autoSuppressed = ""
    if (autoModeSource !== "" && activeMode !== autoModeSource) {
      _autoSuppressed = autoModeSource       // the user changed mode by hand: respect it
      autoModeSource = ""
    }
    if (want === autoModeSource || want === _autoSuppressed) return
    if (want === "") {
      var src = autoModeSource
      autoModeSource = ""
      if (src !== "" && activeMode === src) applyMode("", true)
      return
    }
    if (activeMode === "" || activeMode === autoModeSource) {
      autoModeSource = want
      _autoApplying = true
      applyMode(want)
      _autoApplying = false
    }
  }
  Timer { id: autoModeDebounce; interval: 1500; onTriggered: barRoot._evalAutoModes() }
  onGameWindowOpenChanged: autoModeDebounce.restart()
  onCallMicActiveChanged: autoModeDebounce.restart()
  onChillHoursChanged: autoModeDebounce.restart()

  function _updateChillHours() {
    var d = new Date()
    var h = d.getHours()
    chillHours = h >= chillHour || h < 6
    var next = new Date(d)
    next.setSeconds(0, 0)
    next.setMinutes(0)
    if (h < 6) next.setHours(6)
    else if (h < chillHour) next.setHours(chillHour)
    else { next.setDate(next.getDate() + 1); next.setHours(6) }
    chillClock.interval = Math.max(60000, Math.min(2147483647, next.getTime() - d.getTime() + 1000))
    chillClock.restart()
  }
  Timer { id: chillClock; repeat: false; onTriggered: barRoot._updateChillHours() }

  // ---------- Today in FLOW: focus rounds + time spent per mode ----------
  readonly property string statsPath: stateDir + "/today.json"
  property string statsDay: ""
  property int statsPomos: 0
  property int statsFocusSec: 0
  property var statsModeSec: ({})
  property double _modeSince: Date.now() / 1000
  property string _modeTracked: ""
  property double statsClock: Date.now() / 1000
  property double _countedPomoEnd: 0
  property int _pomoSpanSec: 25 * 60

  function _dayKey() {
    var d = new Date()
    var m = d.getMonth() + 1
    var dd = d.getDate()
    return d.getFullYear() + "-" + (m < 10 ? "0" : "") + m + "-" + (dd < 10 ? "0" : "") + dd
  }
  function _rollStats() {
    var k = _dayKey()
    if (statsDay === k) return
    statsDay = k
    statsPomos = 0
    statsFocusSec = 0
    statsModeSec = ({})
    _modeSince = Date.now() / 1000
  }
  function _accumMode() {
    _rollStats()
    var now = Date.now() / 1000
    var seg = Math.max(0, Math.min(now - _modeSince, 6 * 3600))
    var key = _modeTracked || "std"
    var next = Object.assign({}, statsModeSec)
    next[key] = Math.round((Number(next[key]) || 0) + seg)
    statsModeSec = next
    _modeSince = now
  }
  function modeSecondsToday(key) {
    var base = Number(statsModeSec[key]) || 0
    if ((_modeTracked || "std") === key) base += Math.max(0, statsClock - _modeSince)
    return base
  }
  readonly property var todayModeBreakdown: {
    var _c = statsClock
    var keys = ["std"].concat(builtinModes)
    for (var i = 0; i < customModes.length; i++) keys.push(customModes[i].id)
    var rows = []
    var total = 0
    for (var j = 0; j < keys.length; j++) {
      var sec = modeSecondsToday(keys[j])
      if (sec < 60) continue
      rows.push({ id: keys[j], sec: sec })
      total += sec
    }
    for (var r = 0; r < rows.length; r++) rows[r].frac = total > 0 ? rows[r].sec / total : 0
    return rows
  }
  function _countFocusRound() {
    if (pomoPhase !== "focus" || pomoEndsAt <= 0 || _countedPomoEnd === pomoEndsAt) return
    _countedPomoEnd = pomoEndsAt
    _rollStats()
    statsPomos += 1
    statsFocusSec += _pomoSpanSec
    _saveStats()
  }
  onActiveModeChanged: {
    _accumMode()
    _modeTracked = activeMode
    _saveStats()
    autoModeDebounce.restart()
  }

  FileView {
    id: statsFile
    path: barRoot.statsPath
    printErrors: false
    onLoaded: {
      try {
        var d = JSON.parse(text() || "{}")
        if (d && d.day === barRoot._dayKey()) {
          barRoot.statsDay = d.day
          barRoot.statsPomos = Math.max(0, Math.round(Number(d.pomos) || 0))
          barRoot.statsFocusSec = Math.max(0, Math.round(Number(d.focusSec) || 0))
          var ms = ({})
          if (d.modeSec && typeof d.modeSec === "object")
            for (var k in d.modeSec) if (typeof d.modeSec[k] === "number") ms[String(k).slice(0, 40)] = Math.max(0, d.modeSec[k])
          barRoot.statsModeSec = ms
        }
      } catch (e) {}
      barRoot._rollStats()
    }
    onLoadFailed: barRoot._rollStats()
  }
  property string _pendingStatsPayload: ""
  Process {
    id: statsWriter
    onExited: {
      if (barRoot._pendingStatsPayload !== "") {
        var p = barRoot._pendingStatsPayload
        barRoot._pendingStatsPayload = ""
        barRoot._writeStatsNow(p)
      }
    }
  }
  function _writeStatsNow(payload) {
    statsWriter.command = [
      "python3", "-B", "-c",
      "import os, sys, tempfile; p = sys.argv[1]; os.makedirs(os.path.dirname(p), exist_ok=True); "
      + "fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p)); os.write(fd, sys.argv[2].encode()); os.close(fd); os.replace(tmp, p)",
      statsPath, payload
    ]
    statsWriter.running = true
  }
  function _saveStats() {
    if (!statsDay) return
    var payload = JSON.stringify({ day: statsDay, pomos: statsPomos, focusSec: statsFocusSec, modeSec: statsModeSec })
    if (statsWriter.running) _pendingStatsPayload = payload
    else _writeStatsNow(payload)
  }
  Timer {
    interval: 300000
    repeat: true
    running: !barRoot.userHidden
    onTriggered: { barRoot._accumMode(); barRoot._saveStats() }
  }
  Timer {
    interval: 15000
    repeat: true
    triggeredOnStart: true
    running: barRoot.expandedScreen !== "" && barRoot.activeTab === "flow"
    onTriggered: { barRoot._rollStats(); barRoot.statsClock = Date.now() / 1000 }
  }

  // ---------- Sustained temperature alert ----------
  readonly property var tempAlertSteps: [80, 85, 90, 0]
  property int tempAlertC: 85            // GPU threshold; CPU uses +10 °C; 0 = off
  property double _hotSince: 0
  property double _tempSnoozeUntil: 0
  property int _slowGpuTick: 0

  function setTempAlert(c) {
    tempAlertC = tempAlertSteps.indexOf(c) >= 0 ? c : 85
    _hotSince = 0
    savePrefs()
  }
  function _checkTemps() {
    if (tempAlertC <= 0) { _hotSince = 0; return }
    var gpuHot = gpuPct >= 0 && gpuTempC >= tempAlertC
    var cpuHot = cpuTempC >= tempAlertC + 10
    var now = Date.now() / 1000
    if (!gpuHot && !cpuHot) { _hotSince = 0; return }
    if (_hotSince === 0) { _hotSince = now; return }
    if (now - _hotSince < 180 || now < _tempSnoozeUntil) return
    _tempSnoozeUntil = now + 3600
    var which = gpuHot ? "GPU" : "CPU"
    var temp = gpuHot ? gpuTempC : cpuTempC
    var head = barStrings.t("temp.alert").arg(which).arg(Commons.I18n.formatNumber(temp, 0))
    triggerFlash("󰔐", head, true, 3500)
    var args = ["omarchy-notification-send", "--app-name", "Núcleo Bar", "-g", "󰔐", "-u", "critical", head, barStrings.t("temp.alertBody")]
    if (powerProfile === "performance") args = args.concat(["--action", barStrings.t("temp.toBalanced"), "powerprofilesctl", "set", "balanced"])
    Quickshell.execDetached(args)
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

  // ---------- Recent Omarchy Notifications Feed + Dynamic Island Live Banner ----------
  property var recentNotifications: []
  property bool _notifsInitialized: false
  property double _lastSeenNotifTs: 0
  property bool liveNotifActive: false
  property string liveNotifApp: ""
  property string liveNotifTitle: ""
  property string liveNotifBody: ""

  Timer {
    id: liveNotifTimer
    interval: 3800
    onTriggered: barRoot.liveNotifActive = false
  }
  function dismissLiveNotif() {
    liveNotifTimer.stop()
    liveNotifActive = false
  }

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
      if (out.length > 0 && out[0].ts > 0) {
        if (_notifsInitialized && out[0].ts > _lastSeenNotifTs && !dndActive && expandedScreen === "" && out[0].app !== "Núcleo Bar") {
          liveNotifApp = out[0].app
          liveNotifTitle = out[0].summary || out[0].app
          liveNotifBody = out[0].body
          liveNotifActive = true
          liveNotifTimer.restart()
        }
        if (out[0].ts > _lastSeenNotifTs) _lastSeenNotifTs = out[0].ts
      }
      _notifsInitialized = true
    } catch (e) {
      recentNotifications = []
      _notifsInitialized = true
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
    dismissLiveNotif()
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
    Quickshell.execDetached(["bash", "-c", "[ -f \"$2\" ] && [ -x \"$1\" ] && \"$1\" poner \"$2\" --fit cover >/dev/null 2>&1 || true", "_", miniTool, path])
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
    _slowGpuTick = (_slowGpuTick + 1) % 12      // ~30 s while collapsed, for the temperature alert
    var wantGpu = expandedScreen !== "" || gpuPct >= 85 || (tempAlertC > 0 && _slowGpuTick === 0)
    if (_gpuAvailable && wantGpu && !gpuProbe.running) gpuProbe.running = true
    _pushSparkSamples()
    _checkTemps()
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

  // ---------- Adaptive Hardware Presence Detection ----------
  readonly property bool hasMouseHw: hasWidget("corico.mouse") || _mousePct >= 0 || mouseConnected
  readonly property bool hasKbHw: hasWidget("corico.keyboard") || _kbMode !== "" || _kbColor !== ""
  readonly property bool hasMiniHw: hasWidget("corico.minipantalla") || _miniResPath !== ""
  readonly property bool hasMonitorHw: hasWidget("corico.monitor") || monitorScenes.length > 0 || (Quickshell.screens || []).length > 1
  readonly property bool hasAnyCustomHw: hasMouseHw || hasKbHw || hasMiniHw || hasMonitorHw

  // ---------- Per-screen expansion + active tab state ----------
  property string expandedScreen: ""
  property string activeTab: "deck"   // "deck" | "flow" | "eco" | "cmd"
  property bool settingsOpen: false

  function _normalizeTab(t) {
    if (t === "plugins" || t === "hw" || t === "eco") return "eco"
    if (t === "flow" || t === "cmd" || t === "deck") return t
    return "deck"
  }

  function toggleExpand(screenName, tabName) {
    if (expandedScreen === screenName && !tabName) {
      expandedScreen = ""
      settingsOpen = false
    } else {
      closeActivePopout()
      hideTooltip(null)
      dismissLiveNotif()
      settingsOpen = false
      if (tabName) activeTab = _normalizeTab(tabName)
      expandedScreen = screenName
      refreshVolume()
      refreshControlStates()
      sampleSystem()
      if (!powerProbe.running) powerProbe.running = true
      notifHistoryFile.reload()
      clipboardHistoryFile.reload()
      pomoFile.reload()
      clauditoViewFile.reload()
      clauditoStatusFile.reload()
      mouseBattWatch.reload()
      mouseRulesWatch.reload()
      if (activeTab === "eco") refreshMouseState()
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
    if (expandedScreen !== "" && activeTab === "eco") refreshMouseState()
  }
  function collapseAll() { expandedScreen = ""; settingsOpen = false }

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
  readonly property var quickIslandOrder: [
    "omarchy.weather",
    "omarchy.bluetooth",
    "omarchy.network",
    "omarchy.audio"
  ]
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
  property var compactQuickWidgets: []
  property var compactUserPlugins: []
  property var expandedInfoWidgets: []
  property var expandedControlWidgets: []
  property var expandedSystemWidgets: []
  property var allUserPlugins: []

  property string _sigLayout: ""
  property string _sigCompactStatus: ""
  property string _sigCompactQuick: ""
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
    var cQuickMap = ({})
    var eInfo = []
    var eCtrl = []
    var eSys = []
    for (var j = 0; j < all.length; j++) {
      var id = all[j].id
      if (compactStatusIds[id]) cStatus.push(all[j])
      else if (id.indexOf("omarchy.") === 0 && !nativeBuiltins[id]) {
        eSys.push(all[j])
        if (quickIslandOrder.indexOf(id) >= 0) cQuickMap[id] = all[j]
        if (infoWidgetIds[id]) eInfo.push(all[j])
        else eCtrl.push(all[j])
      }
    }
    var cQuick = []
    for (var qi = 0; qi < quickIslandOrder.length; qi++) {
      var qid = quickIslandOrder[qi]
      if (cQuickMap[qid]) cQuick.push(cQuickMap[qid])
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
    var sCQ = JSON.stringify(cQuick)
    if (sCQ !== _sigCompactQuick) { _sigCompactQuick = sCQ; compactQuickWidgets = cQuick }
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
  // widgetInstances[screen][id] is a list: the same widget can live in the
  // capsule and in the Deck shelf of one monitor at once. Keeping only the
  // last one meant a click could open the copy hidden inside a closed Deck.
  function registerWidgetInstance(screenName, widgetId, item) {
    if (!screenName || !widgetId || !item) return
    var next = Object.assign({}, widgetInstances)
    var per = Object.assign({}, next[screenName] || ({}))
    var list = (per[widgetId] || []).filter(function(x) { return x && x !== item })
    list.push(item)
    per[widgetId] = list
    next[screenName] = per
    widgetInstances = next
  }
  function unregisterWidgetInstance(screenName, widgetId, item) {
    if (activePopout === item) activePopout = null
    var per0 = widgetInstances[screenName]
    if (!per0 || !per0[widgetId] || per0[widgetId].indexOf(item) < 0) return
    var next = Object.assign({}, widgetInstances)
    var per = Object.assign({}, next[screenName])
    var list = per[widgetId].filter(function(x) { return x && x !== item })
    if (list.length > 0) per[widgetId] = list
    else delete per[widgetId]
    next[screenName] = per
    widgetInstances = next
  }
  // Best live copy of a widget in a list: one actually on screen first.
  function _pickInstance(list) {
    if (!list) return null
    if (!Array.isArray(list)) return list
    var fallback = null
    for (var i = list.length - 1; i >= 0; i--) {
      var it = list[i]
      if (!it) continue
      if (it.visible === true) return it
      if (!fallback) fallback = it
    }
    return fallback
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
    for (var s in widgetInstances) {
      var l = widgetInstances[s] ? widgetInstances[s][key] : null
      if (l) for (var i = 0; i < l.length; i++) if (l[i]) out.push(l[i])
    }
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
      if (moduleWidgets(order[i]).indexOf(owner) >= 0) { currentIdx = i; break }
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
    var own = screenName && widgetInstances[screenName] ? _pickInstance(widgetInstances[screenName][key]) : null
    if (own) return own
    if (screenName && onDemandWidgets[screenName] && onDemandWidgets[screenName][key]) return onDemandWidgets[screenName][key]
    if (allowFallback === false) return null
    for (var s in widgetInstances) {
      var other = widgetInstances[s] ? _pickInstance(widgetInstances[s][key]) : null
      if (other) return other
    }
    for (var s2 in onDemandWidgets) if (onDemandWidgets[s2] && onDemandWidgets[s2][key]) return onDemandWidgets[s2][key]
    return null
  }

  function ensureWidgetOnScreen(screenName, id) {
    var key = String(id || "")
    var scr = screenName || focusedScreenName()
    // Strictly look up on the requested screen first so secondary-monitor clicks open on THAT monitor!
    var existing = _findWidgetForScreen(scr, key, false)
    if (existing) return existing
    var comp = componentFor(key)
    var anchor = screenAnchors[scr]
    if (!anchor) {
      var ak = Object.keys(screenAnchors)
      anchor = ak.length > 0 ? screenAnchors[ak[0]] : null
    }
    if (!comp || !anchor) return null
    var api = apiFor(key)
    var obj = null
    try {
      obj = comp.createObject(anchor, { visible: false, width: 1, height: 1 })
    } catch (e) {
      console.warn("nucleo-bar: could not build " + key + " on " + scr + ": " + e)
      obj = null
    }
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

  // The registry facade hands components over as opaque variants: plain JS
  // sees an object whose createObject() throws ("Type error"), and an empty
  // slot still looks truthy. A typed Component property unwraps it, the same
  // way WidgetSlot's Loader does, and turns an empty slot into a real null.
  QtObject {
    id: compUnwrap
    property Component comp: null
  }
  function componentFor(id) {
    var key = String(id || "")
    var reg = barWidgetRegistry && barWidgetRegistry.widgets ? barWidgetRegistry.widgets : null
    var entry = reg ? reg[key] : null
    if (!entry) return null
    var c = null
    try {
      compUnwrap.comp = entry.component || null
      c = compUnwrap.comp
    } catch (e) {
      c = null
    }
    compUnwrap.comp = null
    return c && typeof c.createObject === "function" ? c : null
  }

  // A plugin's own IPC target for its panel, when it differs from its id.
  function _ipcTargetForPlugin(id) {
    var k = String(id || "")
    if (k === "corico.monitor") return "omarchy.monitor"
    if (k === "corico.claudito") return "corico.claudito.panel"
    if (k === "superwhisper.panel") return "superwhisper"
    return k
  }
  // Panel-kind plugins (Radio Atlas) are owned by the shell's panel loader.
  function _isShellPanelPlugin(id) {
    var meta = barWidgetRegistry && typeof barWidgetRegistry.metadataFor === "function"
      ? barWidgetRegistry.metadataFor(id) : null
    var kinds = meta && Array.isArray(meta.kinds) ? meta.kinds : null
    if (kinds) return kinds.indexOf("panel") >= 0 || kinds.indexOf("overlay") >= 0
    return String(id || "") === "akshar.radio-atlas"
  }

  // Opens a widget's panel on `screenName` (the focused monitor by default).
  // Clicks from the Deck, the CMD palette and the shell's own summon/toggle
  // all come through here, so it must never throw: every step falls back to
  // the next one, ending with the plugin's IPC target.
  function summonBarWidget(id, screenName, toggleIfOpen) {
    var key = String(id || "")
    if (!key) return false
    var scr = screenName || focusedScreenName()
    hideTooltip(null)
    var w = null
    try { w = ensureWidgetOnScreen(scr, key) } catch (e) { w = null }
    if (!w) {
      try { w = _findWidgetForScreen(scr, key, true) } catch (e2) { w = null }
    }
    if (w && (typeof w.open === "function" || typeof w.toggle === "function")) {
      collapseAll()
      // Let the Deck start closing before the panel grabs the keyboard.
      Qt.callLater(function() {
        try {
          if (toggleIfOpen === true && w.opened === true && typeof w.close === "function") w.close()
          else if (typeof w.open === "function") w.open()
          else w.toggle()
        } catch (e3) {
          console.warn("nucleo-bar: opening " + key + " failed: " + e3)
        }
      })
      return true
    }
    collapseAll()
    if (_isShellPanelPlugin(key)) {
      Quickshell.execDetached(["omarchy-shell", "-q", "shell", toggleIfOpen === true ? "toggle" : "summon", key])
      return true
    }
    // Plugins not placed in bar.layout have no compiled widget here; their
    // panel lives elsewhere (Peripherals hosts the mouse, keyboard, mini
    // screen and display panels) and answers on its IPC target.
    var target = _ipcTargetForPlugin(key)
    Quickshell.execDetached(["omarchy-shell", "-q", target, toggleIfOpen === true ? "toggle" : "open"])
    return true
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
      if (name) barRoot.toggleExpand(name, "eco")
    }
    function eco(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "eco")
    }
    function flow(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "flow")
    }
    function hw(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "eco")
    }
    function settings(): void {
      var name = barRoot.focusedScreenName()
      if (name) { barRoot.toggleExpand(name, "deck"); barRoot.settingsOpen = true }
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
    // `omarchy-shell corico.nucleo-bar open corico.mouse`: opens (or closes, if
    // open) any plugin's panel on the focused monitor, for keybindings.
    function open(id: string): string {
      return barRoot.summonBarWidget(id, barRoot.focusedScreenName(), true) ? "ok" : "unknown: " + id
    }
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
