.pragma library

// The clipboard receipt printer's numbers and helpers (DockClipboardCard.qml). The feed is
// modelled on a thermal printer: steps of STEP px, each eased in over MOVE_MS, with a pause
// of PAUSE_MS plus up to JITTER_MS between steps (uneven on purpose: a motor, not a tween).

var STEP = 24
var MOVE_MS = 70
var PAUSE_MS = 22
var JITTER_MS = 24
var FIRST_PAUSE = 180

// The wait before the next step, from a random number 0..1.
function stepMs(r) {
    var j = Math.max(0, Math.min(1, isFinite(r) ? r : 0))
    return MOVE_MS + PAUSE_MS + Math.round(j * JITTER_MS)
}

function two(n) { return (n < 10 ? "0" : "") + n }

// "- - - - ..." n dashes long.
function rule(n) {
    var s = ""
    for (var i = 0; i < n; i++) s += "- "
    return s
}

// What the receipt shows, as one string: the same history gives the same key (no reprint).
function keyOf(entries, missing) {
    return (missing ? "!" : "") + (entries || []).map(function (e) { return e.id }).join(",")
}

// Bar widths (1..3 px) for a barcode, steady for a given key.
function bars(key, count) {
    var h = 2166136261
    var s = String(key || "sekaipop")
    var out = []
    for (var i = 0; i < count; i++) {
        h ^= s.charCodeAt(i % s.length) + i
        h = (h * 16777619) >>> 0
        out.push(1 + (h % 3))
    }
    return out
}
