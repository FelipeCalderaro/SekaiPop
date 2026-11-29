.pragma library

// The login stamp card's rules. Stamps are the days you were here, kept as one string of
// "YYYY-MM-DD" separated by commas (the `stamps` setting). Every `size` stamps fill a card;
// each full card unlocks the next stamp design. Pure functions, tested in tests/.

const DESIGNS = [
    { icon: "star", name: "Star" },
    { icon: "favorite", name: "Heart" },
    { icon: "music_note", name: "Note" },
    { icon: "diamond", name: "Gem" },
    { icon: "bolt", name: "Bolt" },
    { icon: "local_florist", name: "Flower" },
    { icon: "crown", name: "Crown" }
]

function two(n) { return (n < 10 ? "0" : "") + n }
function keyOf(d) { return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) }

function parse(text) {
    const seen = {}
    for (const raw of String(text || "").split(",")) {
        const k = raw.trim()
        const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(k)
        if (!m) continue
        const d = new Date(+m[1], +m[2] - 1, +m[3])
        if (d.getMonth() === +m[2] - 1 && d.getDate() === +m[3]) seen[k] = true
    }
    return Object.keys(seen).sort()
}

// The string with today added, or the same string when today is already stamped.
function stamp(text, today) {
    const list = parse(text), k = keyOf(today)
    return list.indexOf(k) >= 0 ? list.join(",") : list.concat([k]).sort().join(",")
}

// Days in a row up to today (or up to yesterday, when today isn't stamped yet).
function streak(list, today) {
    const has = {}
    for (const k of list) has[k] = true
    const d = new Date(today.getFullYear(), today.getMonth(), today.getDate())
    if (!has[keyOf(d)]) d.setDate(d.getDate() - 1)
    let n = 0
    while (has[keyOf(d)]) { n++; d.setDate(d.getDate() - 1) }
    return n
}

// What the card on the desk shows. A card completed today stays full (with its reward)
// until tomorrow's stamp starts the next one.
function card(list, today, size) {
    const s = Math.max(1, size | 0), n = list.length
    const fullToday = n > 0 && n % s === 0 && list[n - 1] === keyOf(today)
    const completed = Math.floor(n / s)
    const index = fullToday ? completed - 1 : completed     // which card this is, from 0
    const filled = fullToday ? s : n % s
    const days = list.slice(index * s, index * s + filled)
    return {
        index: index,
        filled: filled,
        size: s,
        days: days,
        full: fullToday,
        design: DESIGNS[index % DESIGNS.length],
        reward: fullToday ? DESIGNS[(index + 1) % DESIGNS.length] : null,
        stampedToday: list.length > 0 && list[n - 1] === keyOf(today)
    }
}

// A slight, steady tilt per stamp (the same day always lands the same way).
function tilt(key) {
    let h = 0
    for (let i = 0; i < key.length; i++) h = (h * 31 + key.charCodeAt(i)) | 0
    return ((Math.abs(h) % 25) - 12)
}
