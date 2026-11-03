import QtQuick
Item {
  id: root
  property var anchorItem
  property var owner
  property var bar
  property bool open
  property bool centerOnBar
  property var focusTarget
  property real contentWidth
  property real contentHeight
  property Component content
  readonly property var loadedContent: contentLoader.item
  readonly property real loadedContentHeight: contentLoader.item ? contentLoader.item.implicitHeight : 0
  x: 20
  y: 20
  width: 380
  height: 1260
  function fittedContentWidth(w) { return w }
  function fittedContentHeight(h) { return h }
  Loader { id: contentLoader; anchors.fill: parent; sourceComponent: root.content }
}
