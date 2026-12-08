import QtQuick

// Lightweight live rolling sparkline for CPU / GPU / RAM / NET telemetry cards.
// Only repaints when visible and samples change; zero internal timers.
Canvas {
  id: spark

  property var samples: []
  property real maxValue: 100
  property color strokeColor: "#439f73"
  property color fillColor: Qt.rgba(strokeColor.r, strokeColor.g, strokeColor.b, 0.18)

  implicitHeight: 22
  height: implicitHeight
  renderStrategy: Canvas.Cooperative

  onSamplesChanged: if (visible) requestPaint()
  onStrokeColorChanged: if (visible) requestPaint()
  onWidthChanged: if (visible) requestPaint()
  onVisibleChanged: if (visible) requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.clearRect(0, 0, width, height)
    var arr = samples
    if (!arr || arr.length < 2 || width <= 4 || height <= 4) return

    var ceiling = Math.max(10, Number(maxValue) || 100)
    var padTop = 2
    var padBot = 1
    var usableH = Math.max(2, height - padTop - padBot)
    var stepX = width / (arr.length - 1)

    // Subtle shaded area under curve
    ctx.beginPath()
    ctx.moveTo(0, height)
    for (var i = 0; i < arr.length; i++) {
      var v = Math.max(0, Math.min(ceiling, Number(arr[i]) || 0))
      var x = i * stepX
      var y = padTop + usableH * (1 - v / ceiling)
      ctx.lineTo(x, y)
    }
    ctx.lineTo(width, height)
    ctx.closePath()
    ctx.fillStyle = fillColor
    ctx.fill()

    // Crisp top line
    ctx.beginPath()
    for (var j = 0; j < arr.length; j++) {
      var v2 = Math.max(0, Math.min(ceiling, Number(arr[j]) || 0))
      var x2 = j * stepX
      var y2 = padTop + usableH * (1 - v2 / ceiling)
      if (j === 0) ctx.moveTo(x2, y2)
      else ctx.lineTo(x2, y2)
    }
    ctx.strokeStyle = strokeColor
    ctx.lineWidth = 1.6
    ctx.lineJoin = "round"
    ctx.lineCap = "round"
    ctx.stroke()
  }
}
