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
    readonly property string medicationId: store.medication
    readonly property var medicationProfile: Doses.medication(medicationId)
    readonly property var todayDoses: Doses.dosesForDay(store.doses, now, dayStartHour)
    readonly property var todayDosesForMed: {
      var list = []
      for (var i = 0; i < todayDoses.length; i++) {
        if (todayDoses[i].med === medicationId) list.push(todayDoses[i])
      }
      return list
    }
    readonly property var todayDose: todayDosesForMed.length > 0 ? todayDosesForMed[todayDosesForMed.length - 1] : null
    readonly property var latestDose: todayDoses.length > 0 ? todayDoses[todayDoses.length - 1] : null
    readonly property int todayDoseCount: todayDoses.length
    readonly property int todayDoseCountForMed: todayDosesForMed.length
    readonly property bool takenToday: todayDoseCount > 0
    readonly property bool takenSelectedMed: todayDose !== null
    readonly property real durationOverride: 0
    readonly property real activeMedDurationHours: medicationProfile.durationHours
    readonly property real durationHours: takenSelectedMed ? Doses.doseDurationHours(todayDose, 0) : activeMedDurationHours
    readonly property int windowStart: medicationProfile.windowStart
    readonly property int windowEnd: medicationProfile.windowEnd
    readonly property string windowLabel: Doses.minutesLabel(windowStart) + "–" + Doses.minutesLabel(windowEnd)
    readonly property string windowPhase: Doses.windowPhase(now, windowStart, windowEnd, dayStartHour)
    readonly property int minutesToWindowEnd: Doses.minutesUntil(now, windowEnd, dayStartHour)
    readonly property bool takenInWindow: takenSelectedMed && Doses.inWindow(Doses.minutesOfDay(todayDose.at), windowStart, windowEnd, dayStartHour)
    readonly property var effect: takenSelectedMed ? Doses.doseEffect(todayDose, now, 0) : null
    readonly property var latestEffect: latestDose ? Doses.doseEffect(latestDose, now, 0) : null
    readonly property string todayKey: Doses.dayKey(now, dayStartHour)
    readonly property string todayExcuse: !takenToday && store.excused[todayKey] !== undefined ? store.excused[todayKey] : ""
    readonly property bool overdue: false
    readonly property color popColor: "#7e9cd8"
    readonly property var stats: Doses.stats(store.doses, now, dayStartHour, windowStart, windowEnd, store.excused, medicationId)
    function take(m) {}
    function shift(d) {}
    function undo() {}
    function removeDose(at) {}
    function chooseMedication(id) { store = Doses.withMedication(store, id) }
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

      // Ritalina com duas doses no dia: menu, lista de doses e próxima dose.
      host.now = new Date(2026, 9, 14, 14, 0).getTime()
      var ritalina = history.concat([
        { at: new Date(2026, 9, 14, 8, 10).getTime(), med: "ritalina" },
        { at: new Date(2026, 9, 14, 12, 30).getTime(), med: "ritalina" }
      ])
      host.store = Doses.parse(JSON.stringify({ medication: "ritalina", doses: ritalina, excused: excused }))
      shot("painel-ritalina")
    }
  }
}
