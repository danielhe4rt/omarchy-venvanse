import QtQuick
import QtTest
import "../../Doses.js" as Doses

Rectangle {
  id: top
  width: 420
  height: 1100
  color: "#1f1f28"

  QtObject {
    id: host
    readonly property double now: new Date(2026, 10, 3, 10, 30).getTime()
    property var store: Doses.parse(JSON.stringify({ doses: [
      { at: new Date(2026, 9, 29, 12, 22).getTime() },
      { at: new Date(2026, 9, 30, 12, 41).getTime() },
      { at: new Date(2026, 9, 31, 12, 19).getTime() }
    ] }))
    readonly property int dayStartHour: 4
    readonly property real durationHours: 10
    readonly property int windowStart: 480
    readonly property int windowEnd: 780
    readonly property string windowLabel: "08:00–13:00"
    readonly property string windowPhase: Doses.windowPhase(now, windowStart, windowEnd, dayStartHour)
    readonly property int minutesToWindowEnd: 150
    readonly property var todayDose: Doses.todayDose(store.doses, now, dayStartHour)
    readonly property bool takenInWindow: true
    readonly property var effect: todayDose ? Doses.effect(todayDose.at, now, durationHours) : null
    readonly property string todayKey: Doses.dayKey(now, dayStartHour)
    readonly property string todayExcuse: !todayDose && store.excused[todayKey] !== undefined ? store.excused[todayKey] : ""
    readonly property bool overdue: false
    readonly property color popColor: "#7e9cd8"
    readonly property var stats: Doses.stats(store.doses, now, dayStartHour, windowStart, windowEnd, store.excused)
    readonly property var todayCheckin: store.checkins[todayKey] !== undefined ? store.checkins[todayKey] : null
    readonly property var weekly: Doses.weeklySummary(store, now, dayStartHour)
    property int takes: 0
    function take(m) { takes++; store = Doses.withDose(store, now, dayStartHour) }
    function shift(d) {}
    function undo() {}
    function excuse(day, reason) { store = Doses.withExcuse(store, day, reason, now, dayStartHour) }
    function removeExcuse(day) { store = Doses.withoutExcuse(store, day) }
    function setDoseDetails(day, details) { store = Doses.withDoseDetails(store, day, details, dayStartHour) }
    function checkin(day, patch) { store = Doses.withCheckin(store, day, patch, now) }
    function checkinScore(day, group, id, score) {
      var patch = {}; patch[group] = {}; patch[group][id] = score
      checkin(day, patch)
    }
  }

  Loader {
    id: loader
    source: Qt.resolvedUrl("../../Panel.qml")
    onLoaded: item.hostWidget = host
  }

  TestCase {
    name: "venvanse"
    when: loader.status === Loader.Ready
    function walk(item, visit) {
      visit(item)
      var kids = item.children
      for (var i = 0; i < kids.length; i++) walk(kids[i], visit)
    }
    function isShown(item) {
      for (var cur = item; cur; cur = cur.parent) if (cur.visible === false) return false
      return true
    }
    function visibleButton(label) {
      var found = null
      walk(loader.item, function (it) { if (it.text === label && it.clicked !== undefined && isShown(it) && !found) found = it })
      verify(found !== null, "botão visível: " + label)
      return found
    }
    function hasText(label) {
      var found = false
      walk(loader.item, function (it) { if (it.text === label && isShown(it)) found = true })
      return found
    }
    function strip() {
      var found = null
      walk(loader.item, function (it) { if (it.dayClicked !== undefined) found = it })
      verify(found !== null)
      return found
    }
    function clickDay(key) {
      var s = strip()
      var index = s.days.findIndex(function (d) { return d.key === key })
      verify(index >= 0)
      var cx = index * (s.cellWidth + s.gap) + s.cellWidth / 2
      mouseClick(s, cx, s.height / 2)
    }

    function test_flow() {
      var p = loader.item
      tryCompare(p, "metaLine", "hora de tomar · janela até 13:00")
      compare(p.canTake, true)
      verify(hasText("Hoje não vou tomar:"))
      verify(hasText("SEMANA E LABORATÓRIO"))
      verify(hasText("Clique em um dia para ver ou justificar."))
      compare(p.stats.streak, 0)


      clickDay("2026-11-02")
      compare(p.selectedDayLine, "seg 02/11 · sem dose")
      verify(hasText("Justificar este dia:"))


      // O seletor do dia vem depois do de hoje; pegamos o último botão Doente visível.
      var doentes = []
      walk(p, function (it) { if (it.text === "Doente" && it.clicked !== undefined && isShown(it)) doentes.push(it) })
      compare(doentes.length, 2)
      doentes[doentes.length - 1].clicked()
      compare(host.store.excused["2026-11-02"], "sick")
      compare(host.store.excused["2026-11-03"], undefined)
      compare(p.selectedDayLine, "seg 02/11 · justificado: Doente")
      verify(hasText("Remover justificativa"))

      clickDay("2026-11-01")
      doentes = []
      walk(p, function (it) { if (it.text === "Doente" && it.clicked !== undefined && isShown(it)) doentes.push(it) })
      doentes[doentes.length - 1].clicked()
      compare(p.stats.excusedRecent, 2)
      compare(p.stats.streak, 3)
      compare(p.stats.expectedDays, 4)
      verify(hasText("3 de 4 dias") )
      clickDay("2026-11-01")
      compare(p.selectedKey, "")
      verify(hasText("2 dias justificados. Clique em um dia para ver ou justificar."))


      clickDay("2026-10-30")
      compare(p.selectedDayLine, "sex 30/10 · tomado às 12:41")
      verify(!hasText("Justificar este dia:"))
      verify(!hasText("Remover justificativa"))
      clickDay("2026-10-30")

      // Hoje justificado: some o botão de tomar e o Enter não marca dose.
      visibleButton("Doente").clicked()
      compare(p.metaLine, "dia justificado · Doente")
      compare(p.canTake, false)
      verify(!hasText("Tomei agora"))
      verify(hasText("Justificado: Doente"))
      compare(p.stats.expectedDays, 3)
      var catcher = null
      walk(p, function (it) { if (it.returnRequested !== undefined) catcher = it })
      catcher.returnRequested()
      catcher.textKey(" ")
      compare(host.takes, 0)


      // Desfazer volta ao estado de tomar.
      visibleButton("Desfazer").clicked()
      compare(p.canTake, true)
      compare(p.todayExcuse, "")
    }
  }
}
