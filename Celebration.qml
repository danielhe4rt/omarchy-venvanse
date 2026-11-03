import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Full-screen celebration when the daily dose is marked. Visual only: the
// input region is empty and it never takes the keyboard. One animation drives
// a millisecond clock (`elapsed`); every element derives its pose from it.
//
//   0–700     capsule drops in, spinning
//   560–800   capsule shakes and charges
//   800       capsule splits: flash, shockwaves, confetti, screen shake
//   1000–2500 focus ring fills hour by hour, title pops letter by letter
//   1900      streak badge
//   3150–3800 everything fades out
OverlayWindow {
  id: window

  signal finished()

  property string endsLabel: ""
  property real durationHours: 10
  property int streak: 0
  property string fontFamily: Style.font.family

  property real elapsed: 0
  property var particles: []
  property bool pending: false

  readonly property real total: 3800
  readonly property real splitAt: 800
  readonly property real cx: width / 2
  readonly property real cy: height * 0.47
  readonly property real minDim: Math.max(1, Math.min(width, height))
  readonly property real maxDim: Math.max(width, height)
  readonly property real unit: minDim / 1080
  readonly property real ringRadius: minDim * 0.31
  readonly property real sweep: outCubic(seg(1000, 1500))

  property color pop: Commons.Color.accent
  property var confetti: ["#ff5c8a", "#ffd166", "#06d6a0", "#4cc9f0", "#b388ff", "#ff9f1c"]
  readonly property color foreground: Commons.Color.foreground
  readonly property color background: Commons.Color.background

  shownKeyboardFocus: WlrKeyboardFocus.None
  WlrLayershell.namespace: "he4rt-venvanse"
  mask: Region {}

  function seg(start, length) {
    return Math.max(0, Math.min(1, (window.elapsed - start) / length))
  }

  function outCubic(x) {
    return 1 - Math.pow(1 - x, 3)
  }

  function outBack(x) {
    var c1 = 1.70158
    var c3 = c1 + 1
    return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2)
  }

  function makeParticles() {
    var list = []
    for (var i = 0; i < 190; i++) {
      var trailing = i >= 150
      list.push({
        angle: Math.random() * Math.PI * 2,
        speed: trailing ? 250 + Math.random() * 500 : 420 + Math.random() * 980,
        size: trailing ? 3 + Math.random() * 4 : 6 + Math.random() * 10,
        shape: trailing ? 0 : Math.floor(Math.random() * 3),
        color: window.confetti[Math.floor(Math.random() * window.confetti.length)],
        spin: (Math.random() - 0.5) * 1100,
        delay: trailing ? 120 + Math.random() * 700 : Math.random() * 80,
        life: 1.6 + Math.random() * 1.3,
        wobble: 2 + Math.random() * 6,
        phase: Math.random() * Math.PI * 2,
        flip: 4 + Math.random() * 9
      })
    }
    return list
  }

  function play() {
    window.particles = makeParticles()
    window.elapsed = 0
    window.pending = true
    window.shown = true
    safety.restart()
    if (window.contentRevealed) begin()
  }

  function begin() {
    window.pending = false
    sunburst.requestPaint()
    glow.requestPaint()
    timeline.restart()
  }

  function stop() {
    timeline.stop()
    safety.stop()
    window.shown = false
    window.finished()
  }

  onContentRevealedChanged: if (contentRevealed && pending) begin()
  onElapsedChanged: {
    var ringMoving = window.elapsed > 950 && window.elapsed < 2700
    if (ringMoving) ring.requestPaint()
  }

  NumberAnimation {
    id: timeline
    target: window
    property: "elapsed"
    from: 0
    to: window.total
    duration: Style.duration(window.total)
    onFinished: window.stop()
  }

  Timer {
    id: safety
    interval: window.total + 3000
    onTriggered: window.stop()
  }

  Item {
    id: everything
    anchors.fill: parent
    opacity: 1 - window.outCubic(window.seg(3150, 650))

    // ---- Backdrop.

    Rectangle {
      anchors.fill: parent
      color: Util.alpha(window.background, 0.86 * window.seg(0, 320))
    }

    Canvas {
      id: glow
      anchors.fill: parent
      opacity: window.seg(0, 400) * (0.75 + 0.25 * Math.sin(window.elapsed / 140))
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var c = window.pop
        var g = ctx.createRadialGradient(window.cx, window.cy, 0, window.cx, window.cy, window.maxDim * 0.55)
        g.addColorStop(0, "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.42)")
        g.addColorStop(1, "rgba(0,0,0,0)")
        ctx.fillStyle = g
        ctx.fillRect(0, 0, width, height)
      }
    }

    Canvas {
      id: sunburst
      width: window.maxDim * 1.6
      height: width
      x: window.cx - width / 2
      y: window.cy - height / 2
      rotation: window.elapsed * 0.03
      opacity: 0.22 * window.seg(window.splitAt, 350)
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var c = window.pop
        var rgb = Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255)
        var center = width / 2
        var g = ctx.createRadialGradient(center, center, 0, center, center, center)
        g.addColorStop(0, "rgba(" + rgb + ",0.9)")
        g.addColorStop(1, "rgba(" + rgb + ",0)")
        ctx.fillStyle = g
        var rays = 18
        for (var i = 0; i < rays; i++) {
          var a = i / rays * Math.PI * 2
          var spread = Math.PI / rays * 0.55
          ctx.beginPath()
          ctx.moveTo(center, center)
          ctx.lineTo(center + Math.cos(a - spread) * center, center + Math.sin(a - spread) * center)
          ctx.lineTo(center + Math.cos(a + spread) * center, center + Math.sin(a + spread) * center)
          ctx.closePath()
          ctx.fill()
        }
      }
    }

    // ---- Stage. Shakes for a moment when the capsule splits.

    Item {
      id: stage
      anchors.fill: parent
      readonly property real shake: window.elapsed > window.splitAt ? 1 - window.seg(window.splitAt, 380) : 0
      x: Math.sin(window.elapsed / 9) * 14 * window.unit * shake
      y: Math.cos(window.elapsed / 11) * 10 * window.unit * shake

      // Shockwaves.
      Repeater {
        model: 3

        Rectangle {
          required property int index
          readonly property real p: window.seg(window.splitAt + index * 130, 950)
          readonly property real size: (40 + window.outCubic(p) * window.maxDim * 0.95) * (index === 0 ? 1 : 0.85)
          visible: p > 0 && p < 1
          width: size
          height: size
          radius: size / 2
          x: window.cx - size / 2
          y: window.cy - size / 2
          color: "transparent"
          border.width: Math.max(1, 14 * window.unit * (1 - p))
          border.color: window.confetti[[0, 3, 6][index] % window.confetti.length]
          opacity: 0.9 * (1 - p)
        }
      }

      // Flash.
      Rectangle {
        readonly property real p: window.seg(window.splitAt - 20, 380)
        readonly property real size: (60 + window.outCubic(p) * 760) * window.unit
        visible: p > 0 && p < 1
        width: size
        height: size
        radius: size / 2
        x: window.cx - size / 2
        y: window.cy - size / 2
        color: "white"
        opacity: 0.85 * (1 - p)
      }

      // Pulse when the ring closes the last hour.
      Rectangle {
        readonly property real p: window.seg(2480, 700)
        readonly property real size: (window.ringRadius + window.outCubic(p) * window.minDim * 0.35) * 2
        visible: p > 0 && p < 1
        width: size
        height: size
        radius: size / 2
        x: window.cx - size / 2
        y: window.cy - size / 2
        color: "transparent"
        border.width: Math.max(1, 18 * window.unit * (1 - p))
        border.color: window.pop
        opacity: 0.8 * (1 - p)
      }

      // Focus ring: fills hour by hour.
      Canvas {
        id: ring
        readonly property real pad: 60 * window.unit
        width: (window.ringRadius + pad) * 2
        height: width
        x: window.cx - width / 2
        y: window.cy - height / 2
        opacity: window.seg(950, 260)
        scale: 0.94 + 0.06 * window.outCubic(window.seg(950, 400)) + 0.05 * Math.sin(Math.PI * window.seg(2480, 320))
        onPaint: {
          var ctx = getContext("2d")
          ctx.reset()
          var c = width / 2
          var r = window.ringRadius
          var lineWidth = Math.max(4, 12 * window.unit)
          var hours = Math.max(1, Math.round(window.durationHours))
          var start = -Math.PI / 2
          var fg = window.foreground
          var ac = window.pop
          var fgRgb = Math.round(fg.r * 255) + "," + Math.round(fg.g * 255) + "," + Math.round(fg.b * 255)
          var acRgb = Math.round(ac.r * 255) + "," + Math.round(ac.g * 255) + "," + Math.round(ac.b * 255)

          ctx.lineCap = "round"
          ctx.lineWidth = lineWidth
          ctx.strokeStyle = "rgba(" + fgRgb + ",0.12)"
          ctx.beginPath()
          ctx.arc(c, c, r, 0, Math.PI * 2)
          ctx.stroke()

          if (window.sweep > 0) {
            ctx.strokeStyle = "rgba(" + acRgb + ",1)"
            ctx.beginPath()
            ctx.arc(c, c, r, start, start + window.sweep * Math.PI * 2)
            ctx.stroke()

            var tipAngle = start + window.sweep * Math.PI * 2
            ctx.fillStyle = "rgba(" + acRgb + ",0.35)"
            ctx.beginPath()
            ctx.arc(c + Math.cos(tipAngle) * r, c + Math.sin(tipAngle) * r, lineWidth * 1.4, 0, Math.PI * 2)
            ctx.fill()
          }

          ctx.font = "bold " + Math.round(Math.max(10, 18 * window.unit)) + "px \"" + window.fontFamily + "\""
          ctx.textAlign = "center"
          ctx.textBaseline = "middle"
          for (var h = 1; h <= hours; h++) {
            var a = start + h / hours * Math.PI * 2
            var lit = window.sweep >= h / hours - 0.001
            var tickInner = r - lineWidth * 1.6
            var tickOuter = r + lineWidth * 1.6
            ctx.lineWidth = Math.max(2, 3 * window.unit)
            ctx.strokeStyle = lit ? "rgba(" + fgRgb + ",0.95)" : "rgba(" + fgRgb + ",0.18)"
            ctx.beginPath()
            ctx.moveTo(c + Math.cos(a) * tickInner, c + Math.sin(a) * tickInner)
            ctx.lineTo(c + Math.cos(a) * tickOuter, c + Math.sin(a) * tickOuter)
            ctx.stroke()
            ctx.fillStyle = lit ? "rgba(" + acRgb + ",1)" : "rgba(" + fgRgb + ",0.2)"
            ctx.fillText(h + "h", c + Math.cos(a) * (r + lineWidth * 3.6), c + Math.sin(a) * (r + lineWidth * 3.6))
          }
        }
      }

      // Capsule: drops in, charges, then the two halves fly apart.
      Item {
        id: capsule
        readonly property real enter: window.seg(0, 700)
        readonly property real charge: window.seg(560, 240) * (window.elapsed < window.splitAt ? 1 : 0)
        readonly property real split: window.outCubic(window.seg(window.splitAt, 900))
        readonly property real capsuleWidth: 230 * window.unit
        readonly property real capsuleHeight: 92 * window.unit

        width: capsuleWidth
        height: capsuleHeight
        x: window.cx - width / 2
        y: window.cy - height / 2 - window.minDim * 0.45 * (1 - window.outCubic(enter))
        rotation: -35 - 540 * (1 - window.outCubic(enter)) + Math.sin(window.elapsed / 16) * 7 * charge
        scale: (0.25 + 0.75 * window.outBack(enter)) * (1 + 0.1 * charge)
        visible: window.elapsed < 2200

        Item {
          id: capHalf
          width: parent.width / 2
          height: parent.height
          clip: true
          x: -capsule.split * 360 * window.unit
          rotation: -230 * capsule.split
          opacity: 1 - window.seg(1250, 550)

          Rectangle {
            width: capsule.width
            height: capsule.height
            radius: height / 2
            color: window.pop
          }
        }

        Item {
          id: bodyHalf
          x: parent.width / 2 + capsule.split * 360 * window.unit
          width: parent.width / 2
          height: parent.height
          clip: true
          rotation: 230 * capsule.split
          opacity: 1 - window.seg(1250, 550)

          Rectangle {
            x: -capsule.width / 2
            width: capsule.width
            height: capsule.height
            radius: height / 2
            color: window.foreground
          }
        }

        Rectangle {
          visible: capsule.split === 0
          x: parent.width * 0.14
          y: parent.height * 0.2
          width: parent.width * 0.5
          height: parent.height * 0.14
          radius: height / 2
          color: Qt.rgba(1, 1, 1, 0.45)
        }
      }

      // Confetti and powder.
      Repeater {
        model: window.particles

        Rectangle {
          required property var modelData
          readonly property real tau: Math.max(0, window.elapsed - window.splitAt - modelData.delay) / 1000
          readonly property real reach: modelData.speed * window.unit * (1 - Math.exp(-2.4 * tau)) / 2.4

          visible: tau > 0 && tau < modelData.life
          width: modelData.shape === 2 ? modelData.size * 2 * window.unit : modelData.size * window.unit
          height: modelData.size * window.unit
          radius: modelData.shape === 1 ? Math.max(1, 2 * window.unit) : height / 2
          color: modelData.color
          x: window.cx + Math.cos(modelData.angle) * reach + Math.sin(tau * modelData.wobble + modelData.phase) * 16 * window.unit * tau - width / 2
          y: window.cy + Math.sin(modelData.angle) * reach + 300 * window.unit * tau * tau - height / 2
          rotation: modelData.spin * tau
          opacity: Math.max(0, Math.min(1, (modelData.life - tau) / 0.6))
          transform: Scale {
            origin.x: width / 2
            origin.y: height / 2
            xScale: modelData.shape === 1 ? 0.15 + Math.abs(Math.cos(tau * modelData.flip)) : 1
          }
        }
      }

      // Title, one letter at a time.
      Row {
        id: title
        readonly property var glyphs: splitGlyphs("Vai tomando 😎")
        readonly property real size: Math.round(window.minDim * 0.115)
        readonly property real fit: Math.min(1, window.width * 0.88 / Math.max(1, implicitWidth))
        x: window.cx - width / 2
        y: window.cy - height * 0.62
        scale: fit * (1 + 0.025 * Math.sin(window.elapsed / 110) * window.seg(1700, 300))

        function splitGlyphs(text) {
          const result = []
          for (let i = 0; i < text.length; i++) {
            const code = text.charCodeAt(i)
            const startsSurrogatePair = code >= 0xd800 && code <= 0xdbff
            result.push(startsSurrogatePair ? text.substr(i++, 2) : text.charAt(i))
          }
          return result
        }

        Repeater {
          model: title.glyphs.length

          Item {
            id: letter
            required property int index
            readonly property string character: title.glyphs[index]
            readonly property bool isEmoji: character.length > 1
            readonly property real p: window.seg(1000 + index * 60, 460)
            width: glyph.implicitWidth
            height: glyph.implicitHeight
            opacity: Math.min(1, p * 3)
            scale: 0.3 + 0.7 * window.outBack(p)
            rotation: (index % 2 === 0 ? -1 : 1) * 28 * (1 - window.outCubic(p))
            transform: Translate { y: 70 * window.unit * (1 - window.outCubic(letter.p)) }

            Text {
              textFormat: Text.PlainText
              visible: !letter.isEmoji
              x: 6 * window.unit
              y: 6 * window.unit
              text: letter.character
              color: window.pop
              font.family: window.fontFamily
              font.pixelSize: title.size
              font.bold: true
            }

            Text {
              id: glyph
              textFormat: Text.PlainText
              text: letter.character
              color: window.foreground
              font.family: window.fontFamily
              font.pixelSize: title.size
              font.bold: true
            }
          }
        }
      }

      Column {
        readonly property real p: window.outCubic(window.seg(1450, 420))
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: window.cx - parent.width / 2
        y: title.y + title.height * 1.02 + 24 * window.unit * (1 - p)
        opacity: p
        spacing: 8 * window.unit

        Text {
          textFormat: Text.PlainText
          anchors.horizontalCenter: parent.horizontalCenter
          text: Math.round(window.sweep * window.durationHours) + "h de cérebro turbinado"
          color: window.foreground
          font.family: window.fontFamily
          font.pixelSize: Math.round(34 * window.unit)
          font.bold: true
        }

        Text {
          textFormat: Text.PlainText
          anchors.horizontalCenter: parent.horizontalCenter
          visible: window.endsLabel !== ""
          text: "acaba às " + window.endsLabel
          color: window.pop
          font.family: window.fontFamily
          font.pixelSize: Math.round(26 * window.unit)
          font.bold: true
        }

        Item {
          width: 1
          height: 10 * window.unit
        }

        Rectangle {
          id: badge
          readonly property real p: window.seg(1900, 450)
          anchors.horizontalCenter: parent.horizontalCenter
          width: badgeText.implicitWidth + 36 * window.unit
          height: badgeText.implicitHeight + 16 * window.unit
          radius: height / 2
          color: Util.alpha(window.pop, 0.18)
          border.width: Math.max(1, 2 * window.unit)
          border.color: window.pop
          scale: 0.4 + 0.6 * window.outBack(p)
          opacity: Math.min(1, p * 3)

          Text {
            id: badgeText
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: window.streak > 1
              ? String.fromCodePoint(0xF0238) + "  " + window.streak + " dias seguidos"
              : String.fromCodePoint(0xF0238) + "  primeiro dia da sequência"
            color: window.foreground
            font.family: window.fontFamily
            font.pixelSize: Math.round(24 * window.unit)
            font.bold: true
          }
        }
      }
    }
  }
}
