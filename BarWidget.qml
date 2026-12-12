import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Núcleo's own widgets for your bar, placed in shell.json like any other:
//   { "id": "corico.nucleo-bar", "show": "system" }  CPU with its graph, RAM, temperature
//   { "id": "corico.nucleo-bar", "show": "mode" }    the active mode; click to change it
// Núcleo Bar hands each one its live state (`nucleo`) and the screen it is on,
// so they read the numbers Núcleo already samples: no processes or timers of
// their own. On any other bar they have no state and draw nothing.
BarWidget {
  id: root

  moduleName: "corico.nucleo-bar"
  property var nucleo: null
  property string nucleoScreen: ""

  readonly property string show: settings && settings.show === "mode" ? "mode" : "system"
  readonly property bool ready: !!nucleo
  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.rgba(fg.r, fg.g, fg.b, 0.62)
  readonly property color hot: Commons.Color.urgent.hslSaturation > 0.15 ? Commons.Color.urgent : "#e5484d"
  readonly property bool cpuHot: ready && (nucleo.cpuPct >= 85 || nucleo.cpuTempC >= 90)
  readonly property bool modeOn: ready && nucleo.activeMode !== ""
  readonly property color modeTint: modeOn ? nucleo.modeColor(nucleo.activeMode) : Commons.Color.accent

  visible: ready
  implicitWidth: ready ? (show === "mode" ? modeBox.width : sysRow.implicitWidth) + Style.space(8) : 0
  implicitHeight: barSize

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---- System: CPU and its graph, RAM, CPU temperature; red when hot ----
  Row {
    id: sysRow
    visible: root.show === "system"
    anchors.centerIn: parent
    spacing: Style.space(5)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText; font.family: Style.font.family; font.pixelSize: Style.font.caption
      color: root.cpuHot ? root.hot : root.dim
      text: strings.t("cpu")
    }
    Sparkline {
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(30); height: Style.space(12)
      samples: root.ready ? root.nucleo.cpuHistory : []
      strokeColor: root.cpuHot ? root.hot : root.fg
      fillColor: "transparent"
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: root.cpuHot
      color: root.cpuHot ? root.hot : root.fg
      text: root.ready ? strings.t("percent").arg(Commons.I18n.formatNumber(root.nucleo.cpuPct, 0)) : ""
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText; font.family: Style.font.family; font.pixelSize: Style.font.caption
      color: root.dim
      text: root.ready ? strings.t("ram") + " " + strings.t("percent").arg(Commons.I18n.formatNumber(root.nucleo.ramPct, 0)) : ""
    }
    Text {
      visible: root.ready && root.nucleo.cpuTempC > 0
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: root.cpuHot
      color: root.cpuHot ? root.hot : root.dim
      text: root.ready ? Commons.I18n.formatNumber(root.nucleo.cpuTempC, 0) + "°" : ""
    }
  }

  // ---- Mode: the active mode, tinted; ◈ when none is on ----
  Rectangle {
    id: modeBox
    visible: root.show === "mode"
    anchors.centerIn: parent
    width: root.modeOn ? modeTxt.implicitWidth + Style.space(14) : Style.space(22)
    height: Style.space(22)
    radius: height / 2
    color: root.modeOn
      ? Qt.rgba(root.modeTint.r, root.modeTint.g, root.modeTint.b, area.containsMouse ? 0.28 : 0.18)
      : (area.containsMouse ? Style.hoverFillFor(root.fg, Commons.Color.accent) : "transparent")
    border.width: root.modeOn ? Math.max(1, Style.spacing.hairline) : 0
    border.color: Qt.rgba(root.modeTint.r, root.modeTint.g, root.modeTint.b, 0.65)
    Behavior on width { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

    Text {
      id: modeTxt
      anchors.centerIn: parent
      textFormat: Text.PlainText; font.family: Style.font.family; font.pixelSize: Style.font.caption - 1; font.bold: root.modeOn
      color: root.modeOn ? root.modeTint : root.dim
      text: !root.ready ? "" : (root.modeOn ? root.nucleo.modeGlyph(root.nucleo.activeMode) + " " + root.nucleo.modeName(root.nucleo.activeMode) : "◈")
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    enabled: root.ready
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onEntered: root.nucleo.showTooltip(root, root.show === "mode"
      ? strings.t("mode.cycleTip").arg(root.nucleo.modeName(root.nucleo.activeMode))
      : strings.t("widget.systemTip"))
    onExited: root.nucleo.hideTooltip(root)
    onClicked: function(mouse) {
      // Mode: right click switches to the next mode. Both open the Modes tab,
      // where the modes and the system cards are.
      if (root.show === "mode" && mouse.button === Qt.RightButton) root.nucleo.cycleQuickMode()
      else root.nucleo.toggleExpand(root.nucleoScreen, "deck")
    }
  }
}
