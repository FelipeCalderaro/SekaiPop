-- Focus among floating windows (keybinds.lua):
--   SUPER + SHIFT + Space   jump between the floating windows and the tiled ones on a workspace
--   SUPER + arrows          from a floating window, the floating window in that direction
--                           (from a tiled one, Hyprland's own movefocus, unchanged)
-- Pure: plain tables in, a choice out (no hl.* calls), so it runs in plain `lua` for the tests
-- (sekaipop/tests/float-focus-test/). A window here is
--   { key, floating, x, y, w, h, hist }   (hist: Hyprland's focus_history_id, 0 = most recent)

local M = {}

local function centre(w) return w.x + w.w / 2, w.y + w.h / 2 end

-- Per direction: is o beyond c, how far along, how far off to the side, and do they share
-- a row / column (the way tiled windows sit beside each other).
local DIRS = {
    l = { horizontal = true, sign = -1 },
    r = { horizontal = true, sign = 1 },
    u = { horizontal = false, sign = -1 },
    d = { horizontal = false, sign = 1 },
}

-- The window in `dir` from `cur`, or nil. Prefers a window that shares cur's row (left / right)
-- or column (up / down); then the nearest, counting sideways distance double; then the one used
-- last. Only centres that lie on that side count, so it never goes "left" to a window whose
-- middle is to the right; and one that doesn't share the row / column must be within 45°.
function M.pick(windows, cur, dir)
    local d = DIRS[dir]
    if not d or not cur then return nil end
    local cx, cy = centre(cur)
    local best, bestKey
    for _, o in ipairs(windows or {}) do
        if o.key ~= cur.key then
            local ox, oy = centre(o)
            local along = ((d.horizontal and ox or oy) - (d.horizontal and cx or cy)) * d.sign
            if along > 0.5 then
                -- (if / else, not `a and b or c`: that falls through to c whenever b is false)
                local side, shares
                if d.horizontal then
                    side = math.abs(oy - cy)
                    shares = o.y < cur.y + cur.h and o.y + o.h > cur.y
                else
                    side = math.abs(ox - cx)
                    shares = o.x < cur.x + cur.w and o.x + o.w > cur.x
                end
                local key = { shares and 0 or 1, along + 2 * side, o.hist or 1e9 }
                -- not sharing the row / column: only within 45 degrees of the direction, so a
                -- window almost straight below isn't "right" because its middle is 20 px over
                if (shares or side <= along) and (not bestKey or key[1] < bestKey[1]
                    or (key[1] == bestKey[1] and (key[2] < bestKey[2]
                        or (key[2] == bestKey[2] and key[3] < bestKey[3])))) then
                    best, bestKey = o, key
                end
            end
        end
    end
    return best
end

-- SUPER + SHIFT + Space: from a floating window, the tiled one used last; from a tiled one (or
-- nothing focused), the floating one used last. nil when the other kind isn't there.
function M.other(windows, cur)
    local wantFloating = not (cur and cur.floating)
    local best
    for _, o in ipairs(windows or {}) do
        if (not cur or o.key ~= cur.key) and (o.floating == wantFloating)
            and (not best or (o.hist or 1e9) < (best.hist or 1e9)) then
            best = o
        end
    end
    return best
end

-- SUPER + SHIFT + arrows on a floating window: where it goes, `step` px in `dir`, kept inside
-- `area` (the monitor less its bar: { x, y, w, h }). Returns x, y, and whether it moved at all
-- (false = already against that edge: the caller hands over to Hyprland, which carries the
-- window on to the monitor that way).
function M.nudge(win, dir, step, area)
    local x, y = win.x, win.y
    if dir == "l" then x = x - step elseif dir == "r" then x = x + step
    elseif dir == "u" then y = y - step elseif dir == "d" then y = y + step end
    local function clamp(v, lo, size, room)
        local hi = lo + room - size
        if hi < lo then return lo end    -- bigger than the area: pinned to its start
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end
    x = clamp(x, area.x, win.w, area.w)
    y = clamp(y, area.y, win.h, area.h)
    return x, y, (x ~= win.x or y ~= win.y)
end

-- A monitor -> its usable area in layout coordinates (rotation and scale applied, bar left out).
function M.area(m)
    local scale = (m.scale and m.scale > 0) and m.scale or 1
    local w, h = m.width or 0, m.height or 0
    if (m.transform or 0) % 2 == 1 then w, h = h, w end
    w, h = w / scale, h / scale
    local r = m.reserved or {}
    local l, t, rr, b = r.left or 0, r.top or 0, r.right or 0, r.bottom or 0
    return { x = (m.x or 0) + l, y = (m.y or 0) + t, w = w - l - rr, h = h - t - b }
end

-- Where the cursor goes when a key moves the focus (Hyprland's own warp, to the middle, is off:
-- `cursor.no_warps` in general.lua): the top centre of the window, `inset` px in so it is on the
-- window (its title area) and not on the border; a window shorter than that, its middle.
function M.topCentre(x, y, w, h, inset)
    local i = math.min(inset or 20, h / 2)
    return math.floor(x + w / 2), math.floor(y + i)
end

-- Hyprland's windows -> the plain ones above: mapped, shown, on `cur`'s workspace (or pinned on
-- its monitor). `ws` / `mon` are compared as Hyprland gives them.
function M.plain(hlWindows, ws, mon)
    local out = {}
    for _, w in ipairs(hlWindows or {}) do
        if w.mapped ~= false and not w.hidden and (w.workspace == ws or (w.pinned and w.monitor == mon))
            and w.at and w.size then
            out[#out + 1] = { key = tostring(w.address), floating = w.floating and true or false,
                x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y, hist = w.focus_history_id, win = w }
        end
    end
    return out
end

return M
