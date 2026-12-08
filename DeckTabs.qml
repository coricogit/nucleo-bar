import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Núcleo Bar v5.0 — Right-Stage 5-View Command Deck inside MONOLITH // OXIDE:
// 1. DECK    — Workspaces + One-Click Modes + 8-Control Matrix + Live Telemetry
//              with Sparklines + Claudito & Superwhisper status bar.
// 2. PLUGINS — Rich 2-column plugin cards with 1-click ●/○ bar pinning +
//              Omarchy Bar Widgets shelf.
// 3. FLOW    — Unified Focus Timer (25m/50m/5m), Quick Captures + Color Picker
//              (hyprpicker), Recent Clipboard Peek (last 3), Notifications feed.
// 4. HW      — Direct Hardware Deck: Mouse DPI/battery, Akko RGB modes/intensity,
//              Mini Screen live faces, Monitors & Display scenes.
// 5. CMD     — Universal Command Palette across modes, plugins, hardware, audio,
//              captures, workspaces 1-10, and bar style switch.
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
  readonly property color warm: win.warm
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

  function fmtDur(sec) {
    var m = Math.floor(Math.max(0, sec) / 60)
    var h = Math.floor(m / 60)
    if (h > 0) return strings.t("dur.hm").arg(Commons.I18n.formatNumber(h, 0)).arg(Commons.I18n.formatNumber(m % 60, 0))
    return strings.t("dur.m").arg(Commons.I18n.formatNumber(m, 0))
  }
  // Mode colors come from the theme; lightness steps keep them apart on monochrome themes.
  function statColor(id) {
    if (id === "std") return Qt.rgba(fg.r, fg.g, fg.b, 0.22)
    var c = host.modeColor(id)
    var a = id === "deep" ? 1.0 : (id === "gaming" ? 0.82 : (id === "call" ? 0.62 : (id === "chill" ? 0.46 : 0.7)))
    return Qt.rgba(c.r, c.g, c.b, a)
  }

  // ---------- Modes model + custom mode editor draft ----------
  readonly property var modeCards: {
    var out = []
    if (!host) return out
    var builtin = [
      { id: "deep", sub: strings.t("mode.deepSub") },
      { id: "gaming", sub: strings.t("mode.gamingSub") },
      { id: "call", sub: strings.t("mode.callSub") },
      { id: "chill", sub: strings.t("mode.chillSub") }
    ]
    for (var i = 0; i < builtin.length; i++)
      out.push({ id: builtin[i].id, glyph: host.modeGlyph(builtin[i].id), name: host.modeName(builtin[i].id), sub: builtin[i].sub, custom: false })
    var cm = host.customModes || []
    for (var j = 0; j < cm.length; j++) {
      var c = cm[j]
      var bits = []
      if (c.profile) bits.push(strings.t("power.short." + c.profile))
      if (c.dnd) bits.push(strings.t("ctrl.dnd"))
      if (c.awake) bits.push(strings.t("ctrl.awake"))
      if (c.warmth >= 0) bits.push(strings.t("percent").arg(Commons.I18n.formatNumber(c.warmth, 0)))
      if (c.face) bits.push(strings.t("face." + c.face))
      out.push({ id: c.id, glyph: c.glyph, name: c.name, sub: bits.join(" · ") || strings.t("mode.keep"), custom: true })
    }
    return out
  }

  property bool modeEditorOpen: false
  property string draftId: ""
  property string draftGlyph: "◈"
  property string draftProfile: ""
  property bool draftDnd: false
  property bool draftAwake: false
  property bool draftWarmOn: false
  property int draftWarmth: 50
  property string draftFace: ""

  function openModeEditor(id) {
    var c = id ? host.customModeById(id) : null
    draftId = c ? c.id : ""
    draftNameField.text = c ? c.name : ""
    draftGlyph = c ? c.glyph : "◈"
    draftProfile = c ? c.profile : ""
    draftDnd = c ? c.dnd : false
    draftAwake = c ? c.awake : false
    draftWarmOn = !!c && c.warmth >= 0
    draftWarmth = c && c.warmth >= 0 ? c.warmth : 50
    draftFace = c ? c.face : ""
    modeEditorOpen = true
    Qt.callLater(function() { draftNameField.forceActiveFocus() })
  }
  function saveDraft() {
    var id = host.saveCustomMode({
      id: draftId, name: draftNameField.text, glyph: draftGlyph, profile: draftProfile,
      dnd: draftDnd, awake: draftAwake, warmth: draftWarmOn ? draftWarmth : -1, face: draftFace
    })
    if (id) modeEditorOpen = false
    else draftNameField.forceActiveFocus()
  }

  // ---------- Quick typed commands: turbo 30 · noche 40 · vol 50 · foco 45 ----------
  readonly property var quickCommand: {
    var q = String(cmdInput.text || "").trim().toLowerCase()
    if (!q) return null
    var m = q.match(/^(?:turbo|juego|game)\s+(\d{1,3}|off|apagar|inf|∞)$/)
    if (m) {
      if (m[1] === "off" || m[1] === "apagar" || m[1] === "0")
        return { label: "󰊗 " + strings.t("cmd.parsedTurboOff"), cat: strings.t("cmd.catQuick"), kind: "quick", arg: { op: "turbo", n: -1 } }
      var tn = (m[1] === "inf" || m[1] === "∞") ? 0 : Math.max(1, Math.min(240, parseInt(m[1], 10)))
      return { label: "󰊗 " + strings.t("cmd.parsedTurbo").arg(host.turboDurationLabel(tn)), cat: strings.t("cmd.catQuick"), kind: "quick", arg: { op: "turbo", n: tn } }
    }
    m = q.match(/^(?:noche|night|calidez|warm(?:th)?)\s+(\d{1,3})%?$/)
    if (m) {
      var wn = Math.min(100, parseInt(m[1], 10))
      return { label: "󰔎 " + strings.t("cmd.parsedNight").arg(Commons.I18n.formatNumber(wn, 0)), cat: strings.t("cmd.catQuick"), kind: "quick", arg: { op: "night", n: wn } }
    }
    m = q.match(/^(?:vol|volumen|volume)\s+(\d{1,3})%?$/)
    if (m) {
      var vn = Math.min(100, parseInt(m[1], 10))
      return { label: "󰕾 " + strings.t("cmd.parsedVol").arg(Commons.I18n.formatNumber(vn, 0)), cat: strings.t("cmd.catQuick"), kind: "quick", arg: { op: "vol", n: vn } }
    }
    m = q.match(/^(?:foco|focus|pomo|timer)\s+(\d{1,3})$/)
    if (m) {
      var fn = Math.max(1, Math.min(180, parseInt(m[1], 10)))
      return { label: "󰔟 " + strings.t("cmd.parsedFocus").arg(Commons.I18n.formatNumber(fn, 0)), cat: strings.t("cmd.catQuick"), kind: "quick", arg: { op: "focus", n: fn } }
    }
    return null
  }

  // ---------- Integrated Command Palette model ----------
  property int selectedCmdIdx: 0

  readonly property var allCommands: {
    var out = []
    if (!host) return out

    // One-Click Modes
    out.push({ label: "󰔟 " + strings.t("mode.deep"), sub: "deep work pomodoro dnd", cat: strings.t("cmd.catMode"), kind: "mode", arg: "deep" })
    out.push({ label: "󰊗 " + strings.t("mode.gaming"), sub: "gaming turbo performance", cat: strings.t("cmd.catMode"), kind: "mode", arg: "gaming" })
    out.push({ label: "󰍬 " + strings.t("mode.call"), sub: "call voice mic superwhisper", cat: strings.t("cmd.catMode"), kind: "mode", arg: "call" })
    out.push({ label: "󰔎 " + strings.t("mode.chill"), sub: "chill night warm 3600k", cat: strings.t("cmd.catMode"), kind: "mode", arg: "chill" })
    var cms = host.customModes || []
    for (var ci = 0; ci < cms.length; ci++)
      out.push({ label: cms[ci].glyph + " " + cms[ci].name, sub: "mode custom", cat: strings.t("cmd.catMode"), kind: "mode", arg: cms[ci].id })

    // Bar style, background look & core audio/voice actions
    out.push({ label: "󰕰 " + (host.barStyle === "rail" ? strings.t("bar.switchToMonolith") : strings.t("bar.switchToRail")), sub: "bar style rail monolith", cat: strings.t("cmd.catSystem"), kind: "action", arg: "barStyle" })
    out.push({ label: "󰂴 " + strings.t("bg.cmdPrefix").arg(strings.t("bg.opaque")), sub: "background opaque solid opaco", cat: strings.t("cmd.catSystem"), kind: "bg", arg: "opaque" })
    out.push({ label: "󰂵 " + strings.t("bg.cmdPrefix").arg(strings.t("bg.glassy")), sub: "background glassy blur glass", cat: strings.t("cmd.catSystem"), kind: "bg", arg: "glassy" })
    out.push({ label: "󰂷 " + strings.t("bg.cmdPrefix").arg(strings.t("bg.transparent")), sub: "background transparent none clear", cat: strings.t("cmd.catSystem"), kind: "bg", arg: "none" })
    out.push({ label: "󰍭 " + strings.t("mic.toggle"), sub: "mic mute pipewire", cat: strings.t("cmd.catToggle"), kind: "action", arg: "micMute" })
    out.push({ label: "󰍬 " + strings.t("voice.toggle"), sub: "superwhisper dictate", cat: strings.t("cmd.catFlow"), kind: "action", arg: "voice" })
    out.push({ label: "󰈊 " + strings.t("flow.colorPicker"), sub: "hyprpicker color", cat: strings.t("cmd.catCapture"), kind: "action", arg: "colorPicker" })
    out.push({ label: "󰾰 " + strings.t("tab.hw"), sub: "hardware mouse rgb lcd monitor", cat: strings.t("cmd.catSystem"), kind: "tab", arg: "hw" })
    out.push({ label: "󱐋 " + strings.t("power.cycle"), sub: "power profile performance balanced", cat: strings.t("cmd.catToggle"), kind: "action", arg: "powerCycle" })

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
    out.push({ label: "󰊗 " + strings.t("ctrl.game"), sub: "Game Turbo", cat: strings.t("cmd.catToggle"), kind: "action", arg: "game" })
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
    if (!q) return list.slice(0, 9)
    var out = quickCommand ? [quickCommand] : []
    for (var i = 0; i < list.length && out.length < 10; i++) {
      var hay = (list[i].label + " " + list[i].sub + " " + list[i].cat).toLowerCase()
      if (hay.indexOf(q) >= 0) out.push(list[i])
    }
    return out
  }

  function runCommandEntry(entry) {
    if (!entry || !host) return
    if (entry.kind === "quick") {
      var a = entry.arg
      if (a.op === "turbo") {
        if (a.n < 0) { if (host.turboActive) host.toggleTurboMode() }
        else { host.setTurboMinutes(a.n); if (!host.turboActive) host.toggleTurboMode() }
      }
      else if (a.op === "night") host.setNightWarmthPct(a.n)
      else if (a.op === "vol") host.setVolume(a.n)
      else if (a.op === "focus") host.startPomoMinutes(a.n)
    } else if (entry.kind === "mode") {
      host.applyMode(entry.arg)
    } else if (entry.kind === "bg") {
      host.setBarBackground(entry.arg)
    } else if (entry.kind === "tab") {
      host.activeTab = entry.arg
    } else if (entry.kind === "plugin" || entry.kind === "widget") {
      host.summonBarWidget(entry.arg, win.screenName)
    } else if (entry.kind === "ws") {
      win.focusWorkspaceSlot(Number(entry.arg))
      host.collapseAll()
    } else if (entry.kind === "pin") {
      host.togglePluginPin(entry.arg)
    } else if (entry.kind === "action") {
      if (entry.arg === "barStyle") host.toggleBarStyle()
      else if (entry.arg === "micMute") host.toggleMicMute()
      else if (entry.arg === "voice") host.toggleVoiceDictation()
      else if (entry.arg === "colorPicker") host.runColorPicker()
      else if (entry.arg === "powerCycle") host.cyclePowerProfile()
      else if (entry.arg === "dnd") host.toggleDnd()
      else if (entry.arg === "awake") host.toggleStayAwake()
      else if (entry.arg === "night") host.toggleNightLight()
      else if (entry.arg === "game") host.toggleTurboMode()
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
    spacing: Style.space(11)

    // ==================== TAB 1: DECK (MODES · WORKSPACES · MATRIX · SPARKLINES · AI/VOICE) ====================
    Column {
      visible: deck.activeTab === "deck"
      width: parent.width
      spacing: Style.space(11)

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
          spacing: Style.space(6)

          Repeater {
            model: deck.win.workspaces
            Button {
              id: expWs
              required property var modelData
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; selected: expWs.modelData.active
              horizontalPadding: Style.space(11); verticalPadding: Style.space(5)
              text: expWs.modelData.label
              onClicked: {
                deck.win.focusWorkspace(expWs.modelData.id)
                deck.host.collapseAll()
              }
            }
          }

          Button {
            foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
            bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(5)
            text: "+"
            tooltipText: deck.strings.t("newWorkspace")
            onClicked: { deck.win.focusEmptyWorkspace(); deck.host.collapseAll() }
          }
        }

        Row {
          id: wsRightRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(6)

          Button {
            foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
            bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(5)
            text: deck.win.modeGlyph(deck.win.activeMode) + " " + deck.win.modeLabel(deck.win.activeMode)
            tooltipText: deck.strings.t("cycleLayout")
            onClicked: deck.win.cycleWorkspaceMode()
          }
          Button {
            foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
            bordered: true; horizontalPadding: Style.space(9); verticalPadding: Style.space(5)
            text: "󰐃"
            tooltipText: deck.strings.t("popWindow")
            onClicked: deck.host.popActiveWindow()
          }
        }
      }

      // 1B. Modes: built-in + custom (right-click a custom one to edit, + to create)
      Column {
        width: parent.width
        spacing: Style.space(6)

        Item {
          width: parent.width; implicitHeight: mHdr.implicitHeight; height: implicitHeight
          Text {
            id: mHdr; anchors.left: parent.left; textFormat: Text.PlainText
            font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.dim
            text: deck.strings.t("mode.header")
          }
          Text {
            anchors.right: parent.right; textFormat: Text.PlainText
            font.family: deck.fontFamily; font.pixelSize: Style.font.caption
            color: deck.host && deck.host.activeMode ? deck.host.modeColor(deck.host.activeMode) : deck.dim
            text: (deck.host ? deck.host.modeName(deck.host.activeMode) : "")
              + (deck.host && deck.host.autoModeSource !== "" && deck.host.autoModeSource === deck.host.activeMode ? " · " + deck.strings.t("auto.badge") : "")
          }
        }

        Grid {
          width: parent.width
          columns: 4
          spacing: Style.space(7)
          readonly property real modeW: Math.floor((width - spacing * 3) / 4)

          Repeater {
            model: deck.modeCards

            Rectangle {
              id: modeCard
              required property var modelData
              readonly property bool isActive: !!deck.host && deck.host.activeMode === modelData.id
              readonly property color tint: deck.host ? deck.host.modeColor(modelData.id) : deck.accentSolid
              width: parent.modeW
              implicitHeight: Style.space(52)
              height: implicitHeight
              radius: Style.cornerRadius
              color: isActive
                ? Qt.rgba(tint.r, tint.g, tint.b, 0.16)
                : (mcMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent))
              border.width: Math.max(1, Style.spacing.hairline)
              border.color: isActive ? tint : deck.track
              Behavior on color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

              Rectangle {
                visible: modeCard.isActive
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: Math.max(3, Style.space(3)); color: modeCard.tint
              }

              Column {
                anchors.left: parent.left; anchors.leftMargin: Style.space(9)
                anchors.right: parent.right; anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg
                  text: modeCard.modelData.glyph + " " + modeCard.modelData.name
                }
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim
                  text: modeCard.modelData.sub
                }
              }

              MouseArea {
                id: mcMouse
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onEntered: if (modeCard.modelData.custom) deck.host.showTooltip(modeCard, deck.strings.t("mode.editHint"))
                onExited: deck.host.hideTooltip(modeCard)
                onClicked: function(mouse) {
                  if (mouse.button === Qt.RightButton) {
                    if (modeCard.modelData.custom) deck.openModeEditor(modeCard.modelData.id)
                  } else {
                    deck.host.applyMode(modeCard.modelData.id)
                  }
                }
              }
            }
          }

          Rectangle {
            id: addModeCard
            visible: !!deck.host && deck.host.customModes.length < 8
            width: parent.modeW
            implicitHeight: Style.space(52)
            height: implicitHeight
            radius: Style.cornerRadius
            color: addMouse.containsMouse || deck.modeEditorOpen ? Style.hoverFillFor(deck.fg, deck.accent) : "transparent"
            border.width: Math.max(1, Style.spacing.hairline)
            border.color: deck.track
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
              text: "+ " + deck.strings.t("mode.new")
            }
            MouseArea {
              id: addMouse
              anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onClicked: deck.openModeEditor("")
            }
          }
        }

        // Custom mode editor
        BorderSurface {
          visible: deck.modeEditorOpen
          width: parent.width
          implicitHeight: editorCol.implicitHeight + Style.space(22)
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(Qt.rgba(deck.accentSolid.r, deck.accentSolid.g, deck.accentSolid.b, 0.6), Math.max(1, Style.spacing.hairline))

          Column {
            id: editorCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(11)
            spacing: Style.space(9)

            PanelSectionHeader {
              text: deck.draftId ? deck.strings.t("mode.edit") : deck.strings.t("mode.new")
              foreground: deck.fg; fontFamily: deck.fontFamily
            }

            Row {
              width: parent.width
              spacing: Style.space(8)
              Text {
                width: Style.space(84); anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                text: deck.strings.t("mode.name")
              }
              TextField {
                id: draftNameField
                width: parent.width - Style.space(92)
                foreground: deck.fg; accent: deck.accent
                font.family: deck.fontFamily; font.pixelSize: Style.font.bodySmall
                placeholderText: deck.strings.t("mode.namePlaceholder")
                maximumLength: 24
                onAccepted: deck.saveDraft()
                Keys.onEscapePressed: deck.modeEditorOpen = false
              }
            }

            Row {
              width: parent.width
              spacing: Style.space(8)
              Text {
                width: Style.space(84); anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                text: deck.strings.t("mode.icon")
              }
              ButtonGroup {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                options: ["◈", "󰕾", "󰎆", "󰈹", "󰠮", "󰄛", "󰖔", "󰋑"]
                value: deck.draftGlyph
                onChanged: function(v) { deck.draftGlyph = v }
              }
            }

            Row {
              width: parent.width
              spacing: Style.space(8)
              Text {
                width: Style.space(84); anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                text: deck.strings.t("mode.profile")
              }
              ButtonGroup {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                options: [
                  { value: "", label: deck.strings.t("mode.keep") },
                  { value: "performance", label: deck.strings.t("power.short.performance") },
                  { value: "balanced", label: deck.strings.t("power.short.balanced") },
                  { value: "power-saver", label: deck.strings.t("power.short.power-saver") }
                ]
                value: deck.draftProfile
                onChanged: function(v) { deck.draftProfile = v }
              }
            }

            Row {
              spacing: Style.space(16)
              Row {
                spacing: Style.space(6)
                ToggleSwitch {
                  anchors.verticalCenter: parent.verticalCenter
                  foreground: deck.fg; accent: deck.accent
                  checked: deck.draftDnd
                  onToggled: deck.draftDnd = !deck.draftDnd
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.fg
                  text: deck.strings.t("ctrl.dnd")
                }
              }
              Row {
                spacing: Style.space(6)
                ToggleSwitch {
                  anchors.verticalCenter: parent.verticalCenter
                  foreground: deck.fg; accent: deck.accent
                  checked: deck.draftAwake
                  onToggled: deck.draftAwake = !deck.draftAwake
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.fg
                  text: deck.strings.t("ctrl.awake")
                }
              }
              Row {
                spacing: Style.space(6)
                ToggleSwitch {
                  anchors.verticalCenter: parent.verticalCenter
                  foreground: deck.fg; accent: deck.accent
                  checked: deck.draftWarmOn
                  onToggled: deck.draftWarmOn = !deck.draftWarmOn
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.fg
                  text: deck.strings.t("mode.warmth")
                }
              }
            }

            Row {
              visible: deck.draftWarmOn
              width: parent.width
              spacing: Style.space(8)
              Text {
                width: Style.space(84); anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                text: deck.strings.t("warmth")
              }
              PanelSlider {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Style.space(140)
                height: Style.space(20)
                minimum: 0; maximum: 100; step: 1; integer: true
                value: deck.draftWarmth
                trackColor: deck.track; fillColor: Commons.Color.warning; knobColor: deck.fg
                onMoved: function(v) { deck.draftWarmth = Math.round(v) }
                onReleased: function(v) { deck.draftWarmth = Math.round(v) }
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.fg
                text: deck.strings.t("percent").arg(Commons.I18n.formatNumber(deck.draftWarmth, 0))
              }
            }

            Row {
              width: parent.width
              spacing: Style.space(8)
              Text {
                width: Style.space(84); anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                text: deck.strings.t("mode.face")
              }
              Flow {
                width: parent.width - Style.space(92)
                spacing: Style.space(5)
                Repeater {
                  model: [""].concat(deck.host ? deck.host.miniFaces : [])
                  Button {
                    required property var modelData
                    foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                    bordered: true; selected: deck.draftFace === modelData
                    horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                    text: modelData === "" ? deck.strings.t("mode.keep") : deck.strings.t("face." + modelData)
                    onClicked: deck.draftFace = modelData
                  }
                }
              }
            }

            Row {
              spacing: Style.space(6)
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: true
                horizontalPadding: Style.space(12); verticalPadding: Style.space(5)
                text: deck.strings.t("mode.save")
                onClicked: deck.saveDraft()
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true
                horizontalPadding: Style.space(12); verticalPadding: Style.space(5)
                text: deck.strings.t("mode.cancel")
                onClicked: deck.modeEditorOpen = false
              }
              Button {
                visible: deck.draftId !== ""
                foreground: deck.hot; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true
                horizontalPadding: Style.space(12); verticalPadding: Style.space(5)
                text: deck.strings.t("mode.delete")
                onClicked: { deck.host.deleteCustomMode(deck.draftId); deck.modeEditorOpen = false }
              }
            }
          }
        }
      }

      // 1C. Tactical Control Matrix (8 Controls in 4x2 grid)
      BorderSurface {
        width: parent.width
        implicitHeight: matrixCol.implicitHeight + Style.space(20)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: matrixCol
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(10)
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.dim
            text: deck.strings.t("ctrl.matrix")
          }

          Grid {
            width: parent.width
            columns: 4
            spacing: Style.space(6)
            readonly property real cellW: Math.floor((width - spacing * 3) / 4)

            Button {
              width: parent.cellW; foreground: deck.host.dndActive ? deck.hot : deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true; selected: deck.host.dndActive
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: "󰂛 " + deck.strings.t("ctrl.dnd")
              onClicked: deck.host.toggleDnd()
            }
            Button {
              width: parent.cellW; foreground: deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true; selected: deck.host.stayAwakeActive
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: " " + deck.strings.t("ctrl.awake")
              onClicked: deck.host.toggleStayAwake()
            }
            Button {
              width: parent.cellW; foreground: deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true; selected: deck.host.nightLightActive
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: "󰔎 " + deck.strings.t("ctrl.night")
              onClicked: deck.host.toggleNightLight()
            }
            Button {
              width: parent.cellW; foreground: deck.host.turboActive ? deck.host.modeColor("gaming") : deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true; selected: deck.host.turboActive
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: "󰊗 " + deck.strings.t("ctrl.game") + (deck.host.turboActive && deck.host.turboUntil > 0
                ? " " + deck.strings.t("dur.m").arg(Commons.I18n.formatNumber(Math.ceil(deck.host.turboSecondsLeft / 60), 0)) : "")
              tooltipText: deck.strings.t("turbo.duration").arg(deck.host.turboDurationLabel(deck.host.turboMinutes)) + " · " + deck.strings.t("turbo.tip")
              onClicked: deck.host.toggleTurboMode()
              onRightClicked: deck.host.cycleTurboMinutes()
            }
            Button {
              width: parent.cellW; foreground: deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true
              selected: (Quickshell.screens || []).length > 1 && deck.host.secondaryMinimal
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: (Quickshell.screens || []).length > 1
                ? ("󰍺 " + (deck.host.secondaryMinimal ? deck.strings.t("ctrl.monSmart") : deck.strings.t("ctrl.monAll")))
                : ("󰕰 " + (deck.host.barStyle === "rail" ? "Rail" : "Isla"))
              onClicked: {
                if ((Quickshell.screens || []).length > 1) deck.host.toggleSecondaryMinimal()
                else deck.host.toggleBarStyle()
              }
            }
            Button {
              width: parent.cellW; foreground: deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: "󰅌 " + deck.strings.t("ctrl.clipboard")
              onClicked: deck.host.openClipboard()
            }
            Button {
              width: parent.cellW; foreground: deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: "󰌾 " + deck.strings.t("ctrl.lock")
              onClicked: deck.host.lockSession()
            }
            Button {
              width: parent.cellW; foreground: deck.fg; accent: deck.accent
              fontFamily: deck.fontFamily; fontSize: Style.font.caption; bordered: true
              horizontalPadding: Style.space(4); verticalPadding: Style.space(7)
              text: "󰑓 " + deck.strings.t("ctrl.reload")
              onClicked: deck.host.reloadHyprland()
            }
          }
        }
      }

      // 1C-bis. Automatic modes · turbo duration · temperature alert
      BorderSurface {
        width: parent.width
        implicitHeight: autoRow.implicitHeight + Style.space(20)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Row {
          id: autoRow
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(10)
          spacing: Style.space(14)
          readonly property real halfW: Math.floor((width - spacing) / 2)

          Column {
            width: parent.halfW
            spacing: Style.space(7)
            Text {
              textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.dim
              text: deck.strings.t("auto.header")
            }
            Repeater {
              model: [
                { key: "gaming", label: deck.strings.t("auto.gaming") },
                { key: "call", label: deck.strings.t("auto.call") },
                { key: "chill", label: deck.strings.t("auto.chill") }
              ]
              Row {
                required property var modelData
                spacing: Style.space(7)
                ToggleSwitch {
                  anchors.verticalCenter: parent.verticalCenter
                  foreground: deck.fg; accent: deck.accent
                  checked: !!deck.host && !!deck.host.autoModes[modelData.key]
                  onToggled: deck.host.setAutoMode(modelData.key, !deck.host.autoModes[modelData.key])
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.fg
                  text: deck.host.modeGlyph(modelData.key) + " " + modelData.label
                }
              }
            }
          }

          Column {
            width: parent.halfW
            spacing: Style.space(7)
            Text {
              textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.dim
              text: deck.strings.t("turbo.header")
            }
            ButtonGroup {
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              options: deck.host ? deck.host.turboDurations.map(function(m) {
                return { value: String(m), label: m > 0 ? deck.strings.t("turbo.minutes").arg(Commons.I18n.formatNumber(m, 0)) : "∞", tooltip: m > 0 ? "" : deck.strings.t("turbo.untilOff") }
              }) : []
              value: deck.host ? String(deck.host.turboMinutes) : "60"
              onChanged: function(v) { deck.host.setTurboMinutes(Number(v)) }
            }
            Text {
              textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.dim
              text: deck.strings.t("temp.header")
            }
            ButtonGroup {
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              options: deck.host ? deck.host.tempAlertSteps.map(function(c) {
                return { value: String(c), label: c > 0 ? deck.strings.t("temp.c").arg(Commons.I18n.formatNumber(c, 0)) : deck.strings.t("temp.off") }
              }) : []
              value: deck.host ? String(deck.host.tempAlertC) : "85"
              onChanged: function(v) { deck.host.setTempAlert(Number(v)) }
            }
          }
        }
      }

      // 1D. Live 4-Cell Telemetry Ribbon WITH LIVE SPARKLINES (click opens Núcleo!)
      Item {
        width: parent.width
        implicitHeight: Style.space(86)
        height: implicitHeight

        Row {
          id: telRow
          width: parent.width
          height: parent.height
          spacing: Style.space(7)
          readonly property bool showGpu: deck.host.gpuPct >= 0
          readonly property int cols: showGpu ? 4 : 3
          readonly property real cellW: Math.floor((width - spacing * (cols - 1)) / cols)

          // CPU
          BorderSurface {
            width: telRow.cellW; implicitHeight: Style.space(86); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.host.cpuPct >= 85 ? deck.hot : deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(9); spacing: Style.space(3)
              Item {
                width: parent.width; implicitHeight: tc1.implicitHeight; height: implicitHeight
                Text { id: tc1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("cpu") }
                Text { visible: deck.host.cpuTempC > 0; anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: Commons.I18n.formatNumber(deck.host.cpuTempC, 0) + "°C" }
              }
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.subtitle + 2; font.bold: true; color: deck.host.cpuPct >= 85 ? deck.hot : deck.fg; text: deck.strings.t("percent").arg(Commons.I18n.formatNumber(deck.host.cpuPct, 0)) }
              Sparkline {
                width: parent.width; height: Style.space(22)
                samples: deck.host.cpuHistory
                maxValue: 100
                strokeColor: deck.host.cpuPct >= 85 ? deck.hot : deck.accentSolid
              }
            }
          }

          // GPU
          BorderSurface {
            visible: telRow.showGpu
            width: telRow.cellW; implicitHeight: Style.space(86); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.host.gpuPct >= 90 ? deck.hot : deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(9); spacing: Style.space(3)
              Item {
                width: parent.width; implicitHeight: tg1.implicitHeight; height: implicitHeight
                Text { id: tg1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("gpu") }
                Text { visible: deck.host.gpuTempC > 0; anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: Commons.I18n.formatNumber(deck.host.gpuTempC, 0) + "°C" }
              }
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.subtitle + 2; font.bold: true; color: deck.host.gpuPct >= 90 ? deck.hot : deck.fg; text: deck.strings.t("percent").arg(Commons.I18n.formatNumber(Math.max(0, deck.host.gpuPct), 0)) }
              Sparkline {
                width: parent.width; height: Style.space(22)
                samples: deck.host.gpuHistory
                maxValue: 100
                strokeColor: deck.host.gpuPct >= 90 ? deck.hot : deck.accentSolid
              }
            }
          }

          // RAM
          BorderSurface {
            width: telRow.cellW; implicitHeight: Style.space(86); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.host.ramPct >= 90 ? deck.hot : deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(9); spacing: Style.space(3)
              Item {
                width: parent.width; implicitHeight: tr1.implicitHeight; height: implicitHeight
                Text { id: tr1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("ram") }
                Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.host.ramUsedText }
              }
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.subtitle + 2; font.bold: true; color: deck.host.ramPct >= 90 ? deck.hot : deck.fg; text: deck.strings.t("percent").arg(Commons.I18n.formatNumber(deck.host.ramPct, 0)) }
              Sparkline {
                width: parent.width; height: Style.space(22)
                samples: deck.host.ramHistory
                maxValue: 100
                strokeColor: deck.host.ramPct >= 90 ? deck.hot : deck.accentSolid
              }
            }
          }

          // NET
          BorderSurface {
            width: telRow.cellW; implicitHeight: Style.space(86); height: implicitHeight; radius: Style.cornerRadius
            color: telMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))
            Column {
              anchors.fill: parent; anchors.margins: Style.space(9); spacing: Style.space(3)
              Item {
                width: parent.width; implicitHeight: tn1.implicitHeight; height: implicitHeight
                Text { id: tn1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("net") }
                Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: "I/O" }
              }
              Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.body; font.bold: true; color: deck.fg; text: deck.host.netSpeedText }
              Sparkline {
                width: parent.width; height: Style.space(22)
                samples: deck.host.netHistory
                maxValue: 100
                strokeColor: deck.accentSolid
              }
            }
          }
        }

        MouseArea {
          id: telMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.ArrowCursor
        }
      }

      // 1E. Live Claudito Quota + Superwhisper Quick Dictation Strip
      Row {
        width: parent.width
        spacing: Style.space(7)
        readonly property real halfW: Math.floor((width - spacing) / 2)

        // Claudito Quota Mini-Card
        BorderSurface {
          width: parent.halfW; implicitHeight: Style.space(48); height: implicitHeight; radius: Style.cornerRadius
          color: clCardMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Item {
            anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
            Column {
              anchors.left: parent.left; anchors.right: clBarWrap.left; anchors.rightMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              Text {
                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg
                text: "󰚩 Claudito"
              }
              Text {
                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim
                text: deck.host ? deck.host.pluginLiveSubtitle("corico.claudito", deck.strings.t("live.idle")) : ""
              }
            }
            Rectangle {
              id: clBarWrap
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              width: Style.space(58); height: Style.space(5); radius: Style.cornerRadius; color: deck.track
              Rectangle {
                width: parent.width * (deck.host && deck.host._clauditoFivePct >= 0 ? Math.min(1, deck.host._clauditoFivePct / 100) : 0)
                height: parent.height; radius: Style.cornerRadius
                color: deck.host && deck.host._clauditoFivePct >= 80 ? deck.hot : deck.accentSolid
              }
            }
          }
          MouseArea {
            id: clCardMouse
            anchors.fill: parent; hoverEnabled: true
            cursorShape: deck.host && deck.host.hasWidget("corico.claudito") ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (deck.host && deck.host.hasWidget("corico.claudito")) deck.host.summonBarWidget("corico.claudito", deck.win.screenName)
          }
        }

        // Superwhisper Live Card
        BorderSurface {
          width: parent.halfW; implicitHeight: Style.space(48); height: implicitHeight; radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.host && deck.host.voiceActive ? deck.warm : deck.track, Math.max(1, Style.spacing.hairline))

          Item {
            anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(8)
            Column {
              anchors.left: parent.left; anchors.right: swBtn.left; anchors.rightMargin: Style.space(8); anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              Text {
                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                color: deck.host && deck.host.voiceActive ? deck.warm : deck.fg
                text: "󰍬 Superwhisper"
              }
              Text {
                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim
                text: deck.host && deck.host.voiceActive ? deck.strings.t("voice.listening") : deck.strings.t("voice.ready")
              }
            }
            Button {
              id: swBtn
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              foreground: deck.host && deck.host.voiceActive ? deck.warm : deck.fg
              accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
              bordered: true; selected: !!(deck.host && deck.host.voiceActive)
              horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
              text: deck.host && deck.host.voiceActive ? deck.strings.t("flow.stop") : deck.strings.t("voice.dictate")
              onClicked: deck.host.toggleVoiceDictation()
            }
          }
        }
      }
    }

    // ==================== TAB 2: PLUGINS HUB ====================
    Column {
      visible: deck.activeTab === "plugins"
      width: parent.width
      spacing: Style.space(12)

      Item {
        width: parent.width
        implicitHeight: plHdr.implicitHeight
        height: implicitHeight
        PanelSectionHeader { id: plHdr; anchors.left: parent.left; text: deck.strings.t("plugins"); foreground: deck.fg; fontFamily: deck.fontFamily }
        Text { anchors.right: parent.right; anchors.baseline: plHdr.baseline; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.strings.t("pinHint") }
      }

      Grid {
        width: parent.width
        columns: 2
        spacing: Style.space(7)
        readonly property real cardW: Math.floor((width - spacing) / 2)

        Repeater {
          model: deck.host ? deck.host.allUserPlugins : []
          BorderSurface {
            id: pCard
            required property var modelData
            width: parent.cardW
            implicitHeight: Style.space(58)
            height: implicitHeight
            radius: Style.cornerRadius
            color: pCardMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent)
            borderSpec: Border.flat(
              pCard.modelData.onCompact ? Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.42) : deck.track,
              Math.max(1, Style.spacing.hairline)
            )

            Rectangle {
              visible: pCard.modelData.onCompact
              anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
              width: Math.max(3, Style.space(3)); color: deck.accentSolid
            }

            MouseArea {
              id: pCardMouse
              anchors.fill: parent; hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(m) {
                if (m.button === Qt.RightButton) deck.host.togglePluginPin(pCard.modelData.id)
                else deck.host.summonBarWidget(pCard.modelData.id, deck.win.screenName)
              }
            }

            Row {
              anchors.left: parent.left; anchors.leftMargin: Style.space(10)
              anchors.right: pinBtn.left; anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(8)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(30); height: Style.space(30); radius: Style.cornerRadius; color: deck.track
                Text {
                  anchors.centerIn: parent; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.body; color: deck.fg
                  text: pCard.modelData.glyph
                }
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(Style.space(50), parent.width - Style.space(38))
                spacing: Style.space(2)
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Style.font.bodySmall; font.bold: true; color: deck.fg
                  text: pCard.modelData.name
                }
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim
                  text: deck.host.pluginLiveSubtitle(pCard.modelData.id, pCard.modelData.description)
                }
              }
            }

            Button {
              id: pinBtn
              z: 2
              anchors.right: parent.right; anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; selected: pCard.modelData.onCompact
              horizontalPadding: Style.space(7); verticalPadding: Style.space(3)
              text: pCard.modelData.onCompact ? "●" : "○"
              tooltipText: deck.strings.t("pinHint")
              onClicked: deck.host.togglePluginPin(pCard.modelData.id)
            }
          }
        }
      }

      // Omarchy Bar Widgets Shelf
      Column {
        visible: deck.host && deck.host.expandedSystemWidgets.length > 0
        width: parent.width
        spacing: Style.space(6)

        PanelSectionHeader { text: deck.strings.t("widgets"); foreground: deck.fg; fontFamily: deck.fontFamily }

        BorderSurface {
          visible: deck.win.isFullIsland
          width: parent.width
          implicitHeight: splitWidgetsWrap.implicitHeight + Style.space(14)
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Item {
            id: splitWidgetsWrap
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(8)
            readonly property bool stacked: (infoRow.implicitWidth + ctrlRow.implicitWidth + Style.space(20)) > width
            implicitHeight: stacked
              ? infoRow.implicitHeight + Style.space(6) + ctrlRow.implicitHeight
              : Math.max(infoRow.implicitHeight, ctrlRow.implicitHeight)
            height: implicitHeight

            Row {
              id: infoRow
              x: 0
              y: 0
              spacing: Style.space(6)
              Repeater {
                model: deck.win.isFullIsland && deck.host ? deck.host.expandedInfoWidgets : []
                WidgetSlot {
                  required property var modelData
                  host: deck.host; screenName: deck.win.screenName
                  widgetId: modelData.id; widgetSettings: modelData.settings
                  slotHeight: Math.max(Style.space(34), deck.win.compactH)
                  gapBefore: Style.space(2); gapAfter: Style.space(2)
                  underFullscreen: deck.win.underFullscreen; hoverCell: true
                }
              }
            }

            Row {
              id: ctrlRow
              x: splitWidgetsWrap.stacked ? 0 : Math.max(infoRow.implicitWidth + Style.space(12), splitWidgetsWrap.width - ctrlRow.implicitWidth)
              y: splitWidgetsWrap.stacked ? (infoRow.implicitHeight + Style.space(6)) : 0
              spacing: Style.space(6)
              Repeater {
                model: deck.win.isFullIsland && deck.host ? deck.host.expandedControlWidgets : []
                WidgetSlot {
                  required property var modelData
                  host: deck.host; screenName: deck.win.screenName
                  widgetId: modelData.id; widgetSettings: modelData.settings
                  slotHeight: Math.max(Style.space(34), deck.win.compactH)
                  gapBefore: Style.space(2); gapAfter: Style.space(2)
                  underFullscreen: deck.win.underFullscreen; hoverCell: true
                }
              }
            }
          }
        }

        Flow {
          visible: !deck.win.isFullIsland
          width: parent.width; spacing: Style.space(6)
          Repeater {
            model: !deck.win.isFullIsland && deck.host
              ? deck.host.expandedSystemWidgets.filter(function(w) {
                  return w.id !== "omarchy.keyboard-layout" && w.id !== "omarchy.tray"
                    && w.id !== "omarchy.indicators" && w.id !== "omarchy.system-update"
                })
              : []
            Button {
              required property var modelData
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; horizontalPadding: Style.space(10); verticalPadding: Style.space(5)
              text: deck.host.widgetDisplayName(modelData.id)
              onClicked: deck.host.summonBarWidget(modelData.id, deck.win.screenName)
            }
          }
        }
      }
    }

    // ==================== TAB 3: FLOW (TIMER + CAPTURES/COLOR PICKER + CLIPBOARD PEEK + NOTIFS) ====================
    Column {
      visible: deck.activeTab === "flow"
      width: parent.width
      spacing: Style.space(11)

      // Today: focus rounds + time per mode
      BorderSurface {
        width: parent.width
        implicitHeight: todayCol.implicitHeight + Style.space(22)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: todayCol
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(11)
          spacing: Style.space(8)

          Item {
            width: parent.width; implicitHeight: tdHdr.implicitHeight; height: implicitHeight
            PanelSectionHeader { id: tdHdr; anchors.left: parent.left; text: deck.strings.t("today.header"); foreground: deck.fg; fontFamily: deck.fontFamily }
            Text {
              anchors.right: parent.right; anchors.baseline: tdHdr.baseline
              textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.fg
              text: deck.strings.tn("today.pomos", deck.host.statsPomos).arg(Commons.I18n.formatNumber(deck.host.statsPomos, 0))
                + "  ·  " + deck.strings.t("today.focus").arg(deck.fmtDur(deck.host.statsFocusSec))
            }
          }

          Row {
            visible: deck.host.todayModeBreakdown.length > 0
            width: parent.width
            height: Style.space(8)
            spacing: Math.max(1, Style.spacing.hairline)
            Repeater {
              model: deck.host.todayModeBreakdown
              Rectangle {
                required property var modelData
                required property int index
                width: Math.max(2, Math.floor((parent.width - parent.spacing * (deck.host.todayModeBreakdown.length - 1)) * modelData.frac))
                height: parent.height
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, height / 2) : 0
                color: deck.statColor(modelData.id)
              }
            }
          }

          Flow {
            visible: deck.host.todayModeBreakdown.length > 0
            width: parent.width
            spacing: Style.space(12)
            Repeater {
              model: deck.host.todayModeBreakdown
              Row {
                required property var modelData
                spacing: Style.space(5)
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(8); height: width; radius: Style.cornerRadius > 0 ? 2 : 0
                  color: deck.statColor(modelData.id)
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                  text: (modelData.id === "std" ? deck.strings.t("mode.standard") : deck.host.modeName(modelData.id))
                    + " " + deck.fmtDur(modelData.sec)
                }
              }
            }
          }

          Text {
            visible: deck.host.todayModeBreakdown.length === 0 && deck.host.statsPomos === 0
            textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
            text: deck.strings.t("today.empty")
          }
        }
      }


      Row {
        width: parent.width
        spacing: Style.space(8)
        readonly property real halfW: Math.floor((width - spacing) / 2)

        // Focus Timer Card (Unified across Bar + Akko RGB + Mini Screen)
        BorderSurface {
          width: parent.halfW
          implicitHeight: Math.max(pomoCol.implicitHeight, captureCol.implicitHeight) + Style.space(22)
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.host.pomoRunning ? deck.accentSolid : deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: pomoCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(11)
            spacing: Style.space(8)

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
              textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.display + Style.space(2); font.bold: true; color: deck.fg
              text: deck.win.formatDuration(deck.host.pomoSeconds)
            }

            Flow {
              width: parent.width
              spacing: Style.space(6)
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: deck.host.pomoRunning; horizontalPadding: Style.space(10); verticalPadding: Style.space(5)
                text: deck.host.pomoRunning ? ("󰏤 " + deck.strings.t("flow.pause")) : ("󰐊 " + deck.strings.t("flow.start"))
                onClicked: deck.host.togglePomo()
              }
              Button {
                visible: deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(5)
                text: "󰒭"; tooltipText: deck.strings.t("flow.skip")
                onClicked: deck.host.skipPomo()
              }
              Button {
                visible: deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(5)
                text: "󰓛"; tooltipText: deck.strings.t("flow.reset")
                onClicked: deck.host.resetPomo()
              }
              Button {
                visible: !deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(5)
                text: "25m"; onClicked: deck.host.setPomoMinutes(25)
              }
              Button {
                visible: !deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(5)
                text: "50m"; onClicked: deck.host.setPomoMinutes(50)
              }
              Button {
                visible: !deck.host.pomoRunning
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(5)
                text: "5m"; onClicked: deck.host.setPomoMinutes(5)
              }
            }
          }
        }

        // Quick Captures Card (Region / OCR / Video / QR + Color Picker)
        BorderSurface {
          width: parent.halfW
          implicitHeight: Math.max(pomoCol.implicitHeight, captureCol.implicitHeight) + Style.space(22)
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: captureCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(11)
            spacing: Style.space(7)

            PanelSectionHeader { text: deck.strings.t("flow.capture"); foreground: deck.fg; fontFamily: deck.fontFamily }

            Grid {
              width: parent.width; columns: 2; spacing: Style.space(6)
              readonly property real cw: Math.floor((width - spacing) / 2)

              Button {
                width: parent.cw; foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; verticalPadding: Style.space(6)
                text: "󰩭 " + deck.strings.t("flow.region")
                onClicked: deck.host.runCapture("omarchy-capture-region")
              }
              Button {
                width: parent.cw; foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; verticalPadding: Style.space(6)
                text: "󰊄 " + deck.strings.t("flow.ocr")
                onClicked: deck.host.runCapture("omarchy-capture-text")
              }
              Button {
                width: parent.cw; foreground: deck.host.recordingActive ? deck.hot : deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: deck.host.recordingActive; verticalPadding: Style.space(6)
                text: "󰻂 " + (deck.host.recordingActive ? deck.strings.t("flow.stop") : deck.strings.t("flow.video"))
                onClicked: deck.host.startOrStopRecording()
              }
              Button {
                width: parent.cw; foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; verticalPadding: Style.space(6)
                text: "󰐲 " + deck.strings.t("flow.qr")
                onClicked: deck.host.runCapture("omarchy-capture-qr")
              }
            }

            Button {
              width: parent.width; foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; verticalPadding: Style.space(6)
              text: "󰈊 " + deck.strings.t("flow.colorPicker")
              onClicked: deck.host.runColorPicker()
            }
          }
        }
      }

      // Recent Clipboard Peek (last 3 entries from clipboard-history.json, 1-click re-copy!)
      BorderSurface {
        width: parent.width
        implicitHeight: clipCol.implicitHeight + Style.space(20)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: clipCol
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(10)
          spacing: Style.space(6)

          Item {
            width: parent.width; implicitHeight: Math.max(ch.implicitHeight, openClipBtn.implicitHeight); height: implicitHeight
            PanelSectionHeader { id: ch; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: deck.strings.t("flow.clipboard"); foreground: deck.fg; fontFamily: deck.fontFamily }
            Button {
              id: openClipBtn
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(3)
              text: deck.strings.t("flow.openAll")
              onClicked: deck.host.openClipboard()
            }
          }

          Text {
            visible: !deck.host || deck.host.recentClipboard.length === 0
            textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
            text: deck.strings.t("flow.emptyClip")
          }

          Repeater {
            model: deck.host ? deck.host.recentClipboard : []
            Rectangle {
              required property var modelData
              width: parent.width; height: Style.space(28); radius: Style.cornerRadius
              color: clItemMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.04)
              border.width: Math.max(1, Style.spacing.hairline)
              border.color: clItemMouse.containsMouse ? deck.accentSolid : deck.track

              Item {
                anchors.fill: parent; anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
                Text {
                  anchors.left: parent.left; anchors.right: cpGlyph.left; anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.fg
                  text: modelData.preview
                }
                Text {
                  id: cpGlyph
                  anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.accentSolid
                  text: "󰆏"
                }
              }
              MouseArea {
                id: clItemMouse
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: deck.host.copyClipboardText(modelData.text)
              }
            }
          }
        }
      }

      // Live Omarchy Notifications Feed
      BorderSurface {
        width: parent.width
        implicitHeight: notifCol.implicitHeight + Style.space(20)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: notifCol
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(10)
          spacing: Style.space(6)

          Item {
            width: parent.width; implicitHeight: Math.max(nh.implicitHeight, clrBtn.implicitHeight); height: implicitHeight
            PanelSectionHeader { id: nh; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: deck.strings.t("flow.notifs"); foreground: deck.fg; fontFamily: deck.fontFamily }
            Button {
              id: clrBtn
              visible: deck.host.recentNotifications.length > 0
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
              bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(3)
              text: deck.strings.t("flow.clear")
              onClicked: deck.host.clearNotifications()
            }
          }

          Text {
            visible: deck.host.recentNotifications.length === 0
            textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
            text: deck.strings.t("flow.emptyNotifs")
          }

          Repeater {
            model: deck.host ? deck.host.recentNotifications : []
            Rectangle {
              required property var modelData
              width: parent.width
              implicitHeight: nItemCol.implicitHeight + Style.space(12)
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
                anchors.left: parent.left; anchors.leftMargin: Style.space(10)
                anchors.right: parent.right; anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Item {
                  width: parent.width; implicitHeight: nApp.implicitHeight; height: implicitHeight
                  Text {
                    id: nApp; anchors.left: parent.left; textFormat: Text.PlainText
                    font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg
                    text: modelData.app + (modelData.count > 1 ? (" ×" + Commons.I18n.formatNumber(modelData.count, 0)) : "")
                  }
                  Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim; text: deck.relativeTime(modelData.ts) }
                }
                Text {
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim
                  text: modelData.summary + (modelData.body ? " — " + modelData.body : "")
                }
              }
            }
          }
        }
      }
    }

    // ==================== TAB 4: HARDWARE DECK (MOUSE · AKKO RGB · MINI LCD · MONITORS) ====================
    Column {
      visible: deck.activeTab === "hw"
      width: parent.width
      spacing: Style.space(10)

      Grid {
        id: hwGrid
        width: parent.width
        columns: 2
        spacing: Style.space(8)
        readonly property real cardW: Math.floor((width - spacing) / 2)
        readonly property real topRowH: Math.max(hwMouseCol.implicitHeight, hwKbCol.implicitHeight) + Style.space(22)
        readonly property real botRowH: Math.max(hwMiniCol.implicitHeight, hwMonCol.implicitHeight) + Style.space(22)

        // 4A. Mouse Card (corico.mouse)
        BorderSurface {
          width: hwGrid.cardW
          implicitHeight: hwGrid.topRowH
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: hwMouseCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(11)
            spacing: Style.space(8)

            Item {
              width: parent.width; implicitHeight: hm1.implicitHeight; height: implicitHeight
              Text { id: hm1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg; text: "󰍽 " + deck.strings.t("hw.mouse") }
              Text {
                anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                color: deck.host._mousePct >= 0 && deck.host._mousePct <= 15 ? deck.hot : deck.accentSolid
                text: deck.host._mousePct >= 0 ? ((deck.host._mouseCharging ? "⚡ " : "") + Commons.I18n.formatNumber(deck.host._mousePct, 0) + "%") : "--"
              }
            }

            Rectangle {
              width: parent.width; height: Style.space(5); radius: Style.cornerRadius; color: deck.track
              Rectangle {
                width: parent.width * (deck.host._mousePct >= 0 ? Math.min(1, deck.host._mousePct / 100) : 0)
                height: parent.height; radius: Style.cornerRadius
                color: deck.host._mousePct <= 15 ? deck.hot : deck.accentSolid
              }
            }

            Text {
              width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
              font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
              text: deck.host._mouseRuleCount > 0
                ? deck.strings.tn("live.rules", deck.host._mouseRuleCount).arg(Commons.I18n.formatNumber(deck.host._mouseRuleCount, 0))
                : deck.strings.t("hw.dpiStages")
            }

            Flow {
              width: parent.width; spacing: Style.space(5)
              Repeater {
                model: deck.host && deck.host.mouseStages.length > 0 ? deck.host.mouseStages : [800, 1600, 3200]
                Button {
                  required property var modelData
                  required property int index
                  foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                  bordered: true; selected: deck.host && deck.host.mouseActiveStage === index
                  horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                  text: String(modelData)
                  onClicked: deck.host.setMouseStage(index)
                }
              }
              Button {
                visible: deck.host && deck.host.hasWidget("corico.mouse")
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: "↗"
                tooltipText: deck.strings.t("hw.openPanel")
                onClicked: deck.host.summonBarWidget("corico.mouse", deck.win.screenName)
              }
            }
          }
        }

        // 4B. Akko RGB Card (corico.keyboard)
        BorderSurface {
          width: hwGrid.cardW
          implicitHeight: hwGrid.topRowH
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: hwKbCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(11)
            spacing: Style.space(8)

            Item {
              width: parent.width; implicitHeight: hk1.implicitHeight; height: implicitHeight
              Text { id: hk1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg; text: "󰌌 " + deck.strings.t("hw.keyboard") }
              Text {
                anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true
                color: deck.host._kbOn ? deck.accentSolid : deck.dim
                text: deck.host._kbOn ? (deck.host._kbThemeSync ? deck.strings.t("live.theme") : (deck.host._kbMode || "ON")) : deck.strings.t("live.off")
              }
            }

            Flow {
              width: parent.width; spacing: Style.space(5)
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; selected: deck.host._kbOn && deck.host._kbThemeSync
                horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: deck.strings.t("live.theme")
                onClicked: deck.host.setKbThemeSync(false)
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; selected: deck.host._kbOn && deck.host._kbMode === "Direct"
                horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: "Direct"
                onClicked: deck.host.setKbMode("Direct")
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; selected: !deck.host._kbOn
                horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: deck.host._kbOn ? deck.strings.t("live.off") : "ON"
                onClicked: deck.host.toggleKbPower()
              }
              Button {
                visible: deck.host && deck.host.hasWidget("corico.keyboard")
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: "↗"
                tooltipText: deck.strings.t("hw.openPanel")
                onClicked: deck.host.summonBarWidget("corico.keyboard", deck.win.screenName)
              }
            }

            // Intensity Slider
            Column {
              width: parent.width; spacing: Style.space(3)
              Item {
                width: parent.width; implicitHeight: kiLbl.implicitHeight; height: implicitHeight
                Text { id: kiLbl; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim; text: deck.strings.t("hw.intensity") }
                Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); font.bold: true; color: deck.fg; text: Commons.I18n.formatNumber(deck.host._kbIntensity, 0) + "%" }
              }
              Item {
                width: parent.width; height: Style.space(14)
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width; height: Style.space(5); radius: Style.cornerRadius; color: deck.track
                  Rectangle { width: parent.width * Math.min(1, deck.host._kbIntensity / 100); height: parent.height; radius: Style.cornerRadius; color: deck.accentSolid }
                }
                MouseArea {
                  anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                  function apply(mx) { deck.host.setKbIntensity(Math.round(100 * Math.max(0, Math.min(1, mx / Math.max(1, width))))) }
                  onPressed: function(m) { apply(m.x) }
                  onPositionChanged: function(m) { if (pressed) apply(m.x) }
                }
              }
            }
          }
        }

        // 4C. Mini Screen Card (corico.minipantalla)
        BorderSurface {
          width: hwGrid.cardW
          implicitHeight: hwGrid.botRowH
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: hwMiniCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(11)
            spacing: Style.space(8)

            Item {
              width: parent.width; implicitHeight: hmi1.implicitHeight; height: implicitHeight
              Text { id: hmi1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg; text: "󰋩 " + deck.strings.t("hw.mini") }
              Text { anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.accentSolid; text: deck.host.miniFaceLabel }
            }

            Flow {
              width: parent.width; spacing: Style.space(5)
              Repeater {
                model: ["nucleo", "reloj", "sistema", "pomodoro", "musica", "claude"]
                Button {
                  required property string modelData
                  foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                  bordered: true; selected: deck.host && deck.host.miniFaceName === modelData
                  horizontalPadding: Style.space(7); verticalPadding: Style.space(4)
                  text: deck.strings.t("face." + modelData)
                  onClicked: deck.host.setMiniFace(modelData, false)
                }
              }
              Button {
                visible: deck.host && deck.host.hasWidget("corico.minipantalla")
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: "↗"
                tooltipText: deck.strings.t("hw.openPanel")
                onClicked: deck.host.summonBarWidget("corico.minipantalla", deck.win.screenName)
              }
            }
          }
        }

        // 4D. Monitors & Scenes Card (corico.monitor)
        BorderSurface {
          width: hwGrid.cardW
          implicitHeight: hwGrid.botRowH
          height: implicitHeight
          radius: Style.cornerRadius
          color: Style.normalFillFor(deck.fg, deck.accent)
          borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

          Column {
            id: hwMonCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(11)
            spacing: Style.space(8)

            Item {
              width: parent.width; implicitHeight: hmo1.implicitHeight; height: implicitHeight
              Text { id: hmo1; anchors.left: parent.left; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg; text: "󰍹 " + deck.strings.t("hw.monitors") }
              Text {
                anchors.right: parent.right; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                text: deck.strings.t("monitor.count").arg(Commons.I18n.formatNumber((Quickshell.screens || []).length, 0))
              }
            }

            // Active displays summary
            Column {
              width: parent.width; spacing: Style.space(2)
              Repeater {
                model: Quickshell.screens || []
                Text {
                  required property var modelData
                  width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                  font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim
                  text: "● " + modelData.name + " · " + modelData.width + "×" + modelData.height
                }
              }
            }

            Flow {
              width: parent.width; spacing: Style.space(5)
              Repeater {
                model: deck.host ? deck.host.monitorScenes : []
                Button {
                  required property string modelData
                  foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                  bordered: true; horizontalPadding: Style.space(7); verticalPadding: Style.space(4)
                  text: modelData
                  onClicked: deck.host.applyMonitorScene(modelData)
                }
              }
              Button {
                visible: (Quickshell.screens || []).length > 1
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; selected: deck.host.secondaryMinimal
                horizontalPadding: Style.space(7); verticalPadding: Style.space(4)
                text: deck.host.secondaryMinimal ? deck.strings.t("ctrl.monSmart") : deck.strings.t("ctrl.monAll")
                onClicked: deck.host.toggleSecondaryMinimal()
              }
              Button {
                visible: deck.host && deck.host.hasWidget("corico.monitor")
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption - 1
                bordered: true; horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: "↗"
                tooltipText: deck.strings.t("hw.openPanel")
                onClicked: deck.host.summonBarWidget("corico.monitor", deck.win.screenName)
              }
            }
          }
        }
      }

      // Top Bar Appearance Card: Layout (Precision Rail / Monolith) + Background (Opaque / Glassy / Transparent)
      BorderSurface {
        width: parent.width
        implicitHeight: barPrefCol.implicitHeight + Style.space(20)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(deck.fg, deck.accent)
        borderSpec: Border.flat(deck.track, Math.max(1, Style.spacing.hairline))

        Column {
          id: barPrefCol
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(10)
          spacing: Style.space(8)

          // Row 1: Top bar layout (Precision Rail vs Monolith)
          Item {
            width: parent.width
            implicitHeight: Math.max(bpLbl.implicitHeight, bpBtns.implicitHeight)
            height: implicitHeight

            Column {
              id: bpLbl
              anchors.left: parent.left; anchors.right: bpBtns.left; anchors.rightMargin: Style.space(10); anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg; text: "󰕰 " + deck.strings.t("bar.styleTitle") }
              Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim; text: deck.strings.t("bar.styleDesc") }
            }

            Row {
              id: bpBtns
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: !!deck.host && deck.host.barStyle === "rail"
                horizontalPadding: Style.space(10); verticalPadding: Style.space(4)
                text: deck.strings.t("bar.styleRail")
                onClicked: deck.host.setBarStyle("rail")
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: !!deck.host && deck.host.barStyle === "monolith"
                horizontalPadding: Style.space(10); verticalPadding: Style.space(4)
                text: deck.strings.t("bar.styleMonolith")
                onClicked: deck.host.setBarStyle("monolith")
              }
            }
          }

          Rectangle { width: parent.width; height: Math.max(1, Style.spacing.hairline); color: deck.track }

          // Row 2: Bar background (Opaque / Glassy / Transparent)
          Item {
            width: parent.width
            implicitHeight: Math.max(bgLbl.implicitHeight, bgBtns.implicitHeight)
            height: implicitHeight

            Column {
              id: bgLbl
              anchors.left: parent.left; anchors.right: bgBtns.left; anchors.rightMargin: Style.space(10); anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              Text { textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: deck.fg; text: "󰂵 " + deck.strings.t("bg.title") }
              Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Math.max(10, Style.font.caption - 1); color: deck.dim; text: deck.strings.t("bg.desc") }
            }

            Row {
              id: bgBtns
              anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(5)
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: !!deck.host && deck.host.barBackground === "opaque"
                horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: deck.strings.t("bg.opaque")
                onClicked: deck.host.setBarBackground("opaque")
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: !!deck.host && deck.host.barBackground === "glassy"
                horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: deck.strings.t("bg.glassy")
                onClicked: deck.host.setBarBackground("glassy")
              }
              Button {
                foreground: deck.fg; accent: deck.accent; fontFamily: deck.fontFamily; fontSize: Style.font.caption
                bordered: true; selected: !!deck.host && deck.host.barBackground === "none"
                horizontalPadding: Style.space(8); verticalPadding: Style.space(4)
                text: deck.strings.t("bg.transparent")
                onClicked: deck.host.setBarBackground("none")
              }
            }
          }
        }
      }
    }

    // ==================== TAB 5: INTEGRATED COMMAND PALETTE ====================
    Column {
      visible: deck.activeTab === "cmd"
      width: parent.width
      spacing: Style.space(8)

      BorderSurface {
        width: parent.width
        implicitHeight: Style.space(40)
        height: implicitHeight
        radius: Style.cornerRadius
        color: Qt.rgba(0, 0, 0, 0.28)
        borderSpec: Border.flat(Qt.rgba(deck.fg.r, deck.fg.g, deck.fg.b, 0.55), Math.max(1, Style.spacing.hairline))

        Row {
          anchors.fill: parent; anchors.leftMargin: Style.space(12); anchors.rightMargin: Style.space(12); spacing: Style.space(8)

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.subtitle; font.bold: true
            color: deck.accentSolid; text: "⌘"
          }

          Item {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(Style.space(80), parent.width - Style.space(28))
            height: parent.height

            Text {
              visible: cmdInput.text === ""
              anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.right: parent.right
              elide: Text.ElideRight; textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.bodySmall
              color: deck.dim; text: deck.strings.t("cmd.placeholder")
            }

            TextInput {
              id: cmdInput
              anchors.fill: parent
              verticalAlignment: TextInput.AlignVCenter
              color: deck.fg
              selectionColor: Style.selectedFillFor(deck.fg, deck.accent)
              selectedTextColor: deck.fg
              font.family: deck.fontFamily; font.pixelSize: Style.font.body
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
                deck.host.activeTab = (ev.modifiers & Qt.ShiftModifier) ? "hw" : "deck"
                deck.win.focusDismiss()
              }
              Keys.onBacktabPressed: function(ev) {
                ev.accepted = true
                deck.host.activeTab = "hw"
                deck.win.focusDismiss()
              }
            }
          }
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: deck.filteredCommands
          Rectangle {
            required property var modelData
            required property int index
            width: parent.width
            implicitHeight: Style.space(36)
            height: implicitHeight
            radius: Style.cornerRadius
            color: index === deck.selectedCmdIdx
              ? Style.selectedFillFor(deck.fg, deck.accent)
              : (cmdRowMouse.containsMouse ? Style.hoverFillFor(deck.fg, deck.accent) : Style.normalFillFor(deck.fg, deck.accent))
            border.width: Math.max(1, Style.spacing.hairline)
            border.color: index === deck.selectedCmdIdx ? deck.accentSolid : deck.track

            Item {
              anchors.fill: parent; anchors.leftMargin: Style.space(12); anchors.rightMargin: Style.space(12)
              Text {
                anchors.left: parent.left; anchors.right: cCat.left; anchors.rightMargin: Style.spacing.sm
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight; textFormat: Text.PlainText
                font.family: deck.fontFamily; font.pixelSize: Style.font.caption; font.bold: index === deck.selectedCmdIdx
                color: deck.fg; text: modelData.label
              }
              Text {
                id: cCat
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
                text: modelData.cat
              }
            }

            MouseArea {
              id: cmdRowMouse
              anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onEntered: deck.selectedCmdIdx = index
              onClicked: deck.runCommandEntry(modelData)
            }
          }
        }

        Text {
          visible: deck.filteredCommands.length === 0
          width: parent.width; horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText; font.family: deck.fontFamily; font.pixelSize: Style.font.caption; color: deck.dim
          text: deck.strings.t("cmd.noResults")
        }
      }
    }
  }
}
