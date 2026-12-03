import QtQuick
import qs.Commons

// Doses per hour of day. Bars start at the hour the day turns, so a late
// night dose sits at the right end instead of the left.
Item {
  id: root

  property var hourCounts: []
  property int peakHour: -1
  property int likelyMinutes: -1
  property int dayStartHour: 4
  property int windowStart: 8 * 60
  property int windowEnd: 13 * 60
  property color accent: "#7aa2f7"
  property color foreground: "#e6e6e6"
  property string fontFamily: Style.font.family

  readonly property int maxCount: Math.max(1, Math.max.apply(null, hourCounts.length ? hourCounts : [0]))
  readonly property real gap: Style.space(2)
  readonly property real barWidth: (width - gap * 23) / 24
  readonly property real barsHeight: height - labels.height - Style.space(4)

  implicitHeight: Style.space(64)

  function slotX(minutes) {
    var relative = ((minutes - dayStartHour * 60) % 1440 + 1440) % 1440 / 60
    return relative * (barWidth + gap)
  }

  readonly property real windowStartX: slotX(windowStart)
  readonly property real windowEndX: slotX(windowEnd)
  readonly property bool windowCrosses: windowEndX < windowStartX

  Item {
    id: windowBand
    x: 0
    y: -Style.space(4)
    width: root.width
    height: root.barsHeight + Style.space(4)

    Rectangle {
      visible: !root.windowCrosses
      x: root.windowStartX - root.gap / 2
      width: root.windowEndX - root.windowStartX
      height: parent.height
      radius: Style.space(3)
      color: Util.alpha(root.accent, 0.1)
      border.width: Math.max(1, Style.space(1))
      border.color: Util.alpha(root.accent, 0.35)
    }

    Rectangle {
      visible: root.windowCrosses
      x: root.windowStartX - root.gap / 2
      width: root.width - root.windowStartX + root.gap / 2
      height: parent.height
      radius: Style.space(3)
      color: Util.alpha(root.accent, 0.1)
      border.width: Math.max(1, Style.space(1))
      border.color: Util.alpha(root.accent, 0.35)
    }

    Rectangle {
      visible: root.windowCrosses
      x: 0
      width: root.windowEndX
      height: parent.height
      radius: Style.space(3)
      color: Util.alpha(root.accent, 0.1)
      border.width: Math.max(1, Style.space(1))
      border.color: Util.alpha(root.accent, 0.35)
    }

    Text {
      visible: !root.windowCrosses
      x: root.windowStartX + (root.windowEndX - root.windowStartX) / 2 - implicitWidth / 2
      y: Style.space(2)
      textFormat: Text.PlainText
      text: "janela"
      color: Util.alpha(root.accent, 0.8)
      font.family: root.fontFamily
      font.pixelSize: Math.max(7, Style.font.caption - 1)
      font.bold: true
    }
  }

  Repeater {
    model: 24

    Rectangle {
      required property int index
      readonly property int hour: (root.dayStartHour + index) % 24
      readonly property int count: root.hourCounts.length === 24 ? root.hourCounts[hour] : 0
      readonly property bool isPeak: hour === root.peakHour

      x: index * (root.barWidth + root.gap)
      width: root.barWidth
      height: count > 0 ? Math.max(Style.space(3), root.barsHeight * count / root.maxCount) : Style.space(2)
      y: root.barsHeight - height
      radius: Math.min(width / 2, Style.space(2))
      color: isPeak ? root.accent : Util.alpha(root.foreground, count > 0 ? 0.32 : 0.08)

      Behavior on height {
        NumberAnimation { duration: Style.duration(240); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
      }
    }
  }

  Rectangle {
    visible: root.likelyMinutes >= 0
    x: root.slotX(root.likelyMinutes) - width / 2
    y: -Style.space(2)
    width: Math.max(1, Style.space(1))
    height: root.barsHeight + Style.space(2)
    color: Util.alpha(root.foreground, 0.7)
  }

  Item {
    id: labels
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: hourLabelMetrics.height

    Repeater {
      model: 4

      Text {
        required property int index
        readonly property int hour: (root.dayStartHour + index * 6) % 24
        textFormat: Text.PlainText
        x: index * 6 * (root.barWidth + root.gap)
        text: (hour < 10 ? "0" : "") + hour + "h"
        color: Util.alpha(root.foreground, 0.5)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  FontMetrics {
    id: hourLabelMetrics
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }
}
