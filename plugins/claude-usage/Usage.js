.pragma library

// Claude Usage's logic: pure functions, tested by tests/tst_usage.qml.

// The limits the usage endpoint reports, in the order they're drawn. A key it adds later (one with
// a `utilization`) still shows, under a name made from the key.
var NAMES = {
    five_hour: "Session · 5 h",
    seven_day: "Week · all models",
    seven_day_opus: "Week · Opus",
    seven_day_sonnet: "Week · Sonnet",
    seven_day_oauth_apps: "Week · apps"
}

function nameOf(key) {
    if (NAMES[key])
        return NAMES[key]
    var s = String(key).replace(/_/g, " ")
    return s.charAt(0).toUpperCase() + s.slice(1)
}

// "pro" -> "Pro", "max" -> "Max", "" -> ""
function planText(plan) {
    var s = String(plan || "").trim()
    return s ? s.charAt(0).toUpperCase() + s.slice(1) : ""
}

// The service script prints "error <why>" or "ok <plan>", then the body, then curl's HTTP code
// on the last line. Gives { ok, plan, limits: [{ key, label, used, resetsAt }], extra } or
// { ok: false, word }.
function parseReply(text) {
    var lines = String(text || "").replace(/\s+$/, "").split("\n")
    var head = (lines[0] || "").trim().split(/\s+/)
    if (head[0] === "error")
        return { ok: false, word: errorWord(head[1]) }
    if (head[0] !== "ok" || lines.length < 3)
        return { ok: false, word: "No answer from Anthropic" }
    var code = parseInt(lines[lines.length - 1], 10)
    if (code === 401 || code === 403)
        return { ok: false, word: "Signed out: run claude once to sign in again" }
    if (code === 429)
        return { ok: false, word: "Asked too often, trying again later" }
    if (code !== 200)
        return { ok: false, word: "Anthropic answered " + (code || "nothing") }
    var j
    try { j = JSON.parse(lines.slice(1, -1).join("\n")) } catch (e) { return { ok: false, word: "An answer it can't read" } }
    if (!j || typeof j !== "object")
        return { ok: false, word: "An answer it can't read" }

    var limits = []
    var order = Object.keys(NAMES).concat(Object.keys(j).filter(function (k) { return !NAMES[k] }))
    for (var i = 0; i < order.length; i++) {
        var v = j[order[i]]
        if (!v || typeof v !== "object" || typeof v.utilization !== "number" || order[i] === "extra_usage")
            continue
        limits.push({ key: order[i], label: nameOf(order[i]), used: clamp(v.utilization),
                      resetsAt: v.resets_at ? Date.parse(v.resets_at) || 0 : 0 })
    }
    var x = j.extra_usage
    // ponytail: credits are taken to be cents (5000 = $50.00); fix here if the endpoint says otherwise
    var extra = x && x.is_enabled ? { used: (x.used_credits || 0) / 100, limit: x.monthly_limit ? x.monthly_limit / 100 : 0,
                                      pct: typeof x.utilization === "number" ? clamp(x.utilization) : null } : null
    return { ok: true, plan: planText(head.slice(1).join(" ")), limits: limits, extra: extra }
}

function errorWord(why) {
    if (why === "nocreds") return "Not signed in: run claude and log in with your account"
    if (why === "offline") return "No connection"
    if (why === "nojq") return "Needs jq and curl"
    return "Couldn't check"
}

function clamp(p) {
    return Math.max(0, Math.min(100, Math.round(p)))
}

// Used percent -> { word, warn }. Amber from 80 % (a look, not harm); words say it without colour.
function verdict(used) {
    if (used >= 100) return { word: "Limit hit", warn: true }
    return { word: used + "% used", warn: used >= 80 }
}

// Time until a reset: "2 h 14 min", "38 min", "3 d 4 h", "now"; "" without a time.
function untilText(then, now) {
    if (!then)
        return ""
    var m = Math.round((then - now) / 60000)
    if (m <= 0) return "now"
    if (m < 60) return m + " min"
    var h = Math.floor(m / 60)
    if (h < 24) return h + " h " + (m % 60) + " min"
    return Math.floor(h / 24) + " d " + (h % 24) + " h"
}

// The reset as a clock time, with the weekday when it's not today: "17:30", "Sat 09:00".
function atText(then, now) {
    if (!then)
        return ""
    var d = new Date(then), n = new Date(now)
    var hm = ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2)
    if (d.toDateString() === n.toDateString())
        return hm
    return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.getDay()] + " " + hm
}

// "$12.40"
function money(v) {
    return "$" + (Math.round(v * 100) / 100).toFixed(2)
}

// "just now", "4 min ago", "2 h ago"
function ago(then, now) {
    if (!then)
        return ""
    var s = Math.max(0, Math.round((now - then) / 1000))
    if (s < 60) return "just now"
    if (s < 3600) return Math.round(s / 60) + " min ago"
    return Math.round(s / 3600) + " h ago"
}

// The limits whose reset has come since the last check and not been alerted yet: used at all
// (an untouched limit resetting is no news), reset time passed, and not the one in done[key].
function dueResets(limits, now, done) {
    return (limits || []).filter(function (l) {
        return l.used > 0 && l.resetsAt && l.resetsAt <= now && done[l.key] !== l.resetsAt
    })
}
