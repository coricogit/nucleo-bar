import QtQuick
import qs.Commons
import qs.Commons as Commons

// Hosts a single live registered Omarchy or third-party bar widget inside the
// Dynamic Island (compact capsule or expanded widget hub).
// Never sets slot.visible = false based on activeItem.visible (which would
// deadlock Qt Quick's inherited visibility); instead collapses width to 0 when
// the widget has no visible content so spacing stays 0 with `Row { spacing: 0 }`.
Item {
  id: slot

  required property var host
  required property string screenName
  required property string widgetId
  property var widgetSettings: ({})
  property int slotHeight: Style.bar.sizeHorizontal
  property int gapBefore: 0
  property int gapAfter: 0
  property bool underFullscreen: false
  property bool showActiveMark: true
  property bool hoverCell: false

  readonly property var regEntry: {
    var _rev = host && host.barWidgetRegistry ? host.barWidgetRegistry.revision : 0
    return host && host.barWidgetRegistry && host.barWidgetRegistry.widgets
      ? host.barWidgetRegistry.widgets[widgetId] : null
  }
  readonly property Component widgetComp: regEntry ? regEntry.component : null
  readonly property var activeItem: widgetLoader.item
  readonly property bool isFallbackGlyph: !widgetComp && widgetId.indexOf("omarchy.") !== 0
  readonly property bool hasContent: isFallbackGlyph || (!!activeItem && activeItem.visible && activeItem.implicitWidth > 0)
  readonly property bool panelOpen: !!host && !!activeItem && host.activePopout === activeItem
  readonly property real contentW: isFallbackGlyph
    ? Math.max(Style.space(22), fallbackGlyphTxt.implicitWidth + Style.space(8))
    : (hasContent ? Math.ceil(activeItem.implicitWidth) : 0)

  implicitWidth: hasContent ? gapBefore + contentW + gapAfter : 0
  implicitHeight: slotHeight
  width: implicitWidth
  height: slotHeight
  clip: !hasContent

  function injectProps() {
    var target = widgetLoader.item
    if (!target || !host) return
    var api = host.apiFor(widgetId)
    if ("fixedEdge" in target) target.fixedEdge = "center"
    if ("inTraySection" in target) target.inTraySection = false
    if ("bar" in target) target.bar = api
    if ("moduleName" in target) target.moduleName = widgetId
    if ("settings" in target) target.settings = widgetSettings || ({})
    // Núcleo's own widgets (BarWidget.qml) read the bar's live state.
    if (widgetId === "corico.nucleo-bar") {
      if ("nucleo" in target) target.nucleo = host
      if ("nucleoScreen" in target) target.nucleoScreen = screenName
    }
    if ("underFullscreen" in target && target.acceptsUnderFullscreen === true)
      target.underFullscreen = underFullscreen
  }

  onWidgetSettingsChanged: injectProps()
  onUnderFullscreenChanged: injectProps()

  property var _registeredItem: null

  Component.onDestruction: {
    if (host && _registeredItem) host.unregisterWidgetInstance(screenName, widgetId, _registeredItem)
  }

  HoverHandler { id: cellHover }

  // Optional subtle Omarchy cell fill when hovered in the expanded widget shelf (RTL-safe anchors)
  Rectangle {
    visible: slot.hoverCell && slot.hasContent && (cellHover.hovered || slot.panelOpen)
    anchors.left: widgetLoader.left
    anchors.verticalCenter: parent.verticalCenter
    width: slot.contentW
    height: Math.min(slot.height, Style.space(24))
    radius: Style.cornerRadius
    color: slot.panelOpen
      ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)
      : Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent)
  }

  Loader {
    id: widgetLoader
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.leftMargin: slot.hasContent ? slot.gapBefore : 0
    height: slot.slotHeight
    active: !!slot.widgetComp
    sourceComponent: slot.widgetComp

    onItemChanged: {
      if (slot.host && slot._registeredItem && slot._registeredItem !== item) {
        slot.host.unregisterWidgetInstance(slot.screenName, slot.widgetId, slot._registeredItem)
      }
      slot._registeredItem = item
    }
    onLoaded: {
      slot.injectProps()
      if (slot.host && item) {
        slot._registeredItem = item
        slot.host.registerWidgetInstance(slot.screenName, slot.widgetId, item)
      }
      Qt.callLater(slot.injectProps)
    }
  }

  // Live clickable fallback icon for pinned plugins whose QML component isn't
  // compiled by Omarchy because they aren't placed in shell.json's bar.layout
  Item {
    id: fallbackBtn
    visible: slot.isFallbackGlyph
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.leftMargin: slot.gapBefore
    width: slot.contentW
    height: slot.slotHeight

    Rectangle {
      visible: fbMouse.containsMouse
      anchors.centerIn: parent
      width: parent.width
      height: Math.min(parent.height, Style.space(24))
      radius: Style.cornerRadius
      color: Style.hoverFillFor(Commons.Color.popups.text, Commons.Color.accent)
    }

    Text {
      id: fallbackGlyphTxt
      anchors.centerIn: parent
      textFormat: Text.PlainText
      font.family: (slot.host && slot.host.fontFamily) || Style.font.family
      font.pixelSize: Style.bar.iconFont
      color: Commons.Color.popups.text
      text: slot.host ? slot.host.pluginGlyph(slot.widgetId) : "󰐱"
    }

    MouseArea {
      id: fbMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: {
        if (!slot.host) return
        var nm = slot.host.widgetDisplayName(slot.widgetId)
        var sub = slot.host.pluginLiveSubtitle(slot.widgetId, "")
        slot.host.showTooltip(fallbackBtn, sub && sub !== slot.widgetId ? (nm + " · " + sub) : nm)
      }
      onExited: if (slot.host) slot.host.hideTooltip(fallbackBtn)
      onClicked: if (slot.host) slot.host.summonBarWidget(slot.widgetId, slot.screenName, true)
    }
  }

  // Subtle Omarchy active-panel underline when this widget's panel is open
  Rectangle {
    visible: slot.showActiveMark && slot.panelOpen && slot.hasContent
    anchors.horizontalCenter: widgetLoader.horizontalCenter
    anchors.bottom: parent.bottom
    width: Math.max(Style.space(10), Math.round(slot.contentW * 0.55))
    height: Math.max(2, Style.space(2))
    radius: Style.cornerRadius
    color: Commons.Color.accent.hslSaturation > 0.15 ? Commons.Color.accent : Commons.Color.popups.text
  }
}
