.pragma library

// Pure helpers for PasswordService / VaultService (tested in tests/password-test).

// The byte length of a string as UTF-8 (what `head -c` counts).
function utf8Length(s) {
    var n = 0
    s = String(s)
    for (var i = 0; i < s.length; i++) {
        var c = s.charCodeAt(i)
        if (c < 0x80) n += 1
        else if (c < 0x800) n += 2
        else if (c >= 0xd800 && c <= 0xdbff && i + 1 < s.length) { n += 4; i++ }
        else n += 3
    }
    return n
}

// Only a FIFO our own helpers made: directly in the runtime dir, named <prefix>.XXXXXXXX
// (sekaipop-askpass for askpass.sh, sekaipop-fill for the browser bridge).
function fifoOk(path, runtimeDir, prefix) {
    var pre = prefix || "sekaipop-askpass"
    if (!runtimeDir || typeof path !== "string")
        return false
    var dir = String(runtimeDir).replace(/\/+$/, "")
    if (path.indexOf(dir + "/") !== 0)
        return false
    var name = path.slice(dir.length + 1)
    return name.indexOf(pre + ".") === 0 && /^[A-Za-z0-9]{6,}$/.test(name.slice(pre.length + 1))
}

// The askpass prompt says what is wanted ("[sudo] password for vlk: ",
// "Enter passphrase for key '/home/vlk/.ssh/id_ed25519': ").
function cleanPrompt(p) {
    var s = String(p || "").trim()
    s = s.replace(/^\[sudo\]\s*/, "")
    return s.replace(/:\s*$/, "")
}

function askTitle(who, prompt) {
    var p = String(prompt || "")
    if (/passphrase/i.test(p)) return "Key passphrase"
    if (/^\s*\[sudo\]/.test(p) || who === "sudo") return "Administrator password"
    return "Password"
}

function askBadge(who, prompt) {
    var t = askTitle(who, prompt)
    return t === "Key passphrase" ? "KEY" : t === "Administrator password" ? "SUDO" : "ASK"
}

function askMessage(who, prompt) {
    var w = String(who || "").trim() || "A program"
    return w + " asks: " + cleanPrompt(prompt)
}

// Parses a provider's `list` output: id<TAB>name<TAB>username per line.
function parseItems(text, max) {
    var out = []
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var f = lines[i].split("\t")
        if (f.length < 2 || f[0] === "") continue
        out.push({ id: f[0], name: f[1], user: f[2] || "" })
        if (max && out.length >= max) break
    }
    return out
}

// A provider's password output: the first line, as typed (no trailing newline).
function cleanSecret(text) {
    var s = String(text || "")
    var nl = s.indexOf("\n")
    return nl >= 0 ? s.slice(0, nl) : s
}

// A web address -> its host ("https://www.github.com/login" -> "www.github.com"), "" if none.
function hostOf(url) {
    var m = /^[a-z][a-z0-9+.-]*:\/\/([^/?#:@]+(?::[^/?#@]*)?@)?([^/?#:]+)/i.exec(String(url || ""))
    return m ? m[2].toLowerCase() : ""
}

// What to search a vault for when it can't match by address: the site's name
// ("accounts.google.com" -> "google", "www.github.com" -> "github", "localhost" -> "localhost").
function siteWord(host) {
    var parts = String(host || "").split(".").filter(function (p) { return p !== "" })
    if (parts.length <= 1) return parts[0] || ""
    var tld = parts[parts.length - 1], second = parts[parts.length - 2]
    // co.uk, com.br ...: the name is one further in
    if (parts.length >= 3 && second.length <= 3 && tld.length === 2) return parts[parts.length - 3]
    return second
}

// An address the page was served over without encryption (the phone says so).
function insecure(url) {
    var u = String(url || "")
    return /^http:\/\//i.test(u) && !/^http:\/\/(localhost|127\.0\.0\.1|\[::1\])([:/]|$)/i.test(u)
}

// What goes back to the browser bridge: "1" + JSON, or "0" for cancelled.
function fillPayload(user, pass) {
    return "1" + JSON.stringify({ username: String(user || ""), password: String(pass || "") })
}
