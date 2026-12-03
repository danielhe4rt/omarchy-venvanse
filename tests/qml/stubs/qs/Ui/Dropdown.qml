import QtQuick
import qs.Commons

// Stand-in for the shell's Dropdown. Enough for the offscreen panel tests:
// the panel reads popupOpen, value and options, and sets options/value.
Item {
  id: root

  property string label: ""
  property string value: ""
  property var options: []
  property color foreground: "white"
  property color accent: "white"
  property string fontFamily: ""
  property bool popupOpen: false

  signal changed(string value)
  signal hovered(bool isHovered)

  function optionValue(option) {
    return (option && typeof option === "object") ? String(option.value) : String(option)
  }
  function optionLabel(option) {
    return (option && typeof option === "object") ? String(option.label) : String(option)
  }
  function currentLabel() {
    for (var i = 0; i < options.length; i++) {
      if (optionValue(options[i]) === value) return optionLabel(options[i])
    }
    return value
  }
  function open() { popupOpen = true }
  function close() { popupOpen = false }
  function toggle() { popupOpen = !popupOpen }

  implicitWidth: 240
  implicitHeight: column.implicitHeight

  Column {
    id: column
    width: parent.width
    spacing: 4

    Text {
      textFormat: Text.PlainText
      visible: root.label !== ""
      text: root.label
      color: Util.alpha(root.foreground, 0.7)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    Rectangle {
      width: parent.width
      height: 30
      color: "transparent"
      border.width: 1
      border.color: Util.alpha(root.foreground, 0.35)

      Text {
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.currentLabel()
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }

      Text {
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: "▾"
        color: Util.alpha(root.foreground, 0.6)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }

      MouseArea {
        anchors.fill: parent
        onClicked: root.toggle()
      }
    }
  }
}
