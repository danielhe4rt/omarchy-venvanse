import QtQuick
import QtTest
import "../Doses.js" as Doses

// Fictional data only. Nothing here reads the real doses.json.
Rectangle {
  id: top
  // grabImage() ignores QT_SCALE_FACTOR, so at 2x the item must be twice as big
  // to capture the whole 420x1300 logical area.
  width: 840
  height: 2600
  color: "#1f1f28"

  function demoDoses(today) {
    var list = []
    var skipped = { 5: true, 6: true, 17: true }
    for (var back = 1; back <= 44; back++) {
      if (skipped[back]) continue
      var day = new Date(today.getFullYear(), today.getMonth(), today.getDate() - back, 8, 30)
      var weekend = day.getDay() === 0 || day.getDay() === 6
      var jitter = (back * 37) % 55
      var late = back === 11 || back === 23
      day.setMinutes(day.getMinutes() + (late ? 340 : (weekend ? 95 : 0) + jitter))
      list.push({ at: day.getTime() })
    }
    return list
  }

  QtObject {
    id: host
    property double now: new Date(2026, 9, 14, 11, 30).getTime()
    property var store: Doses.emptyStore()
    readonly property int dayStartHour: 4
    readonly property real durationHours: 10
    readonly property int windowStart: 480
    readonly property int windowEnd: 780
    readonly property string windowLabel: "08:00–13:00"
    readonly property string windowPhase: Doses.windowPhase(now, windowStart, windowEnd, dayStartHour)
    readonly property int minutesToWindowEnd: Doses.minutesUntil(now, windowEnd, dayStartHour)
    readonly property var todayDose: Doses.todayDose(store.doses, now, dayStartHour)
    readonly property bool takenInWindow: true
    readonly property var effect: todayDose ? Doses.effect(todayDose.at, now, durationHours) : null
    readonly property string todayKey: Doses.dayKey(now, dayStartHour)
    readonly property string todayExcuse: !todayDose && store.excused[todayKey] !== undefined ? store.excused[todayKey] : ""
    readonly property bool overdue: false
    readonly property color popColor: "#7e9cd8"
    readonly property var stats: Doses.stats(store.doses, now, dayStartHour, windowStart, windowEnd, store.excused)
    function take(m) {}
    function shift(d) {}
    function undo() {}
    function excuse(day, reason) {}
    function removeExcuse(day) {}
  }

  Loader {
    id: loader
    source: Qt.resolvedUrl("../Panel.qml")
    onLoaded: item.hostWidget = host
  }

  TestCase {
    name: "render"
    when: loader.status === Loader.Ready

    function shot(name) {
      wait(120)
      var path = Qt.resolvedUrl("../shots/" + name + ".png").toString().replace("file://", "")
      grabImage(top).save(path)
    }

    function test_shots() {
      var today = new Date(2026, 9, 14)
      var history = top.demoDoses(today)
      var excused = { "2026-10-08": "sick", "2026-10-09": "sick", "2026-09-27": "pause" }
      var todayDose = { at: new Date(2026, 9, 14, 9, 12).getTime() }

      host.store = Doses.parse(JSON.stringify({ doses: history.concat([todayDose]), excused: excused }))
      shot("painel-tomado")

      host.now = new Date(2026, 9, 14, 10, 20).getTime()
      host.store = Doses.parse(JSON.stringify({ doses: history, excused: excused }))
      shot("painel-pendente")

      host.store = Doses.parse(JSON.stringify({ doses: history.concat([todayDose]), excused: { "2026-10-08": "sick", "2026-09-27": "pause" } }))
      host.now = new Date(2026, 9, 14, 11, 30).getTime()
      loader.item.selectedKey = "2026-10-09"
      shot("painel-justificar")
      loader.item.selectedKey = ""

      host.store = Doses.parse(JSON.stringify({ doses: history, excused: { "2026-10-08": "sick", "2026-10-09": "sick", "2026-09-27": "pause", "2026-10-14": "sick" } }))
      shot("painel-doente")
    }
  }
}
