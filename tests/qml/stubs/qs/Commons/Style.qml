pragma Singleton
import QtQuick
QtObject {
  function space(n) { return n }
  function duration(n) { return n }
  property var easeOut: [0.25, 0.1, 0.25, 1, 1, 1]
  property QtObject font: QtObject {
    property string family: "JetBrainsMono Nerd Font"
    property int caption: 10
    property int bodySmall: 11
    property int body: 12
    property int title: 14
    property int heading: 16
    property int display: 24
    property int displayLarge: 28
  }
}
