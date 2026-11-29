// node tests/update-test/whats_new_unit.js   (run from the sekaipop folder)
// "What changed since you last looked" (ChangelogMath.js, UpdateService.qml): keyed by an
// entry's text, a first install is shown nothing, an update shows only its new entries.
const fs = require("fs"), assert = require("assert")
const locate = require("../lib/locate.js")
const CM = new Function(fs.readFileSync(locate("modules/common/functions/ChangelogMath.js"), "utf8").replace(".pragma library", "") + "; return { keyOf, allKeys, fresh, summary }")()

const v1 = [{ title: "Unreleased", items: ["Layouts: record your windows.", "To-Do: copy a task."] }, { title: "1.0.0", items: ["First release."] }]
assert.strictEqual(CM.keyOf("a"), CM.keyOf("a"))
assert.notStrictEqual(CM.keyOf("a"), CM.keyOf("b"))
assert.deepStrictEqual(CM.fresh(v1, null), [], "a first install is shown nothing")
const seen = CM.allKeys(v1)
assert.strictEqual(seen.length, 3)
assert.deepStrictEqual(CM.fresh(v1, seen), [], "nothing new after looking")
const v2 = [{ title: "Unreleased", items: ["Sounds: **two volumes**: clicks and notifications.", "Layouts: record your windows.", "To-Do: copy a task."] }, v1[1]]
assert.deepStrictEqual(CM.fresh(v2, seen), [{ section: "Unreleased", text: "Sounds: **two volumes**: clicks and notifications." }], "only the new entry")
assert.strictEqual(CM.summary(CM.fresh(v2, seen)), "1 new change: Sounds: two volumes: clicks and notifications.")
const many = CM.fresh([{ title: "U", items: ["Dock: a Layouts tool. More words.", "x", "y"] }], [])
assert.strictEqual(many.length, 3)
assert.strictEqual(CM.summary(many), "3 new changes: Dock: a Layouts tool and more.")
assert.deepStrictEqual(CM.fresh(v2, CM.allKeys(v2)), [], "Got it marks everything seen")
console.log("whats_new_unit: all passed")
