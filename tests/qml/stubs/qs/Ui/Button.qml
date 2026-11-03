import QtQuick
import qs.Commons
Rectangle {
  id: root
  property string text
  property string iconText
  property string tooltipText
  property bool bordered
  property color foreground: "white"
  property color accent
  property color background: "transparent"
  property string fontFamily
  property real fontSize: Style.font.body
  property real iconSize: fontSize
  property real verticalPadding: 6
  signal clicked()
  implicitWidth: content.implicitWidth + 20
  implicitHeight: content.implicitHeight + verticalPadding * 2
  color: background
  border.width: bordered ? 1 : 0
  border.color: Util.alpha(foreground, 0.35)
  Row {
    id: content
    anchors.centerIn: parent
    spacing: 8
    Text { visible: root.iconText !== ""; textFormat: Text.PlainText; text: root.iconText; color: root.foreground; font.family: root.fontFamily; font.pixelSize: root.iconSize }
    Text { textFormat: Text.PlainText; text: root.text; color: root.foreground; font.family: root.fontFamily; font.pixelSize: root.fontSize }
  }
}
