// Colour harmonies (HarmonyMath.js, the dock's Harmony tool) and the Color Harmony plugin's copy
// of the same file. Run: node harmony_test.js
const fs = require('fs'), assert = require('assert')
const shellSrc = fs.readFileSync(__dirname + '/../../modules/common/functions/HarmonyMath.js', 'utf8')
const plugSrc = fs.readFileSync(__dirname + '/../../../plugins/color-harmony/Harmony.js', 'utf8')
assert.strictEqual(shellSrc, plugSrc, 'the shell and the plugin carry the same Harmony.js')

const H = new Function(shellSrc.replace('.pragma library', '') + '; return { norm, toHsl, fromHsl, scheme, harmonies, ink, SCHEMES }')()

assert.strictEqual(H.norm('#ABC'), '#aabbcc')
assert.strictEqual(H.norm(' 39C5BB '), '#39c5bb')
assert.strictEqual(H.norm('nope'), '')
assert.deepStrictEqual(H.harmonies('zz'), [], 'no colour, no harmonies')

// round trip
for (const c of ['#39c5bb', '#ff0000', '#123456', '#ffffff', '#000000'])
    assert.strictEqual(H.fromHsl(H.toHsl(c).h, H.toHsl(c).s, H.toHsl(c).l), c, 'hsl round trip ' + c)

assert.deepStrictEqual(H.scheme('#ff0000', 'complementary'), ['#ff0000', '#00ffff'])
assert.deepStrictEqual(H.scheme('#ff0000', 'triadic'), ['#ff0000', '#00ff00', '#0000ff'])
assert.deepStrictEqual(H.scheme('#ff0000', 'square'), ['#ff0000', '#80ff00', '#00ffff', '#8000ff'])
assert.strictEqual(H.scheme('#ff0000', 'analogous')[1], '#ff0000', 'the base sits in the middle')
const mono = H.scheme('#39c5bb', 'mono')
assert.strictEqual(mono.length, 5)
assert.ok(mono.includes('#39c5bb'), 'monochrome keeps the base')
assert.ok(mono.every(c => Math.abs(H.toHsl(c).h - H.toHsl('#39c5bb').h) < 2), 'monochrome keeps the hue')
assert.deepStrictEqual(H.harmonies('#39c5bb').map(h => h.id), H.SCHEMES.map(s => s.id))

assert.strictEqual(H.ink('#ffffff'), '#1d1d2b')
assert.strictEqual(H.ink('#000080'), '#ffffff')
console.log('harmony: ok')
