import QtQuick
import QtTest
import "../Usage.js" as U

// qmltestrunner -platform offscreen -input plugins/claude-usage/tests
TestCase {
    name: "ClaudeUsage"

    readonly property string body: '{"five_hour":{"utilization":37.4,"resets_at":"2026-11-26T17:30:00+00:00"},'
        + '"seven_day":{"utilization":84,"resets_at":"2026-11-29T09:00:00+00:00"},"seven_day_opus":null,'
        + '"seven_day_sonnet":{"utilization":12,"resets_at":null},"new_thing":{"utilization":5},'
        + '"extra_usage":{"is_enabled":true,"monthly_limit":5000,"used_credits":1240,"utilization":24.8}}'

    function test_reply() {
        const r = U.parseReply("ok pro\n" + body + "\n200\n")
        verify(r.ok)
        compare(r.plan, "Pro")
        compare(r.limits.map(l => l.key).join(","), "five_hour,seven_day,seven_day_sonnet,new_thing", "nulls left out, unknown keys last")
        compare(r.limits[0].used, 37)
        compare(r.limits[0].resetsAt, Date.parse("2026-11-26T17:30:00Z"))
        compare(r.limits[2].resetsAt, 0)
        compare(r.limits[3].label, "New thing")
        compare(r.extra.used, 12.4)
        compare(r.extra.limit, 50)
        compare(r.extra.pct, 25)
        compare(U.parseReply("ok max\n{\"extra_usage\":{\"is_enabled\":false}}\n200").extra, null)
    }

    function test_failures() {
        verify(U.parseReply("error nocreds").word.indexOf("Not signed in") === 0)
        compare(U.parseReply("error offline").word, "No connection")
        verify(U.parseReply("ok pro\n{\"error\":1}\n401").word.indexOf("Signed out") === 0)
        compare(U.parseReply("ok pro\n<html>\n200").word, "An answer it can't read")
        compare(U.parseReply("ok pro\n\n500").word, "Anthropic answered 500")
        compare(U.parseReply("").ok, false)
    }

    function test_words() {
        compare(U.verdict(37).word, "37% used")
        verify(!U.verdict(37).warn)
        verify(U.verdict(85).warn)
        compare(U.verdict(100).word, "Limit hit")
        const now = Date.parse("2026-11-26T12:00:00Z")
        compare(U.untilText(now + 38 * 60000, now), "38 min")
        compare(U.untilText(now + 134 * 60000, now), "2 h 14 min")
        compare(U.untilText(now + (3 * 24 + 4) * 3600000, now), "3 d 4 h")
        compare(U.untilText(now - 1000, now), "now")
        compare(U.untilText(0, now), "")
        compare(U.money(12.4), "$12.40")
        compare(U.planText("max"), "Max")
    }

    function test_dueResets() {
        const now = Date.parse("2026-11-26T12:00:00Z")
        const ls = [{ key: "five_hour", used: 37, resetsAt: now - 60000 },
                    { key: "seven_day", used: 84, resetsAt: now + 3600000 },
                    { key: "seven_day_opus", used: 0, resetsAt: now - 60000 },
                    { key: "seven_day_sonnet", used: 5, resetsAt: 0 }]
        compare(U.dueResets(ls, now, {}).map(l => l.key).join(","), "five_hour", "only a used limit whose reset passed")
        compare(U.dueResets(ls, now, { five_hour: now - 60000 }).length, 0, "said once")
        compare(U.dueResets(ls, now, { five_hour: now - 5 * 3600000 }).length, 1, "the next reset is news again")
        compare(U.dueResets(null, now, {}).length, 0)
    }
}
