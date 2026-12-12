import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The command center the island opens into: the two-column deck with its
// tabs (DeckTabs.qml), the settings sheet and the sink picker. `win` is the
// Island window; `catcher` is its full-screen click and key catcher.
BorderSurface {
  id: expandedCard

  required property var win
  required property var catcher
  // For Island.qml, which closes the editor and focuses the command line.
  property alias deck: deckTabs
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

  // Absorb internal clicks so catcher never fires on panel clicks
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
          win: expandedCard.win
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
