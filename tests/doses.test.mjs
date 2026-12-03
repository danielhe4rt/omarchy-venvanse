import fs from "node:fs"
import vm from "node:vm"
import assert from "node:assert/strict"
import { fileURLToPath } from "node:url"

const src = fs.readFileSync(fileURLToPath(new URL("../Doses.js", import.meta.url)), "utf8").replace(".pragma library", "")
const ctx = {}
vm.createContext(ctx)
vm.runInContext(src, ctx)
const D = ctx
const H = 3600000, M = 60000
const at = (y, mo, d, h, mi) => new Date(y, mo - 1, d, h, mi).getTime()

// curve shape

// dayKey with dayStartHour 4
assert.equal(D.dayKey(at(2026, 10, 29, 1, 30), 4), "2026-10-28")
assert.equal(D.dayKey(at(2026, 10, 29, 4, 0), 4), "2026-10-29")
assert.equal(D.shiftKey("2026-03-01", -1), "2026-02-28")
assert.equal(D.daysBetween("2026-10-01", "2026-10-29"), 28)

// parse
assert.equal(D.parse("").valid, true)
assert.equal(D.parse("{oops").valid, false)
assert.equal(D.parse("[]").valid, false)
const p = D.parse(JSON.stringify({ doses: [{ at: at(2026,10,2,8,0) }, { at: "x" }, { at: 5 }, { at: at(2026,10,1,8,0) }], remindedOn: "<b>" }))
assert.equal(p.doses.length, 2)
assert.ok(p.doses[0].at < p.doses[1].at)
assert.equal(p.remindedOn, "")

// one dose per day + undo + shift
const now = at(2026, 10, 29, 9, 0)
let s = D.emptyStore()
s = D.withDose(s, at(2026,10,29,7,40), 4)
s = D.withDose(s, at(2026,10,29,8,10), 4)
assert.equal(s.doses.length, 1)
assert.equal(D.clockLabel(D.todayDose(s.doses, now, 4).at), "08:10")
let shifted = D.shiftToday(s, now, 4, 60)
assert.equal(D.clockLabel(D.todayDose(shifted.doses, now, 4).at), "09:00", "clamped to now")
shifted = D.shiftToday(s, now, 4, -15)
assert.equal(D.clockLabel(D.todayDose(shifted.doses, now, 4).at), "07:55")
const crossing = D.shiftToday(D.withDose(D.emptyStore(), at(2026,10,29,4,5), 4), now, 4, -15)
assert.equal(D.clockLabel(crossing.doses[0].at), "04:05", "does not cross day start")
assert.equal(D.withoutDay(s, now, 4).doses.length, 0)

// clockToday
assert.equal(D.clockLabel(D.clockToday("07:30", now, 4)), "07:30")
assert.equal(D.clockToday("10:00", now, 4), -1, "future rejected")
assert.equal(D.clockToday("25:00", now, 4), -1)
const lateNight = at(2026, 10, 30, 1, 0)
assert.equal(D.dayKey(D.clockToday("23:30", lateNight, 4), 4), "2026-10-29")

// stats on 40 days of synthetic doses
let store = D.emptyStore()
for (let i = 0; i < 40; i++) {
  if (i % 9 === 4) continue
  const day = new Date(2026, 9, 29 - i)
  const weekend = day.getDay() === 0 || day.getDay() === 6
  const h = weekend ? 9 : 7, mi = weekend ? 30 : 40 + (i % 3) * 5
  store = D.withDose(store, new Date(2026, 9, 29 - i, h, mi).getTime(), 4)
}
const st = D.stats(store.doses, now, 4, 480, 780)
assert.equal(st.days.length, 30)
assert.equal(st.days[29].isToday, true)
assert.equal(st.peakHour, 7)
assert.ok(st.weekendDelta > 100)

// streak survives a not-yet-taken today
const yesterdayOnly = D.withDose(D.withDose(D.emptyStore(), at(2026,10,27,8,0), 4), at(2026,10,28,8,0), 4)
assert.equal(D.stats(yesterdayOnly.doses, now, 4, 480, 780).streak, 2)
// empty stats
const e = D.stats([], now, 4, 480, 780)
assert.equal(e.streak, 0); assert.equal(e.likelyMinutes, -1); assert.equal(e.adherence, 0)

// window 08:00-13:00
assert.equal(D.clockMinutes("08:00", -1), 480)
assert.equal(D.clockMinutes("8:05", -1), 485)
assert.equal(D.clockMinutes("24:00", 780), 780)
assert.equal(D.clockMinutes(undefined, 780), 780)
const wp = (h, mi) => D.windowPhase(at(2026,10,29,h,mi), 480, 780, 4)
assert.equal(wp(7, 59), "early")
assert.equal(wp(8, 0), "open")
assert.equal(wp(11, 59), "open")
assert.equal(wp(12, 0), "closing")
assert.equal(wp(12, 59), "closing")
assert.equal(wp(13, 0), "late")
assert.equal(D.windowPhase(at(2026,10,30,1,0), 480, 780, 4), "late", "after midnight still late")
assert.equal(D.windowPhase(at(2026,10,30,4,30), 480, 780, 4), "early", "new day")
assert.equal(D.minutesUntil(at(2026,10,29,12,18), 780, 4), 42)
assert.equal(D.inWindow(12 * 60 + 59, 480, 780, 4), true)
assert.equal(D.inWindow(13 * 60, 480, 780, 4), false)
const expectedInside = store.doses.filter(d => { const m = new Date(d.at).getHours() * 60 + new Date(d.at).getMinutes(); return m >= 480 && m < 780 }).length
assert.equal(st.inWindowCount, expectedInside)
assert.ok(expectedInside > 0 && expectedInside < st.total)
assert.equal(st.days.filter(d => d.inWindow).length, st.days.filter(d => d.taken && d.minutes >= 480 && d.minutes < 780).length)
// effect
const ef = D.effect(at(2026,10,29,7,40), at(2026,10,29,13,52), 10)
assert.equal(D.durationLabel(3 * H + 5 * M), "3h05")
assert.equal(D.durationLabel(45 * M), "45min")
assert.equal(D.durationLabel(2 * H), "2h")
const one = D.stats([{ at: at(2026,10,29,13,7) }], now, 4, 480, 780)
assert.equal(D.minutesLabel(one.likelyMinutes), "13:05")

// ---- Dias justificados.

{
  const plain = v => JSON.parse(JSON.stringify(v))
  const W = [8 * 60, 13 * 60]
  const now = at(2026, 11, 3, 19, 0)
  const doses = [at(2026,10,29,12,22), at(2026,10,30,12,41), at(2026,10,31,12,19), at(2026,11,3,9,59)].map(a => ({ at: a }))
  const statsOf = excused => D.stats(doses, now, 4, W[0], W[1], excused)

  // Sem justificativa: comportamento antigo.
  let st = statsOf(undefined)
  assert.equal(st.streak, 1)
  assert.equal(st.bestStreak, 3)
  assert.equal(st.expectedDays, 6)
  assert.equal(st.takenInWindow, 4)
  assert.equal(st.excusedRecent, 0)

  // Dias doente: a sequência atravessa, não soma, e saem da adesão.
  const sick = { "2026-11-01": "sick", "2026-11-02": "sick" }
  st = statsOf(sick)
  assert.equal(st.streak, 4)
  assert.equal(st.bestStreak, 4)
  assert.equal(st.expectedDays, 4)
  assert.equal(st.adherence, 1)
  assert.equal(st.excusedRecent, 2)
  assert.equal(st.total, 4, "justificativa não vira dose")
  const nov1 = st.days.find(d => d.key === "2026-11-01")
  assert.equal(nov1.taken, false)
  assert.equal(nov1.excused, "sick")

  // Só um dia justificado: o outro ainda quebra a sequência.
  st = statsOf({ "2026-11-02": "sick" })
  assert.equal(st.streak, 1)
  assert.equal(st.expectedDays, 5)

  // Dose vence justificativa no mesmo dia.
  st = statsOf({ "2026-10-30": "sick" })
  assert.equal(st.days.find(d => d.key === "2026-10-30").excused, "")
  assert.equal(st.expectedDays, 6)
  assert.equal(st.excusedRecent, 0)

  // Hoje justificado sem dose: a sequência segue de ontem.
  const dNoToday = doses.slice(0, 3)
  st = D.stats(dNoToday, at(2026,11,1,10,0), 4, W[0], W[1], { "2026-11-01": "sick" })
  assert.equal(st.streak, 3)
  assert.equal(st.expectedDays, 3)

  // Só justificativas, sem dose nenhuma: nada de divisão por zero.
  st = D.stats([], at(2026,11,1,10,0), 4, W[0], W[1], { "2026-11-01": "sick" })
  assert.equal(st.expectedDays, 0)
  assert.equal(st.adherence, 0)
  assert.equal(st.streak, 0)

  // withExcuse: guardas devolvem a mesma loja.
  let store = D.parse(JSON.stringify({ doses: plain(doses) }))
  assert.equal(D.withExcuse(store, "2026-10-30", "sick", now, 4), store, "dia com dose")
  assert.equal(D.withExcuse(store, "2026-11-04", "sick", now, 4), store, "futuro")
  assert.equal(D.withExcuse(store, "2026-13-45", "sick", now, 4), store, "data que não existe")
  assert.equal(D.withExcuse(store, "ontem", "sick", now, 4), store, "formato")
  assert.equal(D.withExcuse(store, "2026-11-01", "   ", now, 4), store, "motivo vazio")
  assert.equal(D.withExcuse(store, "2026-11-01", 7, now, 4), store, "motivo não texto")

  let next = D.withExcuse(store, "2026-11-01", "sick", now, 4)
  assert.equal(next.excused["2026-11-01"], "sick")
  assert.equal(store.excused["2026-11-01"], undefined, "não muta a loja anterior")
  assert.equal(next.doses.length, 4)

  // Ida e volta no arquivo, com campos antigos preservados.
  const withFields = D.withStoreFields(next, { remindedOn: "2026-11-03" })
  const round = D.parse(D.serialize(withFields))
  assert.equal(round.excused["2026-11-01"], "sick")
  assert.equal(round.remindedOn, "2026-11-03")
  assert.equal(round.doses.length, 4)

  // Arquivo antigo, sem o campo novo.
  assert.deepEqual(plain(D.parse(JSON.stringify({ doses: [] })).excused), {})

  // Lixo no arquivo é descartado.
  const dirty = D.parse(JSON.stringify({ doses: [], excused: { "2026-11-01": "sick", "2026-13-45": "sick", "__proto__x": "a", "2026-11-02": 5, "2026-11-03": "  " } }))
  assert.deepEqual(plain(dirty.excused), { "2026-11-01": "sick" })
  assert.deepEqual(plain(D.parse(JSON.stringify({ doses: [], excused: ["x"] })).excused), {})

  // Remover.
  assert.equal(D.withoutExcuse(next, "2026-11-02"), next, "nada a remover")
  assert.equal(D.withoutExcuse(next, "2026-11-01").excused["2026-11-01"], undefined)

  // Tomar o remédio em dia justificado limpa a justificativa.
  const today = D.withExcuse(D.emptyStore(), "2026-11-03", "sick", now, 4)
  const taken = D.withDose(today, now, 4)
  assert.equal(taken.excused["2026-11-03"], undefined)
  assert.equal(taken.doses.length, 1)

  // Rótulos.
  assert.equal(D.reasonLabel("sick"), "Doente")
  assert.equal(D.reasonLabel("gripe forte"), "gripe forte")
  assert.equal(D.dayLabel("2026-11-01"), "dom 01/11")

  // Motivo longo é cortado.
  assert.equal(D.withExcuse(D.emptyStore(), "2026-11-01", "x".repeat(99), now, 4).excused["2026-11-01"].length, 40)
}

// ---- Medicações.

{
  const plain = v => JSON.parse(JSON.stringify(v))
  const now = at(2026, 11, 3, 15, 0)

  // Catálogo.
  assert.equal(D.MEDICATIONS.length, 4)
  assert.equal(D.medication("concerta").label, "Concerta")
  assert.equal(D.medication("ritalina-la").durationHours, 8)
  assert.equal(D.medication("nope").id, "venvanse")
  assert.equal(D.isMedication("ritalina"), true)
  assert.equal(D.isMedication("nope"), false)
  assert.deepEqual(plain(D.medicationOptions().map(o => o.value)), ["venvanse", "concerta", "ritalina", "ritalina-la"])
  assert.ok(D.medicationSummary("ritalina").includes("até 3 doses/dia"))

  // Arquivo antigo: sem medicação, tudo vira Venvanse.
  let oldStore = D.parse(JSON.stringify({ doses: [{ at: at(2026, 11, 2, 8, 0) }] }))
  assert.equal(oldStore.medication, "venvanse")
  assert.equal(oldStore.doses[0].med, "venvanse")

  // Medicação ativa e medicação por dose são preservadas. Dose sem tag é
  // legado e continua Venvanse, mesmo com outra medicação ativa.
  let store = D.parse(JSON.stringify({ medication: "concerta", doses: [
    { at: at(2026, 11, 2, 8, 0) },
    { at: at(2026, 11, 3, 8, 0), med: "ritalina" }
  ] }))
  assert.equal(store.medication, "concerta")
  assert.equal(store.doses[0].med, "venvanse")
  assert.equal(store.doses[1].med, "ritalina")
  assert.equal(D.parse(JSON.stringify({ medication: "x", doses: [] })).medication, "venvanse")
  assert.equal(D.parse(JSON.stringify({ doses: [{ at: at(2026, 11, 3, 8, 0), med: "x" }] })).doses[0].med, "venvanse")

  // Trocar de medicação não mexe nas doses.
  const switched = D.withMedication(store, "ritalina")
  assert.equal(switched.medication, "ritalina")
  assert.equal(switched.doses.length, 2)
  assert.equal(D.withMedication(switched, "ritalina"), switched)
  assert.equal(D.withMedication(switched, "nope"), switched)

  // Várias doses no mesmo dia + proteção contra clique duplo.
  let multi = D.emptyStore()
  multi = D.addDose(multi, at(2026, 11, 3, 8, 0), 4, "ritalina")
  multi = D.addDose(multi, at(2026, 11, 3, 12, 0), 4, "ritalina")
  assert.equal(multi.doses.length, 2)
  assert.equal(D.todayDoseCount(multi.doses, now, 4), 2)
  assert.equal(D.todayDose(multi.doses, now, 4).at, at(2026, 11, 3, 12, 0))
  assert.equal(D.addDose(multi, at(2026, 11, 3, 12, 3), 4, "ritalina"), multi, "clique duplo")
  assert.equal(D.addDose(multi, at(2026, 11, 3, 10, 0), 4, "ritalina").doses.length, 3)
  assert.equal(multi.doses[0].med, "ritalina")

  // Remoção por dose e desfazer a última.
  assert.equal(D.removeDoseAt(multi, at(2026, 11, 3, 8, 0)).doses.length, 1)
  assert.equal(D.removeDoseAt(multi, 1).doses.length, 2)
  assert.equal(D.withoutLastDose(multi, now, 4).doses.length, 1)
  assert.equal(D.withoutLastDose(multi, now, 4).doses[0].at, at(2026, 11, 3, 8, 0))

  // Ajuste de horário mexe só na última dose.
  const shifted = D.shiftToday(multi, at(2026, 11, 3, 15, 0), 4, -15)
  assert.equal(shifted.doses.length, 2)
  assert.equal(D.clockLabel(shifted.doses[0].at), "08:00")
  assert.equal(D.clockLabel(shifted.doses[1].at), "11:45")

  // Duração por medicação e override opcional.
  assert.equal(D.doseDurationHours({ at: 0, med: "concerta" }, 0), 12)
  assert.equal(D.doseDurationHours({ at: 0, med: "ritalina" }, 0), 4)
  assert.equal(D.doseDurationHours({ at: at(2026, 11, 3, 8, 0), med: "ritalina" }, 6), 6)
  const concertaEffect = D.doseEffect({ at: at(2026, 11, 3, 8, 0), med: "concerta" }, at(2026, 11, 3, 14, 0), 0)
  assert.ok(concertaEffect.phase === "peak" || concertaEffect.phase === "steady")
  assert.equal(D.clockLabel(concertaEffect.endsAt), "20:00")
  const ritalinaEffect = D.doseEffect({ at: at(2026, 11, 3, 8, 0), med: "ritalina" }, at(2026, 11, 3, 14, 0), 0)
  assert.equal(ritalinaEffect.phase, "over")
  assert.equal(ritalinaEffect.remaining, 0)

  // Estatísticas de horário filtram pela medicação; a sequência é global.
  const mixed = D.parse(JSON.stringify({ medication: "ritalina", doses: [
    { at: at(2026, 10, 31, 7, 0), med: "venvanse" },
    { at: at(2026, 10, 31, 12, 0), med: "ritalina" },
    { at: at(2026, 11, 1, 8, 0), med: "venvanse" },
    { at: at(2026, 11, 2, 8, 0), med: "ritalina" },
    { at: at(2026, 11, 2, 12, 30), med: "ritalina" },
    { at: at(2026, 11, 3, 8, 5), med: "ritalina" }
  ] }))
  const all = D.stats(mixed.doses, now, 4, 480, 780, {}, "")
  assert.equal(all.total, 6)
  const rit = D.stats(mixed.doses, now, 4, 480, 780, {}, "ritalina")
  assert.equal(rit.medDoses, 4)
  assert.equal(rit.firstDoses, 3, "primeira dose de Ritalina em cada dia")
  assert.equal(rit.inWindowCount, 4)
  assert.equal(rit.peakHour, 8)
  assert.ok(rit.likelyMinutes >= 7 * 60 && rit.likelyMinutes <= 9 * 60)
  assert.equal(rit.streak, 4)
  const busyDay = rit.days.find(d => d.key === "2026-11-02")
  assert.equal(busyDay.doseCount, 2)
  assert.equal(busyDay.times.length, 2)
  const ven = D.stats(mixed.doses, now, 4, 480, 780, {}, "venvanse")
  assert.equal(ven.medDoses, 2)
  assert.equal(ven.firstDoses, 2)
  assert.equal(ven.days.find(d => d.key === "2026-11-02").doseCount, 2, "sequência global")

  // Ida e volta no arquivo com medicação e notificação por dose.
  const notified = D.withStoreFields(multi, { endNotifiedAt: multi.doses[1].at })
  const round = D.parse(D.serialize(notified))
  assert.equal(round.medication, "venvanse")
  assert.equal(round.doses.length, 2)
  assert.equal(round.doses[0].med, "ritalina")
  assert.equal(round.endNotifiedAt, multi.doses[1].at)
  assert.equal(D.parse(JSON.stringify({ doses: [], endNotifiedAt: "x" })).endNotifiedAt, 0)
  assert.equal(D.parse(D.serialize(D.withMedication(multi, "concerta"))).medication, "concerta")
}

// ---- Ajustes, janela e merge entre monitores.

{
  const plain = v => JSON.parse(JSON.stringify(v))
  const now = at(2026, 11, 3, 15, 0)

  // Colisão: 08:00 e 08:15; -15 do segundo bateria em 08:00.
  let colliding = D.emptyStore()
  colliding = D.addDose(colliding, at(2026, 11, 3, 8, 0), 4, "ritalina")
  colliding = D.addDose(colliding, at(2026, 11, 3, 8, 15), 4, "ritalina")
  assert.equal(D.shiftToday(colliding, now, 4, -15), colliding, "não cria dois registros no mesmo horário")
  const moved = D.shiftDose(colliding, at(2026, 11, 3, 8, 15), now, 4, 15)
  assert.equal(D.clockLabel(moved.doses[1].at), "08:30")
  assert.equal(moved.doses.length, 2)
  assert.equal(D.shiftDose(colliding, 0, now, 4, 15), colliding, "dose inexistente")

  // Janela: um override de início sozinho não deixa o fim inválido, e
  // janelas que atravessam a meia-noite continuam válidas.
  const ven = D.medication("venvanse")
  const conc = D.medication("concerta")
  const rit = D.medication("ritalina")
  assert.deepEqual(plain(D.windowPair(null, null, ven)), { start: 480, end: 780 })
  assert.deepEqual(plain(D.windowPair("12:00", null, ven)), { start: 720, end: 780 })
  assert.deepEqual(plain(D.windowPair("12:00", null, conc)), { start: 420, end: 660 })
  assert.deepEqual(plain(D.windowPair("07:30", "11:30", conc)), { start: 450, end: 690 })
  assert.deepEqual(plain(D.windowPair("13:00", "08:00", ven)), { start: 480, end: 780 })
  assert.deepEqual(plain(D.windowPair("22:00", "02:00", ven)), { start: 1320, end: 120 })
  assert.deepEqual(plain(D.windowPair(null, null, rit)), { start: 420, end: 960 })

  // Ritalina 07:00–16:00 com o dia começando às 08:00: a janela cruza o
  // início do dia lógico, mas inWindow e windowPhase ainda funcionam.
  assert.equal(D.inWindow(10 * 60, rit.windowStart, rit.windowEnd, 8), true)
  assert.equal(D.inWindow(7 * 60 + 30, rit.windowStart, rit.windowEnd, 8), true)
  assert.equal(D.inWindow(17 * 60, rit.windowStart, rit.windowEnd, 8), false)
  assert.equal(D.windowPhase(at(2026, 11, 3, 10, 0), rit.windowStart, rit.windowEnd, 8), "open")
  assert.equal(D.windowPhase(at(2026, 11, 3, 15, 30), rit.windowStart, rit.windowEnd, 8), "closing")
  assert.equal(D.windowPhase(at(2026, 11, 3, 16, 30), rit.windowStart, rit.windowEnd, 8), "late")
  assert.equal(D.windowPhase(at(2026, 11, 3, 6, 0), rit.windowStart, rit.windowEnd, 8), "early")
  assert.equal(D.minutesUntil(at(2026, 11, 3, 15, 30), 16 * 60, 8), 30)

  // Merge: duas cópias do arquivo com edições independentes.
  const base = D.parse(JSON.stringify({ doses: [{ at: at(2026, 11, 3, 8, 0), med: "venvanse" }] }))
  const next = D.withMedication(D.addDose(base, at(2026, 11, 3, 8, 30), 4, "venvanse"), "concerta")
  const latest = D.parse(JSON.stringify({ medication: "venvanse", doses: [
    { at: at(2026, 11, 3, 8, 0), med: "venvanse" },
    { at: at(2026, 11, 3, 9, 0), med: "ritalina" }
  ] }))
  const merged = D.mergeStore(base, next, latest)
  assert.equal(merged.medication, "concerta")
  assert.deepEqual(plain(merged.doses.map(d => D.clockLabel(d.at))), ["08:00", "08:30", "09:00"])
  assert.equal(merged.doses.find(d => D.clockLabel(d.at) === "09:00").med, "ritalina")

  // Remoção preserva a dose que o outro monitor adicionou.
  const base2 = D.parse(JSON.stringify({ doses: [
    { at: at(2026, 11, 3, 8, 0), med: "venvanse" },
    { at: at(2026, 11, 3, 9, 0), med: "ritalina" }
  ] }))
  const next2 = D.removeDoseAt(base2, at(2026, 11, 3, 8, 0))
  const latest2 = D.parse(JSON.stringify({ doses: [
    { at: at(2026, 11, 3, 8, 0), med: "venvanse" },
    { at: at(2026, 11, 3, 9, 0), med: "ritalina" },
    { at: at(2026, 11, 3, 10, 0), med: "concerta" }
  ] }))
  const merged2 = D.mergeStore(base2, next2, latest2)
  assert.deepEqual(plain(merged2.doses.map(d => D.clockLabel(d.at))), ["09:00", "10:00"])

  // Ajuste: remove o horário antigo e adiciona o novo.
  const base3 = D.addDose(D.emptyStore(), at(2026, 11, 3, 12, 0), 4, "venvanse")
  const next3 = D.shiftToday(base3, now, 4, -15)
  const latest3 = D.parse(JSON.stringify({ doses: [{ at: at(2026, 11, 3, 12, 0), med: "venvanse" }] }))
  const merged3 = D.mergeStore(base3, next3, latest3)
  assert.equal(D.clockLabel(merged3.doses[0].at), "11:45")
  assert.equal(merged3.doses.length, 1)

  // Justificativa e flags também são mescladas.
  const base4 = D.emptyStore()
  const next4 = D.withStoreFields(D.withExcuse(base4, "2026-11-02", "sick", now, 4), { remindedOn: "2026-11-03" })
  const latest4 = D.parse(JSON.stringify({ doses: [{ at: at(2026, 11, 3, 8, 0), med: "venvanse" }], excused: { "2026-11-01": "pause" } }))
  const merged4 = D.mergeStore(base4, next4, latest4)
  assert.equal(merged4.excused["2026-11-01"], "pause")
  assert.equal(merged4.excused["2026-11-02"], "sick")
  assert.equal(merged4.remindedOn, "2026-11-03")
  assert.equal(merged4.doses.length, 1)

  // Dois monitores ajustam a mesma dose: o segundo não cria uma cópia.
  const shiftBase = D.addDose(D.emptyStore(), at(2026, 11, 3, 12, 0), 4, "venvanse")
  const shiftA = D.shiftDose(shiftBase, at(2026, 11, 3, 12, 0), now, 4, -15)
  const shiftLatestB = D.parse(JSON.stringify({ doses: [{ at: at(2026, 11, 3, 12, 15), med: "venvanse" }] }))
  const shiftConflict = D.mergeStoreResult(shiftBase, shiftA, shiftLatestB)
  assert.equal(shiftConflict.rejected, true)
  assert.equal(shiftConflict.store.doses.length, 1)
  assert.equal(D.clockLabel(shiftConflict.store.doses[0].at), "12:15")
  const shiftAccepted = D.mergeStoreResult(shiftBase, shiftA, shiftBase)
  assert.equal(shiftAccepted.rejected, false)
  assert.equal(D.clockLabel(shiftAccepted.store.doses[0].at), "11:45")

  // Duas doses novas a menos de cinco minutos: a segunda é recusada.
  const emptyBase = D.emptyStore()
  const addA = D.addDose(emptyBase, at(2026, 11, 3, 8, 0), 4, "ritalina")
  const latestAddB = D.parse(JSON.stringify({ doses: [{ at: at(2026, 11, 3, 8, 2), med: "ritalina" }] }))
  const addConflict = D.mergeStoreResult(emptyBase, addA, latestAddB)
  assert.equal(addConflict.rejected, true)
  assert.equal(addConflict.store.doses.length, 1)
  assert.equal(D.clockLabel(addConflict.store.doses[0].at), "08:02")
  const addFar = D.addDose(emptyBase, at(2026, 11, 3, 8, 10), 4, "ritalina")
  const addAccepted = D.mergeStoreResult(emptyBase, addFar, latestAddB)
  assert.equal(addAccepted.rejected, false)
  assert.equal(addAccepted.store.doses.length, 2)
}

console.log("ok")
