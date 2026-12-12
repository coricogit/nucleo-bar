import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The satellite pill beside the capsule: up to two live states at once
// (recording, dictation, the focus timer, game mode, a CPU or GPU load
// alert). `win` is the Island window; `capsule` is the pill it sits beside.
BorderSurface {
  id: satellitePill

  required property var win
  required property var capsule
  // Isla hangs the satellite beside the capsule; Barra spans the screen, so
  // there it sits inside the bar, right after the center group.
  property bool inBar: false
  readonly property bool shown: win.showSatellite && inBar === win.useRailLayout
  visible: shown
  anchors.verticalCenter: capsule.verticalCenter
  width: shown ? satRow.implicitWidth + Style.space(20) : 0
  height: inBar ? win.compactH - Style.space(8) : win.compactH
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
