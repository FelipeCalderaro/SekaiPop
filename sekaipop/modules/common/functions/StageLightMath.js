.pragma library

// The stage light over the day (StageLight.qml): the slanted bands printed on header
// plates lean low and cool at dawn, stand steep and white at noon, lean the other
// way and warm at dusk, and dim to a lavender glow at night. Keyframes by hour,
// blended linearly; `strength` 0 is the fixed look the bands always had.
//
//   hour, r, g, b (0..1), alpha multiplier, skew delta (added to the plate's own skew),
//   shift (fraction of the plate's width the bands move right; the sun crosses)
const KEYS = [
    [0,    0.78, 0.76, 1.00, 0.55,  0.00,  0.00],   // night
    [5,    0.78, 0.76, 1.00, 0.55,  0.00,  0.00],
    [6.5,  0.86, 0.91, 1.00, 0.90,  0.20, -0.22],   // dawn: low, cool, from the left
    [9,    1.00, 1.00, 1.00, 1.00,  0.04, -0.12],
    [13,   1.00, 1.00, 1.00, 1.00, -0.12,  0.00],   // noon: steep and white
    [17,   1.00, 0.95, 0.86, 1.00,  0.06,  0.12],
    [19,   1.00, 0.79, 0.54, 1.15,  0.20,  0.22],   // golden hour: low, warm, from the right
    [21,   0.78, 0.76, 1.00, 0.55,  0.00,  0.00],
    [24,   0.78, 0.76, 1.00, 0.55,  0.00,  0.00]
]
const NEUTRAL = [1, 1, 1, 1, 0, 0]

function at(hour, strength) {
    const h = ((hour % 24) + 24) % 24
    const k = Math.max(0, Math.min(1, isFinite(strength) ? strength : 1))
    let i = 0
    while (i < KEYS.length - 2 && KEYS[i + 1][0] <= h)
        i++
    const a = KEYS[i], b = KEYS[i + 1]
    const t = (h - a[0]) / (b[0] - a[0])
    const v = []
    for (let j = 1; j < 7; j++) {
        const x = a[j] + (b[j] - a[j]) * t
        v.push(NEUTRAL[j - 1] + (x - NEUTRAL[j - 1]) * k)
    }
    return { r: v[0], g: v[1], b: v[2], alpha: v[3], skew: v[4], shift: v[5] }
}
