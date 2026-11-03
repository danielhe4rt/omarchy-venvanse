import QtQuick
import qs.Commons
import "Doses.js" as Doses

// One cell per day for the last 30 days. Doses inside the window glow brighter
// the closer they were to the usual time; doses outside it use `outsideColor`.
// Excused days show as a hollow grey cell. Clicking a cell reports its day.
Item {
  id: root

  property var days: []
  property int likelyMinutes: -1
  property string selectedKey: ""
  property color accent: "#7aa2f7"
  property color outsideColor: "#c34043"
  property color foreground: "#e6e6e6"
  property string fontFamily: Style.font.family

  signal dayClicked(string key)

  readonly property real gap: Style.space(3)
  readonly property real cellWidth: days.length > 0 ? (width - gap * (days.length - 1)) / days.length : 0

  implicitHeight: Style.space(30)

  function closeness(minutes) {
    if (likelyMinutes < 0 || minutes < 0) return 1
    var distance = Doses.circularDistance(minutes, likelyMinutes)
    return Math.max(0.45, 1 - distance / 180)
  }

  Repeater {
    model: root.days

    Item {
      required property var modelData
      required property int index
      readonly property bool selected: modelData.key === root.selectedKey

      x: index * (root.cellWidth + root.gap)
      width: root.cellWidth
      height: root.height

      Rectangle {
        id: cell
        width: parent.width
        height: parent.height - weekdayLabel.height - Style.space(3)
        radius: Math.min(width / 2, Style.space(3))
        color: modelData.excused !== "" ? Util.alpha(root.foreground, 0.22)
          : !modelData.taken ? Util.alpha(root.foreground, dayArea.containsMouse ? 0.16 : 0.07)
          : modelData.inWindow ? Util.alpha(root.accent, root.closeness(modelData.minutes))
          : Util.alpha(root.outsideColor, 0.85)
        border.width: selected || modelData.isToday || modelData.excused !== "" ? Math.max(1, Style.space(1)) : 0
        border.color: selected ? root.accent
          : modelData.isToday ? root.foreground
          : Util.alpha(root.foreground, 0.55)
      }

      Text {
        id: weekdayLabel
        textFormat: Text.PlainText
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        text: Doses.weekdayInitial(modelData.weekDay)
        color: selected ? root.accent : Util.alpha(root.foreground, modelData.isToday ? 0.9 : 0.35)
        font.family: root.fontFamily
        font.pixelSize: Math.max(7, Style.font.caption - 2)
        font.bold: selected || modelData.isToday
      }

      MouseArea {
        id: dayArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.dayClicked(modelData.key)
      }
    }
  }
}
