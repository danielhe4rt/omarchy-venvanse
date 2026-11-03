.pragma library

var MINUTE = 60000
var HOUR = 60 * MINUTE
var DAY = 24 * HOUR
var MAX_DOSES = 5000
var MAX_REASON_LENGTH = 40
var EARLIEST_DOSE = Date.UTC(2000, 0, 1)
var LATEST_DOSE = Date.UTC(2100, 0, 1)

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

function emptyStore() {
  return { valid: true, doses: [], excused: {}, remindedOn: "", lastCallOn: "", endNotifiedOn: "" }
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

  var list = Array.isArray(raw.doses) ? raw.doses : []
  var doses = []
  for (var i = 0; i < list.length; i++) {
    var at = Number(list[i] && list[i].at)
    if (isFinite(at) && at > EARLIEST_DOSE && at < LATEST_DOSE) doses.push({ at: Math.round(at) })
  }
  doses.sort(function (a, b) { return a.at - b.at })
  if (doses.length > MAX_DOSES) doses = doses.slice(doses.length - MAX_DOSES)

  var rawExcused = raw.excused && typeof raw.excused === "object" && !Array.isArray(raw.excused) ? raw.excused : {}
  var excused = {}
  for (var day in rawExcused) {
    var reason = cleanReason(rawExcused[day])
    if (isCalendarDay(day) && reason !== "") excused[day] = reason
  }

  return {
    valid: true,
    doses: doses,
    excused: excused,
    remindedOn: isDayKey(raw.remindedOn) ? raw.remindedOn : "",
    lastCallOn: isDayKey(raw.lastCallOn) ? raw.lastCallOn : "",
    endNotifiedOn: isDayKey(raw.endNotifiedOn) ? raw.endNotifiedOn : ""
  }
}

function serialize(store) {
  return JSON.stringify({
    version: 1,
    doses: store.doses,
    excused: store.excused,
    remindedOn: store.remindedOn,
    lastCallOn: store.lastCallOn,
    endNotifiedOn: store.endNotifiedOn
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

// ---- Store edits. One dose per day; every edit returns a new store.

function todayDose(doses, now, dayStartHour) {
  var today = dayKey(now, dayStartHour)
  for (var i = doses.length - 1; i >= 0; i--) {
    if (dayKey(doses[i].at, dayStartHour) === today) return doses[i]
  }
  return null
}

function withStoreFields(store, fields) {
  var next = {
    valid: store.valid,
    doses: store.doses,
    excused: store.excused,
    remindedOn: store.remindedOn,
    lastCallOn: store.lastCallOn,
    endNotifiedOn: store.endNotifiedOn
  }
  for (var key in fields) next[key] = fields[key]
  return next
}

function withDose(store, at, dayStartHour) {
  var day = dayKey(at, dayStartHour)
  var doses = store.doses.filter(function (d) { return dayKey(d.at, dayStartHour) !== day })
  doses.push({ at: Math.round(at) })
  doses.sort(function (a, b) { return a.at - b.at })
  return withStoreFields(store, { doses: doses, excused: excusedWithout(store.excused, day) })
}

function excusedWithout(excused, day) {
  var next = {}
  for (var key in excused) {
    if (key !== day) next[key] = excused[key]
  }
  return next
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
  return withStoreFields(store, {
    doses: store.doses.filter(function (d) { return dayKey(d.at, dayStartHour) !== day }),
    endNotifiedOn: store.endNotifiedOn === day ? "" : store.endNotifiedOn
  })
}

function shiftToday(store, now, dayStartHour, deltaMinutes) {
  var dose = todayDose(store.doses, now, dayStartHour)
  if (!dose) return store
  var at = Math.min(now, dose.at + deltaMinutes * MINUTE)
  var staysInSameDay = dayKey(at, dayStartHour) === dayKey(now, dayStartHour)
  if (!staysInSameDay) return store
  return withDose(store, at, dayStartHour)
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
function stats(doses, now, dayStartHour, windowStart, windowEnd, excused) {
  var hourCounts = []
  for (var h = 0; h < 24; h++) hourCounts.push(0)

  var byDay = {}
  var samples = []
  var weekday = []
  var weekend = []
  var insideWindow = 0
  for (var i = 0; i < doses.length; i++) {
    var at = doses[i].at
    var minutes = minutesOfDay(at)
    hourCounts[Math.floor(minutes / 60)]++
    if (inWindow(minutes, windowStart, windowEnd, dayStartHour)) insideWindow++
    byDay[dayKey(at, dayStartHour)] = minutes
    samples.push({ at: at, minutes: minutes })
    var weekDay = keyDate(dayKey(at, dayStartHour)).getDay()
    if (weekDay === 0 || weekDay === 6) weekend.push(minutes)
    else weekday.push(minutes)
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
  for (var k = 0; k < coveredKeys.length; k++) {
    var continuesRun = k > 0 && coveredKeys[k] === shiftKey(coveredKeys[k - 1], 1)
    if (!continuesRun) run = 0
    if (byDay[coveredKeys[k]] !== undefined) run++
    if (run > bestStreak) bestStreak = run
  }

  var days = []
  for (var back = 29; back >= 0; back--) {
    var key = shiftKey(today, -back)
    var taken = byDay[key] !== undefined
    days.push({
      key: key,
      taken: taken,
      excused: excuses[key] || "",
      minutes: taken ? byDay[key] : -1,
      inWindow: taken && inWindow(byDay[key], windowStart, windowEnd, dayStartHour),
      isToday: back === 0,
      weekDay: keyDate(key).getDay()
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

  var allMinutes = samples.map(function (s) { return s.minutes })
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
    peakShare: doses.length > 0 ? peakCount / doses.length : 0,
    inWindowCount: insideWindow,
    inWindowShare: doses.length > 0 ? insideWindow / doses.length : 0,
    likelyMinutes: likelyMinutes(samples, now),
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

function clockMinutes(value, fallback) {
  var match = /^(\d{1,2}):(\d{2})$/.exec(String(value === undefined || value === null ? "" : value).trim())
  if (!match || Number(match[1]) > 23 || Number(match[2]) > 59) return fallback
  return Number(match[1]) * 60 + Number(match[2])
}

function inWindow(minutes, windowStart, windowEnd, dayStartHour) {
  var relative = dayMinutes(minutes, dayStartHour)
  return relative >= dayMinutes(windowStart, dayStartHour) && relative < dayMinutes(windowEnd, dayStartHour)
}

// "early" before the window, "open" inside it, "closing" in its last hour,
// "late" after it.
function windowPhase(now, windowStart, windowEnd, dayStartHour) {
  var current = dayMinutes(minutesOfDay(now), dayStartHour)
  var start = dayMinutes(windowStart, dayStartHour)
  var end = dayMinutes(windowEnd, dayStartHour)
  if (current < start) return "early"
  if (current >= end) return "late"
  if (end - current <= CLOSING_MINUTES) return "closing"
  return "open"
}

function minutesUntil(now, targetMinutes, dayStartHour) {
  return dayMinutes(targetMinutes, dayStartHour) - dayMinutes(minutesOfDay(now), dayStartHour)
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
