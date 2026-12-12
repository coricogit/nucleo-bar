import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The island's pill: the compact capsule on the bar, with the workspaces,
// the clock, media and its hover peek, the mode and power badges, pinned
// plugins and the live notification banner. `win` is the Island window,
// which holds the state; everything here reads it as win.*.
BorderSurface {
  id: island

  required property var win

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
