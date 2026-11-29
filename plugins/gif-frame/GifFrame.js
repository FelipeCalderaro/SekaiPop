.pragma library

// The GIF frame plugin's logic: pure functions, tested by tests/tst_gif_frame.qml.

var EXTS = ["gif", "webp", "apng", "png", "jpg", "jpeg", "avif", "bmp"]
var ANIMATED = ["gif", "webp", "apng", "png"]   // AnimatedImage plays these (a still png just shows)

function ext(name) {
    var m = String(name || "").toLowerCase().match(/\.([a-z0-9]+)$/)
    return m ? m[1] : ""
}

function isPicture(name) { return EXTS.indexOf(ext(name)) >= 0 }

// "~/x" -> "/home/you/x"; trims quotes a file manager's "copy path" may add.
function expand(path, home) {
    var p = String(path || "").trim().replace(/^["']|["']$/g, "")
    if (p.indexOf("file://") === 0)
        p = decodeURIComponent(p.slice(7))
    if (p === "~")
        return home
    if (p.indexOf("~/") === 0)
        return home + p.slice(1)
    return p
}

// The chosen pictures (the "picks" setting): one per line, an absolute path with its own
// caption after " | " if it has one:  /home/you/gifs/cat.gif | Monday mood
// -> [{ path, caption }], blanks and repeats left out. The path ends at its picture extension,
// so a "|" inside a folder name is still part of the path.
var PICK_LINE = new RegExp("^(.*?\\.(?:" + EXTS.join("|") + "))\\s*(?:\\|\\s*(.*))?$", "i")

function parseLines(text) {
    var out = []
    var seen = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var l = lines[i].trim()
        if (l === "")
            continue
        var m = PICK_LINE.exec(l)
        var path = m ? m[1].trim() : l.split(" | ")[0].trim()
        var cap = m ? (m[2] || "") : l.split(" | ").slice(1).join(" | ")
        if (seen[path])
            continue
        seen[path] = true
        out.push({ path: path, caption: cap.replace(/\s+/g, " ").trim() })
    }
    return out
}

function joinLines(list) {
    return list.map(function (p) { return p.caption ? p.path + " | " + p.caption : p.path }).join("\n")
}

// Just the paths, in order.
function parsePicks(text) {
    return parseLines(text).map(function (p) { return p.path })
}

// A chosen picture's own caption ("" = none of its own).
function pickCaption(text, path) {
    var list = parseLines(text)
    for (var i = 0; i < list.length; i++)
        if (list[i].path === path)
            return list[i].caption
    return ""
}

// The picks with `path`'s caption set (only for a picture that is chosen).
function setCaption(text, path, caption) {
    var list = parseLines(text)
    for (var i = 0; i < list.length; i++)
        if (list[i].path === path)
            list[i].caption = String(caption || "").replace(/[\n|]+/g, " ").replace(/\s+/g, " ").trim()
    return joinLines(list)
}

// The picks with `path` added, or taken out (with its caption) when it is there already.
function togglePick(text, path) {
    var list = parseLines(text)
    var kept = list.filter(function (p) { return p.path !== path })
    if (kept.length === list.length)
        kept.push({ path: path, caption: "" })
    return joinLines(kept)
}

// A path is a folder to pick from when it doesn't name a picture.
function isFolder(path) { return path !== "" && !isPicture(path) }

// The next picture from a folder: random, never the same one twice in a row (when there is a
// choice). `rnd` is a number in [0, 1), passed in so tests can fix it.
function pickNext(list, current, rnd) {
    var pics = []
    for (var i = 0; i < list.length; i++)
        if (isPicture(list[i]))
            pics.push(list[i])
    if (pics.length === 0)
        return ""
    if (pics.length === 1)
        return pics[0]
    var others = pics.filter(function (p) { return p !== current })
    return others[Math.min(others.length - 1, Math.floor(rnd * others.length))]
}

// The picture's box inside the frame: `width` wide, as tall as the picture's shape asks, kept
// between a strip (0.4 of the width) and a tall portrait (1.6), so one odd file can't make a
// pillar or a ribbon on the desktop. Without a known size yet: 3:4.
function boxHeight(width, imgW, imgH) {
    if (!(imgW > 0 && imgH > 0))
        return Math.round(width * 0.75)
    var h = width * imgH / imgW
    return Math.round(Math.max(width * 0.4, Math.min(width * 1.6, h)))
}

// The caption's words, or the file's name (without extension) when "showName" is on.
function caption(text, file, showName) {
    var t = String(text || "").trim()
    if (t !== "")
        return t
    if (!showName || !file)
        return ""
    var base = String(file).split("/").pop()
    return base.replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ")
}
