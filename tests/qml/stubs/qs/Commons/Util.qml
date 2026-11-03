pragma Singleton
import QtQuick
QtObject {
  function alpha(c, a) { var q = Qt.color(c); return Qt.rgba(q.r, q.g, q.b, a) }
  function clamp(v, a, b) { return Math.min(b, Math.max(a, v)) }
}
