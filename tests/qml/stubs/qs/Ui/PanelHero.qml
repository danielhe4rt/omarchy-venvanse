import QtQuick
import qs.Commons
Item {
  id: root
  property Component iconComponent
  property string title
  property string meta
  property string detail
  property color foreground
  property string fontFamily
  readonly property color dim: Qt.darker(foreground, 1.4)
  width: parent ? parent.width : implicitWidth
  implicitHeight: Math.max(icon.implicitHeight, labels.implicitHeight)
  Loader { id: icon; sourceComponent: root.iconComponent; anchors.verticalCenter: parent.verticalCenter }
  Column {
    id: labels
    anchors.left: icon.right
    anchors.leftMargin: 14
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    spacing: 2
    Item {
      width: parent.width
      height: titleText.implicitHeight
      Text { id: titleText; textFormat: Text.PlainText; text: root.title; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.title; font.bold: true }
      Rectangle {
        visible: root.detail !== ""
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: detailText.implicitWidth + 10
        height: detailText.implicitHeight + 4
        color: "transparent"
        border.width: 1
        border.color: Util.alpha(root.foreground, 0.35)
        Text { id: detailText; textFormat: Text.PlainText; anchors.centerIn: parent; text: root.detail; color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }
      }
    }
    Text { textFormat: Text.PlainText; width: parent.width; text: root.meta.toUpperCase(); color: root.dim; font.family: root.fontFamily; font.pixelSize: Style.font.caption; font.bold: true; font.letterSpacing: 1.2; elide: Text.ElideRight }
  }
}
