import QtQuick
import qs.Commons
import qs.Ui
import "Doses.js" as Doses

Column {
  id: root

  property string label: ""
  property color foreground: "#e6e6e6"
  property string fontFamily: Style.font.family

  signal chosen(string reason)

  spacing: Style.space(4)

  Text {
    textFormat: Text.PlainText
    text: root.label
    color: Util.alpha(root.foreground, 0.6)
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  Row {
    spacing: Style.space(6)

    Repeater {
      model: Doses.EXCUSE_REASONS

      Button {
        required property var modelData
        text: modelData.label
        bordered: true
        foreground: root.foreground
        fontFamily: root.fontFamily
        fontSize: Style.font.bodySmall
        onClicked: root.chosen(modelData.id)
      }
    }
  }
}
