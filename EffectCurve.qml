import QtQuick
import "Doses.js" as Doses

// Effect curve for one dose. The part already lived is solid; the rest is a
// lighter preview. `preview` dims the whole curve for "if you take it now".
Canvas {
  id: root

  property double doseAt: Date.now()
  property double now: Date.now()
  property real durationHours: 10
  property bool preview: false
  property color accent: "#7aa2f7"
  property color foreground: "#e6e6e6"
  property string fontFamily: "monospace"
  property int fontSize: 10

  readonly property real spanHours: durationHours * 1.12
  readonly property real elapsedHours: preview ? 0 : Math.max(0, (now - doseAt) / Doses.HOUR)

  implicitHeight: 110
  antialiasing: true

  onDoseAtChanged: requestPaint()
  onNowChanged: requestPaint()
  onDurationHoursChanged: requestPaint()
  onPreviewChanged: requestPaint()
  onAccentChanged: requestPaint()
  onForegroundChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  function rgba(c, a) {
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
  }

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()

    var left = 4
    var right = width - 4
    var top = 10
    var labelBand = fontSize + 8
    var bottom = height - labelBand
    var plotWidth = right - left
    var plotHeight = bottom - top

    function xAt(hours) { return left + hours / root.spanHours * plotWidth }
    function yAt(level) { return bottom - level * plotHeight * 0.92 }

    var steps = Math.max(60, Math.round(plotWidth / 2))
    var nowHours = Math.min(root.elapsedHours, root.spanHours)

    function tracePath(fromHours, toHours) {
      ctx.beginPath()
      ctx.moveTo(xAt(fromHours), bottom)
      for (var i = 0; i <= steps; i++) {
        var h = fromHours + (toHours - fromHours) * i / steps
        ctx.lineTo(xAt(h), yAt(Doses.level(h, root.durationHours)))
      }
    }

    // Baseline and the threshold the effect drops under at the end.
    ctx.strokeStyle = rgba(root.foreground, 0.12)
    ctx.lineWidth = 1
    ctx.beginPath()
    ctx.moveTo(left, bottom + 0.5)
    ctx.lineTo(right, bottom + 0.5)
    ctx.stroke()

    ctx.setLineDash([3, 4])
    ctx.strokeStyle = rgba(root.foreground, 0.22)
    ctx.beginPath()
    ctx.moveTo(left, yAt(Doses.THRESHOLD))
    ctx.lineTo(right, yAt(Doses.THRESHOLD))
    ctx.stroke()
    ctx.beginPath()
    ctx.moveTo(xAt(root.durationHours), top)
    ctx.lineTo(xAt(root.durationHours), bottom)
    ctx.stroke()
    ctx.setLineDash([])

    // Area under the whole curve, faint.
    var gradient = ctx.createLinearGradient(0, top, 0, bottom)
    gradient.addColorStop(0, rgba(root.accent, root.preview ? 0.14 : 0.22))
    gradient.addColorStop(1, rgba(root.accent, 0.0))
    tracePath(0, root.spanHours)
    ctx.lineTo(xAt(root.spanHours), bottom)
    ctx.closePath()
    ctx.fillStyle = gradient
    ctx.fill()

    // Area already lived, stronger.
    if (nowHours > 0) {
      var lived = ctx.createLinearGradient(0, top, 0, bottom)
      lived.addColorStop(0, rgba(root.accent, 0.55))
      lived.addColorStop(1, rgba(root.accent, 0.05))
      tracePath(0, nowHours)
      ctx.lineTo(xAt(nowHours), bottom)
      ctx.closePath()
      ctx.fillStyle = lived
      ctx.fill()
    }

    // Curve line.
    ctx.lineWidth = 2
    ctx.lineJoin = "round"
    ctx.strokeStyle = rgba(root.accent, root.preview ? 0.55 : 0.95)
    if (root.preview) ctx.setLineDash([5, 4])
    ctx.beginPath()
    for (var j = 0; j <= steps; j++) {
      var hj = root.spanHours * j / steps
      var px = xAt(hj)
      var py = yAt(Doses.level(hj, root.durationHours))
      if (j === 0) ctx.moveTo(px, py)
      else ctx.lineTo(px, py)
    }
    ctx.stroke()
    ctx.setLineDash([])

    // Now marker with a glow.
    var showNowMarker = !root.preview && root.elapsedHours > 0 && root.elapsedHours < root.spanHours
    if (showNowMarker) {
      var nx = xAt(nowHours)
      var ny = yAt(Doses.level(nowHours, root.durationHours))
      ctx.strokeStyle = rgba(root.foreground, 0.35)
      ctx.lineWidth = 1
      ctx.beginPath()
      ctx.moveTo(nx, top)
      ctx.lineTo(nx, bottom)
      ctx.stroke()

      ctx.fillStyle = rgba(root.accent, 0.25)
      ctx.beginPath()
      ctx.arc(nx, ny, 8, 0, Math.PI * 2)
      ctx.fill()
      ctx.fillStyle = rgba(root.foreground, 1)
      ctx.beginPath()
      ctx.arc(nx, ny, 3.5, 0, Math.PI * 2)
      ctx.fill()
    }

    // Labels: dose time, peak, end.
    ctx.font = "bold " + root.fontSize + "px \"" + root.fontFamily + "\""
    ctx.textBaseline = "top"
    var labelY = bottom + 5
    var peakHours = Doses.peakHours(root.durationHours)

    function label(text, x, align, alpha) {
      ctx.fillStyle = rgba(root.foreground, alpha)
      ctx.textAlign = align
      ctx.fillText(text, x, labelY)
    }

    label(Doses.clockLabel(root.doseAt), left, "left", 0.6)
    label("pico " + Doses.clockLabel(root.doseAt + peakHours * Doses.HOUR), xAt(peakHours), "center", 0.6)
    label("fim " + Doses.clockLabel(root.doseAt + root.durationHours * Doses.HOUR), Math.min(right, xAt(root.durationHours) + 2), "right", 0.85)
  }
}
