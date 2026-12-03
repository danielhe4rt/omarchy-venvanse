.pragma library

var MINUTE = 60000
var HOUR = 60 * MINUTE
var DAY = 24 * HOUR
var MAX_DOSES = 5000
var MAX_REASON_LENGTH = 40
var EARLIEST_DOSE = Date.UTC(2000, 0, 1)
var LATEST_DOSE = Date.UTC(2100, 0, 1)
var STORE_VERSION = 2
var DOSE_GUARD = 5 * MINUTE
var DEFAULT_MEDICATION = "venvanse"

// Medication profiles. The duration is a rough estimate used to draw the
// curve; it is not a measurement and it changes from person to person.
// `dosesPerDay` is the usual number of doses and doubles as the soft limit the
// panel shows. Everything can be overridden in shell.json.
var MEDICATIONS = [
  {
    id: "venvanse",
    label: "Venvanse",
    substance: "Lisdexanfetamina",
    durationHours: 10,
    windowStart: 8 * 60,
    windowEnd: 13 * 60,
    dosesPerDay: 1
  },
  {
    id: "concerta",
    label: "Concerta",
    substance: "Metilfenidato OROS",
    durationHours: 12,
    windowStart: 7 * 60,
    windowEnd: 11 * 60,
    dosesPerDay: 1
  },
  {
    id: "ritalina",
    label: "Ritalina",
    substance: "Metilfenidato",
    durationHours: 4,
    windowStart: 7 * 60,
    windowEnd: 16 * 60,
    dosesPerDay: 3
  },
  {
    id: "ritalina-la",
    label: "Ritalina LA",
    substance: "Metilfenidato LA",
    durationHours: 8,
    windowStart: 8 * 60,
    windowEnd: 12 * 60,
    dosesPerDay: 1
  }
]

// Bateman curve for lisdexamfetamine at the 10 h reference: absorption 0.6/h,
// elimination 0.1/h. The peak lands near 3.6 h. The effect ends where the
// curve crosses its own level at the configured duration.
var KA = 0.6
var KE = 0.1
var REFERENCE_HOURS = 10
var PEAK_HOURS = Math.log(KA / KE) / (KA - KE)
var PEAK_LEVEL = rawCurve(PEAK_HOURS)
var THRESHOLD = rawCurve(REFERENCE_HOURS) / PEAK_LEVEL

function rawCurve(hours) {
  if (hours <= 0) return 0
  return Math.exp(-KE * hours) - Math.exp(-KA * hours)
}

function pad(n) {
  return (n < 10 ? "0" : "") + n
}

// ---- Medications.

function isMedication(id) {
  for (var i = 0; i < MEDICATIONS.length; i++) {
    if (MEDICATIONS[i].id === id) return true
  }
  return false
}

function medication(id) {
  for (var i = 0; i < MEDICATIONS.length; i++) {
    if (MEDICATIONS[i].id === id) return MEDICATIONS[i]
  }
  return MEDICATIONS[0]
}

function doseMedication(dose) {
  return isMedication(dose && dose.med) ? dose.med : DEFAULT_MEDICATION
}

function medicationOptions() {
  var options = []
  for (var i = 0; i < MEDICATIONS.length; i++) {
    options.push({ value: MEDICATIONS[i].id, label: MEDICATIONS[i].label })
  }
  return options
}

function medicationSummary(id) {
  var m = medication(id)
  var doses = m.dosesPerDay === 1 ? "1 dose/dia" : "até " + m.dosesPerDay + " doses/dia"
  return m.substance + " · ~" + m.durationHours + " h de efeito · " + doses
}

// ---- Store.

function emptyStore() {
  return {
    valid: true,
    medication: DEFAULT_MEDICATION,
    doses: [],
    excused: {},
    remindedOn: "",
    lastCallOn: "",
    endNotifiedAt: 0
  }
}

function isDayKey(value) {
  return typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value)
}

function isCalendarDay(value) {
  return isDayKey(value) && shiftKey(value, 0) === value
}

function cleanReason(value) {
  return typeof value === "string" ? value.trim().slice(0, MAX_REASON_LENGTH) : ""
}

function parse(text) {
  var source = String(text || "").trim()
  if (source === "") return emptyStore()

  var raw
  try {
    raw = JSON.parse(source)
  } catch (e) {
    var broken = emptyStore()
    broken.valid = false
    return broken
  }
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    var wrongShape = emptyStore()
    wrongShape.valid = false
    return wrongShape
  }

  // Old files have no medication field. They default to Venvanse, which was
  // the only medication the plugin knew about. A dose without a valid `med`
  // is also legacy data and stays Venvanse, even if the active selection is
  // another medication.
  var medicationId = isMedication(raw.medication) ? raw.medication : DEFAULT_MEDICATION

  var list = Array.isArray(raw.doses) ? raw.doses : []
  var doses = []
  for (var i = 0; i < list.length; i++) {
    var at = Number(list[i] && list[i].at)
    if (!isFinite(at) || at <= EARLIEST_DOSE || at >= LATEST_DOSE) continue
    var med = isMedication(list[i] && list[i].med) ? list[i].med : DEFAULT_MEDICATION
    doses.push({ at: Math.round(at), med: med })
  }
  doses.sort(function (a, b) { return a.at - b.at })
  if (doses.length > MAX_DOSES) doses = doses.slice(doses.length - MAX_DOSES)

  var rawExcused = raw.excused && typeof raw.excused === "object" && !Array.isArray(raw.excused) ? raw.excused : {}
  var excused = {}
  for (var day in rawExcused) {
    var reason = cleanReason(rawExcused[day])
    if (isCalendarDay(day) && reason !== "") excused[day] = reason
  }

  var endNotifiedAt = Number(raw.endNotifiedAt)
  if (!isFinite(endNotifiedAt) || endNotifiedAt <= EARLIEST_DOSE || endNotifiedAt >= LATEST_DOSE) endNotifiedAt = 0

  return {
    valid: true,
    medication: medicationId,
    doses: doses,
    excused: excused,
    remindedOn: isDayKey(raw.remindedOn) ? raw.remindedOn : "",
    lastCallOn: isDayKey(raw.lastCallOn) ? raw.lastCallOn : "",
    endNotifiedAt: Math.round(endNotifiedAt)
  }
}

function serialize(store) {
  return JSON.stringify({
    version: STORE_VERSION,
    medication: isMedication(store.medication) ? store.medication : DEFAULT_MEDICATION,
    doses: store.doses,
    excused: store.excused,
    remindedOn: store.remindedOn,
    lastCallOn: store.lastCallOn,
    endNotifiedAt: store.endNotifiedAt
  }, null, 2) + "\n"
}

// ---- Days. A day starts at `dayStartHour`, so 01:30 still counts as yesterday.

function dayKey(ms, dayStartHour) {
  var d = new Date(ms - dayStartHour * HOUR)
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate())
}

function keyDate(key) {
  var parts = key.split("-")
  return new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]), 12)
}

function shiftKey(key, deltaDays) {
  var d = keyDate(key)
  d.setDate(d.getDate() + deltaDays)
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate())
}

function daysBetween(fromKey, toKey) {
  return Math.round((keyDate(toKey).getTime() - keyDate(fromKey).getTime()) / DAY)
}

function minutesOfDay(ms) {
  var d = new Date(ms)
  return d.getHours() * 60 + d.getMinutes()
}

// Minutes since the day started, so 03:00 sorts after 23:00.
function dayMinutes(minutes, dayStartHour) {
  return ((minutes - dayStartHour * 60) % 1440 + 1440) % 1440
}

// ---- Store edits. A day can hold one dose per medication, and short-acting
// medications can hold several doses in the same day.

function dosesForDay(doses, now, dayStartHour) {
  var today = dayKey(now, dayStartHour)
  var list = []
  for (var i = 0; i < doses.length; i++) {
    if (dayKey(doses[i].at, dayStartHour) === today) list.push(doses[i])
  }
  return list
}

function latestDoseForDay(doses, now, dayStartHour) {
  var list = dosesForDay(doses, now, dayStartHour)
  return list.length > 0 ? list[list.length - 1] : null
}

// Most recent dose of the day. The panel shows this one as "today's dose".
function todayDose(doses, now, dayStartHour) {
  return latestDoseForDay(doses, now, dayStartHour)
}

function todayDoseCount(doses, now, dayStartHour) {
  return dosesForDay(doses, now, dayStartHour).length
}

function withStoreFields(store, fields) {
  var next = {
    valid: store.valid,
    medication: store.medication,
    doses: store.doses,
    excused: store.excused,
    remindedOn: store.remindedOn,
    lastCallOn: store.lastCallOn,
    endNotifiedAt: store.endNotifiedAt
  }
  for (var key in fields) next[key] = fields[key]
  return next
}

function withMedication(store, id) {
  if (!isMedication(id) || id === store.medication) return store
  return withStoreFields(store, { medication: id })
}

function dosesWithoutAt(doses, at) {
  var list = []
  for (var i = 0; i < doses.length; i++) {
    if (doses[i].at !== at) list.push(doses[i])
  }
  return list
}

// Applies the difference between `base` and `next` to `latest`, the store
// currently on disk. Two monitors can save independently without one
// overwriting the other's dose or medication selection.
//
// A single removed timestamp plus a single added timestamp is treated as an
// adjustment of one dose, not as an unrelated removal and addition. That keeps
// concurrent adjustments of the same dose down to one record: if another
// monitor already moved or removed it, this edit is rejected instead of adding
// a second copy. `rejected` lets the caller avoid reporting success for a dose
// that lost the race.
function mergeStoreResult(base, next, latest) {
  var merged = withStoreFields(latest, {})
  if (base.medication !== next.medication) merged.medication = next.medication

  var baseDoses = {}
  var nextDoses = {}
  var i
  for (i = 0; i < base.doses.length; i++) baseDoses[base.doses[i].at] = base.doses[i]
  for (i = 0; i < next.doses.length; i++) nextDoses[next.doses[i].at] = next.doses[i]

  var removedKeys = []
  var addedKeys = []
  var key
  for (key in baseDoses) {
    if (nextDoses[key] === undefined) removedKeys.push(key)
  }
  for (key in nextDoses) {
    if (baseDoses[key] === undefined) addedKeys.push(key)
  }

  var doses = latest.doses.slice()
  var rejected = false

  if (removedKeys.length === 1 && addedKeys.length === 1) {
    // One dose was adjusted. Move it only while the original is still on disk.
    var oldAt = Number(removedKeys[0])
    var movedDose = nextDoses[addedKeys[0]]
    var stillThere = false
    for (i = 0; i < doses.length; i++) {
      if (doses[i].at === oldAt) {
        stillThere = true
        break
      }
    }
    if (!stillThere) {
      rejected = true
    } else {
      var rest = dosesWithoutAt(doses, oldAt)
      if (hasDoseNear(rest, movedDose.at)) {
        rejected = true
      } else {
        doses = rest.concat([{ at: movedDose.at, med: movedDose.med }])
      }
    }
  } else {
    // Doses this edit removed.
    for (i = 0; i < removedKeys.length; i++) doses = dosesWithoutAt(doses, Number(removedKeys[i]))

    // Doses this edit added. Reject an addition that lands within DOSE_GUARD
    // of a dose another monitor just added.
    for (i = 0; i < addedKeys.length; i++) {
      var dose = nextDoses[addedKeys[i]]
      var exists = false
      for (var j = 0; j < doses.length; j++) {
        if (doses[j].at === dose.at) {
          exists = true
          break
        }
      }
      if (exists) continue
      if (hasDoseNear(doses, dose.at)) {
        rejected = true
      } else {
        doses.push({ at: dose.at, med: dose.med })
      }
    }

    // Doses whose medication changed in place.
    for (i = 0; i < next.doses.length; i++) {
      var changed = next.doses[i]
      var before = baseDoses[changed.at]
      if (before === undefined || before.med === changed.med) continue
      for (var k = 0; k < doses.length; k++) {
        if (doses[k].at === changed.at) {
          doses[k] = { at: changed.at, med: changed.med }
          break
        }
      }
    }
  }

  var excused = {}
  for (var kept in latest.excused) excused[kept] = latest.excused[kept]
  for (var removedDay in base.excused) {
    if (next.excused[removedDay] === undefined) delete excused[removedDay]
  }
  for (var addedDay in next.excused) {
    if (base.excused[addedDay] !== next.excused[addedDay]) excused[addedDay] = next.excused[addedDay]
  }

  if (base.remindedOn !== next.remindedOn) merged.remindedOn = next.remindedOn
  if (base.lastCallOn !== next.lastCallOn) merged.lastCallOn = next.lastCallOn
  if (base.endNotifiedAt !== next.endNotifiedAt) merged.endNotifiedAt = next.endNotifiedAt

  if (rejected) return { store: withStoreFields(latest, {}), rejected: true }

  merged.doses = sortedDoses(doses)
  merged.excused = excused
  return { store: merged, rejected: false }
}

function mergeStore(base, next, latest) {
  return mergeStoreResult(base, next, latest).store
}

function sortedDoses(doses) {
  return doses.slice().sort(function (a, b) { return a.at - b.at })
}

// Replaces every dose of the day with a single one. Kept for the single-dose
// flow and for edits that correct the whole day.
function withDose(store, at, dayStartHour, med) {
  var day = dayKey(at, dayStartHour)
  var medId = isMedication(med) ? med : (isMedication(store.medication) ? store.medication : DEFAULT_MEDICATION)
  var doses = store.doses.filter(function (d) { return dayKey(d.at, dayStartHour) !== day })
  doses.push({ at: Math.round(at), med: medId })
  return withStoreFields(store, {
    doses: sortedDoses(doses),
    excused: excusedWithout(store.excused, day),
    endNotifiedAt: 0
  })
}

// Adds one more dose without touching the others. Two clicks within a few
// minutes count as the same dose and are ignored, which keeps a double click
// from recording two doses.
function hasDoseNear(doses, at, ignoreAt) {
  for (var i = 0; i < doses.length; i++) {
    if (ignoreAt !== undefined && doses[i].at === ignoreAt) continue
    if (Math.abs(doses[i].at - at) < DOSE_GUARD) return true
  }
  return false
}

function addDose(store, at, dayStartHour, med) {
  var when = Math.round(Number(at))
  if (!isFinite(when) || when <= EARLIEST_DOSE || when >= LATEST_DOSE) return store
  if (hasDoseNear(store.doses, when)) return store
  var medId = isMedication(med) ? med : (isMedication(store.medication) ? store.medication : DEFAULT_MEDICATION)
  var day = dayKey(when, dayStartHour)
  var doses = store.doses.concat([{ at: when, med: medId }])
  return withStoreFields(store, {
    doses: sortedDoses(doses),
    excused: excusedWithout(store.excused, day)
  })
}

function excusedWithout(excused, day) {
  var next = {}
  for (var key in excused) {
    if (key !== day) next[key] = excused[key]
  }
  return next
}

function removeDoseAt(store, at) {
  var when = Math.round(Number(at))
  var doses = store.doses.filter(function (d) { return d.at !== when })
  if (doses.length === store.doses.length) return store
  return withStoreFields(store, {
    doses: doses,
    endNotifiedAt: store.endNotifiedAt === when ? 0 : store.endNotifiedAt
  })
}

// Removes the last dose of today, which is what "Desfazer" means.
function withoutLastDose(store, now, dayStartHour) {
  var dose = latestDoseForDay(store.doses, now, dayStartHour)
  if (!dose) return store
  return removeDoseAt(store, dose.at)
}

// A day with a dose cannot be excused, and neither can a future day.
function withExcuse(store, day, reason, now, dayStartHour) {
  var clean = cleanReason(reason)
  var isPastOrToday = isCalendarDay(day) && day <= dayKey(now, dayStartHour)
  var hasDose = store.doses.some(function (d) { return dayKey(d.at, dayStartHour) === day })
  if (clean === "" || !isPastOrToday || hasDose) return store
  var excused = excusedWithout(store.excused, day)
  excused[day] = clean
  return withStoreFields(store, { excused: excused })
}

function withoutExcuse(store, day) {
  if (store.excused[day] === undefined) return store
  return withStoreFields(store, { excused: excusedWithout(store.excused, day) })
}

function withoutDay(store, now, dayStartHour) {
  var day = dayKey(now, dayStartHour)
  var removed = store.doses.filter(function (d) { return dayKey(d.at, dayStartHour) === day })
  var endNotifiedAt = store.endNotifiedAt
  for (var i = 0; i < removed.length; i++) {
    if (removed[i].at === endNotifiedAt) endNotifiedAt = 0
  }
  return withStoreFields(store, {
    doses: store.doses.filter(function (d) { return dayKey(d.at, dayStartHour) !== day }),
    endNotifiedAt: endNotifiedAt
  })
}

// Moves one dose. Clamped to now and to the day start. A destination that
// would collide with another dose is rejected, so timestamps stay unique and
// removing one dose never removes two.
function shiftDose(store, doseAt, now, dayStartHour, deltaMinutes) {
  var dose = null
  for (var i = 0; i < store.doses.length; i++) {
    if (store.doses[i].at === doseAt) {
      dose = store.doses[i]
      break
    }
  }
  if (!dose) return store

  var at = Math.min(now, dose.at + deltaMinutes * MINUTE)
  if (at === dose.at) return store
  if (dayKey(at, dayStartHour) !== dayKey(now, dayStartHour)) return store
  if (hasDoseNear(store.doses, at, dose.at)) return store

  var doses = store.doses.map(function (d) {
    return d.at === dose.at ? { at: Math.round(at), med: d.med } : d
  })
  return withStoreFields(store, {
    doses: sortedDoses(doses),
    endNotifiedAt: store.endNotifiedAt === dose.at ? Math.round(at) : store.endNotifiedAt
  })
}

// Moves only the last dose of today.
function shiftToday(store, now, dayStartHour, deltaMinutes) {
  var dose = latestDoseForDay(store.doses, now, dayStartHour)
  if (!dose) return store
  return shiftDose(store, dose.at, now, dayStartHour, deltaMinutes)
}

// "07:30" for the current day. Returns -1 for bad input or a future time.
function clockToday(clock, now, dayStartHour) {
  var match = /^(\d{1,2}):(\d{2})$/.exec(String(clock || "").trim())
  if (!match) return -1
  var hours = Number(match[1])
  var minutes = Number(match[2])
  if (hours > 23 || minutes > 59) return -1

  var start = keyDate(dayKey(now, dayStartHour))
  start.setHours(dayStartHour, 0, 0, 0)
  var offset = dayMinutes(hours * 60 + minutes, dayStartHour)
  var at = start.getTime() + offset * MINUTE
  return at > now ? -1 : at
}

// ---- Effect.

// Effect level 0..1 (1 = peak) at `hours` after the dose.
function level(hours, durationHours) {
  return rawCurve(hours * REFERENCE_HOURS / durationHours) / PEAK_LEVEL
}

function peakHours(durationHours) {
  return PEAK_HOURS * durationHours / REFERENCE_HOURS
}

function phaseAt(hours, durationHours) {
  if (hours < 0) return "none"
  if (hours >= durationHours) return "over"
  var current = level(hours, durationHours)
  if (current >= 0.9) return "peak"
  if (hours < peakHours(durationHours)) return "rising"
  if (hours < durationHours * 0.8) return "steady"
  return "fading"
}

function effect(doseAt, now, durationHours) {
  var durationMs = durationHours * HOUR
  var elapsed = Math.max(0, now - doseAt)
  var hours = elapsed / HOUR
  return {
    elapsed: elapsed,
    remaining: Math.max(0, durationMs - elapsed),
    fraction: Math.min(1, elapsed / durationMs),
    level: level(hours, durationHours),
    phase: phaseAt(hours, durationHours),
    endsAt: doseAt + durationMs
  }
}

// `overrideHours` lets a shell.json setting tune the curve for every dose.
function doseDurationHours(dose, overrideHours) {
  var hours = Number(overrideHours)
  if (isFinite(hours) && hours > 0) return hours
  return medication(dose && dose.med).durationHours
}

function doseEffect(dose, now, overrideHours) {
  return effect(dose.at, now, doseDurationHours(dose, overrideHours))
}

var PHASES = {
  none: { label: "", hint: "" },
  rising: { label: "Subindo", hint: "Ainda subindo. O raciocínio clareia em breve; começa pelo que é leve." },
  peak: { label: "Pico", hint: "Cabeça no máximo. Ataca agora o problema mais difícil do dia." },
  steady: { label: "Estável", hint: "Ainda forte. Bom momento para trabalho longo e contínuo." },
  fading: { label: "Descendo", hint: "Reta final. Fecha o que está aberto e anota o que sobrou." },
  over: { label: "Acabou", hint: "O efeito terminou por hoje." }
}

function phaseLabel(phase) {
  return (PHASES[phase] || PHASES.none).label
}

function phaseHint(phase) {
  return (PHASES[phase] || PHASES.none).hint
}

// ---- Statistics.

function circularMean(minutesList) {
  if (minutesList.length === 0) return null
  var x = 0
  var y = 0
  for (var i = 0; i < minutesList.length; i++) {
    var angle = minutesList[i] / 1440 * 2 * Math.PI
    x += Math.cos(angle)
    y += Math.sin(angle)
  }
  x /= minutesList.length
  y /= minutesList.length
  var mean = Math.atan2(y, x) / (2 * Math.PI) * 1440
  var resultant = Math.min(1, Math.sqrt(x * x + y * y))
  var spread = resultant >= 1 ? 0 : Math.sqrt(-2 * Math.log(resultant)) / (2 * Math.PI) * 1440
  return { minutes: (Math.round(mean) % 1440 + 1440) % 1440, spread: Math.round(spread) }
}

function circularDistance(a, b) {
  var d = Math.abs(a - b) % 1440
  return Math.min(d, 1440 - d)
}

function signedCircularDelta(from, to) {
  var d = ((to - from) % 1440 + 1440) % 1440
  return d > 720 ? d - 1440 : d
}

// The most likely time to take the dose: a kernel density over 15-min slots.
// Recent doses weigh more (30-day half-life), so a new routine wins quickly.
function likelyMinutes(samples, now) {
  if (samples.length === 0) return -1
  var sigma = 35
  var weights = samples.map(function (s) { return Math.pow(0.5, Math.max(0, (now - s.at) / DAY) / 30) })

  function density(center) {
    var total = 0
    for (var i = 0; i < samples.length; i++) {
      var distance = circularDistance(center, samples[i].minutes)
      total += Math.exp(-(distance * distance) / (2 * sigma * sigma)) * weights[i]
    }
    return total
  }

  function bestIn(from, to, step) {
    var best = from
    var bestDensity = -1
    for (var m = from; m <= to; m += step) {
      var value = density(m)
      if (value > bestDensity) {
        bestDensity = value
        best = m
      }
    }
    return best
  }

  var coarse = bestIn(0, 1425, 15)
  var fine = bestIn(coarse - 15, coarse + 15, 5)
  return (fine % 1440 + 1440) % 1440
}

// An excused day keeps the streak alive without adding to it, and it leaves the
// adherence count. A dose on the same day wins over the excuse.
//
// `medicationId` narrows the timing statistics to one medication, so switching
// from Venvanse to Ritalina does not mix their usual hours. Streak and
// adherence stay global: they are about taking your medication at all.
function stats(doses, now, dayStartHour, windowStart, windowEnd, excused, medicationId) {
  var filter = isMedication(medicationId) ? medicationId : ""
  var hourCounts = []
  for (var h = 0; h < 24; h++) hourCounts.push(0)

  var byDay = {}
  var timingDoses = []
  var insideWindow = 0
  var firstDoseForMed = {}

  for (var i = 0; i < doses.length; i++) {
    var at = doses[i].at
    var minutes = minutesOfDay(at)
    var key = dayKey(at, dayStartHour)
    var relative = dayMinutes(minutes, dayStartHour)

    if (byDay[key] === undefined) {
      byDay[key] = {
        firstMinutes: minutes,
        firstRelative: relative,
        lastMinutes: minutes,
        lastRelative: relative,
        times: [],
        count: 0
      }
    }
    var day = byDay[key]
    day.count++
    day.times.push(minutes)
    if (relative < day.firstRelative) {
      day.firstMinutes = minutes
      day.firstRelative = relative
    }
    if (relative > day.lastRelative) {
      day.lastMinutes = minutes
      day.lastRelative = relative
    }

    if (filter !== "" && doseMedication(doses[i]) !== filter) continue
    timingDoses.push({ at: at, minutes: minutes })
    if (inWindow(minutes, windowStart, windowEnd, dayStartHour)) insideWindow++
    if (firstDoseForMed[key] === undefined || at < firstDoseForMed[key].at) firstDoseForMed[key] = doses[i]
  }

  // First dose of each day, the one that sets the routine. With a medication
  // filter it is the first dose of that medication, not of the day.
  var firstSamples = []
  var weekday = []
  var weekend = []
  var dayKeys = Object.keys(byDay).sort()
  for (var k = 0; k < dayKeys.length; k++) {
    byDay[dayKeys[k]].times.sort(function (a, b) { return a - b })
  }

  var firstKeys = Object.keys(firstDoseForMed).sort()
  for (var f = 0; f < firstKeys.length; f++) {
    var firstDose = firstDoseForMed[firstKeys[f]]
    var firstMinutes = minutesOfDay(firstDose.at)
    firstSamples.push({ at: firstDose.at, minutes: firstMinutes })
    hourCounts[Math.floor(firstMinutes / 60)]++
    var weekDay = keyDate(firstKeys[f]).getDay()
    if (weekDay === 0 || weekDay === 6) weekend.push(firstMinutes)
    else weekday.push(firstMinutes)
  }

  var today = dayKey(now, dayStartHour)

  var excuses = {}
  for (var excusedKey in excused || {}) {
    if (byDay[excusedKey] === undefined) excuses[excusedKey] = excused[excusedKey]
  }

  function isCovered(key) {
    return byDay[key] !== undefined || excuses[key] !== undefined
  }

  var streak = 0
  var cursor = isCovered(today) ? today : shiftKey(today, -1)
  while (isCovered(cursor)) {
    if (byDay[cursor] !== undefined) streak++
    cursor = shiftKey(cursor, -1)
  }

  var keys = Object.keys(byDay).sort()
  var coveredKeys = keys.concat(Object.keys(excuses)).sort()
  var bestStreak = 0
  var run = 0
  for (var c = 0; c < coveredKeys.length; c++) {
    var continuesRun = c > 0 && coveredKeys[c] === shiftKey(coveredKeys[c - 1], 1)
    if (!continuesRun) run = 0
    if (byDay[coveredKeys[c]] !== undefined) run++
    if (run > bestStreak) bestStreak = run
  }

  var days = []
  for (var back = 29; back >= 0; back--) {
    var dayKeyValue = shiftKey(today, -back)
    var taken = byDay[dayKeyValue] !== undefined
    days.push({
      key: dayKeyValue,
      taken: taken,
      excused: excuses[dayKeyValue] || "",
      minutes: taken ? byDay[dayKeyValue].firstMinutes : -1,
      lastMinutes: taken ? byDay[dayKeyValue].lastMinutes : -1,
      doseCount: taken ? byDay[dayKeyValue].count : 0,
      times: taken ? byDay[dayKeyValue].times : [],
      inWindow: taken && inWindow(byDay[dayKeyValue].firstMinutes, windowStart, windowEnd, dayStartHour),
      isToday: back === 0,
      weekDay: keyDate(dayKeyValue).getDay()
    })
  }

  var firstKey = keys.length > 0 ? keys[0] : today
  var windowDays = Math.max(1, Math.min(30, daysBetween(firstKey, today) + 1))
  var takenInWindow = 0
  var excusedInWindow = 0
  for (var w = days.length - windowDays; w < days.length; w++) {
    if (days[w].taken) takenInWindow++
    else if (days[w].excused !== "") excusedInWindow++
  }
  var expectedDays = windowDays - excusedInWindow
  var excusedRecent = days.filter(function (day) { return day.excused !== "" }).length

  var peakHour = -1
  var peakCount = 0
  for (var hour = 0; hour < 24; hour++) {
    if (hourCounts[hour] > peakCount) {
      peakCount = hourCounts[hour]
      peakHour = hour
    }
  }

  var allMinutes = firstSamples.map(function (s) { return s.minutes })
  var mean = circularMean(allMinutes)
  var weekdayMean = circularMean(weekday)
  var weekendMean = circularMean(weekend)

  var earliest = -1
  var latest = -1
  for (var s = 0; s < allMinutes.length; s++) {
    var relative = dayMinutes(allMinutes[s], dayStartHour)
    if (earliest < 0 || relative < dayMinutes(earliest, dayStartHour)) earliest = allMinutes[s]
    if (latest < 0 || relative > dayMinutes(latest, dayStartHour)) latest = allMinutes[s]
  }

  return {
    total: doses.length,
    medication: filter,
    medDoses: timingDoses.length,
    firstDoses: firstSamples.length,
    streak: streak,
    bestStreak: bestStreak,
    days: days,
    windowDays: windowDays,
    takenInWindow: takenInWindow,
    expectedDays: expectedDays,
    excusedRecent: excusedRecent,
    adherence: expectedDays > 0 ? takenInWindow / expectedDays : 0,
    hourCounts: hourCounts,
    peakHour: peakHour,
    peakShare: firstSamples.length > 0 ? peakCount / firstSamples.length : 0,
    inWindowCount: insideWindow,
    inWindowShare: timingDoses.length > 0 ? insideWindow / timingDoses.length : 0,
    likelyMinutes: likelyMinutes(firstSamples, now),
    meanMinutes: mean ? mean.minutes : -1,
    spreadMinutes: mean ? mean.spread : -1,
    weekdayMinutes: weekdayMean ? weekdayMean.minutes : -1,
    weekendMinutes: weekendMean ? weekendMean.minutes : -1,
    weekendDelta: weekdayMean && weekendMean ? signedCircularDelta(weekdayMean.minutes, weekendMean.minutes) : 0,
    earliestMinutes: earliest,
    latestMinutes: latest
  }
}

// ---- Dose window. The dose belongs between `windowStart` and `windowEnd`
// (08:00–13:00 by default): later, the 10 h effect runs into the night.

var CLOSING_MINUTES = 60
var MAX_WINDOW_MINUTES = 16 * 60

function clockMinutes(value, fallback) {
  var match = /^(\d{1,2}):(\d{2})$/.exec(String(value === undefined || value === null ? "" : value).trim())
  if (!match || Number(match[1]) > 23 || Number(match[2]) > 59) return fallback
  return Number(match[1]) * 60 + Number(match[2])
}

// Resolves the optional shell.json overrides against a medication profile. A
// window may cross midnight (or the configured day start), so end before start
// is valid as long as the window is not empty and not absurdly long. A pair
// longer than 16 h is almost certainly a start override left behind by a
// shorter profile, and the whole profile pair is restored.
function windowPair(startValue, endValue, profile) {
  var start = clockMinutes(startValue, profile.windowStart)
  var end = clockMinutes(endValue, profile.windowEnd)
  var length = (end - start + 1440) % 1440
  if (length === 0 || length > MAX_WINDOW_MINUTES) {
    return { start: profile.windowStart, end: profile.windowEnd }
  }
  return { start: start, end: end }
}

// `dayStartHour` can split a clock window (07:00–16:00 with the day starting
// at 08:00), so the relative bounds wrap. Treat start > end as the part of the
// logical day that runs from the start through midnight and on to the end.
function inWindow(minutes, windowStart, windowEnd, dayStartHour) {
  var relative = dayMinutes(minutes, dayStartHour)
  var start = dayMinutes(windowStart, dayStartHour)
  var end = dayMinutes(windowEnd, dayStartHour)
  if (start === end) return false
  if (start < end) return relative >= start && relative < end
  return relative >= start || relative < end
}

// "early" before the window, "open" inside it, "closing" in its last hour,
// "late" after it.
function windowPhase(now, windowStart, windowEnd, dayStartHour) {
  var current = dayMinutes(minutesOfDay(now), dayStartHour)
  var start = dayMinutes(windowStart, dayStartHour)
  var end = dayMinutes(windowEnd, dayStartHour)
  if (start === end) return "late"

  var crossing = start > end
  var inside = crossing ? (current >= start || current < end) : (current >= start && current < end)
  if (inside) {
    var untilEnd = (end - current + 1440) % 1440
    if (untilEnd <= CLOSING_MINUTES) return "closing"
    return "open"
  }

  if (!crossing) return current < start ? "early" : "late"

  // In the gap between end and start, the side closer in time says whether the
  // window just ended or is about to open.
  var sinceEnd = (current - end + 1440) % 1440
  var untilStart = (start - current + 1440) % 1440
  return sinceEnd <= untilStart ? "late" : "early"
}

function minutesUntil(now, targetMinutes, dayStartHour) {
  var diff = dayMinutes(targetMinutes, dayStartHour) - dayMinutes(minutesOfDay(now), dayStartHour)
  return (diff + 1440) % 1440
}

// ---- Labels.

function clockLabel(ms) {
  var d = new Date(ms)
  return pad(d.getHours()) + ":" + pad(d.getMinutes())
}

function minutesLabel(minutes) {
  if (minutes < 0) return "--:--"
  var m = (Math.round(minutes) % 1440 + 1440) % 1440
  return pad(Math.floor(m / 60)) + ":" + pad(m % 60)
}

function durationLabel(ms) {
  var total = Math.max(0, Math.round(ms / MINUTE))
  var hours = Math.floor(total / 60)
  var minutes = total % 60
  if (hours === 0) return minutes + "min"
  if (minutes === 0) return hours + "h"
  return hours + "h" + pad(minutes)
}

function deltaLabel(minutes) {
  var size = Math.abs(Math.round(minutes))
  var text = size >= 60 ? durationLabel(size * MINUTE) : size + "min"
  return text
}

function doseOrdinal(count) {
  return count + "ª"
}

var EXCUSE_REASONS = [
  { id: "sick", label: "Doente" },
  { id: "pause", label: "Pausa" },
  { id: "out", label: "Sem remédio" }
]

// Reasons sent over IPC may be free text; those show as written.
function reasonLabel(reason) {
  for (var i = 0; i < EXCUSE_REASONS.length; i++) {
    if (EXCUSE_REASONS[i].id === reason) return EXCUSE_REASONS[i].label
  }
  return reason
}

var WEEKDAY_NAMES = ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"]

function dayLabel(key) {
  var d = keyDate(key)
  return WEEKDAY_NAMES[d.getDay()] + " " + pad(d.getDate()) + "/" + pad(d.getMonth() + 1)
}

var WEEKDAY_INITIALS = ["D", "S", "T", "Q", "Q", "S", "S"]

function weekdayInitial(weekDay) {
  return WEEKDAY_INITIALS[weekDay] || ""
}
