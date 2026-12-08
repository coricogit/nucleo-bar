import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Núcleo Bar v4.0 — Monolith Dynamic Island for Omarchy.
// Standalone `kind: "bar"` plugin (completely independent of corico.nucleo).
// The centered capsule IS the entire bar; never reveals a traditional horizontal bar.
// Provides real live telemetry (CPU/GPU/RAM/Temp/Net), Focus Timer & Recording
// Satellite Pill state, PipeWire audio sink & volume control, Night Light warmth
// slider, Omarchy notifications history, persistent plugin pinning, smart
// multi-monitor mode, and the complete PluginBarApi surface.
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
  readonly property string stateRoot: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
  readonly property string stateDir: stateRoot + "/corico.nucleo-bar"
  readonly property string prefsPath: stateDir + "/prefs.json"
  readonly property string fontFamily: Style.font.family
  readonly property string position: {
    var p = barConfig && barConfig.position ? String(barConfig.position) : "top"
    return (p === "bottom") ? "bottom" : "top"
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

  // ---------- Persistent User Preferences (Pinned Plugins + Multi-Monitor + Cleared Notifs) ----------
  property var pinnedOverrides: ({})
  property bool secondaryMinimal: true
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
      notifsClearedAt: notifsClearedAt
    }, null, 2)
    if (prefsWriter.running) _pendingPrefsPayload = payload
    else _writePrefsNow(payload)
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

  // ---------- Focus Timer (Pomodoro -> Detached Satellite Pill!) ----------
  property bool pomoRunning: false
  property int pomoPresetSec: 25 * 60
  property int pomoSeconds: 25 * 60

  function togglePomo() {
    if (!pomoRunning && pomoSeconds <= 0) pomoSeconds = pomoPresetSec
    pomoRunning = !pomoRunning
    if (pomoRunning) {
      triggerFlash("󰔟", barStrings.t("flash.timerStart"), false, 1400)
    }
  }
  function setPomoMinutes(mins) {
    pomoPresetSec = Math.max(60, mins * 60)
    pomoSeconds = pomoPresetSec
    pomoRunning = false
  }
  function startPomoMinutes(mins) {
    pomoPresetSec = Math.max(60, mins * 60)
    pomoSeconds = pomoPresetSec
    pomoRunning = true
    collapseAll()
    triggerFlash("󰔟", barStrings.t("flash.timerStart"), false, 1400)
  }
  function resetPomo() {
    pomoRunning = false
    pomoSeconds = pomoPresetSec
  }

  Timer {
    interval: 1000
    running: barRoot.pomoRunning
    repeat: true
    onTriggered: {
      if (barRoot.pomoSeconds > 1) {
        barRoot.pomoSeconds -= 1
      } else {
        barRoot.pomoSeconds = 0
        barRoot.pomoRunning = false
        barRoot.triggerFlash("󰔟", barStrings.t("flash.timerDone"), false, 3500)
        Quickshell.execDetached(["notify-send", "-a", "Núcleo Bar", barStrings.t("flash.timerDone")])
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
  function openClipboard() { collapseAll(); Quickshell.execDetached(["omarchy-clipboard-open"]) }
  function lockSession() { collapseAll(); Quickshell.execDetached(["omarchy-system-lock"]) }
  function popActiveWindow() { collapseAll(); Quickshell.execDetached(["omarchy-hyprland-window-pop"]) }
  function runCapture(cmd) { collapseAll(); Quickshell.execDetached([cmd]) }
  function reloadHyprland() {
    collapseAll()
    Quickshell.execDetached(["hyprctl", "reload"])
    triggerFlash("󰑓", barStrings.t("flash.reloaded"), false, 1600)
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

  // ---------- Live Telemetry (CPU, GPU, RAM + GB, Temps, Net RX/TX) ----------
  property int cpuPct: 0
  property int ramPct: 0
  property string ramUsedText: "0G"
  property int cpuTempC: 0
  property int gpuPct: -1
  property int gpuTempC: 0
  property string netSpeedText: "0 KB/s"
  property real netActivityFrac: 0.04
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
    if (_gpuAvailable && (expandedScreen !== "" || gpuPct >= 85) && !gpuProbe.running) gpuProbe.running = true
  }

  Timer {
    interval: 2500
    running: !barRoot.userHidden
    repeat: true
    triggeredOnStart: true
    onTriggered: barRoot.sampleSystem()
  }

  // ---------- Instant PipeWire Audio Volume + Clean Sink Switcher ----------
  property int _wpctlVolumePct: 50
  property bool _wpctlVolumeMuted: false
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
    s = s.replace(/High Definition Audio Controller/gi, "")
         .replace(/Digital Stereo\s*\(([^)]+)\)/gi, "$1")
         .replace(/Digital Stereo/gi, "Digital")
         .replace(/Analog Stereo/gi, "")
         .replace(/Audio Controller/gi, "")
         .replace(/\s+/g, " ")
         .trim()
    if (s.length > 16) s = s.slice(0, 15) + "…"
    return s || barStrings.t("audio.default")
  }

  readonly property string sinkLabel: defaultSink
    ? _cleanSinkName(defaultSink.description || defaultSink.nickname || defaultSink.name)
    : barStrings.t("audio.default")

  PwObjectTracker { objects: barRoot.defaultSink ? [barRoot.defaultSink] : [] }

  function cycleAudioSink() {
    var nodes = Pipewire.nodes && Pipewire.nodes.values ? Pipewire.nodes.values : []
    var sinks = []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (n && n.isSink && !n.isStream && n.audio) sinks.push(n)
    }
    if (sinks.length < 2) {
      summonBarWidget("omarchy.audio")
      return
    }
    var curIdx = -1
    for (var j = 0; j < sinks.length; j++) {
      if (defaultSink && sinks[j].id === defaultSink.id) { curIdx = j; break }
    }
    var nextSink = sinks[(curIdx + 1) % sinks.length]
    if (nextSink) {
      Pipewire.preferredDefaultAudioSink = nextSink
      triggerFlash("󰓃", _cleanSinkName(nextSink.description || nextSink.nickname || nextSink.name), false, 1600)
    }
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

  function pluginLiveSubtitle(id, fallbackDesc) {
    var k = String(id || "").toLowerCase()
    if (k === "corico.nucleo") {
      return barStrings.t("cpu") + " " + Commons.I18n.formatNumber(cpuPct, 0) + "%"
        + (cpuTempC > 0 ? (" · " + Commons.I18n.formatNumber(cpuTempC, 0) + "°C") : "")
    }
    if (k === "corico.monitor") {
      var n = (Quickshell.screens || []).length
      return barStrings.t("monitor.count").arg(Commons.I18n.formatNumber(n, 0))
    }
    return fallbackDesc || id
  }

  // ---------- Per-screen expansion + active tab state ----------
  property string expandedScreen: ""
  property string activeTab: "deck"   // "deck" | "plugins" | "flow" | "cmd"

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
      notifHistoryFile.reload()
    }
  }
  function collapseAll() { expandedScreen = "" }

  // ---------- Dynamic Plugin & Widget Discovery ----------
  readonly property var nativeBuiltins: ({
    "omarchy.workspaces": true,
    "omarchy.clock": true,
    "omarchy.media": true,
    "omarchy.menu": true,
    "omarchy.spacer": true,
    "omarchy.active-window": true
  })
  readonly property var compactStatusIds: ({
    "omarchy.indicators": true,
    "omarchy.microphone": true,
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
    if (k.indexOf("perifericos") >= 0) return "󰍽"
    if (k.indexOf("superwhisper") >= 0) return "󰍬"
    if (k.indexOf("keyboard") >= 0) return "󰌌"
    if (k.indexOf("mouse") >= 0) return "󰍽"
    if (k.indexOf("minipantalla") >= 0) return "󰹑"
    if (k.indexOf("monitor") >= 0) return "󰍹"
    return "󰐱"
  }

  Component.onCompleted: {
    _ensurePrimaryScreen()
    Qt.callLater(syncWidgetLists)
    Qt.callLater(refreshControlStates)
  }
  onBarConfigChanged: Qt.callLater(syncWidgetLists)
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
      transparent: false
      activePopout: barRoot.activePopout
      clickTargets: barRoot.clickTargets
      layoutConfig: barRoot.barConfig && barRoot.barConfig.layout ? barRoot.barConfig.layout : ({})
      _showTooltip: function(target, text) { barRoot.showTooltip(target, text) }
      _hideTooltip: function(target) { barRoot.hideTooltip(target) }
      _registerClickTarget: function(target) { barRoot.registerClickTarget(target) }
      _unregisterClickTarget: function(target) { barRoot.unregisterClickTarget(target) }
      _requestPopout: function(owner) {
        if (barRoot.activePopout && barRoot.activePopout !== owner && typeof barRoot.activePopout.close === "function") {
          try { barRoot.activePopout.close() } catch (e) {}
        }
        barRoot.hideTooltip(null)
        barRoot.expandedScreen = ""
        barRoot.activePopout = owner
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

  function summonBarWidget(id, screenName) {
    var scr = screenName || focusedScreenName()
    var w = ensureWidgetOnScreen(scr, id)
    if (!w) return false
    hideTooltip(null)
    collapseAll()
    if (typeof w.open === "function") { w.open(); return true }
    if (typeof w.toggle === "function") { w.toggle(); return true }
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

  // ---------- IPC: `omarchy-shell corico.nucleo-bar toggle|expand|collapse|cmd|flow|plugins` ----------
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
    function cmd(): void {
      var name = barRoot.focusedScreenName()
      if (name) barRoot.toggleExpand(name, "cmd")
    }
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
