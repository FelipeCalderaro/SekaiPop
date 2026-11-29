.pragma library
// a Pro account mid-session: the week nearly used up (amber), Sonnet's week, extra usage on
function service(Qt) {
    var now = Date.now()
    var good = {
        ok: true, plan: "Pro",
        limits: [
            { key: "five_hour", label: "Session · 5 h", used: 37, resetsAt: now + 134 * 60000 },
            { key: "seven_day", label: "Week · all models", used: 84, resetsAt: now + 76 * 3600000 },
            { key: "seven_day_sonnet", label: "Week · Sonnet", used: 12, resetsAt: now + 76 * 3600000 }
        ],
        extra: { used: 12.4, limit: 50, pct: 25 }
    }
    return { reply: good, lastGood: good, at: now - 240000, busy: false, refresh: function () {} }
}
