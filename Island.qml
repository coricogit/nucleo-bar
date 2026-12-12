import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One island per screen. This window holds the island's state (workspaces,
// media, clock, the satellite's slots, geometry) and its keys; what you see
// lives in Capsule.qml (the pill on the bar), Satellite.qml (the pill beside
// it) and CommandCenter.qml (what a click opens), which read it as win.*.
PanelWindow {
  id: win

  required property var targetScreen
  required property var host
  required property var strings
  screen: targetScreen
  // The window itself, for the modules (Capsule, Satellite, CommandCenter),
  // which read its state as win.*.
  readonly property var self: win
  // The deck inside the command center, which the key handling here drives.
  property alias deckTabs: expandedCard.deck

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
  // Barra spans the whole screen, like Omarchy's own bar.
  readonly property int railTargetW: targetScreen ? targetScreen.width - edgePad * 2 : Style.space(1920)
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
    spacing: win.showSatellite && !win.useRailLayout ? Style.space(8) : 0
    opacity: win.expanded ? 0 : 1
    scale: win.expanded ? 0.96 : 1.0
    visible: !win.expanded || opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // -------------------- ORBITA FLUID DYNAMIC ISLAND PILL (zero corner reticles!) --------------------
    Capsule {
      id: island
      win: self
    }

    // -------------------- MULTI-SLOT MAGNETIC SATELLITE PILL (MITOSIS: up to 2 simultaneous live states) --------------------
    Satellite {
      win: self
      capsule: island
    }
  }

  // ==================== EXPANDED ORBITA SQUIRCLE COMMAND CENTER (CLEAN 2-COLUMN LAYOUT) ====================
  CommandCenter {
    id: expandedCard
    win: self
    catcher: dismissCatcher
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
