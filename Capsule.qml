import QtQuick

// Two-tone capsule. `filled: false` draws only the outline, for "not taken yet".
Item {
  id: root

  property color capColor: "#7aa2f7"
  property color bodyColor: "#e6e6e6"
  property bool filled: true
  property real outlineWidth: Math.max(1.5, height * 0.08)

  implicitWidth: 48
  implicitHeight: 20

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    color: root.filled ? root.bodyColor : "transparent"
    border.width: root.filled ? 0 : root.outlineWidth
    border.color: root.bodyColor
  }

  Item {
    width: parent.width / 2
    height: parent.height
    clip: true

    Rectangle {
      width: root.width
      height: root.height
      radius: height / 2
      color: root.filled ? root.capColor : "transparent"
      border.width: root.filled ? 0 : root.outlineWidth
      border.color: root.capColor
    }
  }

  Rectangle {
    visible: root.filled
    x: parent.width * 0.16
    y: parent.height * 0.2
    width: parent.width * 0.5
    height: Math.max(1, parent.height * 0.16)
    radius: height / 2
    color: Qt.rgba(1, 1, 1, 0.45)
  }
}
