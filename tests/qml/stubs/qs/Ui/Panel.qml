import QtQuick
Item {
  property string moduleName; property string ipcTarget; property bool manageIpc
  property var bar: null
  property bool opened: true
  property QtObject controller: QtObject { function show() {} }
  function close() {}
  function switchPanel(d) {}
  width: 420; height: 1100
}
