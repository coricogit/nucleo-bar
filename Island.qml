import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Núcleo Bar v4.0 — Monolith Dynamic Island (Omarchy style).
// The capsule IS the entire bar; clicking morphs it into a 4-view Command Deck
// (DECK · PLUGINS · FLOW · CMD). Secondary live activities (Screen Recording
// or Focus Timer) detach into a magnetic Satellite Pill floating beside the
// compact island.
PanelWindow {
  id: win

  // Bind to PanelWindow's native `screen` without shadowing it!
  required property var targetScreen
  required property var host
  required property var strings
  screen: targetScreen

  readonly property string screenName: targetScreen ? String(targetScreen.name) : ""
  readonly property var monitor: targetScreen ? Hyprland.monitorFor(targetScreen) : null
  readonly property bool isFullIsland: !host || host.isFullIslandScreen(screenName)

  // True only when a real fullscreen (bit 2, covering the full screen) is active,
  // matching Omarchy's BarModel.fullscreenOn — maximized windows (bit 1) keep the island active!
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

  // Hyprland IPC keyboard focus prime: brief Exclusive -> OnDemand so IPC-opened
  // Command Deck & CMD palette immediately accept keystrokes without requiring a click!
  property bool _focusPrimed: false
  Timer {
    id: focusPrimeTimer
    interval: 45
    onTriggered: win._focusPrimed = true
  }

  function focusDismiss() { dismissCatcher.forceActiveFocus() }

  onExpandedChanged: {
    if (expanded) {
      _focusPrimed = false
      focusPrimeTimer.restart()
      if (host && host.activeTab === "cmd") Qt.callLater(deckTabs.focusCommandInput)
      else Qt.callLater(focusDismiss)
    } else {
      focusPrimeTimer.stop()
      _focusPrimed = false
      deckTabs.clearCommandInput()
    }
  }

  // Omarchy theme tokens (strictly live-themed; sharp corners when Style.cornerRadius === 0)
  readonly property color bg: Commons.Color.popups.background
  readonly property color fg: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color accentSolid: accent.hslSaturation > 0.15 ? accent : fg
  readonly property color dim: Qt.rgba(fg.r, fg.g, fg.b, 0.56)
  readonly property color track: Qt.rgba(fg.r, fg.g, fg.b, 0.14)
  readonly property color hot: Commons.Color.urgent.hslSaturation > 0.15 ? Commons.Color.urgent : "#e5484d"
  readonly property string fontFamily: (host && host.fontFamily) || Style.font.family

  // ---------- Omarchy per-monitor Workspaces (Lua-safe dispatchers) ----------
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
      // Only let the primary screen trigger global Hyprland IPC refreshes (avoids N-monitor duplicate refreshes)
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
    return title.length > 44 ? title.slice(0, 43) + "…" : title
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
    if (host.pomoRunning) return "timer"
    if (highLoadAlert) return "load"
    return ""
  }
  readonly property bool showSatellite: satelliteKind !== ""
  readonly property bool showCompactApp: !anyEphemeralFlash && !isPlaying && activeApp !== ""
    && (!isFullIsland || !host || host.compactUserPlugins.length < 4)
  readonly property bool showTip: !!host && host.tooltipText !== "" && host.tooltipScreen === screenName

  // ---------- Window geometry ----------
  readonly property int compactH: host ? host.compactHeight : Style.space(32)
  readonly property int edgePad: host ? host.edgeMargin : Style.space(6)
  readonly property int reservedH: compactH + edgePad * 2
  readonly property int maxCompactW: targetScreen ? Math.max(Style.space(320), Math.round(targetScreen.width * 0.78)) : Style.space(960)
  readonly property int maxExpandedW: Math.min(targetScreen ? Math.max(Style.space(520), targetScreen.width - Style.space(48)) : Style.space(820), Style.space(820))
  readonly property int maxExpandedH: targetScreen ? Math.max(Style.space(420), targetScreen.height - Style.space(72)) : Style.space(820)

  visible: !!host && !host.barHidden
  color: "transparent"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.namespace: "corico-nucleo-island"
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
  implicitHeight: expanded
    ? (targetScreen ? targetScreen.height : 1080)
    : (showTip ? Math.max(reservedH + Style.space(4), reservedH + tipPill.height + Style.space(14)) : reservedH + Style.space(4))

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
        var order = ["deck", "plugins", "flow", "cmd"]
        var dir = (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)) ? -1 : 1
        var nextTab = order[(order.indexOf(win.host.activeTab) + dir + order.length) % order.length]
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

  // ==================== CLUSTER: MAIN MONOLITH ISLAND + MAGNETIC SATELLITE PILL ====================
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

    // -------------------- MAIN MONOLITH DYNAMIC ISLAND --------------------
    BorderSurface {
      id: island

      readonly property real expandedContentH: expandedHeader.height + Style.spacing.md
        + hdrSep.height + Style.spacing.md + deckTabs.implicitHeight
        + Style.spacing.sm + kbdFooter.implicitHeight + expandedRoot.anchors.margins * 2 + Style.space(8)
      readonly property real targetW: win.expanded
        ? win.maxExpandedW
        : Math.min(win.maxCompactW, Math.max(Style.space(180), compactRow.implicitWidth + Style.space(22)))
      readonly property real targetH: win.expanded
        ? Math.min(win.maxExpandedH, expandedContentH)
        : win.compactH

      readonly property bool alertBorder: !win.expanded && !!win.host && (win.host.recordingActive || (win.host.flashActive && win.host.flashUrgent))

      width: targetW
      height: targetH
      clip: true
      radius: Style.cornerRadius
      color: Qt.rgba(win.bg.r, win.bg.g, win.bg.b, win.expanded ? 0.96 : 0.92)
      borderSpec: win.expanded
        ? Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(2, Style.space(2)))
        : Border.flat(
            alertBorder
              ? Qt.rgba(win.hot.r, win.hot.g, win.hot.b, 0.88)
              : (islandHover.hovered ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.60) : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.28)),
            Math.max(1, Style.spacing.hairline)
          )

      Behavior on width {
        NumberAnimation { duration: Style.duration(win.expanded ? 210 : 160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
      Behavior on height {
        NumberAnimation { duration: Style.duration(win.expanded ? 210 : 160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }

      HoverHandler { id: islandHover }

      // Precision Omarchy Corner Reticles (┌ ┐ └ ┘) — non-mirrored so RTL keeps all 4 corners intact
      Item {
        z: 6
        anchors.fill: parent
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        readonly property color reticleColor: island.alertBorder ? win.hot : win.accentSolid
        readonly property real reticleOpacity: (win.expanded || islandHover.hovered || island.alertBorder) ? 0.95 : 0.55
        readonly property int reticleLen: Style.space(7)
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

      // 2 px razor-sharp live MPRIS progress hairline along the bottom edge of the compact capsule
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

      // Compact background interactions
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

      // Absorb clicks inside the expanded island so they don't hit dismissCatcher
      MouseArea { anchors.fill: parent; enabled: win.expanded; z: -1 }

      // -------------------- STATE 1: COMPACT MONOLITH CAPSULE --------------------
      Row {
        id: compactRow
        z: 1
        anchors.centerIn: parent
        spacing: Style.space(8)
        visible: !win.expanded
        opacity: win.expanded ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

        // === FLASH 1: VOLUME OSD ===
        Row {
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

        // === FLASH 2: LIVE ACTIVITY (KEYBOARD / TOGGLES / PINS / TIMER) ===
        Row {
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
            elide: Text.ElideRight; width: Math.min(implicitWidth, Style.space(220))
            text: win.host.flashText
          }
        }

        // === FLASH 3: TRACK CHANGE LIVE PREVIEW ===
        Row {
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

        // === NORMAL COMPACT STATE ===
        Row {
          id: compactWsRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          visible: !win.anyEphemeralFlash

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

        Rectangle {
          visible: !win.anyEphemeralFlash && win.workspaces.length > 0
            && (win.isPlaying || win.showCompactApp || (win.isFullIsland && (compactStatusRow.implicitWidth > 0 || compactPluginsRow.implicitWidth > 0)))
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.44; color: win.track
        }

        // Center activity (Mini-art + 4-bar Equalizer + Title + Hover Peek Controls) + Dynamic Indicators
        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: 0
          visible: !win.anyEphemeralFlash

          Item {
            id: compactMediaZone
            visible: win.isPlaying && win.trackTitle !== ""
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: compactMediaRow.implicitWidth
            implicitHeight: win.compactH
            width: implicitWidth
            height: implicitHeight

            HoverHandler {
              id: mediaHover
              onHoveredChanged: {
                if (hovered) { mediaPeekHold.stop(); compactMediaZone.mediaPeekOpen = true }
                else mediaPeekHold.restart()
              }
            }
            property bool mediaPeekOpen: false
            Timer {
              id: mediaPeekHold
              interval: 190
              onTriggered: if (!mediaHover.hovered) compactMediaZone.mediaPeekOpen = false
            }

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
                    required property int index
                    width: Math.max(2, Style.space(2))
                    height: Style.space(7)
                    radius: Style.cornerRadius > 0 ? width / 2 : 0
                    color: win.accentSolid
                    anchors.verticalCenter: parent.verticalCenter
                    SequentialAnimation on height {
                      running: win.visible && !win.underFullscreen && !win.expanded && win.isPlaying && !Style.reduceMotion
                      loops: Animation.Infinite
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
                width: Math.min(implicitWidth, win.isFullIsland ? Style.space(115) : Style.space(145))
                text: win.trackTitle
              }

              // Hover Peek mini controls (smoothly slide open with 190ms hold timer!)
              Item {
                anchors.verticalCenter: parent.verticalCenter
                height: win.compactH
                width: compactMediaZone.mediaPeekOpen ? peekRow.implicitWidth : 0
                clip: true
                Behavior on width { NumberAnimation { duration: Style.duration(170); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

                Row {
                  id: peekRow
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)
                  Repeater {
                    model: [
                      { glyph: "󰒮", act: "prev" },
                      { glyph: win.isPlaying ? "󰏤" : "󰐊", act: "play" },
                      { glyph: "󰒭", act: "next" }
                    ]
                    Rectangle {
                      required property var modelData
                      width: Style.space(20); height: Style.space(20); radius: Style.cornerRadius
                      color: pkM.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent"
                      Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.fg; text: modelData.glyph }
                      MouseArea {
                        id: pkM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                          if (!win.activePlayer) return
                          if (modelData.act === "prev" && win.activePlayer.canGoPrevious) win.activePlayer.previous()
                          else if (modelData.act === "play" && win.activePlayer.canTogglePlaying) win.activePlayer.togglePlaying()
                          else if (modelData.act === "next" && win.activePlayer.canGoNext) win.activePlayer.next()
                        }
                      }
                    }
                  }
                }
              }
            }

            // Direct media click (behind peek buttons) toggles Play/Pause; middle-click skips
            MouseArea {
              anchors.fill: parent
              z: -1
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
                slotHeight: win.compactH; gapBefore: Style.space(4)
                underFullscreen: win.underFullscreen
              }
            }
          }
        }

        Rectangle {
          visible: !win.anyEphemeralFlash && win.isFullIsland && compactPluginsRow.implicitWidth > 0
            && (win.isPlaying || win.showCompactApp || compactStatusRow.implicitWidth > 0)
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.44; color: win.track
        }

        // Live Pinned User Plugins
        Row {
          id: compactPluginsRow
          anchors.verticalCenter: parent.verticalCenter
          spacing: 0
          visible: !win.anyEphemeralFlash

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
          visible: !win.anyEphemeralFlash
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(1, Style.spacing.hairline); height: win.compactH * 0.44; color: win.track
        }

        // Right wing: DND / Mute micro-indicators + Compact Clock + Expand Cue
        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)
          visible: !win.anyEphemeralFlash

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

      // -------------------- STATE 2: EXPANDED 4-VIEW COMMAND DECK --------------------
      Item {
        id: expandedRoot
        anchors.fill: parent
        anchors.margins: Style.space(18)
        visible: win.expanded
        opacity: win.expanded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(win.expanded ? 180 : 100); easing.type: Easing.OutCubic } }

        // Sticky Header: Clickable Clock/Calendar + REC + Screenshot + Omarchy Menu + Close
        Item {
          id: expandedHeader
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          implicitHeight: Math.max(hdrClockBtn.implicitHeight, hdrRight.implicitHeight)
          height: implicitHeight

          Item {
            id: hdrClockBtn
            anchors.left: parent.left
            anchors.right: hdrRight.left
            anchors.rightMargin: Style.spacing.md
            implicitHeight: hdrLeft.implicitHeight
            height: implicitHeight

            Column {
              id: hdrLeft
              width: parent.width
              spacing: Style.space(2)

              Text {
                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: win.fontFamily; font.pixelSize: Style.font.title + Style.space(4); font.bold: true
                color: clockMouse.containsMouse ? win.accentSolid : win.fg
                text: win.headerTimeText
              }
              Text {
                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: win.fontFamily; font.pixelSize: Style.font.bodySmall
                color: clockMouse.containsMouse ? win.fg : win.dim
                text: win.headerDateText + (win.activeTitle !== "" ? "  ·  " + win.activeTitle : "")
              }
            }

            MouseArea {
              id: clockMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: win.host && win.host.hasWidget("omarchy.clock") ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: if (win.host && win.host.hasWidget("omarchy.clock")) win.host.summonBarWidget("omarchy.clock", win.screenName)
            }
          }

          Row {
            id: hdrRight
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.sm

            Button {
              foreground: win.host && win.host.recordingActive ? win.hot : win.fg
              accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; selected: !!(win.host && win.host.recordingActive)
              horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
              text: "● " + win.strings.t("rec")
              tooltipText: win.strings.t("flow.video")
              onClicked: win.host.startOrStopRecording()
            }
            Button {
              foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
              text: "󰄀"
              tooltipText: win.strings.t("action.shot")
              onClicked: win.host.runCapture("omarchy-capture-screenshot")
            }
            Button {
              foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; horizontalPadding: Style.space(12); verticalPadding: Style.space(6)
              text: "󰣇 " + win.strings.t("action.menu")
              onClicked: win.host.openOmarchyMenu()
            }
            Button {
              foreground: win.fg; accent: win.accent; fontFamily: win.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
              text: "×"
              tooltipText: win.strings.t("close")
              onClicked: win.host.collapseAll()
            }
          }
        }

        PanelSeparator {
          id: hdrSep
          anchors.top: expandedHeader.bottom
          anchors.topMargin: Style.spacing.md
          anchors.left: parent.left
          anchors.right: parent.right
          foreground: win.fg
        }

        // Scrollable 4-View Command Deck
        Flickable {
          id: bodyFlick
          anchors.top: hdrSep.bottom
          anchors.topMargin: Style.spacing.md
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: kbdFooter.top
          anchors.bottomMargin: Style.spacing.sm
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

    // -------------------- DETACHED MAGNETIC SATELLITE PILL --------------------
    // Splits smoothly beside the compact capsule when Screen Recording or Focus Timer runs!
    BorderSurface {
      id: satellitePill
      visible: win.showSatellite
      anchors.verticalCenter: island.verticalCenter
      width: win.showSatellite ? satRow.implicitWidth + Style.space(18) : 0
      height: win.compactH
      clip: true
      radius: Style.cornerRadius
      color: Qt.rgba(win.bg.r, win.bg.g, win.bg.b, 0.94)
      borderSpec: Border.flat(
        (win.satelliteKind === "rec" || win.satelliteKind === "load") ? win.hot : win.accentSolid,
        Math.max(1, Style.spacing.hairline)
      )

      Behavior on width {
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }

      Row {
        id: satRow
        anchors.centerIn: parent
        spacing: Style.space(6)

        Rectangle {
          id: satDot
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(7); height: Style.space(7)
          radius: Style.cornerRadius > 0 ? width / 2 : 0
          color: (win.satelliteKind === "rec" || win.satelliteKind === "load") ? win.hot : win.accentSolid
          SequentialAnimation on opacity {
            running: win.visible && !win.underFullscreen && win.showSatellite && !Style.reduceMotion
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
          color: (win.satelliteKind === "rec" || win.satelliteKind === "load") ? win.hot : win.fg
          text: win.satelliteKind === "rec"
            ? (win.strings.t("rec") + " " + win.formatDuration(win.host ? win.host.recordingSeconds : 0))
            : (win.satelliteKind === "load"
              ? (win.host && win.host.gpuPct >= 90
                  ? ("󰓅 GPU " + Commons.I18n.formatNumber(win.host.gpuPct, 0) + "%")
                  : ("󰓅 CPU " + Commons.I18n.formatNumber(win.host ? win.host.cpuPct : 0, 0) + "%"))
              : ((win.host && win.host.pomoPhase === "break" ? "󰅶 " : "󰔟 ") + win.formatDuration(win.host ? win.host.pomoSeconds : 0)))
        }
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (win.satelliteKind === "rec") win.host.stopRecording()
          else if (win.satelliteKind === "load" && win.host.hasWidget("corico.nucleo")) win.host.summonBarWidget("corico.nucleo", win.screenName)
          else win.host.toggleExpand(win.screenName, "flow")
        }
      }
    }
  }

  // ==================== FLOATING OMARCHY TOOLTIP PILL ====================
  // Tracks hovered target horizontally (compact OR expanded!) and auto-sizes for multi-line tips.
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
        var p = targetObj.mapToItem(win.contentItem, targetObj.width / 2, win.edge !== "bottom" ? targetObj.height : 0)
        return p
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
