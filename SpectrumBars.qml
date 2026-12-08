import QtQuick
import qs.Commons

// Lightweight animated frequency-style bar visualizer for the Media Studio card.
// Respects Style.reduceMotion and highlights bars up to the active track progress.
Item {
  id: spec

  property bool active: false
  property real progress: 0
  property color fillColor: "#ffffff"
  property color dimColor: Qt.rgba(1, 1, 1, 0.22)
  property int barCount: 28

  implicitHeight: Style.space(20)
  height: implicitHeight

  property real phase: 0

  Timer {
    interval: 85
    running: spec.visible && spec.active && !Style.reduceMotion
    repeat: true
    onTriggered: spec.phase += 0.34
  }

  Row {
    anchors.fill: parent
    spacing: Math.max(2, Style.space(2))

    Repeater {
      model: spec.barCount
      Item {
        required property int index
        readonly property real slotW: Math.max(2, (spec.width - (spec.barCount - 1) * Math.max(2, Style.space(2))) / spec.barCount)
        width: slotW
        height: spec.height

        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          readonly property real wave: spec.active
            ? 0.20 + Math.abs(Math.sin(spec.phase + index * 0.55) * Math.cos(spec.phase * 0.45 - index * 0.22)) * 0.80
            : 0.14 + Math.abs(Math.sin(index * 0.7)) * 0.22
          height: Math.max(2, Math.round(parent.height * wave))
          radius: Style.cornerRadius > 0 ? Math.min(width / 2, 2) : 0
          color: (index / Math.max(1, spec.barCount)) <= spec.progress ? spec.fillColor : spec.dimColor
          Behavior on height {
            enabled: spec.visible && spec.active
            NumberAnimation { duration: Style.duration(95); easing.type: Easing.OutCubic }
          }
        }
      }
    }
  }
}
