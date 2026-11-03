import QtQuick
import qs.Commons
Text {
  property color foreground
  property string fontFamily
  textFormat: Text.PlainText
  color: Qt.darker(foreground, 1.4)
  font.family: fontFamily
  font.pixelSize: Style.font.caption
  font.bold: true
}
