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

// ---- Laboratório, check-in diário e dashboard semanal.

{
  const plain = v => JSON.parse(JSON.stringify(v))
  const now = at(2026, 12, 11, 20, 0)

  // Arquivo antigo migra: dose sem laboratório continua válida.
  let store = D.parse(JSON.stringify({ version: 1, doses: [{ at: at(2026,12,1,8,0) }] }))
  assert.equal(store.doses.length, 1)
  assert.deepEqual(plain(store.checkins), {})

  // Laboratório e dose viram padrão das próximas tomadas.
  store = D.withDose(store, at(2026,12,2,8,0), 4, { lab: "EMS", doseMg: 50, batch: "L123" })
  store = D.withDose(store, at(2026,12,3,8,5), 4)
  assert.equal(store.doses[2].lab, "EMS")
  assert.equal(store.doses[2].doseMg, 50)
  assert.equal(store.doses[2].batch, "L123")

  // Ajustar o horário não apaga laboratório/dose.
  const shifted = D.shiftToday(store, at(2026,12,3,9,0), 4, -15)
  assert.equal(shifted.doses[2].lab, "EMS")

  // Trocar o laboratório de um dia existente.
  store = D.withDoseDetails(store, "2026-12-03", { lab: "Takeda" }, 4)
  assert.equal(store.doses[2].lab, "Takeda")
  assert.equal(D.withDoseDetails(store, "2026-12-04", { lab: "EMS" }, 4), store, "dia sem dose")

  // Check-in parcial mescla sem apagar o resto; lixo é descartado.
  store = D.withCheckin(store, "2026-12-03", { effects: { anxiety: 2, bogus: 3 }, benefits: { focus: 3 }, caffeine: "some" }, now)
  store = D.withCheckin(store, "2026-12-03", { effects: { headache: 1 }, sleepHours: 6.5, ateBefore: true }, now)
  assert.deepEqual(plain(store.checkins["2026-12-03"].effects), { anxiety: 2, headache: 1 })
  assert.equal(store.checkins["2026-12-03"].benefits.focus, 3)
  assert.equal(store.checkins["2026-12-03"].caffeine, "some")
  assert.equal(D.withCheckin(store, "2026-13-40", { effects: { anxiety: 1 } }, now), store, "data inválida")

  // Ida e volta na versão 2.
  const round = D.parse(D.serialize(store))
  assert.equal(round.doses[2].lab, "Takeda")
  assert.equal(round.checkins["2026-12-03"].effects.anxiety, 2)
  assert.ok(D.serialize(store).includes('"version": 2'))

  // Semana e laboratório: 7 dias EMS bastam, 1 dia Takeda não.
  let weekly = D.emptyStore()
  for (let i = 0; i < 7; i++) {
    const day = D.shiftKey("2026-12-11", -i)
    const date = D.keyDate(day)
    weekly = D.withDose(weekly, at(date.getFullYear(), date.getMonth() + 1, date.getDate(), 8, 0), 4,
      i === 0 ? { lab: "Takeda", doseMg: 50 } : { lab: "EMS", doseMg: 50 })
    weekly = D.withCheckin(weekly, day,
      { effects: { anxiety: i === 0 ? 3 : 1, appetiteLoss: 2 }, benefits: { focus: i === 0 ? 2 : 3 } }, now)
  }
  const summary = D.weeklySummary(weekly, now, 4)
  assert.equal(summary.checkinDays, 7)
  const anxiety = summary.effects.find(e => e.id === "anxiety")
  assert.equal(anxiety.days, 7)
  assert.ok(Math.abs(anxiety.mean - 9 / 7) < 0.001)
  assert.equal(anxiety.moderateOrStrong, 1)
  const ems = summary.byLab.find(l => l.lab === "EMS")
  const takeda = summary.byLab.find(l => l.lab === "Takeda")
  assert.equal(ems.days, 6)
  assert.equal(ems.sufficient, false, "6 dias ainda não bastam")
  assert.equal(takeda.sufficient, false)
  const lines = D.weeklyLines(summary).join("\n")
  assert.ok(lines.includes("dados insuficientes"))
  assert.ok(lines.includes("não é recomendação"))

  // Com 7 dias do mesmo laboratório, a comparação aparece.
  weekly = D.withDoseDetails(weekly, "2026-12-11", { lab: "EMS" }, 4)
  const summary2 = D.weeklySummary(weekly, now, 4)
  assert.equal(summary2.byLab.find(l => l.lab === "EMS").sufficient, true)

  // Exportações.
  const csv = D.exportCsv(weekly, 4)
  assert.ok(csv.startsWith("data;horario_dose;laboratorio;dose_mg;lote;"))
  assert.ok(csv.includes("2026-12-11;08:00;EMS;50;"))
  assert.ok(D.exportText(weekly, now, 4).includes("resumo de"))

  // Remover check-in.
  assert.equal(D.withoutCheckin(weekly, "2026-12-11").checkins["2026-12-11"], undefined)
  assert.equal(D.withoutCheckin(weekly, "2026-01-01"), weekly)
}

console.log("ok")
