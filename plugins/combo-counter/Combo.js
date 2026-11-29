.pragma library

// Combo Counter's logic: pure functions, tested by tests/tst_combo.qml.

// The judgment a combo of `n` gets when it breaks; "" for one too short to mention.
function judge(n) {
    if (n >= 50) return "FULL COMBO!"
    if (n >= 25) return "PERFECT"
    if (n >= 10) return "GREAT"
    if (n >= 3) return "GOOD"
    return ""
}

// The Hyprland events that count as a hit. One action often fires several (a workspace switch
// also changes the active window), so the service drops hits closer than DEDUPE_MS.
var COUNTED = ["workspacev2", "activewindowv2", "openwindow", "closewindow", "movewindowv2", "fullscreen"]
var DEDUPE_MS = 80

function counts(name, now, lastHit) {
    return COUNTED.indexOf(name) >= 0 && now - lastHit >= DEDUPE_MS
}
