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
  readonly property bool hasContent: !!activeItem && activeItem.visible && activeItem.implicitWidth > 0
  readonly property bool panelOpen: !!host && !!activeItem && host.activePopout === activeItem
  readonly property real contentW: hasContent ? Math.ceil(activeItem.implicitWidth) : 0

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
