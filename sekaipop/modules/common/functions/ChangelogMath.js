.pragma library

// What changed since you last looked (UpdateService.qml): every CHANGELOG entry gets a short key
// from its text; the keys you have seen are kept, and an entry whose key isn't among them is new.
// Keyed by text, not by version, so it works for a git checkout that never bumps VERSION.

function keyOf(text) {
    var h = 5381
    var s = String(text || "")
    for (var i = 0; i < s.length; i++)
        h = ((h << 5) + h + s.charCodeAt(i)) | 0
    return (h >>> 0).toString(36)
}

// changelog: [{ title, items: [text] }]  ->  every key
function allKeys(changelog) {
    var out = []
    for (var i = 0; i < (changelog || []).length; i++)
        for (var j = 0; j < changelog[i].items.length; j++)
            out.push(keyOf(changelog[i].items[j]))
    return out
}

// The entries not seen yet, newest first, as [{ section, text }]. `seen` null (never looked
// before: a first install) is "nothing new", so a new user isn't shown the whole history.
function fresh(changelog, seen) {
    if (!seen)
        return []
    var known = {}
    for (var k = 0; k < seen.length; k++)
        known[seen[k]] = true
    var out = []
    for (var i = 0; i < (changelog || []).length; i++)
        for (var j = 0; j < changelog[i].items.length; j++)
            if (!known[keyOf(changelog[i].items[j])])
                out.push({ section: changelog[i].title, text: changelog[i].items[j] })
    return out
}

// The text of a notification about them.
function summary(items) {
    var n = items.length
    if (n === 0) return ""
    var first = String(items[0].text).replace(/\*\*/g, "")
    var head = first.split(/\.(\s|$)/)[0]
    return n + (n === 1 ? " new change" : " new changes") + ": " + (head.length > 90 ? head.slice(0, 88) + "…" : head)
        + (n > 1 ? " and more." : ".")
}
