.pragma library

// Reads the named colors from the current theme's colors.toml. Some themes
// (Kanagawa, for one) use the same color for accent and foreground, which
// leaves a two-tone capsule with one tone. The plugin then takes a vivid
// color from the theme's own palette instead.

var FALLBACK_POP = "#7aa2f7"
var FALLBACK_CONFETTI = ["#ff5c8a", "#ffd166", "#06d6a0", "#4cc9f0", "#b388ff", "#ff9f1c"]
var POP_CANDIDATES = ["blue", "bright_blue", "magenta", "cyan", "green", "orange"]
var CONFETTI_KEYS = ["bright_red", "bright_yellow", "bright_green", "bright_cyan", "bright_blue", "magenta", "orange", "red", "yellow", "green", "blue"]

function parse(text) {
  var colors = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length && i < 400; i++) {
    var match = /^\s*([a-z_]{1,32})\s*=\s*"(#[0-9a-fA-F]{6})"/.exec(lines[i])
    if (match) colors[match[1]] = match[2].toLowerCase()
  }
  return colors
}

function channels(hex) {
  var value = String(hex || "").replace("#", "")
  if (value.length === 8) value = value.substring(2)
  if (!/^[0-9a-fA-F]{6}$/.test(value)) return null
  return [parseInt(value.substring(0, 2), 16) / 255, parseInt(value.substring(2, 4), 16) / 255, parseInt(value.substring(4, 6), 16) / 255]
}

function distance(a, b) {
  var ca = channels(a)
  var cb = channels(b)
  if (!ca || !cb) return 1
  return Math.sqrt(Math.pow(ca[0] - cb[0], 2) + Math.pow(ca[1] - cb[1], 2) + Math.pow(ca[2] - cb[2], 2))
}

function pop(colors, accent, foreground) {
  if (distance(accent, foreground) > 0.25) return accent
  for (var i = 0; i < POP_CANDIDATES.length; i++) {
    var candidate = colors[POP_CANDIDATES[i]]
    if (candidate && distance(candidate, foreground) > 0.25) return candidate
  }
  return FALLBACK_POP
}

function confetti(colors, popColor, foreground) {
  var list = [popColor, foreground]
  for (var i = 0; i < CONFETTI_KEYS.length && list.length < 9; i++) {
    var candidate = colors[CONFETTI_KEYS[i]]
    if (candidate && list.indexOf(candidate) === -1) list.push(candidate)
  }
  return list.length >= 5 ? list : list.concat(FALLBACK_CONFETTI)
}
