import QtQuick
import QtTest
import "../Combo.js" as C

// qmltestrunner -platform offscreen -input plugins/combo-counter/tests
TestCase {
    name: "ComboCounter"

    function test_judge() {
        compare(C.judge(0), "")
        compare(C.judge(2), "")
        compare(C.judge(3), "GOOD")
        compare(C.judge(10), "GREAT")
        compare(C.judge(25), "PERFECT")
        compare(C.judge(50), "FULL COMBO!")
    }

    function test_counts() {
        verify(C.counts("workspacev2", 1000, 0))
        verify(!C.counts("activewindow", 1000, 0), "the v1 twin is not counted twice")
        verify(!C.counts("activewindowv2", 1050, 1000), "same action, inside the dedupe window")
        verify(C.counts("openwindow", 1100, 1000))
    }
}
