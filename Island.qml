import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Núcleo Bar v6.0 — ORBITA Dynamic Island for Omarchy.
// Organic full-pill Dynamic Island capsule with Hover Peek media controls,
// multi-slot magnetic mitosis Satellite Pill, live notification morphing,
// zero corner reticles, and a clean 2-column squircle Command Center.
PanelWindow {
  id: win

  required property var targetScreen
  required property var host
  required property var strings
  screen: targetScreen

  readonly property string screenName: targetScreen ? String(targetScreen.name) : ""
  readonly property var monitor: targetScreen ? Hyprland.monitorFor(targetScreen) : null
  readonly property bool isFullIsland: !host || host.isFullIslandScreen(screenName)

  // True only when a real fullscreen (bit 2, covering the full screen) is active
  readonly property bool underFullscreen: {
    if (!monitor || !targetScreen) return false
    var ws = monitor.activeWorkspace
    var mIpc = monitor.lastIpcObject
    if (!ws || !mIpc) return false
    var special = mIpc.specialWorkspace ? String(mIpc.specialWorkspace.name || "") : ""
    if (!special && !ws.hasFullscreen) return false
    var tops = Hyprland.toplevels && Hyprland.toplevels.values ? Hyprland.toplevels.values : []
    for (var i = 0; i < tops.length; i++) {
      var t = tops[i]
      if (!t || !t.workspace) continue
      if (special) {
        if (String(t.workspace.name || "") !== special) continue
      } else if (t.workspace.id !== ws.id) continue
      var ipc = t.lastIpcObject
      if (!ipc || (Number(ipc.fullscreen) & 2) === 0 || !ipc.at || !ipc.size) continue
      if (ipc.at[0] <= mIpc.x + 1 && ipc.at[1] <= mIpc.y + 1
          && ipc.at[0] + ipc.size[0] >= mIpc.x + targetScreen.width - 1
          && ipc.at[1] + ipc.size[1] >= mIpc.y + targetScreen.height - 1) return true
    }
    return false
  }
  readonly property bool expanded: !!host && host.expandedScreen === screenName && !underFullscreen && !host.barHidden
  readonly property string edge: host ? host.position : "top"

  // Hyprland IPC keyboard focus prime: Exclusive -> OnDemand so keyboard input works immediately
  property bool _focusPrimed: false
  property bool sinkPickerOpen: false
  Timer {
    id: focusPrimeTimer
    interval: 45
    onTriggered: win._focusPrimed = true
  }

  function focusDismiss() { dismissCatcher.forceActiveFocus() }

  onExpandedChanged: {
    if (expanded) {
      _focusPrimed = false
      sinkPickerOpen = false
      focusPrimeTimer.restart()
      if (host && host.activeTab === "cmd" && !host.settingsOpen) Qt.callLater(deckTabs.focusCommandInput)
      else Qt.callLater(focusDismiss)
    } else {
      focusPrimeTimer.stop()
      _focusPrimed = false
      sinkPickerOpen = false
      deckTabs.closeEditor()
      deckTabs.clearCommandInput()
    }
  }

  // Omarchy live theme tokens (strictly theme-derived, no hardcoded accent/warm overrides)
  readonly property color bg: Commons.Color.popups.background
  readonly property color fg: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color accentSolid: accent.hslSaturation > 0.15 ? accent : fg
  readonly property color dim: Qt.rgba(fg.r, fg.g, fg.b, 0.56)
  readonly property color track: Qt.rgba(fg.r, fg.g, fg.b, 0.14)
  readonly property color hot: Commons.Color.urgent.hslSaturation > 0.15 ? Commons.Color.urgent : "#e5484d"
  readonly property color warm: Commons.Color.warning.hslSaturation > 0.15 ? Commons.Color.warning : "#e5a93c"
  readonly property string fontFamily: (host && host.fontFamily) || Style.font.family

  // Organic ORBITA geometry radii
  readonly property int pillRadius: Math.round(compactH / 2)
  readonly property int deckRadius: Style.space(22)
  readonly property int cardRadius: Style.space(14)
  readonly property int controlRadius: Style.space(10)

  // Active mode semantic tint from theme
  readonly property bool modeOn: !!host && host.activeMode !== ""
  readonly property color modeTint: modeOn ? host.modeColor(host.activeMode) : accentSolid
  readonly property bool cpuHot: !!host && (host.cpuPct >= 85 || host.cpuTempC >= 90)
  readonly property bool gpuHot: !!host && host.gpuPct >= 0 && (host.gpuPct >= 90 || host.gpuTempC >= 80)

  // ---------- Omarchy per-monitor Workspaces ----------
  readonly property int wsSlots: 10
  readonly property int activeWsId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1

  function blockOf(id) { return Math.floor((id - 1) / wsSlots) }
  function slotOf(id) { return (id - 1) % wsSlots + 1 }

  readonly property int monitorBlock: {
    var b = host && host.monitorBlocks ? host.monitorBlocks[screenName] : undefined
    if (b !== undefined) return b
    return activeWsId > 0 ? blockOf(activeWsId) : 0
  }

  readonly property var workspaces: {
    var byId = ({})
    var tops = Hyprland.toplevels && Hyprland.toplevels.values ? Hyprland.toplevels.values : []
    for (var i = 0; i < tops.length; i++) {
      var ws = tops[i] ? tops[i].workspace : null
      if (!ws || ws.id <= 0) continue
      if (ws.monitor && monitor && ws.monitor.name !== monitor.name) continue
      byId[ws.id] = (byId[ws.id] || 0) + 1
    }
    if (activeWsId > 0 && byId[activeWsId] === undefined) byId[activeWsId] = 0
    var ids = Object.keys(byId).map(Number).sort(function(a, b) { return a - b })
    var out = []
    for (var j = 0; j < ids.length; j++) {
      var id = ids[j]
      var slotNum = slotOf(id)
      out.push({
        id: id,
        label: slotNum === wsSlots ? "0" : Commons.I18n.formatNumber(slotNum, 0),
        active: id === activeWsId,
        occupied: byId[id] > 0
      })
    }
    return out
  }

  function focusWorkspace(id) {
    if (id <= 0) return
    if (blockOf(id) === monitorBlock && screenName !== "") {
      var safeScreen = screenName.replace(/["\\]/g, "")
      Hyprland.dispatch("o.workspaces.focus(" + slotOf(id) + ", \"" + safeScreen + "\")")
    } else {
      Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
    }
  }
  function focusWorkspaceSlot(slotNum) {
    var s = Math.max(1, Math.min(wsSlots, slotNum))
    focusWorkspace(monitorBlock * wsSlots + s)
  }
  function focusEmptyWorkspace() {
    var occupied = ({})
    var tops = Hyprland.toplevels && Hyprland.toplevels.values ? Hyprland.toplevels.values : []
    for (var i = 0; i < tops.length; i++) {
      var ws = tops[i] ? tops[i].workspace : null
      if (ws && ws.id > 0) occupied[ws.id] = true
    }
    var base = monitorBlock * wsSlots
    for (var s = 1; s <= wsSlots; s++) {
      var candidate = base + s
      if (!occupied[candidate] && candidate !== activeWsId) { focusWorkspace(candidate); return }
    }
    focusWorkspace(base + 1)
  }
  function scrollWorkspaces(deltaY) {
    if (!workspaces || workspaces.length < 2) return
    var idx = -1
    for (var i = 0; i < workspaces.length; i++) if (workspaces[i].active) { idx = i; break }
    if (idx < 0) return
    var nextIdx = deltaY > 0 ? Math.max(0, idx - 1) : Math.min(workspaces.length - 1, idx + 1)
    if (nextIdx !== idx) focusWorkspace(workspaces[nextIdx].id)
  }

  property string activeMode: "dwindle"
  function modeGlyph(mode) {
    if (mode === "scrolling") return "󰝥"
    if (mode === "floating") return "󰔶"
    return "󱓻"
  }
  function modeLabel(mode) {
    if (mode === "scrolling") return strings.t("layout.scrolling")
    if (mode === "floating") return strings.t("layout.floating")
    return strings.t("layout.tiled")
  }
  function readWorkspaceMode() {
    if (activeWsId <= 0 || modeProc.running) return
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(activeWsId)]
    modeProc.running = true
  }
  function cycleWorkspaceMode() {
    var cmd = "omarchy-hyprland-workspace-layout-toggle"
    if (monitor && !monitor.focused && screenName !== "") {
      cmd = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + screenName + "\" })") + " >/dev/null && " + cmd
    }
    Quickshell.execDetached(["bash", "-c", cmd])
    modeRefreshDelay.restart()
  }

  Process {
    id: modeProc
    stdout: StdioCollector { onStreamFinished: { var m = text.trim(); if (m) win.activeMode = m } }
  }
  Timer { id: modeRefreshDelay; interval: 180; onTriggered: win.readWorkspaceMode() }
  onActiveWsIdChanged: readWorkspaceMode()

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") win.readWorkspaceMode()
      if (!win.isFullIsland) return
      var switched = name === "workspacev2" && win.monitor !== null && win.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid"
          || name === "fullscreen" || name === "activespecial" || name === "activewindowv2") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      }
    }
  }

  // ---------- Active window ----------
  readonly property string activeApp: {
    var t = ToplevelManager.activeToplevel
    var id = t && t.appId ? String(t.appId).split(".").pop().toLowerCase().trim() : ""
    return id.length > 16 ? id.slice(0, 15) + "…" : id
  }
  readonly property string activeTitle: {
    var t = ToplevelManager.activeToplevel
    var title = t && t.title ? String(t.title).trim() : ""
    return title.length > 40 ? title.slice(0, 39) + "…" : title
  }

  // ---------- Live MPRIS player + progress + Hover Peek ----------
  readonly property var activePlayer: {
    if (!Mpris.players || !Mpris.players.values) return null
    var list = Mpris.players.values
    for (var i = 0; i < list.length; i++) if (list[i] && list[i].isPlaying) return list[i]
    for (var j = 0; j < list.length; j++) if (list[j] && list[j].trackTitle) return list[j]
    return null
  }
  readonly property bool isPlaying: !!(activePlayer && activePlayer.isPlaying)
  readonly property string trackTitle: activePlayer && activePlayer.trackTitle ? String(activePlayer.trackTitle).trim() : ""
  readonly property string trackArtist: activePlayer && activePlayer.trackArtist ? String(activePlayer.trackArtist).trim() : ""
  readonly property string trackArt: activePlayer && activePlayer.trackArtUrl ? String(activePlayer.trackArtUrl) : ""
  readonly property bool hasValidArt: trackArt !== "" && (trackArt.indexOf("file://") === 0 || trackArt.indexOf("https://") === 0)
  readonly property real trackLength: activePlayer && activePlayer.length > 0 ? activePlayer.length : 0
  property real trackPos: 0
  readonly property real trackProgress: trackLength > 0 ? Math.max(0, Math.min(1, trackPos / trackLength)) : 0

  function syncTrackPos() {
    trackPos = activePlayer && activePlayer.position >= 0 ? activePlayer.position : 0
  }

  property string _lastTrack: ""
  property bool trackFlash: false
  Timer { id: trackFlashTimer; interval: 2600; onTriggered: win.trackFlash = false }

  property bool mediaPeekOpen: false
  Timer {
    id: mediaPeekHold
    interval: 260
    onTriggered: win.mediaPeekOpen = false
  }
  function bumpMediaPeek(inside) {
    if (inside) {
      mediaPeekHold.stop()
      mediaPeekOpen = true
    } else {
      mediaPeekHold.restart()
    }
  }

  onActivePlayerChanged: syncTrackPos()
  onIsPlayingChanged: syncTrackPos()
  onTrackTitleChanged: {
    syncTrackPos()
    if (trackTitle !== "" && _lastTrack !== "" && trackTitle !== _lastTrack && isPlaying && !expanded) {
      trackFlash = true
      trackFlashTimer.restart()
    }
    if (trackTitle !== "") _lastTrack = trackTitle
  }

  Timer {
    interval: 1000
    running: win.visible && !win.underFullscreen && win.isPlaying && win.trackLength > 0
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      if (win.activePlayer && win.activePlayer.position >= 0) win.trackPos = win.activePlayer.position
    }
  }

  function formatDuration(secs) {
    var s = Math.max(0, Math.floor(Number(secs) || 0))
    var m = Math.floor(s / 60)
    var r = s % 60
    return String(m) + ":" + (r < 10 ? "0" : "") + String(r)
  }

  // ---------- Live localized clock & ISO week date ----------
  SystemClock { id: sysClock; precision: SystemClock.Minutes }

  function _capFirst(s) {
    var str = String(s || "").trim()
    return str.length > 0 ? str.charAt(0).toUpperCase() + str.slice(1) : ""
  }
  function _isoWeek(d) {
    var tmp = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()))
    var dayNum = tmp.getUTCDay() || 7
    tmp.setUTCDate(tmp.getUTCDate() + 4 - dayNum)
    var yearStart = new Date(Date.UTC(tmp.getUTCFullYear(), 0, 1))
    return Math.ceil((((tmp - yearStart) / 86400000) + 1) / 7)
  }
  function _formatClock(d, fmt) {
    var resolved = String(fmt || "")
    if (resolved.indexOf("ww") >= 0) {
      var w = _isoWeek(d)
      var wStr = (w < 10 ? "0" : "") + String(w)
      resolved = resolved.replace(/'([^']*)'ww/g, "'$1" + wStr + "'").replace(/ww/g, "'" + wStr + "'")
    }
    return _capFirst(d.toLocaleString(activeLocale, resolved))
  }

  readonly property var activeLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property string compactTimeText: {
    var fmt = host ? host.clockFormat : ""
    if (fmt && fmt.indexOf("h:") >= 0) return sysClock.date.toLocaleString(activeLocale, "h:mm AP")
    if (fmt && fmt.indexOf("HH:") >= 0) return sysClock.date.toLocaleString(activeLocale, "HH:mm")
    return sysClock.date.toLocaleTimeString(activeLocale, Locale.ShortFormat)
  }
  readonly property string headerTimeText: {
    var fmt = host ? host.clockFormat : ""
    if (fmt) return _formatClock(sysClock.date, fmt)
    return sysClock.date.toLocaleTimeString(activeLocale, Locale.ShortFormat)
  }
  readonly property string headerDateText: {
    var fmtAlt = host ? host.clockFormatAlt : ""
    if (fmtAlt) return _formatClock(sysClock.date, fmtAlt)
    return _capFirst(sysClock.date.toLocaleDateString(activeLocale, Locale.LongFormat))
  }

  // ---------- Multi-Slot Magnetic Satellite Pill & Live Island Flash ----------
  readonly property bool showLiveNotif: !!host && host.liveNotifActive && !host.volumeFlash && !host.flashActive && !win.trackFlash && !win.expanded && isFullIsland
  readonly property bool anyEphemeralFlash: !!host && (host.volumeFlash || host.flashActive || win.trackFlash || showLiveNotif)
  readonly property bool highLoadAlert: !!host && (host.cpuPct >= 85 || host.gpuPct >= 90)

  // Up to 2 simultaneous active live-activity slots inside the split Satellite Pill!
  readonly property var satelliteSlots: {
    if (win.expanded || !host) return []
    var out = []
    if (host.recordingActive) out.push("rec")
    if (host.voiceActive) out.push("voice")
    if (host.pomoRunning) out.push("timer")
    if (host.turboActive) out.push("turbo")
    if (highLoadAlert && out.length < 2) out.push("load")
    return out.slice(0, 2)
  }
  readonly property bool showSatellite: satelliteSlots.length > 0
  readonly property string primarySatKind: satelliteSlots.length > 0 ? satelliteSlots[0] : ""

  function satColor(kind) {
    if (kind === "rec" || kind === "load") return hot
    if (kind === "voice") return warm
    if (kind === "turbo") return host ? host.modeColor("gaming") : hot
    return modeTint
  }
  function satText(kind) {
    if (!host) return ""
    if (kind === "rec") return strings.t("rec") + " " + formatDuration(host.recordingSeconds)
    if (kind === "voice") return "󰍬 " + strings.t("voice.listening")
    if (kind === "load") {
      return host.gpuPct >= 90
        ? ("󰓅 GPU " + Commons.I18n.formatNumber(host.gpuPct, 0) + "%")
        : ("󰓅 CPU " + Commons.I18n.formatNumber(host.cpuPct, 0) + "%")
    }
    if (kind === "turbo") {
      return "Turbo " + (host.turboUntil > 0
        ? (host.turboSecondsLeft >= 60
            ? strings.t("dur.m").arg(Commons.I18n.formatNumber(Math.ceil(host.turboSecondsLeft / 60), 0))
            : formatDuration(host.turboSecondsLeft))
        : "∞")
    }
    return (host.pomoPhase === "break" ? "󰅶 " : "󰔟 ") + formatDuration(host.pomoSeconds)
  }
  function satRingProgress(kind) {
    if (!host) return 0
    if (kind === "turbo") return host.turboFrac
    var denom = Math.max(1, host.pomoPhaseTotalSec || host.pomoPresetSec || 1)
    return Math.max(0, Math.min(1, host.pomoSeconds / denom))
  }
  function handleSatClick(kind, button) {
    if (!host) return
    if (kind === "turbo" && button === Qt.RightButton) { host.cycleTurboMinutes(); return }
    if (kind === "turbo") host.toggleExpand(screenName, "deck")
    else if (kind === "rec") host.stopRecording()
    else if (kind === "voice") host.toggleVoiceDictation()
    else if (kind === "load") host.toggleExpand(screenName, "deck")
    else host.toggleExpand(screenName, "flow")
  }

  readonly property bool showCompactApp: !anyEphemeralFlash && !isPlaying && activeApp !== ""
    && (!isFullIsland || !host || host.compactUserPlugins.length < 4 || useRailLayout)
  readonly property bool showTip: !!host && host.tooltipText !== "" && host.tooltipScreen === screenName

  // ---------- Window geometry ----------
  readonly property int compactH: Math.max(Style.space(34), host ? host.compactHeight : Style.space(34))
  readonly property int edgePad: host ? host.edgeMargin : Style.space(6)
  readonly property int reservedH: compactH + edgePad * 2
  readonly property int maxCompactW: targetScreen ? Math.max(Style.space(320), Math.round(targetScreen.width * 0.84)) : Style.space(980)
  readonly property bool useRailLayout: isFullIsland && !!host && host.barStyle === "rail" && maxCompactW >= Style.space(760)
  readonly property int railTargetW: Math.min(maxCompactW, Style.space(920))
  readonly property int maxExpandedW: Math.min(targetScreen ? Math.max(Style.space(640), targetScreen.width - Style.space(48)) : Style.space(860), Style.space(860))
  readonly property int maxExpandedH: targetScreen ? Math.max(Style.space(460), targetScreen.height - Style.space(64)) : Style.space(820)

  readonly property string modeBadgeText: {
    if (!host || !host.activeMode) return ""
    var key = "mode.short." + host.activeMode
    var t = strings.t(key)
    if (t && t !== key) return t
    var nm = host.modeName(host.activeMode)
    return nm ? nm.toUpperCase().slice(0, 8) : ""
  }

  readonly property string powerPillText: {
    var p = host ? host.powerProfile : "balanced"
    if (p === "performance") return "󱐋 " + strings.t("power.short.performance")
    if (p === "power-saver") return "󰌪 " + strings.t("power.short.power-saver")
    return "󰾅 " + strings.t("power.short.balanced")
  }

  readonly property string barBgMode: host ? host.barBackground : "opaque"
  readonly property bool isTransparentBar: barBgMode === "none"
  readonly property bool isGlassyBar: barBgMode === "glassy"
  readonly property color compactBarFill: isTransparentBar
    ? "transparent"
    : (isGlassyBar
        ? Qt.rgba(bg.r, bg.g, bg.b, isFullIsland ? 0.50 : 0.34)
        : Qt.rgba(bg.r, bg.g, bg.b, isFullIsland ? 0.96 : 0.84))
  readonly property color satelliteFill: isTransparentBar
    ? Qt.rgba(bg.r, bg.g, bg.b, 0.80)
    : (isGlassyBar ? Qt.rgba(bg.r, bg.g, bg.b, 0.54) : Qt.rgba(bg.r, bg.g, bg.b, 0.96))
  readonly property color expandedFill: isGlassyBar
    ? Qt.rgba(bg.r, bg.g, bg.b, 0.78)
    : (isTransparentBar ? Qt.rgba(bg.r, bg.g, bg.b, 0.94) : Qt.rgba(bg.r, bg.g, bg.b, 0.98))

  visible: !!host && !host.barHidden
  color: "transparent"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.namespace: "omarchy-bar"
  WlrLayershell.keyboardFocus: expanded
    ? (_focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
    : WlrKeyboardFocus.None
  exclusionMode: (!host || host.barHidden) ? ExclusionMode.Ignore : ExclusionMode.Normal
  exclusiveZone: (!host || host.barHidden) ? 0 : reservedH
  mask: underFullscreen ? noInputRegion : interactiveRegion

  Region { id: noInputRegion }
  Region { id: interactiveRegion; item: win.expanded ? dismissCatcher : islandCluster }

  anchors {
    top: edge !== "bottom"
    bottom: edge === "bottom"
    left: true
    right: true
  }
  implicitHeight: (expanded || expandedCard.opacity > 0.01)
    ? (targetScreen ? targetScreen.height : 1080)
    : (reservedH + Style.space(96))

  Component.onCompleted: {
    if (host && screenName) host.registerAnchor(screenName, widgetAnchor)
    readWorkspaceMode()
    syncTrackPos()
  }
  Component.onDestruction: {
    if (host && screenName) host.unregisterAnchor(screenName, widgetAnchor)
  }

  // Subtle Edge Scrim behind Transparent bar so text stays legible over bright wallpapers
  Rectangle {
    visible: win.isTransparentBar && !win.expanded && !win.underFullscreen
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: win.edge !== "bottom" ? parent.top : undefined
    anchors.bottom: win.edge === "bottom" ? parent.bottom : undefined
    height: win.reservedH + Style.space(18)
    z: 0
    gradient: Gradient {
      GradientStop { position: 0.0; color: win.edge !== "bottom" ? Qt.rgba(0, 0, 0, 0.44) : "transparent" }
      GradientStop { position: 1.0; color: win.edge !== "bottom" ? "transparent" : Qt.rgba(0, 0, 0, 0.44) }
    }
  }

  // Fullscreen click-outside & keyboard controller when expanded
  Item {
    id: dismissCatcher
    anchors.fill: parent
    focus: win.expanded

    Keys.onPressed: function(event) {
      if (!win.expanded || !win.host) return
      if (event.key === Qt.Key_Escape) {
        if (win.sinkPickerOpen) { win.sinkPickerOpen = false; event.accepted = true; return }
        if (deckTabs.modeEditorOpen) { deckTabs.closeEditor(); event.accepted = true; return }
        if (win.host.settingsOpen) { win.host.settingsOpen = false; event.accepted = true; return }
        win.host.collapseAll(); event.accepted = true; return
      }
      // Never hijack single-letter shortcuts while typing inside mode editor or any TextInput!
      var focusObj = win.activeFocusItem
      var typing = deckTabs.modeEditorOpen || (focusObj && String(focusObj).indexOf("TextInput") >= 0)
      if (typing) return

      if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
        win.host.settingsOpen = false
        var order = ["deck", "flow", "eco", "cmd"]
        var dir = (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)) ? -1 : 1
        var cur = order.indexOf(win.host.activeTab)
        var nextTab = order[((cur < 0 ? 0 : cur) + dir + order.length) % order.length]
        win.host.activeTab = nextTab
        if (nextTab === "cmd") Qt.callLater(deckTabs.focusCommandInput)
        event.accepted = true
      } else if (event.key === Qt.Key_Slash) {
        win.host.settingsOpen = false
        win.host.activeTab = "cmd"
        Qt.callLater(deckTabs.focusCommandInput)
        event.accepted = true
      } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
        win.focusWorkspaceSlot(event.key - Qt.Key_0)
        win.host.collapseAll(); event.accepted = true
      } else if (event.key === Qt.Key_0) {
        win.focusWorkspaceSlot(10)
        win.host.collapseAll(); event.accepted = true
      } else if (event.key === Qt.Key_Space && win.activePlayer && win.activePlayer.canTogglePlaying) {
        win.activePlayer.togglePlaying(); event.accepted = true
      } else if (event.key === Qt.Key_M) {
        win.host.toggleMute(); event.accepted = true
      } else if (event.key === Qt.Key_V) {
        win.host.toggleMicMute(); event.accepted = true
      } else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal || event.key === Qt.Key_Up) {
        win.host.stepVolume(5); event.accepted = true
      } else if (event.key === Qt.Key_Minus || event.key === Qt.Key_Down) {
        win.host.stepVolume(-5); event.accepted = true
      } else if (event.key === Qt.Key_D) {
        win.host.toggleDnd(); event.accepted = true
      } else if (event.key === Qt.Key_N) {
        win.host.toggleNightLight(); event.accepted = true
      } else if (event.key === Qt.Key_C) {
        win.host.openClipboard(); event.accepted = true
      } else if (event.key === Qt.Key_S) {
        win.host.runCapture("omarchy-capture-screenshot"); event.accepted = true
      }
    }

    MouseArea {
      anchors.fill: parent
      enabled: win.expanded
      onClicked: if (win.host) win.host.collapseAll()
    }
  }

  // Centered anchor under the Dynamic Island for on-demand plugin panels
  Item {
    id: widgetAnchor
    width: 1
    height: 1
    x: Math.round(islandCluster.x + island.x + island.width / 2)
    y: win.edge !== "bottom" ? Math.round(islandCluster.y + island.height) : Math.round(islandCluster.y)
  }

  // ==================== CLUSTER: ORBITA FLUID PILL + MULTI-SLOT MAGNETIC SATELLITE ====================
  Row {
    id: islandCluster
    z: 2
    LayoutMirroring.enabled: Commons.I18n.rightToLeft
    LayoutMirroring.childrenInherit: true

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: win.edge !== "bottom" ? parent.top : undefined
    anchors.bottom: win.edge === "bottom" ? parent.bottom : undefined
    anchors.topMargin: win.edge !== "bottom" ? win.edgePad : 0
    anchors.bottomMargin: win.edge === "bottom" ? win.edgePad : 0
    spacing: win.showSatellite ? Style.space(8) : 0
    opacity: win.expanded ? 0 : 1
    scale: win.expanded ? 0.96 : 1.0
    visible: !win.expanded || opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // -------------------- ORBITA FLUID DYNAMIC ISLAND PILL (zero corner reticles!) --------------------
    BorderSurface {
      id: island

      readonly property real monolithW: Math.min(win.maxCompactW, Math.max(Style.space(200), compactRow.naturalContentW + Style.space(28)))
      readonly property bool alertBorder: !!win.host && (win.host.recordingActive || (win.host.flashActive && win.host.flashUrgent))

      width: win.useRailLayout && !win.anyEphemeralFlash ? win.railTargetW : monolithW
      height: win.showLiveNotif ? Style.space(52) : win.compactH
      clip: true
      radius: win.showLiveNotif ? Style.space(20) : Math.round(height / 2)
      color: win.compactBarFill
      borderSpec: Border.flat(
        alertBorder
          ? Qt.rgba(win.hot.r, win.hot.g, win.hot.b, 0.85)
          : win.showLiveNotif
          ? Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.72)
          : win.modeOn
          ? Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, islandHover.hovered ? 0.85 : 0.62)
          : (win.isTransparentBar
              ? (islandHover.hovered ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.34) : "transparent")
              : (islandHover.hovered ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.44) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.22))),
        Math.max(1, Style.spacing.hairline)
      )

      Behavior on width {
        enabled: !win.expanded
        NumberAnimation { duration: Style.duration(210); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      Behavior on height {
        enabled: !win.expanded
        NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      Behavior on radius {
        enabled: !win.expanded
        NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic }
      }

      HoverHandler { id: islandHover }

      // Subtle top specular highlight rim (gives organic Dynamic Island depth without corner brackets)
      Rectangle {
        z: 4
        visible: !win.isTransparentBar
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Math.round(parent.radius * 0.75)
        anchors.rightMargin: Math.round(parent.radius * 0.75)
        height: 1
        color: Qt.rgba(1, 1, 1, islandHover.hovered ? 0.20 : 0.11)
      }

      // Soft bottom MPRIS progress filament (inset inside the rounded pill silhouette)
      Item {
        z: 5
        visible: !win.expanded && win.isPlaying && win.trackLength > 0 && !win.anyEphemeralFlash
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Math.round(island.height * 0.55)
        anchors.rightMargin: Math.round(island.height * 0.55)
        anchors.bottomMargin: 1
        height: Math.max(2, Style.space(2))

        Rectangle {
          width: Math.round(parent.width * win.trackProgress)
          height: parent.height
          radius: height / 2
          color: win.accentSolid
          Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        }
      }

      // Compact background click & scroll
      MouseArea {
        anchors.fill: parent
        enabled: !win.expanded
        z: 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
          if (win.showLiveNotif) {
            if (mouse.button === Qt.RightButton) win.host.dismissLiveNotif()
            else win.host.toggleExpand(win.screenName, "flow")
            return
          }
          if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) win.host.toggleMute()
          else win.host.toggleExpand(win.screenName)
        }
        onWheel: function(wheel) {
          if (wheel.angleDelta.y > 0) win.host.stepVolume(5)
          else if (wheel.angleDelta.y < 0) win.host.stepVolume(-5)
        }
      }

      // -------------------- COMPACT CONTENT --------------------
      Row {
        id: compactRow
        z: 1
        anchors.centerIn: parent
        spacing: 0

        readonly property real naturalContentW: win.anyEphemeralFlash
          ? (volFlashRow.visible ? volFlashRow.implicitWidth
              : (actFlashRow.visible ? actFlashRow.implicitWidth
                : (liveNotifRow.visible ? liveNotifRow.implicitWidth : trackFlashRow.implicitWidth)))
          : (leftZone.implicitWidth + centerZone.implicitWidth + rightZone.implicitWidth + Style.space(16) * 2)
        readonly property real innerRailW: Math.max(0, island.width - Style.space(28))
        readonly property real railExtraW: Math.max(0, innerRailW - (leftZone.implicitWidth + centerZone.implicitWidth + rightZone.implicitWidth))

        // === FLASH 1: INLINE VOLUME OSD ===
        Row {
          id: volFlashRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)
          visible: !!win.host && win.host.volumeFlash

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body
            color: win.host.volumeMuted ? win.hot : win.accentSolid
            text: win.host.volumeMuted ? "󰖁" : (win.host.volumePct > 50 ? "󰕾" : "󰖀")
          }
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(124); height: Math.max(6, Style.space(6)); radius: height / 2; color: win.track
            Rectangle {
              width: parent.width * Math.min(1, win.host.volumePct / 100); height: parent.height; radius: height / 2
              color: win.host.volumeMuted ? win.hot : win.accentSolid
              Behavior on width { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
            }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
            color: win.host.volumeMuted ? win.hot : win.fg
            text: win.host.volumeMuted ? win.strings.t("muted") : win.strings.t("percent").arg(Commons.I18n.formatNumber(win.host.volumePct, 0))
          }
        }

        // === FLASH 2: LIVE ACTIVITY ===
        Row {
          id: actFlashRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(7)
          visible: !!win.host && !win.host.volumeFlash && win.host.flashActive

          Text {
            visible: win.host.flashIcon !== ""
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body
            color: win.host.flashUrgent ? win.hot : win.accentSolid
            text: win.host.flashIcon
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
            color: win.host.flashUrgent ? win.hot : win.fg
            elide: Text.ElideRight; width: Math.min(implicitWidth, Style.space(260))
            text: win.host.flashText
          }
        }

        // === FLASH 3: TRACK CHANGE ===
        Row {
          id: trackFlashRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(7)
          visible: !win.host.volumeFlash && !win.host.flashActive && win.trackFlash && win.trackTitle !== ""

          Rectangle {
            visible: win.hasValidArt
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(20); height: Style.space(20); radius: Style.space(6); color: win.track; clip: true
            Image { anchors.fill: parent; source: win.hasValidArt ? win.trackArt : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
            color: win.fg; elide: Text.ElideRight; width: Math.min(implicitWidth, Style.space(190))
            text: win.trackTitle
          }
          Text {
            visible: win.trackArtist !== ""
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
            color: win.dim; elide: Text.ElideRight; width: Math.min(implicitWidth, Style.space(110))
            text: "· " + win.trackArtist
          }
        }

        // === FLASH 4: LIVE DYNAMIC ISLAND NOTIFICATION BANNER ===
        Row {
          id: liveNotifRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(10)
          visible: win.showLiveNotif

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(30); height: Style.space(30); radius: Style.space(10)
            color: Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.20)
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body
              color: win.accentSolid; text: "󰂚"
            }
          }
          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(240)
            spacing: Style.space(1)
            Text {
              width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
              font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: win.fg
              text: win.host ? (win.host.liveNotifApp + " · " + win.host.liveNotifTitle) : ""
            }
            Text {
              visible: !!win.host && win.host.liveNotifBody !== ""
              width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
              font.family: win.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: win.dim
              text: win.host ? win.host.liveNotifBody : ""
            }
          }
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(22); height: Style.space(22); radius: height / 2
            color: notifDismissMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.08)
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim; text: "×" }
            MouseArea {
              id: notifDismissMouse
              anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onClicked: if (win.host) win.host.dismissLiveNotif()
            }
          }
        }

        // === ZONE 1 (LEFT): INTERACTIVE MODE PILL + ELASTIC WORKSPACES ===
        Row {
          id: leftZone
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)
          visible: !win.anyEphemeralFlash

          // Interactive Mode Pill (minimal ◈ in Standard, tinted pill when Mode active; right-click cycles modes!)
          Rectangle {
            id: modePillBtn
            visible: win.isFullIsland
            anchors.verticalCenter: parent.verticalCenter
            width: win.modeOn ? (modePillTxt.implicitWidth + Style.space(14)) : Style.space(22)
            height: Style.space(22)
            radius: height / 2
            color: win.modeOn
              ? Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, modePillMouse.containsMouse ? 0.28 : 0.18)
              : (modePillMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06))
            border.width: win.modeOn ? Math.max(1, Style.spacing.hairline) : 0
            border.color: Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, 0.65)
            Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            Text {
              id: modePillTxt
              anchors.centerIn: parent
              textFormat: Text.PlainText
              font.family: win.fontFamily
              font.pixelSize: Style.font.caption - 1
              font.bold: true
              color: win.modeOn ? win.modeTint : (modePillMouse.containsMouse ? win.accentSolid : win.dim)
              text: win.modeOn
                ? ((win.host && win.host.autoModeSource !== "" && win.host.autoModeSource === win.host.activeMode ? "A·" : "")
                    + win.host.modeGlyph(win.host.activeMode) + " " + win.modeBadgeText)
                : "◈"
            }

            MouseArea {
              id: modePillMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onEntered: if (win.host) win.host.showTooltip(modePillBtn, win.strings.t("mode.cycleTip").arg(win.host.modeName(win.host.activeMode)))
              onExited: if (win.host) win.host.hideTooltip(modePillBtn)
              onClicked: function(mouse) {
                if (!win.host) return
                if (mouse.button === Qt.RightButton) win.host.cycleQuickMode()
                else win.host.toggleExpand(win.screenName, "deck")
              }
            }
          }

          Rectangle {
            visible: !win.isFullIsland && win.modeOn
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(7); height: width; radius: width / 2
            color: win.modeTint
          }

          // Elastic Workspaces: Active pill shows "1 · 󱓻" (number + layout!), inactive are crisp micro-pills
          Row {
            id: compactWsRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(3)

            Repeater {
              model: win.workspaces
              Rectangle {
                id: wsPill
                required property var modelData
                width: wsPill.modelData.active
                  ? Math.max(Style.space(34), wsTxt.implicitWidth + Style.space(12))
                  : (wsMouse.containsMouse ? Style.space(22) : Style.space(18))
                height: Style.space(22)
                radius: height / 2
                color: wsPill.modelData.active
                  ? Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, 0.22)
                  : (wsMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent")
                border.width: wsPill.modelData.active ? Math.max(1, Style.spacing.hairline) : 0
                border.color: Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, 0.60)
                Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

                Text {
                  id: wsTxt
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: wsPill.modelData.active
                    ? (wsPill.modelData.label + " " + win.modeGlyph(win.activeMode))
                    : wsPill.modelData.label
                  font.family: win.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: wsPill.modelData.active
                  color: wsPill.modelData.active ? win.fg : (wsPill.modelData.occupied ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.72) : win.dim)
                }
                MouseArea {
                  id: wsMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (wsPill.modelData.active) win.cycleWorkspaceMode()
                    else win.focusWorkspace(wsPill.modelData.id)
                  }
                  onWheel: function(wheel) { win.scrollWorkspaces(wheel.angleDelta.y) }
                }
              }
            }
          }
        }

        // Dynamic Spacer Left
        Item {
          id: leftSpacer
          visible: !win.anyEphemeralFlash && (win.useRailLayout || centerZone.implicitWidth > 0)
          anchors.verticalCenter: parent.verticalCenter
          width: win.useRailLayout
            ? Math.max(Style.space(12), Math.floor(compactRow.railExtraW / 2))
            : (centerZone.implicitWidth > 0 ? Style.space(14) : 0)
          height: win.compactH
          Rectangle {
            visible: !win.useRailLayout && centerZone.implicitWidth > 0
            anchors.centerIn: parent
            width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.36; color: win.track
          }
        }

        // === ZONE 2 (CENTER): MEDIA HOVER-PEEK CAPSULE / ACTIVE APP + OPTIONAL RAIL TELEMETRY + STATUS ===
        Row {
          id: centerZone
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)
          visible: !win.anyEphemeralFlash

          Rectangle {
            id: compactMediaZone
            visible: win.isPlaying && win.trackTitle !== ""
            anchors.verticalCenter: parent.verticalCenter
            height: Style.space(24)
            width: compactMediaRow.implicitWidth + Style.space(12)
            radius: height / 2
            color: win.mediaPeekOpen ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.10) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.05)
            Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

            HoverHandler {
              onHoveredChanged: win.bumpMediaPeek(hovered)
            }

            Row {
              id: compactMediaRow
              anchors.centerIn: parent
              spacing: Style.space(6)

              Rectangle {
                visible: win.hasValidArt
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(18); height: Style.space(18); radius: Style.space(5); color: win.track; clip: true
                Image { anchors.fill: parent; source: win.hasValidArt ? win.trackArt : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true }
              }

              Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)
                Repeater {
                  model: [0, 1, 2, 3]
                  Rectangle {
                    id: eqBar
                    required property int index
                    width: Math.max(2, Style.space(2))
                    height: Style.space(7)
                    radius: width / 2
                    color: win.accentSolid
                    anchors.verticalCenter: parent.verticalCenter
                    SequentialAnimation on height {
                      running: win.visible && !win.underFullscreen && !win.expanded && win.isPlaying && !Style.reduceMotion
                      loops: Animation.Infinite
                      onRunningChanged: if (!running) eqBar.height = Style.space(7)
                      NumberAnimation { to: Style.space(4 + (index % 3) * 2); duration: Style.duration(200 + index * 55); easing.type: Easing.OutCubic }
                      NumberAnimation { to: Style.space(12 - (index % 2) * 2); duration: Style.duration(210 + index * 45); easing.type: Easing.OutCubic }
                    }
                  }
                }
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
                color: win.fg; elide: Text.ElideRight
                width: Math.min(implicitWidth, win.useRailLayout ? Style.space(130) : Style.space(116))
                text: win.trackTitle
                MouseArea {
                  anchors.fill: parent
                  acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                  cursorShape: Qt.PointingHandCursor
                  onClicked: function(mouse) {
                    if (!win.activePlayer) return
                    if (mouse.button === Qt.MiddleButton && win.activePlayer.canGoNext) win.activePlayer.next()
                    else if (mouse.button === Qt.LeftButton && win.activePlayer.canTogglePlaying) win.activePlayer.togglePlaying()
                  }
                }
              }

              // Inline Hover Peek Transport Controls (⏮ ⏸ ⏭)
              Row {
                id: mediaPeekRow
                visible: win.mediaPeekOpen
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Rectangle {
                  width: Style.space(19); height: Style.space(19); radius: height / 2
                  color: pkPrevM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent"
                  Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption - 1; color: win.fg; text: "󰒮" }
                  MouseArea { id: pkPrevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (win.activePlayer && win.activePlayer.canGoPrevious) win.activePlayer.previous() }
                }
                Rectangle {
                  width: Style.space(19); height: Style.space(19); radius: height / 2
                  color: pkPlayM.containsMouse ? Style.selectedFillFor(win.fg, win.accent) : Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.22)
                  Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption - 1; color: win.fg; text: win.isPlaying ? "󰏤" : "󰐊" }
                  MouseArea { id: pkPlayM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (win.activePlayer && win.activePlayer.canTogglePlaying) win.activePlayer.togglePlaying() }
                }
                Rectangle {
                  width: Style.space(19); height: Style.space(19); radius: height / 2
                  color: pkNextM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent"
                  Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption - 1; color: win.fg; text: "󰒭" }
                  MouseArea { id: pkNextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (win.activePlayer && win.activePlayer.canGoNext) win.activePlayer.next() }
                }
              }
            }
          }

          Text {
            visible: win.showCompactApp
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
            color: win.dim; text: win.activeApp
          }

          // Inline Telemetry Ticker (shown in Precision Rail mode on wide displays)
          Row {
            visible: win.useRailLayout && island.width >= Style.space(820) && !!win.host
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(7)

            Rectangle {
              visible: win.isPlaying || win.showCompactApp
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.36; color: win.track
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
              color: win.cpuHot ? win.hot : win.dim
              text: "CPU " + Commons.I18n.formatNumber(win.host ? win.host.cpuPct : 0, 0) + "%"
                + (win.host && win.host.cpuTempC > 0 ? (" " + Commons.I18n.formatNumber(win.host.cpuTempC, 0) + "°") : "")
            }
            Sparkline {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(28); height: Style.space(12)
              samples: win.host ? win.host.cpuHistory : []
              strokeColor: win.cpuHot ? win.hot : win.dim
              fillColor: "transparent"
            }
            Text {
              visible: !!win.host && win.host.gpuPct >= 0
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
              color: win.gpuHot ? win.hot : win.dim
              text: "GPU " + Commons.I18n.formatNumber(win.host ? Math.max(0, win.host.gpuPct) : 0, 0) + "%"
                + (win.host && win.host.gpuTempC > 0 ? (" " + Commons.I18n.formatNumber(win.host.gpuTempC, 0) + "°") : "")
            }
          }

          Row {
            id: compactStatusRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Repeater {
              model: win.isFullIsland && win.host ? win.host.compactStatusWidgets : []
              WidgetSlot {
                required property var modelData
                host: win.host; screenName: win.screenName
                widgetId: modelData.id; widgetSettings: modelData.settings
                slotHeight: win.compactH; gapBefore: Style.space(2)
                underFullscreen: win.underFullscreen
              }
            }
          }
        }

        // Dynamic Spacer Right
        Item {
          id: rightSpacer
          visible: !win.anyEphemeralFlash
          anchors.verticalCenter: parent.verticalCenter
          width: win.useRailLayout ? Math.max(Style.space(12), compactRow.railExtraW - leftSpacer.width) : Style.space(14)
          height: win.compactH
          Rectangle {
            visible: !win.useRailLayout && (centerZone.implicitWidth > 0 || leftZone.implicitWidth > 0)
            anchors.centerIn: parent
            width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.36; color: win.track
          }
        }

        // === ZONE 3 (RIGHT): PINNED PLUGINS + QUICK SYSTEM (WEATHER/BT/WIFI/AUDIO) + MIC + STATUS + CLOCK ===
        Row {
          id: rightZone
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)
          visible: !win.anyEphemeralFlash

          Row {
            id: compactPluginsRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Repeater {
              model: win.isFullIsland && win.host ? win.host.compactUserPlugins : []
              WidgetSlot {
                required property var modelData
                host: win.host; screenName: win.screenName
                widgetId: modelData.id; widgetSettings: modelData.settings
                slotHeight: win.compactH; gapAfter: Style.space(2)
                underFullscreen: win.underFullscreen
              }
            }
          }

          Rectangle {
            visible: win.isFullIsland && compactPluginsRow.implicitWidth > 0 && compactQuickRow.implicitWidth > 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.36; color: win.track
          }

          // Always-at-hand Omarchy quick system widgets (Weather, Bluetooth, Wi-Fi, Audio)
          Row {
            id: compactQuickRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Repeater {
              model: win.isFullIsland && win.host && win.host.showQuickWidgetsInBar ? win.host.compactQuickWidgets : []
              WidgetSlot {
                required property var modelData
                host: win.host; screenName: win.screenName
                widgetId: modelData.id; widgetSettings: modelData.settings
                slotHeight: win.compactH; gapBefore: Style.space(1); gapAfter: Style.space(2)
                underFullscreen: win.underFullscreen
              }
            }
          }

          Rectangle {
            visible: win.isFullIsland && (compactPluginsRow.implicitWidth > 0 || compactQuickRow.implicitWidth > 0)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.36; color: win.track
          }

          // Quick Mic Mute Pill
          Rectangle {
            id: compactMicBtn
            visible: win.isFullIsland && !!win.host
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(22); height: Style.space(22)
            radius: height / 2
            color: win.host && win.host.micMuted
              ? Qt.rgba(win.hot.r, win.hot.g, win.hot.b, 0.20)
              : (micBarMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent")
            border.width: win.host && win.host.micMuted ? Math.max(1, Style.spacing.hairline) : 0
            border.color: win.hot

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
              color: win.host && win.host.micMuted ? win.hot : win.dim
              text: win.host && win.host.micMuted ? "󰍭" : "󰍬"
            }
            MouseArea {
              id: micBarMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: if (win.host) win.host.showTooltip(compactMicBtn, win.host.micMuted ? win.strings.t("mic.tipMuted") : win.strings.t("mic.tipLive"))
              onExited: if (win.host) win.host.hideTooltip(compactMicBtn)
              onClicked: if (win.host) win.host.toggleMicMute()
            }
          }

          Text {
            visible: !!win.host && win.host.dndActive
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.hot
            text: "󰂛"
          }
          Text {
            visible: !!win.host && win.host.volumeMuted && !(win.isFullIsland && win.host.showQuickWidgetsInBar && win.host.hasWidget("omarchy.audio"))
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.hot
            text: "󰖁"
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body; font.bold: true; color: win.fg
            text: win.compactTimeText
          }
        }
      }
    }

    // -------------------- MULTI-SLOT MAGNETIC SATELLITE PILL (MITOSIS: up to 2 simultaneous live states) --------------------
    BorderSurface {
      id: satellitePill
      visible: win.showSatellite
      anchors.verticalCenter: island.verticalCenter
      width: win.showSatellite ? satRow.implicitWidth + Style.space(20) : 0
      height: win.compactH
      clip: true
      radius: Math.round(height / 2)
      color: win.satelliteFill
      readonly property color primaryCol: win.satColor(win.primarySatKind)
      borderSpec: Border.flat(
        Qt.rgba(primaryCol.r, primaryCol.g, primaryCol.b, 0.78),
        Math.max(1, Style.spacing.hairline)
      )
      Behavior on width { NumberAnimation { duration: Style.duration(200); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

      Row {
        id: satRow
        anchors.centerIn: parent
        spacing: Style.space(8)

        Repeater {
          model: win.satelliteSlots
          Row {
            id: satItem
            required property string modelData
            required property int index
            readonly property color slotCol: win.satColor(modelData)
            readonly property bool isRing: modelData === "turbo" || modelData === "timer"
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Rectangle {
              visible: satItem.index > 0
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(1, Style.spacing.hairline)
              height: win.compactH * 0.42
              color: win.track
            }

            Ring {
              visible: satItem.isRing
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(15); height: width
              thickness: Math.max(2, Style.space(2))
              progress: win.satRingProgress(satItem.modelData)
              trackColor: win.track
              fillColor: satItem.slotCol
            }

            // Organic voice wave for Superwhisper
            Row {
              visible: satItem.modelData === "voice"
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              Repeater {
                model: [0, 1, 2, 3]
                Rectangle {
                  id: vwBar
                  required property int index
                  width: Math.max(2, Style.space(2)); height: Style.space(7); radius: width / 2
                  color: win.warm; anchors.verticalCenter: parent.verticalCenter
                  SequentialAnimation on height {
                    running: satItem.modelData === "voice" && win.visible && !win.underFullscreen && !Style.reduceMotion
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) vwBar.height = Style.space(7)
                    NumberAnimation { to: Style.space(4 + (index % 2) * 2); duration: Style.duration(170 + index * 40); easing.type: Easing.OutCubic }
                    NumberAnimation { to: Style.space(13 - (index % 3) * 2); duration: Style.duration(180 + index * 35); easing.type: Easing.OutCubic }
                  }
                }
              }
            }

            Rectangle {
              id: satDot
              visible: !satItem.isRing && satItem.modelData !== "voice"
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(7); height: Style.space(7); radius: width / 2
              color: satItem.slotCol
              SequentialAnimation on opacity {
                running: satDot.visible && win.visible && !win.underFullscreen && win.showSatellite && !Style.reduceMotion
                loops: Animation.Infinite
                onRunningChanged: if (!running) satDot.opacity = 1.0
                NumberAnimation { to: 0.25; duration: Style.duration(520); easing.type: Easing.OutCubic }
                NumberAnimation { to: 1.0; duration: Style.duration(520); easing.type: Easing.OutCubic }
              }
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
              color: (satItem.modelData === "rec" || satItem.modelData === "load")
                ? win.hot
                : (satItem.modelData === "voice" ? win.warm : win.fg)
              text: win.satText(satItem.modelData)
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: function(m) { win.handleSatClick(satItem.modelData, m.button) }
              }
            }
          }
        }
      }
    }
  }

  // ==================== EXPANDED ORBITA SQUIRCLE COMMAND CENTER (CLEAN 2-COLUMN LAYOUT) ====================
  BorderSurface {
    id: expandedCard
    z: 10
    LayoutMirroring.enabled: Commons.I18n.rightToLeft
    LayoutMirroring.childrenInherit: true

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: win.edge !== "bottom" ? parent.top : undefined
    anchors.bottom: win.edge === "bottom" ? parent.bottom : undefined
    anchors.topMargin: win.edge !== "bottom" ? win.edgePad : 0
    anchors.bottomMargin: win.edge === "bottom" ? win.edgePad : 0

    readonly property real bodyContentH: Math.max(ctxCol.implicitHeight, deckTabs.implicitHeight)
    readonly property real expandedContentH: deckTopHeader.implicitHeight + Style.space(12)
      + bodyContentH + Style.space(10) + kbdFooter.implicitHeight
      + expandedRoot.anchors.margins * 2 + Style.space(6)

    width: win.maxExpandedW
    height: Math.min(win.maxExpandedH, expandedContentH)
    clip: true
    radius: win.deckRadius
    color: win.expandedFill
    borderSpec: Border.flat(
      win.modeOn
        ? Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, 0.52)
        : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.24),
      Math.max(1, Style.spacing.hairline)
    )

    visible: win.expanded || opacity > 0.01
    opacity: win.expanded ? 1 : 0
    scale: win.expanded ? 1 : 0.95
    transformOrigin: win.edge === "bottom" ? Item.Bottom : Item.Top

    Behavior on opacity {
      NumberAnimation { duration: Style.duration(win.expanded ? 185 : 120); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(win.expanded ? 200 : 120); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }
    Behavior on height {
      enabled: win.expanded && expandedCard.opacity > 0.95
      NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
    }

    // Subtle top specular highlight rim inside squircle card
    Rectangle {
      z: 4
      anchors.top: parent.top
      anchors.topMargin: 1
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: win.deckRadius
      anchors.rightMargin: win.deckRadius
      height: 1
      color: Qt.rgba(1, 1, 1, 0.14)
    }

    // Absorb internal clicks so dismissCatcher never fires on panel clicks
    MouseArea { anchors.fill: parent; enabled: win.expanded; z: -1 }

    Item {
      id: expandedRoot
      anchors.fill: parent
      anchors.margins: Style.space(16)

      // ---------- 1. UNIFIED ORBITA TOP HEADER (CLOCK + PILL TABS + SETTINGS/MENU/CLOSE) ----------
      Item {
        id: deckTopHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        implicitHeight: Math.max(hdrClockRow.implicitHeight, hdrNavPill.implicitHeight, hdrUtilsRow.implicitHeight) + Style.space(10)
        height: implicitHeight

        // Clock + Date + Power Profile
        Row {
          id: hdrClockRow
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: -Style.space(4)
          spacing: Style.space(10)

          Item {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: clockTextCol.implicitWidth
            implicitHeight: clockTextCol.implicitHeight
            width: implicitWidth
            height: implicitHeight

            Column {
              id: clockTextCol
              spacing: 1
              Text {
                textFormat: Text.PlainText
                font.family: win.fontFamily; font.pixelSize: Style.font.title + Style.space(2); font.bold: true
                color: clockArea.containsMouse ? win.accentSolid : win.fg
                text: win.headerTimeText
              }
              Text {
                textFormat: Text.PlainText
                font.family: win.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1)
                color: win.dim
                text: win.headerDateText
              }
            }

            MouseArea {
              id: clockArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: win.host && win.host.hasWidget("omarchy.clock") ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: if (win.host && win.host.hasWidget("omarchy.clock")) win.host.summonBarWidget("omarchy.clock", win.screenName)
            }
          }

          Rectangle {
            id: powerChip
            anchors.verticalCenter: parent.verticalCenter
            width: powerChipTxt.implicitWidth + Style.space(14)
            height: Style.space(26)
            radius: height / 2
            color: win.host && win.host.powerProfile === "performance"
              ? Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.20)
              : (pwMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06))
            border.width: Math.max(1, Style.spacing.hairline)
            border.color: win.host && win.host.powerProfile === "performance" ? win.accentSolid : win.track

            Text {
              id: powerChipTxt
              anchors.centerIn: parent
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
              color: win.host && win.host.powerProfile === "performance" ? win.accentSolid : win.fg
              text: win.powerPillText
            }
            MouseArea {
              id: pwMouse
              anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onEntered: if (win.host) win.host.showTooltip(powerChip, win.strings.t("power.cycle"))
              onExited: if (win.host) win.host.hideTooltip(powerChip)
              onClicked: if (win.host) win.host.cyclePowerProfile()
            }
          }
        }

        // Centered Pill-Bar View Switcher (Deck · Flow · Ecosistema · CMD)
        Rectangle {
          id: hdrNavPill
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: -Style.space(4)
          width: navPillRow.implicitWidth + Style.space(8)
          height: Style.space(32)
          radius: height / 2
          color: Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.05)
          border.width: Math.max(1, Style.spacing.hairline)
          border.color: win.track

          Row {
            id: navPillRow
            anchors.centerIn: parent
            spacing: Style.space(3)

            Repeater {
              model: [
                { id: "deck", glyph: "◈", label: win.strings.t("tab.deck"), badge: "" },
                { id: "flow", glyph: "◎", label: win.strings.t("tab.flow"), badge: win.host && win.host.recentNotifications.length > 0 ? Commons.I18n.formatNumber(win.host.recentNotifications.length, 0) : "" },
                { id: "eco",  glyph: "⬡", label: win.strings.t("tab.eco"),  badge: "" },
                { id: "cmd",  glyph: "⌘", label: win.strings.t("tab.cmd"),  badge: "" }
              ]

              Rectangle {
                id: tabPill
                required property var modelData
                readonly property bool isCurrent: !!win.host && !win.host.settingsOpen && win.host.activeTab === modelData.id
                width: tabPillRow.implicitWidth + Style.space(16)
                height: Style.space(26)
                radius: height / 2
                color: isCurrent
                  ? Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.24)
                  : (tpMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent")
                border.width: isCurrent ? Math.max(1, Style.spacing.hairline) : 0
                border.color: Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.60)

                Row {
                  id: tabPillRow
                  anchors.centerIn: parent
                  spacing: Style.space(5)
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: tabPill.isCurrent
                    color: tabPill.isCurrent ? win.fg : win.dim
                    text: tabPill.modelData.glyph + " " + tabPill.modelData.label
                  }
                  Text {
                    visible: tabPill.modelData.badge !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Math.max(9, Style.font.caption - 2); font.bold: true
                    color: win.accentSolid
                    text: tabPill.modelData.badge
                  }
                }

                MouseArea {
                  id: tpMouse
                  anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (!win.host) return
                    win.host.settingsOpen = false
                    win.host.activeTab = tabPill.modelData.id
                    if (tabPill.modelData.id === "cmd") Qt.callLater(deckTabs.focusCommandInput)
                    else Qt.callLater(win.focusDismiss)
                  }
                }
              }
            }
          }
        }

        // Right Utility Pills: Settings (⚙), Omarchy Menu (󰣇), Close (×)
        Row {
          id: hdrUtilsRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: -Style.space(4)
          spacing: Style.space(5)

          Rectangle {
            id: settingsBtn
            width: Style.space(30); height: Style.space(30); radius: height / 2
            color: win.host && win.host.settingsOpen
              ? Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.24)
              : (stBtnM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06))
            border.width: Math.max(1, Style.spacing.hairline)
            border.color: win.host && win.host.settingsOpen ? win.accentSolid : win.track
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.bodySmall; color: win.host && win.host.settingsOpen ? win.accentSolid : win.fg; text: "󰒓" }
            MouseArea {
              id: stBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onEntered: if (win.host) win.host.showTooltip(settingsBtn, win.strings.t("tab.settings"))
              onExited: if (win.host) win.host.hideTooltip(settingsBtn)
              onClicked: if (win.host) win.host.settingsOpen = !win.host.settingsOpen
            }
          }

          Rectangle {
            id: omMenuBtn
            width: Style.space(30); height: Style.space(30); radius: height / 2
            color: omMenuM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
            border.width: Math.max(1, Style.spacing.hairline); border.color: win.track
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.bodySmall; color: win.fg; text: "󰣇" }
            MouseArea {
              id: omMenuM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onEntered: if (win.host) win.host.showTooltip(omMenuBtn, win.strings.t("action.menu"))
              onExited: if (win.host) win.host.hideTooltip(omMenuBtn)
              onClicked: if (win.host) win.host.openOmarchyMenu()
            }
          }

          Rectangle {
            id: closeBtn
            width: Style.space(30); height: Style.space(30); radius: height / 2
            color: clBtnM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
            border.width: Math.max(1, Style.spacing.hairline); border.color: win.track
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body; color: win.dim; text: "×" }
            MouseArea {
              id: clBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onEntered: if (win.host) win.host.showTooltip(closeBtn, win.strings.t("close"))
              onExited: if (win.host) win.host.hideTooltip(closeBtn)
              onClicked: if (win.host) win.host.collapseAll()
            }
          }
        }

        Rectangle {
          anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
          height: Math.max(1, Style.spacing.hairline); color: win.track
        }
      }

      // ---------- 2. CLEAN 2-COLUMN BODY: LEFT CONTEXT (MEDIA + FAT SLIDERS + VOICE) + RIGHT STAGE ----------
      Item {
        id: mainBody
        anchors.top: deckTopHeader.bottom
        anchors.topMargin: Style.space(12)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: kbdFooter.top
        anchors.bottomMargin: Style.space(10)

        // Left Persistent Context Column
        Flickable {
          id: ctxFlick
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Style.space(272)
          contentWidth: width
          contentHeight: ctxCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          WheelScroll { flickable: ctxFlick }

          Column {
            id: ctxCol
            width: ctxFlick.width
            spacing: Style.space(10)

            // 2A. Persistent Media Studio + Inline PipeWire Output Sink Picker
            BorderSurface {
              width: parent.width
              implicitHeight: leftMediaCol.implicitHeight + Style.space(22)
              height: implicitHeight
              radius: win.cardRadius
              color: Style.normalFillFor(win.fg, win.accent)
              borderSpec: Border.flat(win.track, Math.max(1, Style.spacing.hairline))

              Column {
                id: leftMediaCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Style.space(11)
                spacing: Style.space(8)

                Item {
                  width: parent.width; implicitHeight: msHdr.implicitHeight; height: implicitHeight
                  Text {
                    id: msHdr; anchors.left: parent.left; textFormat: Text.PlainText
                    font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                    color: win.dim; text: win.strings.t("media.studio")
                  }
                  Text {
                    anchors.right: parent.right; textFormat: Text.PlainText
                    font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                    color: win.isPlaying ? win.accentSolid : win.dim
                    text: win.isPlaying ? win.strings.t("media.playing") : (win.trackTitle !== "" ? win.strings.t("media.paused") : win.strings.t("media.idleShort"))
                  }
                }

                Column {
                  visible: !!win.activePlayer && win.trackTitle !== ""
                  width: parent.width
                  spacing: Style.space(8)

                  Row {
                    width: parent.width
                    spacing: Style.space(10)

                    Rectangle {
                      visible: win.hasValidArt
                      anchors.verticalCenter: parent.verticalCenter
                      width: Style.space(48); height: Style.space(48); radius: Style.space(10)
                      color: win.track; border.width: Math.max(1, Style.spacing.hairline); border.color: win.track; clip: true
                      Image { anchors.fill: parent; source: win.hasValidArt ? win.trackArt : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true }
                    }

                    Column {
                      anchors.verticalCenter: parent.verticalCenter
                      width: win.hasValidArt ? (parent.width - Style.space(58)) : parent.width
                      spacing: Style.space(3)
                      Text {
                        width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                        font.family: win.fontFamily; font.pixelSize: Style.font.bodySmall; font.bold: true; color: win.fg
                        text: win.trackTitle
                      }
                      Text {
                        visible: win.trackArtist !== ""
                        width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                        font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim
                        text: win.trackArtist
                      }
                      SpectrumBars {
                        width: parent.width
                        active: win.isPlaying && win.expanded
                        progress: win.trackProgress
                        fillColor: win.accentSolid
                        dimColor: win.track
                      }
                    }
                  }

                  // Scrubbable pill seek bar
                  Item {
                    visible: win.trackLength > 0
                    width: parent.width; height: Style.space(12)
                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: parent.width; height: Math.max(4, Style.space(4)); radius: height / 2; color: win.track
                      Rectangle { width: parent.width * win.trackProgress; height: parent.height; radius: height / 2; color: win.accentSolid }
                    }
                    MouseArea {
                      anchors.fill: parent
                      cursorShape: win.activePlayer && win.activePlayer.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: function(m) {
                        if (!win.activePlayer || !win.activePlayer.canSeek || win.trackLength <= 0) return
                        var ratio = Math.max(0, Math.min(1, m.x / Math.max(1, width)))
                        win.activePlayer.position = ratio * win.trackLength
                        win.trackPos = ratio * win.trackLength
                      }
                    }
                  }

                  Item {
                    width: parent.width
                    implicitHeight: Math.max(tTimeTxt.implicitHeight, trRow.implicitHeight)
                    height: implicitHeight
                    Text {
                      id: tTimeTxt
                      anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim
                      text: win.trackLength > 0 ? (win.formatDuration(win.trackPos) + " / " + win.formatDuration(win.trackLength)) : ""
                    }
                    Row {
                      id: trRow
                      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(5)
                      Rectangle {
                        width: Style.space(28); height: Style.space(24); radius: height / 2
                        color: trPrevM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
                        Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.bodySmall; color: win.fg; text: "󰒮" }
                        MouseArea { id: trPrevM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (win.activePlayer && win.activePlayer.canGoPrevious) win.activePlayer.previous() }
                      }
                      Rectangle {
                        width: Style.space(34); height: Style.space(24); radius: height / 2
                        color: win.isPlaying ? Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.28) : (trPlayM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.10))
                        border.width: win.isPlaying ? Math.max(1, Style.spacing.hairline) : 0; border.color: win.accentSolid
                        Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.bodySmall; color: win.fg; text: win.isPlaying ? "󰏤" : "󰐊" }
                        MouseArea { id: trPlayM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (win.activePlayer && win.activePlayer.canTogglePlaying) win.activePlayer.togglePlaying() }
                      }
                      Rectangle {
                        width: Style.space(28); height: Style.space(24); radius: height / 2
                        color: trNextM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
                        Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.bodySmall; color: win.fg; text: "󰒭" }
                        MouseArea { id: trNextM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (win.activePlayer && win.activePlayer.canGoNext) win.activePlayer.next() }
                      }
                    }
                  }
                }

                Text {
                  visible: !win.activePlayer || win.trackTitle === ""
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim
                  text: win.strings.t("media.idle")
                }

                // Inline PipeWire Output Sink Selector
                Rectangle {
                  width: parent.width
                  height: Style.space(28)
                  radius: win.controlRadius
                  color: sinkBtnMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: win.sinkPickerOpen ? win.accentSolid : win.track

                  Item {
                    anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                    Text {
                      anchors.left: parent.left; anchors.right: sinkChev.left; anchors.rightMargin: Style.space(6)
                      anchors.verticalCenter: parent.verticalCenter
                      elide: Text.ElideRight; textFormat: Text.PlainText
                      font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.fg
                      text: "󰓃 " + (win.host ? win.host.sinkLabel : "")
                    }
                    Text {
                      id: sinkChev
                      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim
                      text: win.sinkPickerOpen ? "▴" : "▾"
                    }
                  }
                  MouseArea {
                    id: sinkBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (win.host && win.host.candidateSinks.length > 1) win.sinkPickerOpen = !win.sinkPickerOpen
                      else if (win.host) win.host.summonBarWidget("omarchy.audio", win.screenName)
                    }
                  }
                }

                Column {
                  visible: win.sinkPickerOpen && !!win.host && win.host.candidateSinks.length > 1
                  width: parent.width
                  spacing: Style.space(4)

                  Repeater {
                    model: win.host ? win.host.candidateSinks : []
                    Rectangle {
                      required property var modelData
                      readonly property bool isDef: !!(win.host && win.host.defaultSink && modelData.id === win.host.defaultSink.id)
                      width: parent.width; height: Style.space(26); radius: win.controlRadius
                      color: isDef ? Style.selectedFillFor(win.fg, win.accent) : (skItemMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent")
                      border.width: Math.max(1, Style.spacing.hairline)
                      border.color: isDef ? win.accentSolid : win.track

                      Text {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight; textFormat: Text.PlainText
                        font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: isDef; color: win.fg
                        text: (isDef ? "● " : "○ ") + win.host._cleanSinkName(modelData.description || modelData.nickname || modelData.name)
                      }
                      MouseArea {
                        id: skItemMouse
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                          win.host.selectAudioSink(modelData)
                          win.sinkPickerOpen = false
                        }
                      }
                    }
                  }
                }
              }
            }

            // 2B. Fat Tactile Control-Center Sliders (Volume + Night Warmth with Mouse Wheel!) + Mic Strip
            BorderSurface {
              width: parent.width
              implicitHeight: slidersCol.implicitHeight + Style.space(22)
              height: implicitHeight
              radius: win.cardRadius
              color: Style.normalFillFor(win.fg, win.accent)
              borderSpec: Border.flat(win.track, Math.max(1, Style.spacing.hairline))

              Column {
                id: slidersCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Style.space(11)
                spacing: Style.space(8)

                // Fat Volume Slider Capsule (click/drag + wheel + right-click mute)
                Rectangle {
                  id: fatVolBox
                  width: parent.width; height: Style.space(34); radius: win.controlRadius; clip: true
                  color: Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: win.host && win.host.volumeMuted ? win.hot : (volArea.containsMouse ? win.accentSolid : win.track)

                  Rectangle {
                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                    width: parent.width * (win.host && !win.host.volumeMuted ? Math.min(1, win.host.volumePct / 100) : 0)
                    color: Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.26)
                    Rectangle {
                      visible: parent.width > 2
                      anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                      width: 2; color: win.accentSolid
                    }
                  }

                  Item {
                    anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                    Text {
                      anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                      color: win.host && win.host.volumeMuted ? win.hot : win.fg
                      text: (win.host && win.host.volumeMuted ? "󰖁 " : "󰕾 ") + win.strings.t("volume")
                    }
                    Text {
                      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                      color: win.host && win.host.volumeMuted ? win.hot : win.fg
                      text: win.host && win.host.volumeMuted ? win.strings.t("muted") : win.strings.t("percent").arg(Commons.I18n.formatNumber(win.host ? win.host.volumePct : 0, 0))
                    }
                  }

                  MouseArea {
                    id: volArea
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.SizeHorCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    function apply(mx) { win.host.setVolume(Math.round(100 * Math.max(0, Math.min(1, mx / Math.max(1, width))))) }
                    onPressed: function(m) {
                      if (m.button === Qt.RightButton) win.host.toggleMute()
                      else apply(m.x)
                    }
                    onPositionChanged: function(m) { if (pressed && (m.buttons & Qt.LeftButton)) apply(m.x) }
                    onWheel: function(w) { win.host.stepVolume(w.angleDelta.y > 0 ? 5 : -5) }
                  }
                }

                // Fat Night Warmth Slider Capsule (click/drag + wheel + right-click toggle)
                Rectangle {
                  id: fatWarmBox
                  readonly property real frac: win.host ? Math.max(0, Math.min(1, (6500 - win.host.nightTempK) / 3700)) : 0
                  width: parent.width; height: Style.space(34); radius: win.controlRadius; clip: true
                  color: Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: warmArea.containsMouse ? win.warm : win.track

                  Rectangle {
                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                    width: parent.width * fatWarmBox.frac
                    color: Qt.rgba(win.warm.r, win.warm.g, win.warm.b, 0.25)
                    Rectangle {
                      visible: parent.width > 2
                      anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                      width: 2; color: win.warm
                    }
                  }

                  Item {
                    anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                    Text {
                      anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                      color: win.host && win.host.nightLightActive ? win.warm : win.fg
                      text: "󰔎 " + win.strings.t("warmth")
                    }
                    Text {
                      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: win.fg
                      text: Commons.I18n.formatNumber(win.host ? win.host.nightTempK : 6500, 0) + "K"
                    }
                  }

                  MouseArea {
                    id: warmArea
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.SizeHorCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    function apply(mx) { win.host.setNightWarmthPct(Math.round(100 * Math.max(0, Math.min(1, mx / Math.max(1, width))))) }
                    onPressed: function(m) {
                      if (m.button === Qt.RightButton) win.host.toggleNightLight()
                      else apply(m.x)
                    }
                    onPositionChanged: function(m) { if (pressed && (m.buttons & Qt.LeftButton)) apply(m.x) }
                    onWheel: function(w) {
                      var curPct = Math.round(fatWarmBox.frac * 100)
                      win.host.setNightWarmthPct(curPct + (w.angleDelta.y > 0 ? 6 : -6))
                    }
                  }
                }

                // Dedicated PipeWire Mic Mute Strip
                Rectangle {
                  width: parent.width
                  height: Style.space(32)
                  radius: win.controlRadius
                  color: win.host && win.host.micMuted
                    ? Qt.rgba(win.hot.r, win.hot.g, win.hot.b, 0.16)
                    : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.05)
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: win.host && win.host.micMuted ? win.hot : win.track

                  Item {
                    anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(7)
                    Text {
                      anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: !!(win.host && win.host.micMuted)
                      color: win.host && win.host.micMuted ? win.hot : win.fg
                      text: win.host && win.host.micMuted ? ("󰍭 " + win.strings.t("mic.muted")) : ("󰍬 " + win.strings.t("mic.live"))
                    }
                    Rectangle {
                      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      width: micActTxt.implicitWidth + Style.space(14); height: Style.space(22); radius: height / 2
                      color: micStripM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.10)
                      Text {
                        id: micActTxt; anchors.centerIn: parent; textFormat: Text.PlainText
                        font.family: win.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); font.bold: true
                        color: win.host && win.host.micMuted ? win.hot : win.fg
                        text: win.host && win.host.micMuted ? win.strings.t("mic.unmute") : win.strings.t("mic.mute")
                      }
                      MouseArea { id: micStripM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.host.toggleMicMute() }
                    }
                  }
                }
              }
            }

            // 2C. Superwhisper Quick Dictation Card (single source of truth — zero duplicate in DECK!)
            BorderSurface {
              width: parent.width
              implicitHeight: Style.space(52)
              height: implicitHeight
              radius: win.cardRadius
              color: Style.normalFillFor(win.fg, win.accent)
              borderSpec: Border.flat(win.host && win.host.voiceActive ? win.warm : win.track, Math.max(1, Style.spacing.hairline))

              Item {
                anchors.fill: parent; anchors.leftMargin: Style.space(11); anchors.rightMargin: Style.space(9)
                Column {
                  anchors.left: parent.left; anchors.right: swPillBtn.left; anchors.rightMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)
                  Text {
                    width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                    font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                    color: win.host && win.host.voiceActive ? win.warm : win.fg
                    text: "󰍬 Superwhisper"
                  }
                  Text {
                    width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                    font.family: win.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: win.dim
                    text: win.host && win.host.voiceActive ? win.strings.t("voice.listening") : win.strings.t("voice.ready")
                  }
                }
                Rectangle {
                  id: swPillBtn
                  anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                  width: swPillTxt.implicitWidth + Style.space(16); height: Style.space(26); radius: height / 2
                  color: win.host && win.host.voiceActive
                    ? Qt.rgba(win.warm.r, win.warm.g, win.warm.b, 0.24)
                    : (swPillM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.08))
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: win.host && win.host.voiceActive ? win.warm : win.track
                  Text {
                    id: swPillTxt; anchors.centerIn: parent; textFormat: Text.PlainText
                    font.family: win.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); font.bold: true
                    color: win.host && win.host.voiceActive ? win.warm : win.fg
                    text: win.host && win.host.voiceActive ? win.strings.t("flow.stop") : win.strings.t("voice.dictate")
                  }
                  MouseArea { id: swPillM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.host.toggleVoiceDictation() }
                }
              }
            }
          }
        }

        // Hairline divider between Context Column and Right Active Stage
        Rectangle {
          id: ctxSep
          anchors.left: ctxFlick.right
          anchors.leftMargin: Style.space(12)
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Math.max(1, Style.spacing.hairline)
          color: win.track
        }

        // Right Active Stage (4 views + Settings Sheet inside DeckTabs.qml)
        Flickable {
          id: bodyFlick
          anchors.left: ctxSep.right
          anchors.leftMargin: Style.space(12)
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          contentWidth: width
          contentHeight: deckTabs.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          WheelScroll { flickable: bodyFlick }

          DeckTabs {
            id: deckTabs
            width: bodyFlick.width
            win: win
            host: win.host
            strings: win.strings
          }
        }
      }

      Text {
        id: kbdFooter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        font.family: win.fontFamily
        font.pixelSize: Math.max(10, Style.font.caption - 1)
        color: Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.42)
        elide: Text.ElideRight
        text: win.strings.t("kbdHint")
      }
    }
  }

  // ==================== FLOATING OMARCHY TOOLTIP PILL ====================
  BorderSurface {
    id: tipPill
    z: 50
    visible: win.showTip
    readonly property var targetObj: win.host ? win.host.tooltipTarget : null
    readonly property point targetPos: {
      var _t = win.host ? win.host.tooltipText : ""
      var _e = win.expanded
      if (!targetObj || !win.contentItem || typeof targetObj.mapToItem !== "function")
        return Qt.point(islandCluster.x + island.x + island.width / 2, islandCluster.y + island.height)
      try {
        return targetObj.mapToItem(win.contentItem, targetObj.width / 2, win.edge !== "bottom" ? targetObj.height : 0)
      } catch (e) {
        return Qt.point(islandCluster.x + island.x + island.width / 2, islandCluster.y + island.height)
      }
    }
    x: Math.max(Style.space(8), Math.min(win.width - width - Style.space(8), Math.round(targetPos.x - width / 2)))
    y: {
      if (!win.expanded) {
        return win.edge !== "bottom"
          ? Math.round(islandCluster.y + islandCluster.height + Style.space(6))
          : Math.round(islandCluster.y - height - Style.space(6))
      }
      var below = Math.round(targetPos.y + Style.space(8))
      if (below + height <= win.height - Style.space(8)) return below
      return Math.max(Style.space(8), Math.round(targetPos.y - height - Style.space(36)))
    }
    readonly property real maxTipW: Math.min(Style.space(420), win.maxExpandedW)
    width: Math.min(maxTipW, tipLbl.implicitWidth + Style.space(20))
    height: tipLbl.implicitHeight + Style.space(12)
    radius: Math.round(height / 2)
    color: Qt.rgba(win.bg.r, win.bg.g, win.bg.b, 0.97)
    borderSpec: Border.flat(Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.36), Math.max(1, Style.spacing.hairline))

    Text {
      id: tipLbl
      anchors.centerIn: parent
      width: Math.min(implicitWidth, tipPill.maxTipW - Style.space(20))
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      maximumLineCount: 3
      elide: Text.ElideRight
      horizontalAlignment: Text.AlignHCenter
      font.family: win.fontFamily
      font.pixelSize: Style.font.caption
      color: win.fg
      text: win.host ? win.host.tooltipText : ""
    }
  }
}
