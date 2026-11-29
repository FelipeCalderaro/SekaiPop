// node tests/float-focus-test/float_focus_test.js   (run from the sekaipop folder)
// SUPER + SHIFT + Space and SUPER + arrows among floating windows. Runs the Lua unit test of
// hypr/hyprland/lib/float_focus.lua with the system `lua`, then checks from source how
// keybinds.lua wires the keys.
const fs = require("fs"), path = require("path"), assert = require("assert")
const { spawnSync } = require("child_process")
const repo = path.join(__dirname, "..", "..", "..")

const run = spawnSync("lua", [path.join(__dirname, "float_focus_test.lua")], { encoding: "utf8" })
if (run.error) { console.log("skip: no lua (" + run.error.message + ")"); process.exit(0) }
process.stdout.write(run.stdout + run.stderr)
assert.strictEqual(run.status, 0, "the Lua unit test")

const kb = fs.readFileSync(path.join(repo, "hypr/hyprland/keybinds.lua"), "utf8")
assert(/hl\.bind\("SUPER \+ SHIFT \+ Space"/.test(kb), "SUPER + SHIFT + Space is bound")
assert(/hl\.bind\("SUPER \+ " \.\. arrowkey\[i\], focusDir\(focusdir\[i\]\)/.test(kb), "the arrows go through focusDir")
assert(/if not okFf then\s+hl\.dispatch\(hl\.dsp\.focus\(\{ direction = dir \}\)\)/.test(kb), "without the helper, plain movefocus")
assert((kb.match(/warpToFocus\(/g) || []).length >= 5, "every focus key puts the cursor on the new window")
const gen = fs.readFileSync(path.join(repo, "hypr/hyprland/general.lua"), "utf8")
assert(/no_warps = true/.test(gen), "Hyprland's own warp to the middle is off")
assert((kb.match(/"SUPER \+ SHIFT \+ Space"/g) || []).length === 1, "bound once")
console.log("float_focus_test: wiring ok")
