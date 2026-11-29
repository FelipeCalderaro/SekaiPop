-- lua tests/float-focus-test/float_focus_test.lua   (run from the sekaipop folder, or by float_focus_test.js)
-- hypr/hyprland/lib/float_focus.lua: which floating window SUPER + arrow picks, and where
-- SUPER + SHIFT + Space jumps.
local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local repo = here .. "/../../.."
package.path = repo .. "/hypr/?.lua;" .. repo .. "/hypr/?/init.lua;" .. package.path
local ff = require("hyprland.lib.float_focus")

local fails = 0
local function eq(got, want, msg)
    if got ~= want then fails = fails + 1; print("FAIL " .. msg .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function W(key, x, y, w, h, floating, hist) return { key = key, x = x, y = y, w = w, h = h, floating = floating, hist = hist } end
local function key(w) return w and w.key or nil end

-- floating windows scattered:   A (100,100)   B (700,120)
--                               C (120,600)   D (720,640)      E far right, lower: (1500,900)
local A, B, C, D = W("A", 100, 100, 400, 300, true, 0), W("B", 700, 120, 400, 300, true, 3),
                   W("C", 120, 600, 400, 300, true, 2), W("D", 720, 640, 400, 300, true, 1)
local E = W("E", 1500, 900, 300, 200, true, 4)
local all = { A, B, C, D, E }
eq(key(ff.pick(all, A, "r")), "B", "right of A, same row")
eq(key(ff.pick(all, A, "d")), "C", "below A, same column")
eq(key(ff.pick(all, A, "l")), nil, "nothing left of A")
eq(key(ff.pick(all, A, "u")), nil, "nothing above A")
eq(key(ff.pick(all, D, "u")), "B", "above D")
eq(key(ff.pick(all, D, "l")), "C", "left of D")
eq(key(ff.pick(all, B, "r")), "E", "nothing shares B's row: the nearest to the right")
eq(key(ff.pick(all, E, "l")), "D", "left of E: D shares its row")
eq(key(ff.pick(all, C, "r")), "D", "right of C")
eq(key(ff.pick({ B, D }, B, "r")), nil, "D is below B, not to its right (only 20 px over)")
eq(key(ff.pick({ B, D }, B, "d")), "D", "...it is below")

-- a window whose middle is to the right isn't "left", even if it starts further left
local wide = W("wide", 50, 500, 1200, 200, true, 1)
eq(key(ff.pick({ A, wide }, A, "l")), nil, "a wide window whose centre is to the right")

-- two candidates the same distance away: the one used last
local L1, L2 = W("L1", 0, 100, 100, 100, true, 5), W("L2", 0, 100, 100, 100, true, 2)
local M0 = W("M", 400, 100, 100, 100, true, 0)
eq(key(ff.pick({ L1, L2, M0 }, M0, "l")), "L2", "tie: the one used last")

-- SUPER + SHIFT + Space
local T1, T2 = W("T1", 0, 0, 960, 1080, false, 1), W("T2", 960, 0, 960, 1080, false, 4)
local F1, F2 = W("F1", 300, 300, 400, 300, true, 2), W("F2", 900, 300, 400, 300, true, 0)
local ws = { T1, T2, F1, F2 }
eq(key(ff.other(ws, T1)), "F2", "from tiled: the floating one used last")
eq(key(ff.other(ws, F2)), "T1", "from floating: the tiled one used last")
eq(key(ff.other(ws, nil)), "F2", "nothing focused: the floating ones")
eq(key(ff.other({ T1, T2 }, T1)), nil, "no floating windows: nothing")
eq(key(ff.other({ F1, F2 }, F1)), nil, "no tiled windows: nothing")

-- Hyprland's windows -> plain ones
local wsA, wsB, mon = {}, {}, {}
local hw = {
    { address = "0x1", floating = true, at = { x = 1, y = 2 }, size = { x = 3, y = 4 }, workspace = wsA, monitor = mon, focus_history_id = 0, mapped = true, hidden = false },
    { address = "0x2", floating = true, at = { x = 1, y = 2 }, size = { x = 3, y = 4 }, workspace = wsB, monitor = mon, focus_history_id = 1, mapped = true, hidden = false },
    { address = "0x3", floating = true, at = { x = 1, y = 2 }, size = { x = 3, y = 4 }, workspace = wsB, monitor = mon, pinned = true, focus_history_id = 2, mapped = true },
    { address = "0x4", floating = false, at = { x = 1, y = 2 }, size = { x = 3, y = 4 }, workspace = wsA, monitor = mon, hidden = true },
}
local p = ff.plain(hw, wsA, mon)
eq(#p, 2, "this workspace's shown windows, plus pinned ones on the monitor")
eq(p[1].key, "0x1", "first kept")
eq(p[2].key, "0x3", "a pinned window from another workspace")
eq(p[1].w, 3, "size carried")

-- SUPER + SHIFT + arrows: nudging a floating window, kept inside the usable area
local area = { x = 0, y = 40, w = 1920, h = 1040 }          -- a 40 px bar on top
local win = { x = 500, y = 300, w = 400, h = 300 }
local x, y, moved = ff.nudge(win, "r", 60, area); eq(x, 560, "right 60"); eq(y, 300, "y stays"); eq(moved, true, "moved")
x, y = ff.nudge(win, "u", 60, area); eq(y, 240, "up 60")
x, y = ff.nudge({ x = 10, y = 300, w = 400, h = 300 }, "l", 60, area); eq(x, 0, "stops at the left edge")
x, y, moved = ff.nudge({ x = 0, y = 300, w = 400, h = 300 }, "l", 60, area); eq(moved, false, "already at the edge: hand over")
x, y = ff.nudge({ x = 500, y = 60, w = 400, h = 300 }, "u", 60, area); eq(y, 40, "not under the bar")
x, y = ff.nudge({ x = 500, y = 760, w = 400, h = 300 }, "d", 60, area); eq(y, 780, "stops at the bottom (1080 - 300)")
x, y = ff.nudge({ x = 1600, y = 300, w = 400, h = 300 }, "r", 60, area); eq(x, 1520, "stops at the right edge")
x, y = ff.nudge({ x = 0, y = 40, w = 2500, h = 300 }, "r", 60, area); eq(x, 0, "wider than the screen: stays at its start")
-- the monitor's usable area: rotation, scale and the bar
local a = ff.area({ x = 1920, y = 0, width = 2160, height = 3840, scale = 2, transform = 1, reserved = { top = 40 } })
eq(a.x, 1920, "area x"); eq(a.y, 40, "area y below the bar"); eq(a.w, 1920, "rotated and scaled width"); eq(a.h, 1040, "height less the bar")

-- the cursor lands on the top centre of the window the focus moved to
local cx, cy = ff.topCentre(100, 200, 801, 600, 20); eq(cx, 500, "top centre x (floored)"); eq(cy, 220, "20 px below the top")
cx, cy = ff.topCentre(0, 0, 400, 30, 20); eq(cy, 15, "a short window: its middle")
cx, cy = ff.topCentre(1920, 40, 960, 1040); eq(cx, 2400, "default inset, on a second monitor"); eq(cy, 60, "default inset 20")

if fails > 0 then print(fails .. " failed"); os.exit(1) end
print("float_focus: all passed")
