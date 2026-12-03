import QtQuick

Item {
  property bool blocked: false
  signal closeRequested()
  signal tabRequested(int direction)
  signal returnRequested()
  signal textKey(string t)
}
