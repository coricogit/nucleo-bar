import QtQuick

// Small countdown ring for the Satellite Pill (turbo, focus timer).
// Repaints only when its value or colors change; no timers of its own.
Canvas {
  id: ring

  property real progress: 1            // 0..1, drawn clockwise from 12 o'clock
  property color trackColor: "#333333"
  property color fillColor: "#ffffff"
  property real thickness: 2.5

  implicitWidth: 16
  implicitHeight: 16
  renderStrategy: Canvas.Cooperative

  onProgressChanged: requestPaint()
  onFillColorChanged: requestPaint()
  onTrackColorChanged: requestPaint()
  onWidthChanged: requestPaint()
  onVisibleChanged: if (visible) requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.clearRect(0, 0, width, height)
    var r = Math.min(width, height) / 2 - thickness / 2
    if (r <= 0) return
    var cx = width / 2
    var cy = height / 2
    ctx.lineWidth = thickness
    ctx.lineCap = "round"
    ctx.strokeStyle = trackColor
    ctx.beginPath()
    ctx.arc(cx, cy, r, 0, Math.PI * 2)
    ctx.stroke()
    var p = Math.max(0, Math.min(1, progress))
    if (p <= 0) return
    ctx.strokeStyle = fillColor
    ctx.beginPath()
    ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * p)
    ctx.stroke()
  }
}
