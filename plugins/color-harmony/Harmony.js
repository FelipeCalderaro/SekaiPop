.pragma library
// Colour harmonies (color theory on the HSL wheel): the colours that go with one colour.
// Pure functions. The shell's dock tool carries a byte-for-byte copy of this file
// (sekaipop/modules/common/functions/HarmonyMath.js); a test checks the two match.

var SCHEMES = [
    { id: "complementary", name: "Complementary", offsets: [0, 180] },
    { id: "analogous", name: "Analogous", offsets: [-30, 0, 30] },
    { id: "triadic", name: "Triadic", offsets: [0, 120, 240] },
    { id: "split", name: "Split complementary", offsets: [0, 150, 210] },
    { id: "square", name: "Square", offsets: [0, 90, 180, 270] },
    { id: "mono", name: "Monochrome", offsets: null }
]

function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v) }

// "#abc", "abc", "#AABBCC", " aabbcc " -> "#aabbcc"; anything else -> ""
function norm(s) {
    var t = String(s || "").trim().replace(/^#/, "").toLowerCase()
    if (/^[0-9a-f]{3}$/.test(t))
        t = t[0] + t[0] + t[1] + t[1] + t[2] + t[2]
    return /^[0-9a-f]{6}$/.test(t) ? "#" + t : ""
}

function toHsl(hex) {
    var n = norm(hex) || "#000000"
    var r = parseInt(n.substr(1, 2), 16) / 255, g = parseInt(n.substr(3, 2), 16) / 255, b = parseInt(n.substr(5, 2), 16) / 255
    var max = Math.max(r, g, b), min = Math.min(r, g, b), l = (max + min) / 2, h = 0, s = 0
    if (max !== min) {
        var d = max - min
        s = l > 0.5 ? d / (2 - max - min) : d / (max + min)
        h = max === r ? (g - b) / d + (g < b ? 6 : 0) : (max === g ? (b - r) / d + 2 : (r - g) / d + 4)
        h *= 60
    }
    return { h: h, s: s, l: l }
}

function fromHsl(h, s, l) {
    h = ((h % 360) + 360) % 360
    s = clamp(s, 0, 1); l = clamp(l, 0, 1)
    var c = (1 - Math.abs(2 * l - 1)) * s, x = c * (1 - Math.abs((h / 60) % 2 - 1)), m = l - c / 2
    var rgb = h < 60 ? [c, x, 0] : h < 120 ? [x, c, 0] : h < 180 ? [0, c, x] : h < 240 ? [0, x, c] : h < 300 ? [x, 0, c] : [c, 0, x]
    return "#" + rgb.map(function (v) {
        var p = Math.round((v + m) * 255).toString(16)
        return p.length < 2 ? "0" + p : p
    }).join("")
}

// The colours of one scheme around `hex` (the base itself is in the list as it is).
function scheme(hex, id) {
    var base = norm(hex)
    if (base === "")
        return []
    var c = toHsl(base)
    var sc = SCHEMES.filter(function (x) { return x.id === id })[0]
    if (!sc)
        return []
    if (sc.offsets === null) {
        // one hue, a lightness ladder with the base in its place
        var steps = [0.18, 0.34, 0.5, 0.66, 0.82]
        var near = 0
        for (var i = 1; i < steps.length; i++)
            if (Math.abs(steps[i] - c.l) < Math.abs(steps[near] - c.l)) near = i
        return steps.map(function (l, k) { return k === near ? base : fromHsl(c.h, c.s, l) })
    }
    return sc.offsets.map(function (o) { return o === 0 ? base : fromHsl(c.h + o, c.s, c.l) })
}

// Every scheme: [{ id, name, colors }]
function harmonies(hex) {
    if (norm(hex) === "")
        return []
    return SCHEMES.map(function (sc) { return { id: sc.id, name: sc.name, colors: scheme(hex, sc.id) } })
}

// Text that reads on `hex`: dark ink on light colours, white on dark ones.
function ink(hex) {
    var n = norm(hex) || "#000000"
    var lin = function (i) {
        var v = parseInt(n.substr(i, 2), 16) / 255
        return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    }
    var L = 0.2126 * lin(1) + 0.7152 * lin(3) + 0.0722 * lin(5)
    return L > 0.36 ? "#1d1d2b" : "#ffffff"
}
