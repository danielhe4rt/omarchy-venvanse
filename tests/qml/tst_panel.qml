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
    property double now: new Date(2026, 10, 3, 10, 30).getTime()
    property var store: Doses.parse(JSON.stringify({ doses: [
      { at: new Date(2026, 9, 29, 12, 22).getTime() },
      { at: new Date(2026, 9, 30, 12, 41).getTime() },
      { at: new Date(2026, 9, 31, 12, 19).getTime() }
    ] }))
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
    property int takes: 0
    function take(m) {
      takes++
      store = Doses.addDose(store, now - (Number(m) || 0) * Doses.MINUTE, dayStartHour, medicationId)
    }
    function shift(d) {}
    function undo() { if (todayDose) store = Doses.removeDoseAt(store, todayDose.at) }
    function removeDose(at) { store = Doses.removeDoseAt(store, at) }
    function chooseMedication(id) { store = Doses.withMedication(store, id) }
    function excuse(day, reason) { store = Doses.withExcuse(store, day, reason, now, dayStartHour) }
    function removeExcuse(day) { store = Doses.withoutExcuse(store, day) }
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

    function test_medication_menu() {
      var p = loader.item
      host.now = new Date(2026, 10, 3, 10, 30).getTime()
      host.store = Doses.parse(JSON.stringify({ doses: [] }))

      compare(p.medicationId, "venvanse")
      compare(p.medicationOptions.length, 4)
      compare(p.durationHours, 10)

      // Trocar no menu troca o perfil, a duração e a janela.
      p.setMedication("ritalina")
      compare(host.store.medication, "ritalina")
      compare(p.medicationProfile.label, "Ritalina")
      compare(p.medicationProfile.durationHours, 4)
      compare(p.windowLabel, "07:00–16:00")
      compare(p.durationHours, 4)
      verify(hasText("Metilfenidato · ~4 h de efeito · até 3 doses/dia"))

      // Duas doses no mesmo dia, com a medicação carimbada em cada uma.
      p.take(60)
      compare(p.todayDoseCount, 1)
      p.take(0)
      compare(p.todayDoseCount, 2)
      compare(p.todayDose.med, "ritalina")
      compare(p.metaLine, "2 doses · última às 10:30 · dentro da janela")
      compare(p.canAddDose, true)
      verify(hasText("2 de 3 doses hoje"))

      p.undo()
      compare(p.todayDoseCount, 1)
      p.undo()
      compare(p.todayDoseCount, 0)

      // Outro perfil, outra janela.
      p.setMedication("concerta")
      compare(host.store.medication, "concerta")
      compare(p.durationHours, 12)
      compare(p.windowLabel, "07:00–11:00")

      // Trocar de medicação depois de uma dose não bloqueia registrar a nova.
      p.setMedication("venvanse")
      host.store = Doses.parse(JSON.stringify({ doses: [] }))
      p.take(0)
      compare(p.takenToday, true)
      compare(p.takenSelectedMed, true)

      p.setMedication("concerta")
      compare(p.takenToday, true)
      compare(p.takenSelectedMed, false)
      compare(p.todayDoseCount, 1)
      compare(p.todayDoseCountForMed, 0)
      compare(p.canAddDose, true)
      verify(hasText("Tomei agora · 1ª dose"))
      compare(p.metaLine, "ainda sem dose de Concerta hoje · última de Venvanse às 10:30")

      p.take(60)
      compare(p.todayDoseCount, 2)
      compare(p.todayDoseCountForMed, 1)
      compare(p.todayDose.med, "concerta")
      compare(p.metaLine, "tomado às 09:30 · dentro da janela")
      compare(p.canAddDose, false)
    }
  }
}
