import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Núcleo Bar v5.0 — MONOLITH // OXIDE Unified Command Center (Fusion A + C).
// Top bar switches cleanly between Precision Rail (C) and Centered Monolith (A)
// with zero hover jumps and clean scale+opacity Command Deck expansion.
// Expanded Command Deck fuses C's vertical icon rail & persistent bottom hardware
// dock with A's persistent left context column + 5-view stage (DECK · PLUGINS ·
// FLOW · HW · CMD).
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
      if (host && host.activeTab === "cmd") Qt.callLater(deckTabs.focusCommandInput)
      else Qt.callLater(focusDismiss)
    } else {
      focusPrimeTimer.stop()
      _focusPrimed = false
      sinkPickerOpen = false
      deckTabs.clearCommandInput()
    }
  }

  // Omarchy live theme tokens
  readonly property color bg: Commons.Color.popups.background
  readonly property color fg: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color accentSolid: accent.hslSaturation > 0.15 ? accent : fg
  readonly property color dim: Qt.rgba(fg.r, fg.g, fg.b, 0.56)
  readonly property color track: Qt.rgba(fg.r, fg.g, fg.b, 0.14)
  readonly property color hot: Commons.Color.urgent.hslSaturation > 0.15 ? Commons.Color.urgent : "#e5484d"
  readonly property color warm: "#e5a93c"
  readonly property string fontFamily: (host && host.fontFamily) || Style.font.family
  // Active mode color, taken from the theme's semantic palette (accent/urgent/warning/foreground)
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
      Hyprland.dispatch("o.workspaces.focus(" + slotOf(id) + ", \"" + screenName + "\")")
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
    Quickshell.execDetached(["bash", "-lc", cmd])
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

  // ---------- Live MPRIS player + progress + track-change flash ----------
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

  // ---------- Satellite Pill & Flash state ----------
  readonly property bool anyEphemeralFlash: !!host && (host.volumeFlash || host.flashActive || win.trackFlash)
  readonly property bool highLoadAlert: !!host && (host.cpuPct >= 85 || host.gpuPct >= 90)
  readonly property string satelliteKind: {
    if (win.expanded || !host) return ""
    if (host.recordingActive) return "rec"
    if (host.voiceActive) return "voice"
    if (host.pomoRunning) return "timer"
    if (host.turboActive) return "turbo"
    if (highLoadAlert) return "load"
    return ""
  }
  readonly property bool showSatellite: satelliteKind !== ""
  readonly property bool showCompactApp: !anyEphemeralFlash && !isPlaying && activeApp !== ""
    && (!isFullIsland || !host || host.compactUserPlugins.length < 4 || useRailLayout)
  readonly property bool showTip: !!host && host.tooltipText !== "" && host.tooltipScreen === screenName

  // ---------- Window geometry ----------
  readonly property int compactH: host ? host.compactHeight : Style.space(32)
  readonly property int edgePad: host ? host.edgeMargin : Style.space(6)
  readonly property int reservedH: compactH + edgePad * 2
  readonly property int maxCompactW: targetScreen ? Math.max(Style.space(320), Math.round(targetScreen.width * 0.84)) : Style.space(980)
  readonly property bool useRailLayout: isFullIsland && !!host && host.barStyle === "rail" && maxCompactW >= Style.space(760)
  readonly property int railTargetW: Math.min(maxCompactW, Style.space(960))
  readonly property int maxExpandedW: Math.min(targetScreen ? Math.max(Style.space(640), targetScreen.width - Style.space(48)) : Style.space(960), Style.space(960))
  readonly property int maxExpandedH: targetScreen ? Math.max(Style.space(480), targetScreen.height - Style.space(64)) : Style.space(860)

  readonly property string sysBadgeText: {
    if (!host || !host.activeMode) return "SYS//05"
    if (host.activeMode === "deep") return "DEEP"
    if (host.activeMode === "gaming") return "GAME"
    if (host.activeMode === "call") return "CALL"
    if (host.activeMode === "chill") return "CHILL"
    var nm = host.modeName(host.activeMode)
    return nm ? nm.toUpperCase().slice(0, 8) : "SYS//05"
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
        ? Qt.rgba(bg.r, bg.g, bg.b, isFullIsland ? 0.44 : 0.30)
        : Qt.rgba(bg.r, bg.g, bg.b, isFullIsland ? 1.0 : 0.82))
  readonly property color satelliteFill: isTransparentBar
    ? Qt.rgba(bg.r, bg.g, bg.b, 0.78)
    : (isGlassyBar ? Qt.rgba(bg.r, bg.g, bg.b, 0.48) : Qt.rgba(bg.r, bg.g, bg.b, 1.0))
  readonly property color expandedFill: isGlassyBar
    ? Qt.rgba(bg.r, bg.g, bg.b, 0.72)
    : (isTransparentBar ? Qt.rgba(bg.r, bg.g, bg.b, 0.94) : Qt.rgba(bg.r, bg.g, bg.b, 0.99))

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
    : (reservedH + Style.space(84))

  Component.onCompleted: {
    if (host && screenName) host.registerAnchor(screenName, widgetAnchor)
    readWorkspaceMode()
    syncTrackPos()
  }
  Component.onDestruction: {
    if (host && screenName) host.unregisterAnchor(screenName, widgetAnchor)
  }

  // Fullscreen click-outside & keyboard controller when expanded
  Item {
    id: dismissCatcher
    anchors.fill: parent
    focus: win.expanded

    Keys.onPressed: function(event) {
      if (!win.expanded || !win.host) return
      if (event.key === Qt.Key_Escape) {
        win.host.collapseAll(); event.accepted = true
      } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
        var order = ["deck", "plugins", "flow", "hw", "cmd"]
        var dir = (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)) ? -1 : 1
        var cur = order.indexOf(win.host.activeTab)
        var nextTab = order[((cur < 0 ? 0 : cur) + dir + order.length) % order.length]
        win.host.activeTab = nextTab
        if (nextTab === "cmd") Qt.callLater(deckTabs.focusCommandInput)
        event.accepted = true
      } else if (event.key === Qt.Key_Slash) {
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

  // Centered anchor under the top bar for on-demand plugin panels
  Item {
    id: widgetAnchor
    width: 1
    height: 1
    x: Math.round(islandCluster.x + island.x + island.width / 2)
    y: win.edge !== "bottom" ? Math.round(islandCluster.y + island.height) : Math.round(islandCluster.y)
  }

  // ==================== CLUSTER: TOP BAR (RAIL OR MONOLITH) + MAGNETIC SATELLITE PILL ====================
  Row {
    id: islandCluster
    LayoutMirroring.enabled: Commons.I18n.rightToLeft
    LayoutMirroring.childrenInherit: true

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: win.edge !== "bottom" ? parent.top : undefined
    anchors.bottom: win.edge === "bottom" ? parent.bottom : undefined
    anchors.topMargin: win.edge !== "bottom" ? win.edgePad : 0
    anchors.bottomMargin: win.edge === "bottom" ? win.edgePad : 0
    spacing: win.showSatellite ? Style.space(8) : 0
    opacity: win.expanded ? 0 : 1
    visible: !win.expanded || opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

    // -------------------- COMPACT BAR (Precision Rail C or Monolith A — zero hover jumps!) --------------------
    BorderSurface {
      id: island

      readonly property real monolithW: Math.min(win.maxCompactW, Math.max(Style.space(190), compactRow.naturalContentW + Style.space(26)))
      readonly property bool alertBorder: !!win.host && (win.host.recordingActive || (win.host.flashActive && win.host.flashUrgent))

      width: win.useRailLayout && !win.anyEphemeralFlash ? win.railTargetW : monolithW
      height: win.compactH
      clip: true
      radius: Style.cornerRadius
      color: win.compactBarFill
      borderSpec: Border.flat(
        alertBorder
          ? Qt.rgba(win.hot.r, win.hot.g, win.hot.b, 0.88)
          : win.modeOn
          ? Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, islandHover.hovered ? 0.85 : 0.6)
          : (win.isTransparentBar
              ? (islandHover.hovered ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.36) : "transparent")
              : (win.isGlassyBar
                  ? (islandHover.hovered ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.70) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.38))
                  : (islandHover.hovered ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.62) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.32)))),
        Math.max(1, Style.spacing.hairline)
      )

      HoverHandler { id: islandHover }

      // Precision Corner Reticles (┌ ┐ └ ┘)
      Item {
        z: 6
        anchors.fill: parent
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        readonly property color reticleColor: island.alertBorder ? win.hot : win.modeTint
        Behavior on reticleColor { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        readonly property real reticleOpacity: island.alertBorder
          ? 0.95
          : (win.isTransparentBar
              ? (islandHover.hovered ? 0.85 : 0.0)
              : (islandHover.hovered ? 0.95 : (win.isGlassyBar ? 0.78 : 0.65)))
        readonly property int reticleLen: Style.space(8)
        readonly property int reticleThick: Math.max(2, Style.space(2))

        Rectangle { anchors.left: parent.left; anchors.top: parent.top; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: parent.reticleOpacity }
        Rectangle { anchors.left: parent.left; anchors.top: parent.top; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: parent.reticleOpacity }
        Rectangle { anchors.right: parent.right; anchors.top: parent.top; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: parent.reticleOpacity }
        Rectangle { anchors.right: parent.right; anchors.top: parent.top; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: parent.reticleOpacity }
        Rectangle { anchors.left: parent.left; anchors.bottom: parent.bottom; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: parent.reticleOpacity }
        Rectangle { anchors.left: parent.left; anchors.bottom: parent.bottom; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: parent.reticleOpacity }
        Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: parent.reticleOpacity }
        Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: parent.reticleOpacity }
      }

      // 2px MPRIS progress hairline along bottom edge
      Rectangle {
        z: 5
        visible: !win.expanded && win.isPlaying && win.trackLength > 0 && !win.host.volumeFlash
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        height: Math.max(2, Style.space(2))
        width: Math.round(parent.width * win.trackProgress)
        color: win.accentSolid
        Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
      }

      // Compact background click & scroll
      MouseArea {
        anchors.fill: parent
        enabled: !win.expanded
        z: 0
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
          if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) win.host.toggleMute()
          else win.host.toggleExpand(win.screenName)
        }
        onWheel: function(wheel) {
          if (wheel.angleDelta.y > 0) win.host.stepVolume(5)
          else if (wheel.angleDelta.y < 0) win.host.stepVolume(-5)
        }
      }

      // -------------------- COMPACT CONTENT (SINGLE WIDGET INSTANCE TREE FOR BOTH RAIL & MONOLITH!) --------------------
      Row {
        id: compactRow
        z: 1
        anchors.centerIn: parent
        spacing: 0

        readonly property real naturalContentW: win.anyEphemeralFlash
          ? (volFlashRow.visible ? volFlashRow.implicitWidth : (actFlashRow.visible ? actFlashRow.implicitWidth : trackFlashRow.implicitWidth))
          : (leftZone.implicitWidth + centerZone.implicitWidth + rightZone.implicitWidth + Style.space(18) * 2)
        readonly property real innerRailW: Math.max(0, island.width - Style.space(26))
        readonly property real railExtraW: Math.max(0, innerRailW - (leftZone.implicitWidth + centerZone.implicitWidth + rightZone.implicitWidth))

        // === FLASH 1: VOLUME OSD ===
        Row {
          id: volFlashRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)
          visible: !!win.host && win.host.volumeFlash

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body
            color: win.host.volumeMuted ? win.hot : win.fg
            text: win.host.volumeMuted ? "󰖁" : (win.host.volumePct > 50 ? "󰕾" : "󰖀")
          }
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(104); height: Math.max(4, Style.space(4)); radius: Style.cornerRadius; color: win.track
            Rectangle {
              width: parent.width * Math.min(1, win.host.volumePct / 100); height: parent.height; radius: Style.cornerRadius
              color: win.host.volumeMuted ? win.hot : win.accentSolid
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
          spacing: Style.space(6)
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
            elide: Text.ElideRight; width: Math.min(implicitWidth, Style.space(240))
            text: win.host.flashText
          }
        }

        // === FLASH 3: TRACK CHANGE ===
        Row {
          id: trackFlashRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)
          visible: !win.host.volumeFlash && !win.host.flashActive && win.trackFlash && win.trackTitle !== ""

          Rectangle {
            visible: win.hasValidArt
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(18); height: Style.space(18); radius: Style.cornerRadius; color: win.track; clip: true
            Image { anchors.fill: parent; source: win.hasValidArt ? win.trackArt : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: true }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
            color: win.fg; elide: Text.ElideRight; width: Math.min(implicitWidth, Style.space(180))
            text: win.trackTitle
          }
          Text {
            visible: win.trackArtist !== ""
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
            color: win.dim; elide: Text.ElideRight; width: Math.min(implicitWidth, Style.space(100))
            text: "· " + win.trackArtist
          }
        }

        // === ZONE 1 (LEFT): SYS/MODE TAG + WORKSPACES ===
        Row {
          id: leftZone
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)
          visible: !win.anyEphemeralFlash

          Rectangle {
            visible: win.isFullIsland
            anchors.verticalCenter: parent.verticalCenter
            width: sysTagTxt.implicitWidth + Style.space(10)
            height: Math.max(Style.space(19), win.compactH - Style.space(10))
            radius: Style.cornerRadius
            color: Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, win.modeOn ? 0.2 : 0.14)
            border.width: Math.max(1, Style.spacing.hairline)
            border.color: Qt.rgba(win.modeTint.r, win.modeTint.g, win.modeTint.b, win.modeOn ? 0.7 : 0.45)

            Text {
              id: sysTagTxt
              anchors.centerIn: parent
              textFormat: Text.PlainText
              font.family: win.fontFamily
              font.pixelSize: Style.font.caption - 1
              font.bold: true
              color: win.modeTint
              text: (win.host && win.host.autoModeSource !== "" && win.host.autoModeSource === win.host.activeMode ? "A·" : "") + win.sysBadgeText
            }
          }

          Rectangle {
            visible: !win.isFullIsland && win.modeOn
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(7); height: width
            radius: Style.cornerRadius > 0 ? width / 2 : 0
            color: win.modeTint
          }

          Row {
            id: compactWsRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Repeater {
              model: win.workspaces
              Rectangle {
                id: wsPill
                required property var modelData
                width: Math.max(Style.space(19), wsTxt.implicitWidth + Style.space(8))
                height: Math.max(Style.space(19), win.compactH - Style.space(9))
                radius: Style.cornerRadius
                color: wsPill.modelData.active
                  ? Style.selectedFillFor(win.fg, win.accent)
                  : (wsMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent")
                border.width: wsPill.modelData.active ? Math.max(1, Style.spacing.hairline) : 0
                border.color: Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.58)

                Text {
                  id: wsTxt
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: wsPill.modelData.active ? win.modeGlyph(win.activeMode) : wsPill.modelData.label
                  font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: wsPill.modelData.active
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

        // Dynamic Spacer Left (pushes zones apart in Rail mode; collapses cleanly when centerZone is empty in Monolith mode)
        Item {
          id: leftSpacer
          visible: !win.anyEphemeralFlash && (win.useRailLayout || centerZone.implicitWidth > 0)
          anchors.verticalCenter: parent.verticalCenter
          width: win.useRailLayout
            ? Math.max(Style.space(12), Math.floor(compactRow.railExtraW / 2))
            : (centerZone.implicitWidth > 0 ? Style.space(17) : 0)
          height: win.compactH
          Rectangle {
            visible: !win.useRailLayout && centerZone.implicitWidth > 0
            anchors.centerIn: parent
            width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.44; color: win.track
          }
        }

        // === ZONE 2 (CENTER): MEDIA / APP + INLINE TELEMETRY (IN RAIL MODE) + STATUS WIDGETS ===
        Row {
          id: centerZone
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)
          visible: !win.anyEphemeralFlash

          Item {
            id: compactMediaZone
            visible: win.isPlaying && win.trackTitle !== ""
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: compactMediaRow.implicitWidth
            implicitHeight: win.compactH
            width: implicitWidth
            height: implicitHeight

            Row {
              id: compactMediaRow
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              Rectangle {
                visible: win.hasValidArt
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(18); height: Style.space(18); radius: Style.cornerRadius; color: win.track; clip: true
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
                    radius: Style.cornerRadius > 0 ? width / 2 : 0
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
                width: Math.min(implicitWidth, win.useRailLayout ? Style.space(132) : Style.space(112))
                text: win.trackTitle
              }
            }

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

          Text {
            visible: win.showCompactApp
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
            color: win.dim; text: win.activeApp
          }

          // Inline Precision Telemetry Ticker (shown in Precision Rail mode on wide displays)
          Row {
            visible: win.useRailLayout && island.width >= Style.space(840) && !!win.host
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(7)

            Rectangle {
              visible: win.isPlaying || win.showCompactApp
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.42; color: win.track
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
              width: Style.space(30); height: Style.space(12)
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
            Sparkline {
              visible: !!win.host && win.host.gpuPct >= 0
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(30); height: Style.space(12)
              samples: win.host ? win.host.gpuHistory : []
              strokeColor: win.gpuHot ? win.hot : win.dim
              fillColor: "transparent"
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
          width: win.useRailLayout ? Math.max(Style.space(12), compactRow.railExtraW - leftSpacer.width) : Style.space(17)
          height: win.compactH
          Rectangle {
            visible: !win.useRailLayout && (centerZone.implicitWidth > 0 || leftZone.implicitWidth > 0)
            anchors.centerIn: parent
            width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.44; color: win.track
          }
        }

        // === ZONE 3 (RIGHT): PINNED PLUGINS + MIC MUTE + STATUS + CLOCK + CHEVRON ===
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
            visible: win.isFullIsland && compactPluginsRow.implicitWidth > 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.44; color: win.track
          }

          // Quick Mic Mute Pill (click toggles PipeWire default source mute directly!)
          Rectangle {
            id: compactMicBtn
            visible: win.isFullIsland && !!win.host
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(22); height: Style.space(22)
            radius: Style.cornerRadius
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
            visible: !!win.host && win.host.volumeMuted
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.hot
            text: "󰖁"
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body; font.bold: true; color: win.fg
            text: win.compactTimeText
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
            color: islandHover.hovered ? win.accentSolid : win.dim
            text: win.edge === "bottom" ? "▴" : "▾"
          }
        }
      }
    }

    // -------------------- DETACHED MAGNETIC SATELLITE PILL (REC · VOICE · POMODORO · HIGH LOAD) --------------------
    BorderSurface {
      id: satellitePill
      visible: win.showSatellite
      anchors.verticalCenter: island.verticalCenter
      width: win.showSatellite ? satRow.implicitWidth + Style.space(18) : 0
      height: win.compactH
      clip: true
      radius: Style.cornerRadius
      color: win.satelliteFill
      readonly property color kindColor: (win.satelliteKind === "rec" || win.satelliteKind === "load")
        ? win.hot
        : (win.satelliteKind === "voice" ? Commons.Color.warning
          : (win.satelliteKind === "turbo" ? win.host.modeColor("gaming") : win.modeTint))
      readonly property bool showRing: win.satelliteKind === "turbo" || win.satelliteKind === "timer"
      readonly property real ringProgress: win.satelliteKind === "turbo"
        ? (win.host ? win.host.turboFrac : 0)
        : (win.host && win.host.pomoPresetSec > 0 ? win.host.pomoSeconds / Math.max(win.host.pomoSeconds, win.host.pomoPresetSec) : 0)
      borderSpec: Border.flat(
        Qt.rgba(kindColor.r, kindColor.g, kindColor.b, showRing ? 0.7 : 1.0),
        Math.max(1, Style.spacing.hairline)
      )

      Row {
        id: satRow
        anchors.centerIn: parent
        spacing: Style.space(6)

        Ring {
          visible: satellitePill.showRing
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(15); height: width
          thickness: Math.max(2, Style.space(2))
          progress: satellitePill.ringProgress
          trackColor: win.track
          fillColor: satellitePill.kindColor
        }

        Rectangle {
          id: satDot
          visible: !satellitePill.showRing
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(7); height: Style.space(7)
          radius: Style.cornerRadius > 0 ? width / 2 : 0
          color: satellitePill.kindColor
          SequentialAnimation on opacity {
            running: satDot.visible && win.visible && !win.underFullscreen && win.showSatellite && !Style.reduceMotion
            loops: Animation.Infinite
            onRunningChanged: if (!running) satDot.opacity = 1.0
            NumberAnimation { to: 0.25; duration: Style.duration(550); easing.type: Easing.OutCubic }
            NumberAnimation { to: 1.0; duration: Style.duration(550); easing.type: Easing.OutCubic }
          }
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          font.family: win.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          color: (win.satelliteKind === "rec" || win.satelliteKind === "load")
            ? win.hot
            : (win.satelliteKind === "voice" ? Commons.Color.warning : win.fg)
          text: win.satelliteKind === "rec"
            ? (win.strings.t("rec") + " " + win.formatDuration(win.host ? win.host.recordingSeconds : 0))
            : (win.satelliteKind === "voice"
              ? ("󰍬 " + win.strings.t("voice.listening"))
              : (win.satelliteKind === "load"
                ? (win.host && win.host.gpuPct >= 90
                    ? ("󰓅 GPU " + Commons.I18n.formatNumber(win.host.gpuPct, 0) + "%")
                    : ("󰓅 CPU " + Commons.I18n.formatNumber(win.host ? win.host.cpuPct : 0, 0) + "%"))
                : (win.satelliteKind === "turbo"
                  ? ("Turbo " + (win.host.turboUntil > 0
                      ? (win.host.turboSecondsLeft >= 60
                          ? win.strings.t("dur.m").arg(Commons.I18n.formatNumber(Math.ceil(win.host.turboSecondsLeft / 60), 0))
                          : win.formatDuration(win.host.turboSecondsLeft))
                      : "∞"))
                  : ((win.host && win.host.pomoPhase === "break" ? "󰅶 " : "󰔟 ") + win.formatDuration(win.host ? win.host.pomoSeconds : 0)))))
        }
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: function(mouse) {
          if (win.satelliteKind === "turbo" && mouse.button === Qt.RightButton) { win.host.cycleTurboMinutes(); return }
          if (win.satelliteKind === "turbo") win.host.toggleExpand(win.screenName, "deck")
          else if (win.satelliteKind === "rec") win.host.stopRecording()
          else if (win.satelliteKind === "voice") win.host.toggleVoiceDictation()
          else if (win.satelliteKind === "load") win.host.toggleExpand(win.screenName, "deck")
          else win.host.toggleExpand(win.screenName, "flow")
        }
      }
    }
  }

  // ==================== EXPANDED MONOLITH // OXIDE COMMAND DECK (scale+fade, ZERO stretch!) ====================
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

    readonly property real leftSideH: Math.max(vRailCol.implicitHeight, ctxCol.implicitHeight)
    readonly property real rightSideH: stageHdr.implicitHeight + Style.space(10) + deckTabs.implicitHeight
    readonly property real expandedContentH: Math.max(leftSideH, rightSideH)
      + Style.space(12) + hwDockSep.height + Style.space(10) + hwDockRow.height
      + Style.space(8) + kbdFooter.implicitHeight + expandedRoot.anchors.margins * 2 + Style.space(6)

    width: win.maxExpandedW
    height: Math.min(win.maxExpandedH, expandedContentH)
    clip: true
    radius: Style.cornerRadius
    color: win.expandedFill
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(2, Style.space(2)))

    visible: win.expanded || opacity > 0.01
    opacity: win.expanded ? 1 : 0
    scale: win.expanded ? 1 : 0.96
    transformOrigin: win.edge === "bottom" ? Item.Bottom : Item.Top

    Behavior on opacity {
      NumberAnimation { duration: Style.duration(win.expanded ? 175 : 110); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(win.expanded ? 175 : 110); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }
    Behavior on height {
      enabled: win.expanded && expandedCard.opacity > 0.95
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
    }

    // Absorb internal clicks so dismissCatcher never fires on panel clicks
    MouseArea { anchors.fill: parent; enabled: win.expanded; z: -1 }

    // Precision Corner Reticles (┌ ┐ └ ┘)
    Item {
      z: 6
      anchors.fill: parent
      LayoutMirroring.enabled: false
      LayoutMirroring.childrenInherit: true

      readonly property color reticleColor: win.accentSolid
      readonly property int reticleLen: Style.space(9)
      readonly property int reticleThick: Math.max(2, Style.space(2))

      Rectangle { anchors.left: parent.left; anchors.top: parent.top; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: 0.95 }
      Rectangle { anchors.left: parent.left; anchors.top: parent.top; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: 0.95 }
      Rectangle { anchors.right: parent.right; anchors.top: parent.top; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: 0.95 }
      Rectangle { anchors.right: parent.right; anchors.top: parent.top; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: 0.95 }
      Rectangle { anchors.left: parent.left; anchors.bottom: parent.bottom; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: 0.95 }
      Rectangle { anchors.left: parent.left; anchors.bottom: parent.bottom; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: 0.95 }
      Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.reticleLen; height: parent.reticleThick; color: parent.reticleColor; opacity: 0.95 }
      Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: parent.reticleThick; height: parent.reticleLen; color: parent.reticleColor; opacity: 0.95 }
    }

    Item {
      id: expandedRoot
      anchors.fill: parent
      anchors.margins: Style.space(16)

      // ---------- MAIN 3-COLUMN FUSION BODY: VERTICAL RAIL (C) + PERSISTENT LEFT CONTEXT (A) + ACTIVE STAGE ----------
      Item {
        id: mainBody
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: hwDockSep.top
        anchors.bottomMargin: Style.space(12)

        // 1. Far-left Vertical Icon Rail (Cyber-Oxide C)
        Item {
          id: vRailWrap
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Style.space(46)

          Column {
            id: vRailCol
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Style.space(6)

            Repeater {
              model: [
                { id: "deck",    glyph: "◈", tip: win.strings.t("tab.deck"),    badge: "" },
                { id: "plugins", glyph: "⬡", tip: win.strings.t("tab.plugins"), badge: win.host ? Commons.I18n.formatNumber(win.host.compactUserPlugins.length, 0) : "" },
                { id: "flow",    glyph: "◎", tip: win.strings.t("tab.flow"),    badge: win.host && win.host.recentNotifications.length > 0 ? Commons.I18n.formatNumber(win.host.recentNotifications.length, 0) : "" },
                { id: "hw",      glyph: "󰾰", tip: win.strings.t("tab.hw"),      badge: "" },
                { id: "cmd",     glyph: "⌘", tip: win.strings.t("tab.cmd"),     badge: "" }
              ]

              Rectangle {
                id: railTabBtn
                required property var modelData
                readonly property bool isCurrent: !!win.host && win.host.activeTab === modelData.id
                width: Style.space(42)
                height: Style.space(42)
                radius: Style.cornerRadius
                color: isCurrent
                  ? Style.selectedFillFor(win.fg, win.accent)
                  : (rtMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Style.normalFillFor(win.fg, win.accent))
                border.width: Math.max(1, Style.spacing.hairline)
                border.color: isCurrent ? win.accentSolid : win.track

                Rectangle {
                  visible: railTabBtn.isCurrent
                  anchors.left: parent.left
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  anchors.topMargin: Style.space(6)
                  anchors.bottomMargin: Style.space(6)
                  width: Math.max(3, Style.space(3))
                  color: win.accentSolid
                }

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  font.family: win.fontFamily
                  font.pixelSize: Style.font.title
                  color: railTabBtn.isCurrent ? win.fg : win.dim
                  text: railTabBtn.modelData.glyph
                }

                Text {
                  visible: railTabBtn.modelData.badge !== ""
                  anchors.right: parent.right
                  anchors.top: parent.top
                  anchors.rightMargin: Style.space(3)
                  anchors.topMargin: Style.space(2)
                  textFormat: Text.PlainText
                  font.family: win.fontFamily
                  font.pixelSize: Math.max(9, Style.font.caption - 2)
                  font.bold: true
                  color: win.accentSolid
                  text: railTabBtn.modelData.badge
                }

                MouseArea {
                  id: rtMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: if (win.host) win.host.showTooltip(railTabBtn, railTabBtn.modelData.tip)
                  onExited: if (win.host) win.host.hideTooltip(railTabBtn)
                  onClicked: {
                    win.host.activeTab = railTabBtn.modelData.id
                    if (railTabBtn.modelData.id === "cmd") Qt.callLater(deckTabs.focusCommandInput)
                    else Qt.callLater(win.focusDismiss)
                  }
                }
              }
            }
          }

          // Bottom Rail Utilities: Background (Opaque/Glassy/Transparent), Bar Style, Omarchy Menu, Close
          Column {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Style.space(5)

            Button {
              width: Style.space(42); height: Style.space(34)
              foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.body
              bordered: true; selected: win.isGlassyBar
              horizontalPadding: 0; verticalPadding: 0
              text: win.isTransparentBar ? "󰂷" : (win.isGlassyBar ? "󰂵" : "󰂴")
              tooltipText: win.strings.t("bg.cycleTip").arg(
                win.strings.t(win.isTransparentBar ? "bg.transparent" : (win.isGlassyBar ? "bg.glassy" : "bg.opaque"))
              )
              onClicked: win.host.cycleBarBackground()
            }
            Button {
              id: barStyleBtn
              width: Style.space(42); height: Style.space(34)
              foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.body
              bordered: true; selected: !!win.host && win.host.barStyle === "rail"
              horizontalPadding: 0; verticalPadding: 0
              text: win.host && win.host.barStyle === "rail" ? "󰕰" : "󰀻"
              tooltipText: win.host && win.host.barStyle === "rail" ? win.strings.t("bar.switchToMonolith") : win.strings.t("bar.switchToRail")
              onClicked: win.host.toggleBarStyle()
            }
            Button {
              width: Style.space(42); height: Style.space(34)
              foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.body
              bordered: true; horizontalPadding: 0; verticalPadding: 0
              text: "󰣇"
              tooltipText: win.strings.t("action.menu")
              onClicked: win.host.openOmarchyMenu()
            }
            Button {
              width: Style.space(42); height: Style.space(34)
              foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.body
              bordered: true; horizontalPadding: 0; verticalPadding: 0
              text: "×"
              tooltipText: win.strings.t("close")
              onClicked: win.host.collapseAll()
            }
          }
        }

        // Hairline divider between Rail and Context Column
        Rectangle {
          id: railSep
          anchors.left: vRailWrap.right
          anchors.leftMargin: Style.space(8)
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Math.max(1, Style.spacing.hairline)
          color: win.track
        }

        // 2. Persistent Left Context Column (Monolith Split A — always visible across all 5 tabs!)
        Flickable {
          id: ctxFlick
          anchors.left: railSep.right
          anchors.leftMargin: Style.space(12)
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Style.space(282)
          contentWidth: width
          contentHeight: ctxCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          WheelScroll { flickable: ctxFlick }

          Column {
            id: ctxCol
            width: ctxFlick.width
            spacing: Style.space(10)

            // 2A. Clock + Date + Power Profile + Quick Actions
            BorderSurface {
              width: parent.width
              implicitHeight: clockCardCol.implicitHeight + Style.space(22)
              height: implicitHeight
              radius: Style.cornerRadius
              color: Style.normalFillFor(win.fg, win.accent)
              borderSpec: Border.flat(win.track, Math.max(1, Style.spacing.hairline))

              Column {
                id: clockCardCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Style.space(11)
                spacing: Style.space(10)

                Item {
                  width: parent.width
                  implicitHeight: Math.max(clockTextCol.implicitHeight, powerBtn.implicitHeight)
                  height: implicitHeight

                  Column {
                    id: clockTextCol
                    anchors.left: parent.left
                    anchors.right: powerBtn.left
                    anchors.rightMargin: Style.space(6)
                    spacing: Style.space(2)

                    Text {
                      width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                      font.family: win.fontFamily; font.pixelSize: Style.font.title + Style.space(2); font.bold: true
                      color: clockArea.containsMouse ? win.accentSolid : win.fg
                      text: win.headerTimeText
                    }
                    Text {
                      width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                      font.family: win.fontFamily; font.pixelSize: Style.font.caption
                      color: win.dim
                      text: win.headerDateText
                    }
                  }

                  MouseArea {
                    id: clockArea
                    anchors.fill: clockTextCol
                    hoverEnabled: true
                    cursorShape: win.host && win.host.hasWidget("omarchy.clock") ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (win.host && win.host.hasWidget("omarchy.clock")) win.host.summonBarWidget("omarchy.clock", win.screenName)
                  }

                  Button {
                    id: powerBtn
                    anchors.right: parent.right
                    anchors.top: parent.top
                    foreground: win.host && win.host.powerProfile === "performance" ? win.accentSolid : win.fg
                    accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.caption
                    bordered: true; selected: !!win.host && win.host.powerProfile === "performance"
                    horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                    text: win.powerPillText
                    tooltipText: win.strings.t("power.cycle")
                    onClicked: win.host.cyclePowerProfile()
                  }
                }

                // 4 Instant Action Chips (REC, Dictar, Shot, Game)
                Row {
                  width: parent.width
                  spacing: Style.space(6)
                  readonly property real qW: Math.floor((width - spacing * 3) / 4)

                  Button {
                    width: parent.qW
                    foreground: win.host && win.host.recordingActive ? win.hot : win.fg
                    accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.caption
                    bordered: true; selected: !!(win.host && win.host.recordingActive)
                    horizontalPadding: Style.space(4); verticalPadding: Style.space(5)
                    text: "● " + win.strings.t("rec")
                    tooltipText: win.strings.t("flow.video")
                    onClicked: win.host.startOrStopRecording()
                  }
                  Button {
                    width: parent.qW
                    foreground: win.host && win.host.voiceActive ? win.warm : win.fg
                    accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.caption
                    bordered: true; selected: !!(win.host && win.host.voiceActive)
                    horizontalPadding: Style.space(4); verticalPadding: Style.space(5)
                    text: "󰍬"
                    tooltipText: win.strings.t("voice.toggle")
                    onClicked: win.host.toggleVoiceDictation()
                  }
                  Button {
                    width: parent.qW
                    foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.caption
                    bordered: true; horizontalPadding: Style.space(4); verticalPadding: Style.space(5)
                    text: "󰄀"
                    tooltipText: win.strings.t("action.shot")
                    onClicked: win.host.runCapture("omarchy-capture-screenshot")
                  }
                  Button {
                    width: parent.qW
                    foreground: win.host && win.host.turboActive ? win.accentSolid : win.fg
                    accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.caption
                    bordered: true; selected: !!(win.host && win.host.turboActive)
                    horizontalPadding: Style.space(4); verticalPadding: Style.space(5)
                    text: "󰊗"
                    tooltipText: win.strings.t("ctrl.game")
                    onClicked: win.host.toggleTurboMode()
                  }
                }
              }
            }

            // 2B. Persistent Media Studio + Inline PipeWire Output Sink Picker
            BorderSurface {
              width: parent.width
              implicitHeight: leftMediaCol.implicitHeight + Style.space(22)
              height: implicitHeight
              radius: Style.cornerRadius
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
                    text: win.isPlaying ? "● PLAY" : (win.trackTitle !== "" ? "❚❚ PAUSE" : "IDLE")
                  }
                }

                // Active track content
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
                      width: Style.space(48); height: Style.space(48); radius: Style.cornerRadius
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

                  // Seek bar
                  Item {
                    visible: win.trackLength > 0
                    width: parent.width; height: Style.space(10)
                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: parent.width; height: Math.max(3, Style.space(4)); radius: Style.cornerRadius; color: win.track
                      Rectangle { width: parent.width * win.trackProgress; height: parent.height; radius: Style.cornerRadius; color: win.accentSolid }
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

                  // Timestamps + Transport buttons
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
                      Button {
                        foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.bodySmall
                        bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                        text: "󰒮"
                        onClicked: if (win.activePlayer && win.activePlayer.canGoPrevious) win.activePlayer.previous()
                      }
                      Button {
                        foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.bodySmall
                        bordered: true; selected: win.isPlaying; horizontalPadding: Style.space(10); verticalPadding: Style.space(4)
                        text: win.isPlaying ? "󰏤" : "󰐊"
                        onClicked: if (win.activePlayer && win.activePlayer.canTogglePlaying) win.activePlayer.togglePlaying()
                      }
                      Button {
                        foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.bodySmall
                        bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                        text: "󰒭"
                        onClicked: if (win.activePlayer && win.activePlayer.canGoNext) win.activePlayer.next()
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

                // Inline PipeWire Audio Output Sink Selector (expands clean sink list!)
                Rectangle {
                  width: parent.width
                  height: Style.space(28)
                  radius: Style.cornerRadius
                  color: sinkBtnMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.06)
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: win.sinkPickerOpen ? win.accentSolid : win.track

                  Item {
                    anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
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

                // Inline expandable sink list
                Column {
                  visible: win.sinkPickerOpen && !!win.host && win.host.candidateSinks.length > 1
                  width: parent.width
                  spacing: Style.space(4)

                  Repeater {
                    model: win.host ? win.host.candidateSinks : []
                    Rectangle {
                      required property var modelData
                      readonly property bool isDef: !!(win.host && win.host.defaultSink && modelData.id === win.host.defaultSink.id)
                      width: parent.width; height: Style.space(26); radius: Style.cornerRadius
                      color: isDef ? Style.selectedFillFor(win.fg, win.accent) : (skItemMouse.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent")
                      border.width: Math.max(1, Style.spacing.hairline)
                      border.color: isDef ? win.accentSolid : win.track

                      Text {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.leftMargin: Style.space(8); anchors.rightMargin: Style.space(8)
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight; textFormat: Text.PlainText
                        font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: isDef
                        color: win.fg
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

            // 2C. Persistent Audio Volume + Mic Mute Strip + Night Warmth Slider
            BorderSurface {
              width: parent.width
              implicitHeight: slidersCol.implicitHeight + Style.space(22)
              height: implicitHeight
              radius: Style.cornerRadius
              color: Style.normalFillFor(win.fg, win.accent)
              borderSpec: Border.flat(win.track, Math.max(1, Style.spacing.hairline))

              Column {
                id: slidersCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Style.space(11)
                spacing: Style.space(10)

                // Volume Slider
                Column {
                  width: parent.width
                  spacing: Style.space(4)
                  Item {
                    width: parent.width; implicitHeight: vl.implicitHeight; height: implicitHeight
                    Text {
                      id: vl; anchors.left: parent.left; textFormat: Text.PlainText
                      font.family: win.fontFamily; font.pixelSize: Style.font.caption
                      color: win.host && win.host.volumeMuted ? win.hot : win.fg
                      text: (win.host && win.host.volumeMuted ? "󰖁 " : "󰕾 ") + win.strings.t("volume")
                      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.host.toggleMute() }
                    }
                    Text {
                      anchors.right: parent.right; textFormat: Text.PlainText
                      font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                      color: win.host && win.host.volumeMuted ? win.hot : win.fg
                      text: win.host && win.host.volumeMuted ? win.strings.t("muted") : win.strings.t("percent").arg(Commons.I18n.formatNumber(win.host ? win.host.volumePct : 0, 0))
                    }
                  }
                  Item {
                    width: parent.width; height: Style.space(16)
                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: parent.width; height: Math.max(6, Style.space(6)); radius: Style.cornerRadius; color: win.track
                      Rectangle {
                        width: parent.width * (win.host && !win.host.volumeMuted ? Math.min(1, win.host.volumePct / 100) : 0)
                        height: parent.height; radius: Style.cornerRadius
                        color: win.host && win.host.volumeMuted ? win.hot : win.accentSolid
                      }
                    }
                    MouseArea {
                      anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                      function apply(mx) { win.host.setVolume(Math.round(100 * Math.max(0, Math.min(1, mx / Math.max(1, width))))) }
                      onPressed: function(m) { apply(m.x) }
                      onPositionChanged: function(m) { if (pressed) apply(m.x) }
                    }
                  }
                }

                // Dedicated PipeWire Mic Mute Strip
                Rectangle {
                  width: parent.width
                  height: Style.space(30)
                  radius: Style.cornerRadius
                  color: win.host && win.host.micMuted
                    ? Qt.rgba(win.hot.r, win.hot.g, win.hot.b, 0.14)
                    : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.05)
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: win.host && win.host.micMuted ? win.hot : win.track

                  Item {
                    anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(6)
                    Text {
                      anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: !!(win.host && win.host.micMuted)
                      color: win.host && win.host.micMuted ? win.hot : win.fg
                      text: win.host && win.host.micMuted ? ("󰍭 " + win.strings.t("mic.muted")) : ("󰍬 " + win.strings.t("mic.live"))
                    }
                    Button {
                      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                      foreground: win.host && win.host.micMuted ? win.hot : win.fg
                      accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.caption - 1
                      bordered: true; selected: !!(win.host && !win.host.micMuted)
                      horizontalPadding: Style.space(7); verticalPadding: Style.space(2)
                      text: win.host && win.host.micMuted ? win.strings.t("mic.unmute") : win.strings.t("mic.mute")
                      onClicked: win.host.toggleMicMute()
                    }
                  }
                }

                // Night Warmth Slider (6500K -> 2800K)
                Column {
                  id: wCol
                  width: parent.width
                  spacing: Style.space(4)
                  readonly property real frac: win.host ? Math.max(0, Math.min(1, (6500 - win.host.nightTempK) / 3700)) : 0
                  Item {
                    width: parent.width; implicitHeight: nl.implicitHeight; height: implicitHeight
                    Text {
                      id: nl; anchors.left: parent.left; textFormat: Text.PlainText
                      font.family: win.fontFamily; font.pixelSize: Style.font.caption
                      color: win.host && win.host.nightLightActive ? win.accentSolid : win.fg
                      text: "󰔎 " + win.strings.t("warmth")
                      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.host.toggleNightLight() }
                    }
                    Text {
                      anchors.right: parent.right; textFormat: Text.PlainText
                      font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: win.fg
                      text: Commons.I18n.formatNumber(win.host ? win.host.nightTempK : 6500, 0) + "K"
                    }
                  }
                  Item {
                    width: parent.width; height: Style.space(16)
                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      width: parent.width; height: Math.max(6, Style.space(6)); radius: Style.cornerRadius; color: win.track
                      Rectangle { width: parent.width * wCol.frac; height: parent.height; radius: Style.cornerRadius; color: win.accentSolid }
                    }
                    MouseArea {
                      anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                      function apply(mx) { win.host.setNightWarmthPct(Math.round(100 * Math.max(0, Math.min(1, mx / Math.max(1, width))))) }
                      onPressed: function(m) { apply(m.x) }
                      onPositionChanged: function(m) { if (pressed) apply(m.x) }
                    }
                  }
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

        // 3. Right Dynamic Active Stage (5 views inside DeckTabs.qml)
        Item {
          id: stageWrap
          anchors.left: ctxSep.right
          anchors.leftMargin: Style.space(14)
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom

          Item {
            id: stageHdr
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            implicitHeight: Math.max(stTitle.implicitHeight, stMeta.implicitHeight) + Style.space(6)
            height: implicitHeight

            Text {
              id: stTitle
              anchors.left: parent.left; anchors.top: parent.top
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
              color: win.accentSolid
              text: "OXIDE // " + win.strings.t("tab." + (win.host ? win.host.activeTab : "deck"))
            }
            Text {
              id: stMeta
              anchors.right: parent.right; anchors.top: parent.top
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption
              color: win.dim
              elide: Text.ElideRight
              width: Math.min(implicitWidth, Math.max(Style.space(80), parent.width - stTitle.implicitWidth - Style.space(14)))
              text: win.activeTitle !== "" ? win.activeTitle : (win.host && win.host.barStyle === "rail" ? win.strings.t("bar.styleRail") : win.strings.t("bar.styleMonolith"))
            }
            Rectangle {
              anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
              height: Math.max(1, Style.spacing.hairline); color: win.track
            }
          }

          Flickable {
            id: bodyFlick
            anchors.top: stageHdr.bottom
            anchors.topMargin: Style.space(10)
            anchors.left: parent.left
            anchors.right: parent.right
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
      }

      // ---------- PERSISTENT BOTTOM HARDWARE & ECOSYSTEM DOCK (Cyber-Oxide C) ----------
      PanelSeparator {
        id: hwDockSep
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: hwDockRow.top
        anchors.bottomMargin: Style.space(10)
        foreground: win.fg
      }

      Row {
        id: hwDockRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: kbdFooter.top
        anchors.bottomMargin: Style.space(8)
        height: Style.space(34)
        spacing: Style.space(8)
        readonly property real chipW: Math.floor((width - spacing * 4) / 5)

        // 1. Mouse
        Rectangle {
          width: parent.chipW; height: parent.height; radius: Style.cornerRadius
          color: dM1.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Style.normalFillFor(win.fg, win.accent)
          border.width: Math.max(1, Style.spacing.hairline)
          border.color: win.host && win.host.activeTab === "hw" ? win.accentSolid : win.track
          Item {
            anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim; text: "󰍽 MOUSE" }
            Text {
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
              color: win.host && win.host._mousePct >= 0 && win.host._mousePct <= 15 ? win.hot : win.fg
              text: win.host && win.host._mousePct >= 0 ? ((win.host._mouseCharging ? "⚡" : "") + Commons.I18n.formatNumber(win.host._mousePct, 0) + "%") : "--"
            }
          }
          MouseArea { id: dM1; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.host.activeTab = "hw" }
        }

        // 2. Akko RGB
        Rectangle {
          width: parent.chipW; height: parent.height; radius: Style.cornerRadius
          color: dM2.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Style.normalFillFor(win.fg, win.accent)
          border.width: Math.max(1, Style.spacing.hairline)
          border.color: win.host && win.host.activeTab === "hw" ? win.accentSolid : win.track
          Item {
            anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim; text: "󰌌 RGB" }
            Text {
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
              color: win.host && win.host._kbOn ? win.accentSolid : win.dim
              text: win.host ? (win.host._kbOn ? (win.host._kbThemeSync ? win.strings.t("live.theme") : (win.host._kbMode || "ON")) : win.strings.t("live.off")) : "--"
            }
          }
          MouseArea { id: dM2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.host.activeTab = "hw" }
        }

        // 3. Mini LCD
        Rectangle {
          width: parent.chipW; height: parent.height; radius: Style.cornerRadius
          color: dM3.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Style.normalFillFor(win.fg, win.accent)
          border.width: Math.max(1, Style.spacing.hairline)
          border.color: win.host && win.host.activeTab === "hw" ? win.accentSolid : win.track
          Item {
            anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim; text: "󰋩 LCD" }
            Text {
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: win.fg
              text: win.host ? win.host.miniFaceLabel : "--"
            }
          }
          MouseArea { id: dM3; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.host.activeTab = "hw" }
        }

        // 4. Display
        Rectangle {
          width: parent.chipW; height: parent.height; radius: Style.cornerRadius
          color: dM4.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Style.normalFillFor(win.fg, win.accent)
          border.width: Math.max(1, Style.spacing.hairline)
          border.color: win.host && win.host.activeTab === "hw" ? win.accentSolid : win.track
          Item {
            anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim; text: "󰍹 MON" }
            Text {
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: win.fg
              text: Commons.I18n.formatNumber((Quickshell.screens || []).length, 0) + " DISP"
            }
          }
          MouseArea { id: dM4; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.host.activeTab = "hw" }
        }

        // 5. Claude Quota (click opens Claudito!)
        Rectangle {
          width: parent.chipW; height: parent.height; radius: Style.cornerRadius
          color: dM5.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : Style.normalFillFor(win.fg, win.accent)
          border.width: Math.max(1, Style.spacing.hairline)
          border.color: win.track
          Item {
            anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.dim; text: "󰚩 CLAUDE" }
            Text {
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
              color: win.host && (win.host._clauditoFivePct >= 80 || win.host._clauditoWeekPct >= 90) ? win.hot : win.accentSolid
              text: {
                if (!win.host) return win.strings.t("live.idle")
                if (win.host._clauditoWeekPct >= 90 && win.host._clauditoFivePct < 80)
                  return "7d " + Commons.I18n.formatNumber(win.host._clauditoWeekPct, 0) + "%"
                if (win.host._clauditoFivePct >= 0)
                  return "5h " + Commons.I18n.formatNumber(win.host._clauditoFivePct, 0) + "%"
                if (win.host._clauditoWeekPct >= 0)
                  return "7d " + Commons.I18n.formatNumber(win.host._clauditoWeekPct, 0) + "%"
                return win.strings.t("live.idle")
              }
            }
          }
          MouseArea {
            id: dM5; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: if (win.host && win.host.hasWidget("corico.claudito")) win.host.summonBarWidget("corico.claudito", win.screenName)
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
        font.pixelSize: Style.font.caption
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
        return Qt.point(islandCluster.x + islandCluster.width / 2, islandCluster.y + islandCluster.height)
      try {
        return targetObj.mapToItem(win.contentItem, targetObj.width / 2, win.edge !== "bottom" ? targetObj.height : 0)
      } catch (e) {
        return Qt.point(islandCluster.x + islandCluster.width / 2, islandCluster.y + islandCluster.height)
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
    width: Math.min(maxTipW, tipLbl.implicitWidth + Style.space(18))
    height: tipLbl.implicitHeight + Style.space(10)
    radius: Style.cornerRadius
    color: Qt.rgba(win.bg.r, win.bg.g, win.bg.b, 0.97)
    borderSpec: Border.flat(Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.45), Math.max(1, Style.spacing.hairline))

    Text {
      id: tipLbl
      anchors.centerIn: parent
      width: Math.min(implicitWidth, tipPill.maxTipW - Style.space(18))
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
