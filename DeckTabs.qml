import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Modular 4-view Command Deck inside the expanded Monolith Dynamic Island:
// 1. DECK    — Workspaces + layout + pop window, Media Studio w/ spectrum + sink
//              switcher, dual Volume/Warmth sliders + quick toggles, live 4-cell
//              CPU/GPU/RAM/NET telemetry ribbon (-> Núcleo).
// 2. PLUGINS — Rich 2-column plugin cards with 1-click ●/○ capsule pinning +
//              balanced Omarchy Bar Widgets split shelf.
// 3. FLOW    — Built-in Focus Timer (detaches to Satellite Pill!), 4 Omarchy
//              quick captures (Region/OCR/Video/QR), and live Notifications feed.
// 4. CMD     — Integrated Command Palette to search & run any plugin, widget,
//              workspace, toggle, timer, or capture right from the island.
Item {
  id: deck

  required property var win
  required property var host
  required property var strings

  readonly property string activeTab: host ? host.activeTab : "deck"
  readonly property color fg: win.fg
  readonly property color bg: win.bg
  readonly property color accent: win.accent
  readonly property color accentSolid: accent.hslSaturation > 0.15 ? accent : fg
  readonly property color dim: win.dim
  readonly property color track: win.track
  readonly property color hot: win.hot
  readonly property string fontFamily: win.fontFamily

  function focusCommandInput() {
    cmdInput.forceActiveFocus()
    cmdInput.selectAll()
  }

  function clearCommandInput() {
    cmdInput.text = ""
    selectedCmdIdx = 0
  }

  function relativeTime(tsSec) {
    if (!tsSec || tsSec <= 0) return ""
    var diff = Math.max(0, Math.floor(Date.now() / 1000 - tsSec))
    if (diff < 60) return strings.t("time.now")
    if (diff < 3600) return strings.t("time.min").arg(Commons.I18n.formatNumber(Math.floor(diff / 60), 0))
    return strings.t("time.hr").arg(Commons.I18n.formatNumber(Math.floor(diff / 3600), 0))
  }

  // ---------- Integrated Command Palette model ----------
  property int selectedCmdIdx: 0

  readonly property var allCommands: {
    var out = []
    if (!host) return out
    var plugins = host.allUserPlugins || []
    for (var i = 0; i < plugins.length; i++) {
      var p = plugins[i]
      out.push({
        label: p.glyph + " " + p.name,
        sub: p.description || p.id,
        cat: strings.t("cmd.catPlugin"),
        kind: "plugin",
        arg: p.id
      })
    }
    var nonPanel = ({ "omarchy.keyboard-layout": true, "omarchy.tray": true, "omarchy.indicators": true, "omarchy.system-update": true })
    var sysW = host.expandedSystemWidgets || []
    for (var j = 0; j < sysW.length; j++) {
      var wid = sysW[j].id
      if (nonPanel[wid]) continue
      out.push({
        label: host.widgetDisplayName(wid),
        sub: wid,
        cat: strings.t("cmd.catWidget"),
        kind: "widget",
        arg: wid
      })
    }
    out.push({ label: "󰂛 " + strings.t("ctrl.dnd"), sub: "DND", cat: strings.t("cmd.catToggle"), kind: "action", arg: "dnd" })
    out.push({ label: " " + strings.t("ctrl.awake"), sub: "Stay Awake", cat: strings.t("cmd.catToggle"), kind: "action", arg: "awake" })
    out.push({ label: "󰔎 " + strings.t("ctrl.night"), sub: "Night Light", cat: strings.t("cmd.catToggle"), kind: "action", arg: "night" })
    out.push({ label: "󰅌 " + strings.t("ctrl.clipboard"), sub: "Clipboard", cat: strings.t("cmd.catSystem"), kind: "action", arg: "clipboard" })
    out.push({ label: "󰌾 " + strings.t("ctrl.lock"), sub: "Lock", cat: strings.t("cmd.catSystem"), kind: "action", arg: "lock" })
    out.push({ label: "󰻂 " + strings.t("flow.video"), sub: "Screen Recording", cat: strings.t("cmd.catCapture"), kind: "action", arg: "rec" })
    out.push({ label: "󰄀 " + strings.t("flow.region"), sub: "Screenshot Region", cat: strings.t("cmd.catCapture"), kind: "action", arg: "region" })
    out.push({ label: "󰊄 " + strings.t("flow.ocr"), sub: "OCR Text Capture", cat: strings.t("cmd.catCapture"), kind: "action", arg: "ocr" })
    out.push({ label: "󰐲 " + strings.t("flow.qr"), sub: "QR Capture", cat: strings.t("cmd.catCapture"), kind: "action", arg: "qr" })
    out.push({ label: "󰔟 " + strings.t("flow.timer25"), sub: "Pomodoro 25m", cat: strings.t("cmd.catFlow"), kind: "action", arg: "pomo25" })
    out.push({ label: "󰔟 " + strings.t("flow.timer5"), sub: "Timer 5m", cat: strings.t("cmd.catFlow"), kind: "action", arg: "pomo5" })
    if (host.pomoRunning) {
      out.push({ label: "󰒭 " + strings.t("flow.timerSkip"), sub: "Pomodoro skip", cat: strings.t("cmd.catFlow"), kind: "action", arg: "pomoSkip" })
      out.push({ label: "󰓛 " + strings.t("flow.timerStop"), sub: "Pomodoro stop", cat: strings.t("cmd.catFlow"), kind: "action", arg: "pomoStop" })
    }
    out.push({ label: "󰑓 " + strings.t("cmd.reloadHypr"), sub: "hyprctl reload", cat: strings.t("cmd.catSystem"), kind: "action", arg: "reload" })
    out.push({ label: "󰣇 " + strings.t("action.menu"), sub: "Omarchy Menu", cat: strings.t("cmd.catSystem"), kind: "action", arg: "menu" })
    for (var ws = 1; ws <= 10; ws++) {
      out.push({
        label: strings.t("cmd.workspace").arg(Commons.I18n.formatNumber(ws, 0)),
        sub: "workspace " + ws,
        cat: strings.t("cmd.catWs"),
        kind: "ws",
        arg: ws
      })
    }
    for (var pi = 0; pi < plugins.length; pi++) {
      var pp = plugins[pi]
      out.push({
        label: (pp.onCompact ? "○ " : "● ") + strings.t("cmd.togglePin").arg(pp.name),
        sub: "pin " + pp.id,
        cat: strings.t("cmd.catPlugin"),
        kind: "pin",
        arg: pp.id
      })
    }
    return out
  }

  readonly property var filteredCommands: {
    var q = String(cmdInput.text || "").trim().toLowerCase()
    var list = allCommands
    if (!q) return list.slice(0, 8)
    var out = []
    for (var i = 0; i < list.length && out.length < 10; i++) {
      var hay = (list[i].label + " " + list[i].sub + " " + list[i].cat).toLowerCase()
      if (hay.indexOf(q) >= 0) out.push(list[i])
    }
    return out
  }

  function runCommandEntry(entry) {
    if (!entry || !host) return
    if (entry.kind === "plugin" || entry.kind === "widget") {
      host.summonBarWidget(entry.arg, win.screenName)
    } else if (entry.kind === "ws") {
      win.focusWorkspaceSlot(Number(entry.arg))
      host.collapseAll()
    } else if (entry.kind === "pin") {
      host.togglePluginPin(entry.arg)
    } else if (entry.kind === "action") {
      if (entry.arg === "dnd") host.toggleDnd()
      else if (entry.arg === "awake") host.toggleStayAwake()
      else if (entry.arg === "night") host.toggleNightLight()
      else if (entry.arg === "clipboard") host.openClipboard()
      else if (entry.arg === "lock") host.lockSession()
      else if (entry.arg === "rec") host.startOrStopRecording()
      else if (entry.arg === "region") host.runCapture("omarchy-capture-region")
      else if (entry.arg === "ocr") host.runCapture("omarchy-capture-text")
      else if (entry.arg === "qr") host.runCapture("omarchy-capture-qr")
      else if (entry.arg === "pomo25") host.startPomoMinutes(25)
      else if (entry.arg === "pomo5") host.startPomoMinutes(5)
      else if (entry.arg === "pomoSkip") { host.skipPomo(); host.collapseAll() }
      else if (entry.arg === "pomoStop") { host.resetPomo(); host.collapseAll() }
      else if (entry.arg === "reload") host.reloadHyprland()
      else if (entry.arg === "menu") host.openOmarchyMenu()
    }
    clearCommandInput()
  }

  implicitHeight: deckCol.implicitHeight

  Column {
    id: deckCol
    width: parent.width
    spacing: Style.space(14)

    // ==================== 4 MODE TABS (DECK · PLUGINS · FLOW · CMD) ====================
    Row {
      width: parent.width
      spacing: Style.spacing.sm
      readonly property real tabW: Math.floor((width - spacing * 3) / 4)

      Repeater {
        model: [
          { id: "deck",    glyph: "◈", label: deck.strings.t("tab.deck"),    badge: "" },
          { id: "plugins", glyph: "⬡", label: deck.strings.t("tab.plugins"), badge: deck.host ? Commons.I18n.formatNumber(deck.host.compactUserPlugins.length, 0) : "" },
          { id: "flow",    glyph: "◎", label: deck.strings.t("tab.flow"),    badge: deck.host && deck.host.recentNotifications.length > 0 ? Commons.I18n.formatNumber(deck.host.recentNotifications.length, 0) : "" },
          { id: "cmd",     glyph: "⌘", label: deck.strings.t("tab.cmd"),     badge: "" }
        ]

        Button {
          required property var modelData
          width: parent.tabW
          foreground: deck.fg
          accent: deck.accent
          fontFamily: deck.fontFamily
          fontSize: Style.font.bodySmall
          bordered: true
          selected: deck.activeTab === modelData.id
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(7)
          text: modelData.glyph + " " + modelData.label + (modelData.badge !== "" ? " " + modelData.badge : "")
          onClicked: {
            deck.host.activeTab = modelData.id
            if (modelData.id === "cmd") Qt.callLater(deck.focusCommandInput)
            else Qt.callLater(deck.win.focusDismiss)
          }
        }
      }
    }

    // ==================== TAB 1: DECK ====================
    Column {
      visible: deck.activeTab === "deck"
      width: parent.width
      spacing: Style.space(14)

      // 1A. Workspaces + Layout Toggle + Pop Window
      Item {
        width: parent.width
        implicitHeight: Math.max(wsLeftFlow.implicitHeight, wsRightRow.implicitHeight)
        height: implicitHeight

        Flow {
          id: wsLeftFlow
          anchors.left: parent.left
          anchors.right: wsRightRow.left
          anchors.rightMargin: Style.spacing.sm
          spacing: Style.spacing.sm

          Repeater {
            model: deck.win.workspaces
            Button {
              id: expWs
              required property var modelData
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; selected: expWs.modelData.active
              horizontalPadding: Style.space(13); verticalPadding: Style.space(6)
              text: expWs.modelData.label
              onClicked: {
                deck.win.focusWorkspace(expWs.modelData.id)
                deck.host.collapseAll()
              }
            }
          }

          Button {
            foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
            bordered: true; horizontalPadding: Style.space(12); verticalPadding: Style.space(6)
            text: "+"
            tooltipText: deck.strings.t("newWorkspace")
            onClicked: { deck.win.focusEmptyWorkspace(); deck.host.collapseAll() }
          }
        }

        Row {
          id: wsRightRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.sm

          Button {
            foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
            bordered: true; horizontalPadding: Style.space(12); verticalPadding: Style.space(6)
            text: deck.win.modeGlyph(deck.win.activeMode) + " " + deck.win.modeLabel(deck.win.activeMode)
            tooltipText: deck.strings.t("cycleLayout")
            onClicked: deck.win.cycleWorkspaceMode()
          }
          Button {
            foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
            bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
            text: "󰐃"
            tooltipText: deck.strings.t("popWindow")
            onClicked: deck.host.popActiveWindow()
          }
        }
      }

      // 1B. Live Media Studio Card (Art + Live Spectrum + Sink Switcher + Seek)
      BorderSurface {
        visible: !!deck.win.activePlayer && deck.win.trackTitle !== ""
        width: parent.width
        implicitHeight: mediaWrap.implicitHeight + Style.space(24)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: mediaWrap
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(12)
          spacing: Style.spacing.sm

          Item {
            width: parent.width
            implicitHeight: Math.max(artBox.visible ? artBox.height : 0, Math.max(mediaInfo.implicitHeight, mediaCtrls.implicitHeight))
            height: implicitHeight

            Rectangle {
              id: artBox
              visible: deck.win.hasValidArt
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(60)
              height: Style.space(60)
              radius: Style.cornerRadius
              color: deck.track
              border.width: Math.max(1, Style.spacing.hairline)
              border.color: Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.35)
              clip: true

              Image {
                anchors.fill: parent
                source: artBox.visible ? deck.win.trackArt : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
              }
            }

            Column {
              id: mediaInfo
              anchors.left: artBox.visible ? artBox.right : parent.left
              anchors.leftMargin: artBox.visible ? Style.spacing.md : 0
              anchors.right: mediaCtrls.left
              anchors.rightMargin: Style.spacing.md
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(4)

              Text {
                width: parent.width
                textFormat: Text.PlainText
                font.family: deck.fontFamily
                font.pixelSize: Style.font.subtitle
                font.bold: true
                color: deck.fg
                elide: Text.ElideRight
                text: deck.win.trackTitle
              }

              Row {
                width: parent.width
                spacing: Style.spacing.sm

                Text {
                  visible: deck.win.trackArtist !== ""
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  font.family: deck.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  color: deck.dim
                  elide: Text.ElideRight
                  width: Math.min(implicitWidth, Math.max(0, parent.width - sinkPill.width - Style.spacing.sm))
                  text: deck.win.trackArtist
                }

                Rectangle {
                  id: sinkPill
                  anchors.verticalCenter: parent.verticalCenter
                  width: sinkTxt.implicitWidth + Style.space(14)
                  height: sinkTxt.implicitHeight + Style.space(6)
                  radius: Style.cornerRadius
                  color: sinkMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : deck.track
                  border.width: Math.max(1, Style.spacing.hairline)
                  border.color: Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.25)

                  Text {
                    id: sinkTxt
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    font.family: deck.fontFamily
                    font.pixelSize: Style.font.caption
                    color: deck.fg
                    text: "󰓃 " + deck.host.sinkLabel
                  }
                  MouseArea {
                    id: sinkMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: deck.host.cycleAudioSink()
                  }
                }
              }

              SpectrumBars {
                width: parent.width
                active: deck.win.isPlaying && deck.win.expanded
                progress: deck.win.trackProgress
                fillColor: deck.accentSolid
                dimColor: deck.track
              }
            }

            Row {
              id: mediaCtrls
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.spacing.sm

              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.subtitle
                bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
                text: "󰒮"
                onClicked: if (deck.win.activePlayer && deck.win.activePlayer.canGoPrevious) deck.win.activePlayer.previous()
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.subtitle
                bordered: true; selected: deck.win.isPlaying; horizontalPadding: Style.space(12); verticalPadding: Style.space(6)
                text: deck.win.isPlaying ? "󰏤" : "󰐊"
                onClicked: if (deck.win.activePlayer && deck.win.activePlayer.canTogglePlaying) deck.win.activePlayer.togglePlaying()
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.subtitle
                bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
                text: "󰒭"
                onClicked: if (deck.win.activePlayer && deck.win.activePlayer.canGoNext) deck.win.activePlayer.next()
              }
            }
          }

          Row {
            visible: deck.win.trackLength > 0
            width: parent.width
            spacing: Style.spacing.xs

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              font.family: deck.fontFamily
              font.pixelSize: Style.font.caption
              color: deck.dim
              text: deck.win.formatDuration(deck.win.trackPos)
            }
            Item {
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(Style.space(40), parent.width - Style.space(78))
              height: Style.space(12)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: Math.max(3, Style.space(4))
                radius: Style.cornerRadius
                color: deck.track
                Rectangle {
                  width: parent.width * deck.win.trackProgress
                  height: parent.height
                  radius: Style.cornerRadius
                  color: deck.accentSolid
                }
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: deck.win.activePlayer && deck.win.activePlayer.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: function(mouse) {
                  if (!deck.win.activePlayer || !deck.win.activePlayer.canSeek || deck.win.trackLength <= 0) return
                  var ratio = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)))
                  deck.win.activePlayer.position = ratio * deck.win.trackLength
                  deck.win.trackPos = ratio * deck.win.trackLength
                }
              }
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              font.family: deck.fontFamily
              font.pixelSize: Style.font.caption
              color: deck.dim
              text: deck.win.formatDuration(deck.win.trackLength)
            }
          }
        }
      }

      // 1C. Control Matrix: Dual Sliders (Volume + Night Warmth) + 6 Tactical Toggles
      BorderSurface {
        width: parent.width
        implicitHeight: matrixCol.implicitHeight + Style.space(26)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: matrixCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(13)
          spacing: Style.space(14)

          Row {
            width: parent.width
            spacing: Style.space(14)
            readonly property real halfW: Math.floor((width - spacing * 2 - Math.max(1, Style.spacing.hairline)) / 2)

            // Volume Slider
            Column {
              width: parent.halfW
              spacing: Style.space(6)
              Item {
                width: parent.width
                implicitHeight: vLbl.implicitHeight
                height: implicitHeight
                Text {
                  id: vLbl
                  anchors.left: parent.left
                  textFormat: Text.PlainText
                  font.family: deck.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  color: deck.host.volumeMuted ? deck.hot : deck.fg
                  text: (deck.host.volumeMuted ? "󰖁 " : "󰕾 ") + deck.strings.t("volume")
                  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: deck.host.toggleMute() }
                }
                Text {
                  anchors.right: parent.right
                  textFormat: Text.PlainText
                  font.family: deck.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  color: deck.host.volumeMuted ? deck.hot : deck.fg
                  text: deck.host.volumeMuted ? deck.strings.t("muted") : deck.strings.t("percent").arg(Commons.I18n.formatNumber(deck.host.volumePct, 0))
                }
              }
              Item {
                width: parent.width
                implicitHeight: Style.space(20)
                height: implicitHeight
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width; height: Math.max(7, Style.space(7)); radius: Style.cornerRadius; color: deck.track
                  Rectangle {
                    width: parent.width * (deck.host.volumeMuted ? 0 : Math.min(1, deck.host.volumePct / 100))
                    height: parent.height; radius: Style.cornerRadius
                    color: deck.host.volumeMuted ? deck.hot : deck.accentSolid
                    Behavior on width { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
                  }
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  function apply(mx) { deck.host.setVolume(Math.round(100 * Math.max(0, Math.min(1, mx / Math.max(1, width))))) }
                  onPressed: function(m) { apply(m.x) }
                  onPositionChanged: function(m) { if (pressed) apply(m.x) }
                }
              }
            }

            // Crisp hairline vertical divider separating Volume & Warmth
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(1, Style.spacing.hairline)
              height: Style.space(34)
              color: deck.track
            }

            // Night Warmth Slider (6500K neutral -> 2800K warm amber)
            Column {
              id: warmthCol
              width: parent.halfW
              spacing: Style.space(6)
              readonly property real warmthFrac: Math.max(0, Math.min(1, (6500 - deck.host.nightTempK) / 3700))
              Item {
                width: parent.width
                implicitHeight: nLbl.implicitHeight
                height: implicitHeight
                Text {
                  id: nLbl
                  anchors.left: parent.left
                  textFormat: Text.PlainText
                  font.family: deck.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  color: deck.host.nightLightActive ? deck.accentSolid : deck.fg
                  text: "󰔎 " + deck.strings.t("warmth")
                  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: deck.host.toggleNightLight() }
                }
                Text {
                  anchors.right: parent.right
                  textFormat: Text.PlainText
                  font.family: deck.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  color: deck.fg
                  text: Commons.I18n.formatNumber(deck.host.nightTempK, 0) + "K"
                }
              }
              Item {
                width: parent.width
                implicitHeight: Style.space(20)
                height: implicitHeight
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width; height: Math.max(7, Style.space(7)); radius: Style.cornerRadius; color: deck.track
                  Rectangle {
                    width: parent.width * warmthCol.warmthFrac
                    height: parent.height; radius: Style.cornerRadius
                    color: deck.accentSolid
                    Behavior on width { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
                  }
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  function apply(mx) { deck.host.setNightWarmthPct(Math.round(100 * Math.max(0, Math.min(1, mx / Math.max(1, width))))) }
                  onPressed: function(m) { apply(m.x) }
                  onPositionChanged: function(m) { if (pressed) apply(m.x) }
                }
              }
            }
          }

          // 6 Tactical Omarchy Toggles (3x2 grid)
          Grid {
            width: parent.width
            columns: 3
            spacing: Style.spacing.sm
            readonly property real cellW: Math.floor((width - spacing * 2) / 3)

            Button {
              width: parent.cellW
              foreground: deck.host.dndActive ? deck.hot : deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; selected: deck.host.dndActive; verticalPadding: Style.space(8)
              text: "󰂛 " + deck.strings.t("ctrl.dnd")
              onClicked: deck.host.toggleDnd()
            }
            Button {
              width: parent.cellW
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; selected: deck.host.stayAwakeActive; verticalPadding: Style.space(8)
              text: " " + deck.strings.t("ctrl.awake")
              onClicked: deck.host.toggleStayAwake()
            }
            Button {
              width: parent.cellW
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; selected: deck.host.nightLightActive; verticalPadding: Style.space(8)
              text: "󰔎 " + deck.strings.t("ctrl.night")
              onClicked: deck.host.toggleNightLight()
            }
            Button {
              width: parent.cellW
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; verticalPadding: Style.space(8)
              text: "󰅌 " + deck.strings.t("ctrl.clipboard")
              onClicked: deck.host.openClipboard()
            }
            Button {
              width: parent.cellW
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; verticalPadding: Style.space(8)
              text: "󰌾 " + deck.strings.t("ctrl.lock")
              onClicked: deck.host.lockSession()
            }
            Button {
              width: parent.cellW
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; selected: (Quickshell.screens || []).length > 1 && deck.host.secondaryMinimal; verticalPadding: Style.space(8)
              text: (Quickshell.screens || []).length > 1
                ? ("󰍺 " + (deck.host.secondaryMinimal ? deck.strings.t("ctrl.monSmart") : deck.strings.t("ctrl.monAll")))
                : ("󰔟 " + deck.strings.t("tab.flow"))
              onClicked: {
                if ((Quickshell.screens || []).length > 1) deck.host.toggleSecondaryMinimal()
                else deck.host.activeTab = "flow"
              }
            }
          }
        }
      }

      // 1D. Live 4-Cell Telemetry Ribbon (CPU / GPU / RAM / NET — click opens Núcleo!)
      Item {
        width: parent.width
        implicitHeight: Style.space(76)
        height: implicitHeight

        Row {
          id: telRow
          width: parent.width
          height: parent.height
          spacing: Style.spacing.sm
          readonly property bool showGpu: deck.host.gpuPct >= 0
          readonly property int cols: showGpu ? 4 : 3
          readonly property real cellW: Math.floor((width - spacing * (cols - 1)) / cols)

          // CPU
          BorderSurface {
            width: telRow.cellW; implicitHeight: Style.space(76); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.host.cpuPct >= 85 ? deck.hot : deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(10); spacing: Style.space(5)
              Item {
                width: parent.width; implicitHeight: tc1.implicitHeight; height: implicitHeight
                Text { id: tc1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("cpu") }
                Text { visible: deck.host.cpuTempC > 0; anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: Commons.I18n.formatNumber(deck.host.cpuTempC, 0) + "°C" }
              }
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.title; font.bold: true; color: deck.host.cpuPct >= 85 ? deck.hot : deck.fg; text: deck.strings.t("percent").arg(Commons.I18n.formatNumber(deck.host.cpuPct, 0)) }
              Rectangle { width: parent.width; height: 4; color: deck.track; Rectangle { width: parent.width * Math.min(1, deck.host.cpuPct / 100); height: 4; color: deck.host.cpuPct >= 85 ? deck.hot : deck.accentSolid } }
            }
          }

          // GPU (when NVIDIA GPU is present)
          BorderSurface {
            visible: telRow.showGpu
            width: telRow.cellW; implicitHeight: Style.space(76); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.host.gpuPct >= 90 ? deck.hot : deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(10); spacing: Style.space(5)
              Item {
                width: parent.width; implicitHeight: tg1.implicitHeight; height: implicitHeight
                Text { id: tg1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("gpu") }
                Text { visible: deck.host.gpuTempC > 0; anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: Commons.I18n.formatNumber(deck.host.gpuTempC, 0) + "°C" }
              }
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.title; font.bold: true; color: deck.host.gpuPct >= 90 ? deck.hot : deck.fg; text: deck.strings.t("percent").arg(Commons.I18n.formatNumber(Math.max(0, deck.host.gpuPct), 0)) }
              Rectangle { width: parent.width; height: 4; color: deck.track; Rectangle { width: parent.width * Math.min(1, Math.max(0, deck.host.gpuPct) / 100); height: 4; color: deck.host.gpuPct >= 90 ? deck.hot : deck.accentSolid } }
            }
          }

          // RAM
          BorderSurface {
            width: telRow.cellW; implicitHeight: Style.space(76); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.host.ramPct >= 90 ? deck.hot : deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(10); spacing: Style.space(5)
              Item {
                width: parent.width; implicitHeight: tr1.implicitHeight; height: implicitHeight
                Text { id: tr1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("ram") }
                Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.host.ramUsedText }
              }
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.title; font.bold: true; color: deck.host.ramPct >= 90 ? deck.hot : deck.fg; text: deck.strings.t("percent").arg(Commons.I18n.formatNumber(deck.host.ramPct, 0)) }
              Rectangle { width: parent.width; height: 4; color: deck.track; Rectangle { width: parent.width * Math.min(1, deck.host.ramPct / 100); height: 4; color: deck.host.ramPct >= 90 ? deck.hot : deck.accentSolid } }
            }
          }

          // NET
          BorderSurface {
            width: telRow.cellW; implicitHeight: Style.space(76); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(10); spacing: Style.space(5)
              Item {
                width: parent.width; implicitHeight: tn1.implicitHeight; height: implicitHeight
                Text { id: tn1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("net") }
                Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: "I/O" }
              }
              Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.subtitle; font.bold: true; color: deck.fg; text: deck.host.netSpeedText }
              Rectangle {
                width: parent.width; height: 4; color: deck.track
                Rectangle {
                  width: parent.width * deck.host.netActivityFrac; height: 4; color: deck.accentSolid
                  Behavior on width { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
                }
              }
            }
          }
        }

        MouseArea {
          id: telMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: deck.host && deck.host.hasWidget("corico.nucleo") ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: if (deck.host && deck.host.hasWidget("corico.nucleo")) deck.host.summonBarWidget("corico.nucleo", deck.win.screenName)
        }
      }
    }

    // ==================== TAB 2: PLUGINS HUB ====================
    Column {
      visible: deck.activeTab === "plugins"
      width: parent.width
      spacing: Style.space(14)

      Item {
        width: parent.width
        implicitHeight: plHdr.implicitHeight
        height: implicitHeight
        PanelSectionHeader { id: plHdr; anchors.left: parent.left; text: deck.strings.t("plugins"); foreground: deck.fg; fontFamily: deck.fontFamily }
        Text { anchors.right: parent.right; anchors.baseline: plHdr.baseline; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("pinHint") }
      }

      // Rich 2-column Plugin Cards with 1-click Pin toggle
      Grid {
        width: parent.width
        columns: 2
        spacing: Style.spacing.sm
        readonly property real cardW: Math.floor((width - spacing) / 2)

        Repeater {
          model: deck.host ? deck.host.allUserPlugins : []
          BorderSurface {
            id: pCard
            required property var modelData
            width: parent.cardW
            implicitHeight: Style.space(64)
            height: implicitHeight
            radius: Style.cornerRadius
            color: pCardMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(
              pCard.modelData.onCompact ? Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.42) : deck.track,
              Math.max(1, Style.spacing.hairline)
            )

            // Left accent stripe for pinned plugins
            Rectangle {
              visible: pCard.modelData.onCompact
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Math.max(3, Style.space(3))
              color: deck.accentSolid
            }

            MouseArea {
              id: pCardMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(m) {
                if (m.button === Qt.RightButton) deck.host.togglePluginPin(pCard.modelData.id)
                else deck.host.summonBarWidget(pCard.modelData.id, deck.win.screenName)
              }
            }

            Row {
              anchors.left: parent.left
              anchors.leftMargin: Style.space(12)
              anchors.right: pinBtn.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.spacing.sm

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(34); height: Style.space(34); radius: Style.cornerRadius
                color: deck.track
                Text {
                  anchors.centerIn: parent; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.subtitle; color: deck.fg
                  text: pCard.modelData.glyph
                }
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(Style.space(60), parent.width - Style.space(42))
                spacing: Style.space(2)
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Style.font.body; font.bold: true; color: deck.fg
                  text: pCard.modelData.name
                }
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                  text: deck.host.pluginLiveSubtitle(pCard.modelData.id, pCard.modelData.description)
                }
              }
            }

            Button {
              id: pinBtn
              z: 2
              anchors.right: parent.right
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; selected: pCard.modelData.onCompact
              horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
              text: pCard.modelData.onCompact ? "●" : "○"
              tooltipText: deck.strings.t("pinHint")
              onClicked: deck.host.togglePluginPin(pCard.modelData.id)
            }
          }
        }
      }

      // Balanced Live Omarchy Bar Widgets Split Shelf (live on primary, quick launchers on secondary!)
      Column {
        visible: deck.host && deck.host.expandedSystemWidgets.length > 0
        width: parent.width
        spacing: Style.spacing.sm

        PanelSectionHeader { text: deck.strings.t("widgets"); foreground: deck.fg; fontFamily: deck.fontFamily }

        BorderSurface {
          visible: deck.win.isFullIsland
          width: parent.width
          implicitHeight: splitWidgetsWrap.implicitHeight + Style.space(16)
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Item {
            id: splitWidgetsWrap
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(8)
            readonly property bool stacked: (infoRow.implicitWidth + ctrlRow.implicitWidth + Style.space(16)) > width
            implicitHeight: stacked
              ? infoRow.implicitHeight + Style.space(6) + ctrlRow.implicitHeight
              : Math.max(infoRow.implicitHeight, ctrlRow.implicitHeight)
            height: implicitHeight

            Row {
              id: infoRow
              anchors.left: parent.left
              anchors.top: parent.top
              spacing: Style.space(6)
              Repeater {
                model: deck.win.isFullIsland && deck.host ? deck.host.expandedInfoWidgets : []
                WidgetSlot {
                  required property var modelData
                  host: deck.host; screenName: deck.win.screenName
                  widgetId: modelData.id; widgetSettings: modelData.settings
                  slotHeight: Math.max(Style.space(38), deck.win.compactH + Style.space(4)); gapAfter: Style.space(4)
                  underFullscreen: deck.win.underFullscreen; hoverCell: true
                }
              }
            }

            Row {
              id: ctrlRow
              anchors.right: splitWidgetsWrap.stacked ? undefined : parent.right
              anchors.left: splitWidgetsWrap.stacked ? parent.left : undefined
              anchors.top: splitWidgetsWrap.stacked ? infoRow.bottom : parent.top
              anchors.topMargin: splitWidgetsWrap.stacked ? Style.space(6) : 0
              spacing: Style.space(6)
              Repeater {
                model: deck.win.isFullIsland && deck.host ? deck.host.expandedControlWidgets : []
                WidgetSlot {
                  required property var modelData
                  host: deck.host; screenName: deck.win.screenName
                  widgetId: modelData.id; widgetSettings: modelData.settings
                  slotHeight: Math.max(Style.space(38), deck.win.compactH + Style.space(4)); gapAfter: Style.space(4)
                  underFullscreen: deck.win.underFullscreen; hoverCell: true
                }
              }
            }
          }
        }

        // Secondary monitor fallback: clean clickable launchers routed to mounted Omarchy widgets
        Flow {
          visible: !deck.win.isFullIsland
          width: parent.width
          spacing: Style.spacing.sm

          Repeater {
            model: !deck.win.isFullIsland && deck.host
              ? deck.host.expandedSystemWidgets.filter(function(w) {
                  return w.id !== "omarchy.keyboard-layout" && w.id !== "omarchy.tray"
                    && w.id !== "omarchy.indicators" && w.id !== "omarchy.system-update"
                })
              : []
            Button {
              required property var modelData
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
              bordered: true; horizontalPadding: Style.space(12); verticalPadding: Style.space(6)
              text: deck.host.widgetDisplayName(modelData.id)
              onClicked: deck.host.summonBarWidget(modelData.id, deck.win.screenName)
            }
          }
        }
      }
    }

    // ==================== TAB 3: FLOW (TIMER + CAPTURES + NOTIFICATIONS) ====================
    Column {
      visible: deck.activeTab === "flow"
      width: parent.width
      spacing: Style.space(14)

      Row {
        width: parent.width
        spacing: Style.spacing.sm
        readonly property real halfW: Math.floor((width - spacing) / 2)

        // Focus Timer Card (detaches to Magnetic Satellite Pill!)
        BorderSurface {
          width: parent.halfW
          implicitHeight: Math.max(pomoCol.implicitHeight, captureCol.implicitHeight) + Style.space(26)
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.host.pomoRunning ? deck.accentSolid : deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: pomoCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(13)
            spacing: Style.spacing.sm

            Item {
              width: parent.width; implicitHeight: ph1.implicitHeight; height: implicitHeight
              PanelSectionHeader { id: ph1; anchors.left: parent.left; text: deck.strings.t("flow.timer"); foreground: deck.fg; fontFamily: deck.fontFamily }
              Text {
                anchors.right: parent.right; anchors.baseline: ph1.baseline
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption
                color: deck.host.pomoRunning ? deck.accentSolid : deck.dim
                text: deck.host.pomoRunning
                  ? deck.strings.t(deck.host.pomoPhase === "break" ? "flow.break" : "flow.focus").arg(Commons.I18n.formatNumber(deck.host.pomoRound, 0))
                  : deck.strings.t("flow.ready")
              }
            }

            Text {
              textFormat: Text.PlainText
              font.family: deck.fontFamily
              font.pixelSize: Style.font.display + Style.space(4)
              font.bold: true
              color: deck.fg
              text: deck.win.formatDuration(deck.host.pomoSeconds)
            }

            Row {
              spacing: Style.spacing.sm
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; selected: deck.host.pomoRunning; horizontalPadding: Style.space(12); verticalPadding: Style.space(6)
                text: deck.host.pomoRunning ? ("󰏤 " + deck.strings.t("flow.pause")) : ("󰐊 " + deck.strings.t("flow.start"))
                onClicked: deck.host.togglePomo()
              }
              Button {
                visible: deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
                text: "󰒭"
                tooltipText: deck.strings.t("flow.skip")
                onClicked: deck.host.skipPomo()
              }
              Button {
                visible: deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
                text: "󰓛"
                tooltipText: deck.strings.t("flow.reset")
                onClicked: deck.host.resetPomo()
              }
              Button {
                visible: !deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
                text: "25m"
                onClicked: deck.host.setPomoMinutes(25)
              }
              Button {
                visible: !deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(6)
                text: "5m"
                onClicked: deck.host.setPomoMinutes(5)
              }
            }
          }
        }

        // Quick Captures Card (Region / OCR / Video / QR)
        BorderSurface {
          width: parent.halfW
          implicitHeight: Math.max(pomoCol.implicitHeight, captureCol.implicitHeight) + Style.space(26)
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: captureCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(13)
            spacing: Style.spacing.sm

            PanelSectionHeader { text: deck.strings.t("flow.capture"); foreground: deck.fg; fontFamily: deck.fontFamily }

            Grid {
              width: parent.width
              columns: 2
              spacing: Style.spacing.sm
              readonly property real cw: Math.floor((width - spacing) / 2)

              Button {
                width: parent.cw; foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; verticalPadding: Style.space(9)
                text: "󰩭 " + deck.strings.t("flow.region")
                onClicked: deck.host.runCapture("omarchy-capture-region")
              }
              Button {
                width: parent.cw; foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; verticalPadding: Style.space(9)
                text: "󰊄 " + deck.strings.t("flow.ocr")
                onClicked: deck.host.runCapture("omarchy-capture-text")
              }
              Button {
                width: parent.cw; foreground: deck.host.recordingActive ? deck.hot : deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; selected: deck.host.recordingActive; verticalPadding: Style.space(9)
                text: "󰻂 " + (deck.host.recordingActive ? deck.strings.t("flow.stop") : deck.strings.t("flow.video"))
                onClicked: deck.host.startOrStopRecording()
              }
              Button {
                width: parent.cw; foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.bodySmall
                bordered: true; verticalPadding: Style.space(9)
                text: "󰐲 " + deck.strings.t("flow.qr")
                onClicked: deck.host.runCapture("omarchy-capture-qr")
              }
            }
          }
        }
      }

      // Live Omarchy Notifications Feed
      BorderSurface {
        width: parent.width
        implicitHeight: notifCol.implicitHeight + Style.space(26)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: notifCol
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(13)
          spacing: Style.spacing.sm

          Item {
            width: parent.width; implicitHeight: Math.max(nh.implicitHeight, clrBtn.implicitHeight); height: implicitHeight
            PanelSectionHeader { id: nh; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: deck.strings.t("flow.notifs"); foreground: deck.fg; fontFamily: deck.fontFamily }
            Button {
              id: clrBtn
              visible: deck.host.recentNotifications.length > 0
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(4)
              text: deck.strings.t("flow.clear")
              onClicked: deck.host.clearNotifications()
            }
          }

          Text {
            visible: deck.host.recentNotifications.length === 0
            textFormat: Text.PlainText
            font.family: deck.fontFamily
            font.pixelSize: Style.font.bodySmall
            color: deck.dim
            text: deck.strings.t("flow.emptyNotifs")
          }

          Repeater {
            model: deck.host ? deck.host.recentNotifications : []
            Rectangle {
              required property var modelData
              width: parent.width
              implicitHeight: nItemCol.implicitHeight + Style.space(16)
              height: implicitHeight
              radius: Style.cornerRadius
              color: Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.04)
              border.width: Math.max(1, Style.spacing.hairline)
              border.color: deck.track

              Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: Math.max(3, Style.space(3)); color: deck.accentSolid
              }

              Column {
                id: nItemCol
                anchors.left: parent.left; anchors.leftMargin: Style.space(12)
                anchors.right: parent.right; anchors.rightMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Item {
                  width: parent.width; implicitHeight: nApp.implicitHeight; height: implicitHeight
                  Text {
                    id: nApp; anchors.left: parent.left; textFormat: Text.PlainText
                    font.family: deck.fontFamily; font.pixelSize: Style.font.bodySmall; font.bold: true; color: deck.fg
                    text: modelData.app + (modelData.count > 1 ? (" ×" + Commons.I18n.formatNumber(modelData.count, 0)) : "")
                  }
                  Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.relativeTime(modelData.ts) }
                }
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                  text: modelData.summary + (modelData.body ? " — " + modelData.body : "")
                }
              }
            }
          }
        }
      }
    }

    // ==================== TAB 4: INTEGRATED COMMAND PALETTE ====================
    Column {
      visible: deck.activeTab === "cmd"
      width: parent.width
      spacing: Style.spacing.sm

      BorderSurface {
        width: parent.width
        implicitHeight: Style.space(42)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Qt.rgba(0, 0, 0, 0.28)
        borderSpec: Border.flat(Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.55), Math.max(1, Style.spacing.hairline))

        Row {
          anchors.fill: parent
          anchors.leftMargin: Style.space(14)
          anchors.rightMargin: Style.space(14)
          spacing: Style.spacing.sm

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            font.family: deck.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            color: deck.accentSolid
            text: "⌘"
          }

          Item {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(Style.space(80), parent.width - Style.space(32))
            height: parent.height

            Text {
              visible: cmdInput.text === ""
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.right: parent.right
              elide: Text.ElideRight
              textFormat: Text.PlainText
              font.family: deck.fontFamily
              font.pixelSize: Style.font.bodySmall
              color: deck.dim
              text: deck.strings.t("cmd.placeholder")
            }

            TextInput {
              id: cmdInput
              anchors.fill: parent
              verticalAlignment: TextInput.AlignVCenter
              color: deck.fg
              selectionColor: Style.selectedFillFor(deck.fg, deck.accent)
              selectedTextColor: deck.fg
              font.family: deck.fontFamily
              font.pixelSize: Style.font.body
              clip: true
              onTextChanged: deck.selectedCmdIdx = 0
              Keys.onEscapePressed: deck.host.collapseAll()
              Keys.onDownPressed: {
                if (deck.filteredCommands.length > 0)
                  deck.selectedCmdIdx = (deck.selectedCmdIdx + 1) % deck.filteredCommands.length
              }
              Keys.onUpPressed: {
                if (deck.filteredCommands.length > 0)
                  deck.selectedCmdIdx = (deck.selectedCmdIdx - 1 + deck.filteredCommands.length) % deck.filteredCommands.length
              }
              Keys.onReturnPressed: {
                if (deck.filteredCommands.length > 0)
                  deck.runCommandEntry(deck.filteredCommands[Math.min(deck.selectedCmdIdx, deck.filteredCommands.length - 1)])
              }
              Keys.onEnterPressed: {
                if (deck.filteredCommands.length > 0)
                  deck.runCommandEntry(deck.filteredCommands[Math.min(deck.selectedCmdIdx, deck.filteredCommands.length - 1)])
              }
              Keys.onTabPressed: function(ev) {
                ev.accepted = true
                deck.host.activeTab = (ev.modifiers & Qt.ShiftModifier) ? "flow" : "deck"
                deck.win.focusDismiss()
              }
              Keys.onBacktabPressed: function(ev) {
                ev.accepted = true
                deck.host.activeTab = "flow"
                deck.win.focusDismiss()
              }
            }
          }
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(5)

        Repeater {
          model: deck.filteredCommands
          Rectangle {
            required property var modelData
            required property int index
            width: parent.width
            implicitHeight: Style.space(40)
            height: implicitHeight
            radius: Style.cornerRadius
            color: index === deck.selectedCmdIdx
              ? Style.selectedFillFor(deck.fg, deck.accent)
              : (cmdRowMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent))
            border.width: Math.max(1, Style.spacing.hairline)
            border.color: index === deck.selectedCmdIdx ? deck.accentSolid : deck.track

            Item {
              anchors.fill: parent
              anchors.leftMargin: Style.space(14)
              anchors.rightMargin: Style.space(14)
              Text {
                anchors.left: parent.left; anchors.right: cCat.left; anchors.rightMargin: Style.spacing.sm
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: deck.fontFamily; font.pixelSize: Style.font.bodySmall; font.bold: index === deck.selectedCmdIdx
                color: deck.fg
                text: modelData.label
              }
              Text {
                id: cCat
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption
                color: deck.dim
                text: modelData.cat
              }
            }

            MouseArea {
              id: cmdRowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: deck.selectedCmdIdx = index
              onClicked: deck.runCommandEntry(modelData)
            }
          }
        }

        Text {
          visible: deck.filteredCommands.length === 0
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          font.family: deck.fontFamily
          font.pixelSize: Style.font.bodySmall
          color: deck.dim
          text: deck.strings.t("cmd.noResults")
        }
      }
    }
  }
}
