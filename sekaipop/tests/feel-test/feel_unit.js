// node tests/feel-test/feel_unit.js   (run from the sekaipop folder)
// The "feel" pieces: the stage light over the day (StageLightMath.js), the unit greetings
// (UnitGreetings.js), the keycap sounds' files (UiSounds.qml + ui-sounds.py) and the SIM card's
// privacy list (sim-card.sh).
const fs = require("fs"), assert = require("assert"), path = require("path")
const locate = require("../lib/locate.js")
const load = (rel, names) => new Function(fs.readFileSync(locate(rel), "utf8").replace(".pragma library", "") + "; return {" + names + "}")()

// 1. stage light
const SL = load("modules/common/functions/StageLightMath.js", "at")
const off = SL.at(19, 0)
assert.deepStrictEqual([off.r, off.g, off.b, off.alpha, off.skew, off.shift], [1, 1, 1, 1, 0, 0], "strength 0 is the fixed look")
const noon = SL.at(13, 1), dusk = SL.at(19, 1), dawn = SL.at(6.5, 1), night = SL.at(2, 1)
assert(noon.skew < 0 && dusk.skew > 0, "steep at noon, low at dusk")
assert(dawn.shift < 0 && dusk.shift > 0, "the sun crosses from left to right")
assert(dusk.b < dusk.r, "golden hour is warm")
assert(night.alpha < noon.alpha, "night is dimmer")
assert.deepStrictEqual(SL.at(24, 1), SL.at(0, 1), "wraps round midnight")
assert.deepStrictEqual(SL.at(-1, 1), SL.at(23, 1))
const mid = SL.at(18, 1)
assert(mid.shift > SL.at(17, 1).shift && mid.shift < dusk.shift, "blends between keyframes")
console.log("ok  stage light: neutral at 0, crosses the sky, warm at dusk, dim at night, wraps")

// 2. greetings
const UG = load("modules/common/functions/UnitGreetings.js", "line, slot")
assert.deepStrictEqual([5, 11, 17, 22, 3].map(UG.slot), [0, 1, 2, 3, 3])
for (const id of ["vs", "leoneed", "mmj", "vbs", "wxs", "nightcord"])
    for (const h of [8, 14, 19, 1])
        assert(UG.line(id, h).length > 0 && UG.line(id, h).length < 48, id + " " + h + " fits a sticker")
assert.strictEqual(UG.line("mono", 8), UG.line("unknown", 8), "non-unit themes share the plain set")
assert.notStrictEqual(UG.line("nightcord", 1), UG.line("mmj", 1), "units sound different")
console.log("ok  greetings: four slots, every unit has a short line for each")

// 3. sounds: every set has every event the service plays
const svc = fs.readFileSync(locate("services/UiSounds.qml"), "utf8")
const sets = JSON.parse(/sets: (\[[^\]]+\])/.exec(svc)[1])
const events = Object.keys(JSON.parse(/gains: \(\{([^}]*)\}\)/.exec(svc)[1].replace(/(\w+):/g, '"$1":').replace(/^/, "{").replace(/$/, "}")))
assert(/execDetached\(\["pw-play"/.test(svc) && /application\.name = "SekaiPop clicks"/.test(svc), "clicks play on a stream of their own, not the event role")
assert(events.length >= 5)
for (const s of sets) for (const e of events)
    assert(fs.existsSync(path.join(__dirname, "../../assets/sounds/ui", s, e + ".wav")), s + "/" + e + ".wav")
console.log("ok  sounds: " + sets.length + " sets x " + events.length + " events on disk")

// 4. SIM card: the private files stay home
const sim = fs.readFileSync(locate("scripts/state/sim-card.sh"), "utf8")
for (const p of ["config/calendars.json", "state/notifications.json", "state/notes.json", "state/todo.json", "state/usercard.json"])
    assert(sim.includes(p), p + " is left off the card")
console.log("ok  SIM card: calendars, notifications, notes, to-dos and the user card are left off")

// 5. clicks only under a real press, never on a phone
const pill = fs.readFileSync(locate("modules/common/widgets/Pill.qml"), "utf8")
assert(/property bool fingerDown: pressed/.test(pill) && /onFingerDownChanged: .*UiSounds\.press\(root\)/.test(pill), "a Pill clicks on a press, not on any change of `pressed`")
const dock = fs.readFileSync(locate("modules/sekai/dock/Dock.qml"), "utf8")
assert(!/pressed: slot\.pressedNow \|\| slot\.focused(?![\s\S]{0,80}fingerDown: slot\.pressedNow)/.test(dock), "a dock key going down for the focused window makes no sound")
assert(/readonly property bool phoneScreen: true/.test(fs.readFileSync(locate("modules/sekai/phone/PhoneBody.qml"), "utf8")), "phones are marked")
assert(!/UiSounds\./.test(fs.readFileSync(locate("modules/sekai/phone/SekaiKey.qml"), "utf8")), "the Settings phone's keys are silent")
console.log("ok  clicks: pointer presses on the shell's buttons only, nothing on a phone")
