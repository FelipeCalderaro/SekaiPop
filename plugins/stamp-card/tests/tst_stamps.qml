import QtQuick
import QtTest
import "../Stamps.js" as S

// qmltestrunner -platform offscreen -input plugins/stamp-card/tests
TestCase {
    name: "Stamps"

    readonly property date today: new Date(2026, 10, 28, 9, 0, 0)

    function test_parse_cleans() {
        compare(S.parse("2026-11-27, nope,2026-02-30,2026-11-26,2026-11-27").join(","), "2026-11-26,2026-11-27",
                "bad dates dropped, duplicates merged, sorted")
        compare(S.parse("").length, 0)
    }

    function test_stamp_once_a_day() {
        const a = S.stamp("2026-11-27", today)
        compare(a, "2026-11-27,2026-11-28")
        compare(S.stamp(a, today), a, "a second stamp the same day changes nothing")
    }

    function test_streak() {
        compare(S.streak(S.parse("2026-11-26,2026-11-27,2026-11-28"), today), 3)
        compare(S.streak(S.parse("2026-11-26,2026-11-27"), today), 2, "today not stamped yet: up to yesterday")
        compare(S.streak(S.parse("2026-11-20,2026-11-28"), today), 1, "a gap breaks it")
    }

    function test_card_fills_and_rolls() {
        const days = ["2026-11-22", "2026-11-23", "2026-11-24", "2026-11-25", "2026-11-26", "2026-11-27", "2026-11-28"]
        const full = S.card(days, today, 7)
        verify(full.full, "seven stamps with the last today: the card is full")
        compare(full.filled, 7)
        compare(full.index, 0)
        compare(full.reward.name, "Heart", "a full first card unlocks the second design")
        const tomorrow = new Date(2026, 10, 29)
        const next = S.card(days.concat(["2026-11-29"]), tomorrow, 7)
        compare(next.index, 1)
        compare(next.filled, 1)
        compare(next.design.name, "Heart", "the next card wears the new stamp")
        const stale = S.card(days, tomorrow, 7)
        compare(stale.filled, 0, "a card filled yesterday makes room for today")
        compare(stale.index, 1)
    }

    function test_tilt_is_steady() {
        compare(S.tilt("2026-11-28"), S.tilt("2026-11-28"))
        verify(Math.abs(S.tilt("2026-11-28")) <= 12)
    }
}
