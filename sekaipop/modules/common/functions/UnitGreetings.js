.pragma library

// The line the desktop clock greets you with once per session (GreetingService.qml),
// in the voice of the theme's unit and the time of day. Original lines in each unit's
// mood: Virtual Singer airy, Leo/need steady, MMJ bouncy, VBS street, WxS showtime,
// Nightcord quiet and late. Anything else (mono, matugen, custom) gets the plain set.

const SLOTS = ["morning", "day", "evening", "night"]

const LINES = {
    vs:        ["The stage is clear. Sing first!", "Your SEKAI is in tune today", "The lights are warm. One more song?", "Even the quiet has a melody"],
    leoneed:   ["Tune up, plug in, let's go", "Same band, new riff", "Turn the amp down a little. Or don't", "Late session? Keep the beat steady"],
    mmj:       ["Good morning! Smile on, step on!", "Jump in, the day is sparkly!", "Practice, practice, then dessert!", "Lights out soon, tomorrow's a big show!"],
    vbs:       ["Morning. The street is waking up", "Turn it up. Own the block", "Golden hour. Best time to drop a verse", "The night is ours. Don't miss the beat"],
    wxs:       ["Ladies and gentlemen... your morning!", "Showtime! The curtain is up!", "An encore is always possible", "The stage sleeps, the dreams don't"],
    nightcord: ["Up already? ...Coffee first", "Still here. Still making it", "Almost 25:00. Almost ours", "25:00. Let's start"],
    plain:     ["Good morning", "Hello again", "Good evening", "Still up? Take it easy"]
}

function slot(hour) {
    const h = ((hour % 24) + 24) % 24
    if (h >= 5 && h < 11) return 0
    if (h >= 11 && h < 17) return 1
    if (h >= 17 && h < 22) return 2
    return 3
}

function line(themeId, hour) {
    const set = LINES[themeId] || LINES.plain
    return set[slot(hour)]
}
