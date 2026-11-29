.pragma library

// The vault screen's rules (VaultFace.qml): the sidebar (everything, favourites, the item
// types, your folders), what each holds, and the search. Pure functions, tested in
// tests/password-test.

var TYPES = [
    { id: "login", label: "Logins", icon: "key" },
    { id: "card", label: "Cards", icon: "credit_card" },
    { id: "identity", label: "Identities", icon: "person" },
    { id: "note", label: "Notes", icon: "description" },
    { id: "ssh", label: "SSH keys", icon: "terminal" }
]

function typeIcon(type) {
    for (var i = 0; i < TYPES.length; i++)
        if (TYPES[i].id === type) return TYPES[i].icon
    return "lock"
}

// id<TAB>name per line -> [{ id, name }] ("" id = no folder, kept last)
function parseFolders(text) {
    var out = [], none = null
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        if (lines[i].indexOf("\t") < 0) continue
        var f = lines[i].split("\t")
        if (f[0] === "") none = { id: "", name: f[1] || "No folder" }
        else out.push({ id: f[0], name: f[1] })
    }
    out.sort(function (a, b) { return a.name.localeCompare(b.name) })
    if (none) out.push(none)
    return out
}

// id<TAB>type<TAB>name<TAB>subtitle<TAB>folder<TAB>fav<TAB>reprompt -> items, A to Z
function parseItems(text) {
    var out = []
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var f = lines[i].split("\t")
        if (f.length < 3 || f[0] === "") continue
        out.push({ id: f[0], type: f[1], name: f[2], user: f[1] === "login" ? (f[3] || "") : "",
                   subtitle: f[3] || "", folder: f[4] || "", favorite: f[5] === "1", reprompt: f[6] === "1" })
    }
    out.sort(function (a, b) { return a.name.localeCompare(b.name, undefined, { sensitivity: "base" }) })
    return out
}

function matches(item, view) {
    if (view === "all") return true
    if (view === "fav") return item.favorite
    if (view.indexOf("type:") === 0) return item.type === view.slice(5)
    if (view.indexOf("folder:") === 0) return item.folder === view.slice(7)
    return true
}

// The sidebar: [{ view, label, icon, count, kind }] (kind: "head" for a section heading).
// Types and folders with nothing in them are left out (a "No folder" folder too).
function sidebar(folders, items) {
    var out = [
        { view: "all", label: "All items", icon: "apps", count: items.length, kind: "view" },
        { view: "fav", label: "Favorites", icon: "star", count: count(items, "fav"), kind: "view" }
    ]
    var types = []
    for (var i = 0; i < TYPES.length; i++) {
        var n = count(items, "type:" + TYPES[i].id)
        if (n > 0) types.push({ view: "type:" + TYPES[i].id, label: TYPES[i].label, icon: TYPES[i].icon, count: n, kind: "view" })
    }
    if (types.length) out = out.concat([{ kind: "head", label: "Types" }], types)
    var fs = []
    for (var j = 0; j < folders.length; j++) {
        var c = count(items, "folder:" + folders[j].id)
        if (c > 0 || folders[j].id !== "")
            fs.push({ view: "folder:" + folders[j].id, label: folders[j].name, icon: folders[j].id === "" ? "folder_off" : "folder", count: c, kind: "view" })
    }
    if (fs.length) out = out.concat([{ kind: "head", label: "Folders" }], fs)
    return out
}

function count(items, view) {
    var n = 0
    for (var i = 0; i < items.length; i++) if (matches(items[i], view)) n++
    return n
}

// The list: the view (a search looks inside the view picked in the sidebar), narrowed by the search (every word must appear in the name or the
// subtitle, any case). With a search, names that start with it come first.
function filter(items, view, query) {
    var words = String(query || "").toLowerCase().split(/\s+/).filter(function (w) { return w !== "" })
    var out = []
    for (var i = 0; i < items.length; i++) {
        var it = items[i]
        if (!matches(it, view)) continue
        var hay = (it.name + " " + it.subtitle).toLowerCase()
        var ok = true
        for (var w = 0; w < words.length && ok; w++) ok = hay.indexOf(words[w]) >= 0
        if (ok) out.push(it)
    }
    if (words.length) {
        var first = words[0]
        out.sort(function (a, b) {
            var sa = a.name.toLowerCase().indexOf(first) === 0 ? 0 : 1
            var sb = b.name.toLowerCase().indexOf(first) === 0 ? 0 : 1
            return sa - sb || a.name.localeCompare(b.name, undefined, { sensitivity: "base" })
        })
    }
    return out
}

// A provider's `vault` JSON -> { folders, items, details } in the shapes above (folders A to Z,
// no folder last; items A to Z; details by id). null when it can't be read.
function parseVault(text) {
    var j
    try { j = JSON.parse(String(text || "")) } catch (e) { return null }
    if (!j || !j.items) return null
    var folders = [], none = null
    var fs = j.folders || []
    for (var i = 0; i < fs.length; i++) {
        if (!fs[i].id) none = { id: "", name: fs[i].name || "No folder" }
        else folders.push({ id: fs[i].id, name: fs[i].name || "" })
    }
    folders.sort(function (a, b) { return a.name.localeCompare(b.name) })
    if (none) folders.push(none)
    var items = [], details = {}
    for (var k = 0; k < j.items.length; k++) {
        var it = j.items[k]
        items.push({ id: it.id, type: it.type, name: it.name || "", user: it.type === "login" ? (it.subtitle || "") : "",
                     subtitle: it.subtitle || "", folder: it.folder || "", favorite: !!it.favorite, reprompt: !!it.reprompt })
        if (it.detail) details[it.id] = it.detail
    }
    items.sort(function (a, b) { return a.name.localeCompare(b.name, undefined, { sensitivity: "base" }) })
    return { folders: folders, items: items, details: details }
}

// Seconds left on the current one-time code (30 s periods).
function totpLeft(nowMs) {
    return 30 - Math.floor(nowMs / 1000) % 30
}

// "492039" -> "492 039"
function totpText(code) {
    var c = String(code || "")
    return c.length === 6 ? c.slice(0, 3) + " " + c.slice(3) : c
}
