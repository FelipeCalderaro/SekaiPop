import QtQuick
import QtTest
import "../Harmony.js" as H

// qmltestrunner -platform offscreen -input plugins/color-harmony/tests
// (the full checks are sekaipop/tests/harmony-test/harmony_test.js, on the shell's copy)
TestCase {
    name: "Harmony"

    function test_schemes() {
        compare(H.scheme("#ff0000", "complementary").join(","), "#ff0000,#00ffff")
        compare(H.scheme("#ff0000", "triadic").join(","), "#ff0000,#00ff00,#0000ff")
        compare(H.scheme("nope", "triadic").length, 0, "no colour, nothing")
        compare(H.scheme("#39c5bb", "mono").length, 5)
        verify(H.scheme("#39c5bb", "mono").indexOf("#39c5bb") >= 0, "monochrome keeps the base")
    }
    function test_every_scheme_has_the_base() {
        for (const sc of H.SCHEMES)
            verify(H.scheme("#e05a8f", sc.id).indexOf("#e05a8f") >= 0, sc.id)
    }
}
