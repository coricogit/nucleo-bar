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

  readonly property bool alertBorder: !!win.host && (win.host.recordingActive || (win.host.flashActive && win.host.flashUrgent))

  // Isla fits your sections and Barra spans the screen; what happens in the
  // center (volume, a new track, a notification) only moves the center.
  width: win.useRailLayout ? win.railTargetW : Math.min(win.maxCompactW, islaContentW + sidePad * 2)
  height: win.showLiveNotif && !win.useRailLayout ? Style.space(52) : win.compactH
  clip: true
  radius: win.useRailLayout ? 0 : (win.showLiveNotif ? Style.space(20) : Math.round(height / 2))
  color: win.compactBarFill
  borderSpec: Border.flat(
    // Barra has no outline, like Omarchy's bar: the tags say what's going on.
    win.useRailLayout
      ? "transparent"
      : alertBorder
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
    visible: !win.isTransparentBar && !win.useRailLayout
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
    visible: !win.expanded && !win.useRailLayout && win.isPlaying && win.trackLength > 0 && !win.anyEphemeralFlash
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
      else singleClick.restart()
    }
    // Like Omarchy's bar, a double click on empty space cycles the background
    // (clear, glassy, opaque); a single click still opens the command center.
    onDoubleClicked: function(mouse) {
      if (mouse.button !== Qt.LeftButton || win.showLiveNotif) return
      singleClick.stop()
      win.host.cycleBarBackground()
    }
    onWheel: function(wheel) {
      if (wheel.angleDelta.y > 0) win.host.stepVolume(5)
      else if (wheel.angleDelta.y < 0) win.host.stepVolume(-5)
    }
  }

  Timer {
    id: singleClick
    interval: 220
    onTriggered: if (win.host) win.host.toggleExpand(win.screenName)
  }

  // -------------------- YOUR BAR: shell.json's sections, in your order --------------------
  // Isla lines the sections up in the capsule; Barra spreads them edge to
  // edge with the center group on the exact center, like Omarchy's own bar.
  // A secondary screen in minimal mode shows only workspaces and the clock.
  readonly property var sections: win.host ? win.host.layoutSections : ({})
  function sectionFor(key) {
    var list = sections && sections[key] ? sections[key] : []
    if (win.isFullIsland) return list
    var keep = []
    for (var i = 0; i < list.length; i++)
      if (list[i].id === "omarchy.workspaces" || list[i].id === "omarchy.clock") keep.push(list[i])
    return keep
  }
  readonly property real sidePad: win.useRailLayout ? Style.space(10) : Style.space(14)
  readonly property real groupGap: Style.space(10)
  readonly property real islaContentW: leftGroup.implicitWidth + centerBeginGroup.implicitWidth + centerSlot.width
    + barSatellite.width + centerEndGroup.implicitWidth + rightGroup.implicitWidth
    + groupGap * (barSatellite.shown ? 5 : 4)

  component Section: Row {
    id: sec
    required property string key
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    spacing: 0
    Repeater {
      model: island.sectionFor(sec.key)
      WidgetSlot {
        required property var modelData
        host: win.host; screenName: win.screenName
        widgetId: modelData.id; widgetSettings: modelData.settings
        slotHeight: win.compactH; gapBefore: Style.space(1); gapAfter: Style.space(1)
        underFullscreen: win.underFullscreen

        // The clock in the center is the island's handle: a click opens the
        // command center, a right click the clock's own calendar.
        MouseArea {
          z: 10
          anchors.fill: parent
          enabled: sec.key === "center" && parent.widgetId === "omarchy.clock"
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          cursorShape: Qt.PointingHandCursor
          onClicked: function(mouse) {
            if (!win.host) return
            var clock = parent.activeItem
            if (mouse.button === Qt.RightButton) {
              if (clock && typeof clock.togglePanel === "function") clock.togglePanel()
            } else {
              win.host.toggleExpand(win.screenName)
            }
          }
        }
      }
    }
  }

  Item {
    id: layoutZones
    z: 1
    anchors.fill: parent
    anchors.leftMargin: island.sidePad
    anchors.rightMargin: island.sidePad
    LayoutMirroring.enabled: Commons.I18n.rightToLeft
    LayoutMirroring.childrenInherit: true

    Row {
      id: leftGroup
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)
        // Interactive Mode Pill (minimal ◈ in Standard, tinted pill when Mode active; right-click cycles modes!)
        Rectangle {
          id: modePillBtn
          // The Mode widget on your bar (BarWidget.qml) takes its place.
          visible: !win.host || !win.host.hasNucleoWidget("mode")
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
      Section { key: "left" }
    }

    // The center is the island: the clock at rest; the volume, a new track,
    // a notification or the music controls (on hover) take its place for a
    // moment. Isla: one line, in order. Barra: on the exact center.
    Item {
      id: centerSlot
      readonly property bool peek: win.mediaPeekOpen && win.isPlaying && win.trackTitle !== "" && !win.anyEphemeralFlash
      anchors.verticalCenter: parent.verticalCenter
      height: win.compactH
      width: win.anyEphemeralFlash ? compactRow.implicitWidth
        : (peek ? mediaPeek.implicitWidth : centerGroup.implicitWidth)
      x: win.useRailLayout
        ? Math.round((island.width - width) / 2 - island.sidePad)
        : leftGroup.implicitWidth + centerBeginGroup.implicitWidth + island.groupGap * 2
      Behavior on width {
        NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }

      HoverHandler {
        onHoveredChanged: if (win.isPlaying || !hovered) win.bumpMediaPeek(hovered)
      }

      Section {
        id: centerGroup
        key: "center"
        x: Math.round((centerSlot.width - width) / 2)
        opacity: !win.anyEphemeralFlash && !centerSlot.peek ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      }

      // Music, on hover: the track, its controls and how far along it is.
      Row {
        id: mediaPeek
        anchors.centerIn: parent
        spacing: Style.space(6)
        opacity: centerSlot.peek ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, Style.space(220)); elide: Text.ElideRight
          textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption; color: win.fg
          text: win.trackTitle + (win.trackArtist ? " — " + win.trackArtist : "")
        }
        Repeater {
          model: [
            { glyph: "󰒮", act: "prev" },
            { glyph: win.isPlaying ? "󰏤" : "󰐊", act: "play" },
            { glyph: "󰒭", act: "next" }
          ]
          Rectangle {
            required property var modelData
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(19); height: width; radius: height / 2
            color: modelData.act === "play"
              ? (ctl.containsMouse ? Style.selectedFillFor(win.fg, win.accent) : Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.22))
              : (ctl.containsMouse ? Style.hoverFillFor(win.fg, win.accent) : "transparent")
            Text { anchors.centerIn: parent; textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.caption - 1; color: win.fg; text: modelData.glyph }
            MouseArea {
              id: ctl
              anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onClicked: {
                var p = win.activePlayer
                if (!p) return
                if (modelData.act === "prev" && p.canGoPrevious) p.previous()
                else if (modelData.act === "play" && p.canTogglePlaying) p.togglePlaying()
                else if (modelData.act === "next" && p.canGoNext) p.next()
              }
            }
          }
        }
        Rectangle {
          visible: win.trackLength > 0
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(60); height: Math.max(3, Style.space(3)); radius: height / 2; color: win.track
          Rectangle {
            width: Math.round(parent.width * win.trackProgress); height: parent.height; radius: height / 2
            color: win.accentSolid
            Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
          }
        }
      }

      Row {
        id: compactRow
        anchors.centerIn: parent
        spacing: 0
        visible: win.anyEphemeralFlash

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
            width: win.useRailLayout ? Style.space(22) : Style.space(30); height: width; radius: Style.space(win.useRailLayout ? 7 : 10)
            color: Qt.rgba(win.accentSolid.r, win.accentSolid.g, win.accentSolid.b, 0.20)
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText; font.family: win.fontFamily; font.pixelSize: Style.font.body
              color: win.accentSolid; text: "󰂚"
            }
          }
          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: win.useRailLayout ? Style.space(380) : Style.space(240)
            spacing: Style.space(1)
            Text {
              width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
              font.family: win.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; color: win.fg
              text: !win.host ? ""
                : (win.host.liveNotifApp + " · " + win.host.liveNotifTitle
                   + (win.useRailLayout && win.host.liveNotifBody !== "" ? "  " + win.host.liveNotifBody : ""))
            }
            Text {
              visible: !!win.host && win.host.liveNotifBody !== "" && !win.useRailLayout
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
      }
    }

    Section {
      id: centerBeginGroup
      key: "centerBegin"
      x: win.useRailLayout ? centerGroup.x - width - island.groupGap : leftGroup.implicitWidth + island.groupGap
    }
    // Recording, the focus timer, dictation, Turbo, a load alert: tags right
    // after the center, inside the bar.
    Satellite {
      id: barSatellite
      win: island.win
      capsule: layoutZones
      inBar: true
      x: centerSlot.x + centerSlot.width + island.groupGap
    }
    Section {
      id: centerEndGroup
      key: "centerEnd"
      x: barSatellite.x + barSatellite.width + (barSatellite.shown ? island.groupGap : 0)
    }
    Section {
      id: rightGroup
      key: "right"
      x: win.useRailLayout ? parent.width - width : centerEndGroup.x + centerEndGroup.width + island.groupGap
    }
  }
}
