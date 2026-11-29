// node tests/password-test/password_unit.js   (run from the sekaipop folder)
// The password phone's helpers (PasswordMath.js), the clipboard receipt's (Receipt.js), the
// providers' protocol (every providers/*.sh answers name / caps / status) and askpass.sh's
// promise never to take the secret as an argument.
const fs = require("fs"), assert = require("assert"), path = require("path"), cp = require("child_process")
const locate = require("../lib/locate.js")
const load = (rel, names) => new Function(fs.readFileSync(locate(rel), "utf8").replace(".pragma library", "") + "; return {" + names + "}")()

const P = load("modules/common/functions/PasswordMath.js", "utf8Length, fifoOk, cleanPrompt, askTitle, askBadge, askMessage, parseItems, cleanSecret")

// 1. bytes as head -c counts them
assert.strictEqual(P.utf8Length("abc"), 3)
assert.strictEqual(P.utf8Length("ção"), 5)
assert.strictEqual(P.utf8Length("1🔑"), 5, "a surrogate pair is 4 bytes")
assert.strictEqual(P.utf8Length("€"), 3)
for (const s of ["1hunter2", "1pässwörd🔑", "0"])
    assert.strictEqual(P.utf8Length(s), Buffer.byteLength(s, "utf8"))
console.log("ok  utf8 lengths match what head -c counts")

// 2. only askpass's own FIFOs
const rt = "/run/user/1000"
assert(P.fifoOk(rt + "/sekaipop-askpass.Ab12Cd34", rt))
assert(P.fifoOk(rt + "/sekaipop-askpass.Ab12Cd34", rt + "/"))
assert(!P.fifoOk("/home/vlk/.bashrc", rt), "not outside the runtime dir")
assert(!P.fifoOk(rt + "/sekaipop-askpass.Ab12/../../x", rt), "no climbing out")
assert(!P.fifoOk(rt + "/sub/sekaipop-askpass.Ab12Cd34", rt), "not in a subfolder")
assert(!P.fifoOk(rt + "/other.fifo", rt))
assert(!P.fifoOk(rt + "/sekaipop-askpass.Ab12Cd34", ""), "no runtime dir: nothing")
console.log("ok  the askpass FIFO check only lets askpass.sh's own FIFOs through")

// 3. what the phone says
assert.strictEqual(P.cleanPrompt("[sudo] password for vlk: "), "password for vlk")
assert.strictEqual(P.askTitle("ssh", "Enter passphrase for key '/home/vlk/.ssh/id': "), "Key passphrase")
assert.strictEqual(P.askBadge("sudo", "[sudo] password for vlk: "), "SUDO")
assert.strictEqual(P.askBadge("git", "Password for 'https://x@github.com': "), "ASK")
assert.strictEqual(P.askMessage("", "Password: "), "A program asks: Password")
console.log("ok  titles, plate words and messages for sudo / ssh / others")

// 4. provider output
assert.deepStrictEqual(P.parseItems("a1\tLinux login\tvlk\nbad\nb2\tRoot\n\n", 6),
    [{ id: "a1", name: "Linux login", user: "vlk" }, { id: "b2", name: "Root", user: "" }])
assert.strictEqual(P.parseItems("a\tx\nb\ty\nc\tz", 2).length, 2)
assert.strictEqual(P.cleanSecret("s3cret\n"), "s3cret")
assert.strictEqual(P.cleanSecret("with space \nsecond"), "with space ", "trailing spaces are part of a password")
console.log("ok  provider lists and secrets are read as they are")

// 5. the receipt
const R = load("modules/common/functions/Receipt.js", "STEP, MOVE_MS, PAUSE_MS, JITTER_MS, stepMs, two, rule, keyOf, bars")
assert.strictEqual(R.stepMs(0), R.MOVE_MS + R.PAUSE_MS)
assert.strictEqual(R.stepMs(1), R.MOVE_MS + R.PAUSE_MS + R.JITTER_MS)
assert.strictEqual(R.stepMs(NaN), R.MOVE_MS + R.PAUSE_MS)
assert.strictEqual(R.keyOf([{ id: "3" }, { id: "2" }], false), "3,2")
assert.notStrictEqual(R.keyOf([], true), R.keyOf([], false), "a missing cliphist is its own receipt")
assert.deepStrictEqual(R.bars("3,2", 38), R.bars("3,2", 38), "same history, same barcode")
assert(R.bars("3,2", 38).every(w => w >= 1 && w <= 3))
assert.strictEqual(R.two(7), "07")
// a 350 px strip prints in well under 2 s, so the card stays a quick tool
const steps = Math.ceil(350 / R.STEP)
assert(steps * R.stepMs(1) < 2000)
console.log("ok  receipt feed timing, keys and barcode")

// 6. providers answer the protocol; askpass never takes a secret as an argument
const dir = locate("scripts/passwords/askpass.sh").replace(/askpass\.sh$/, "providers")
for (const f of fs.readdirSync(dir).filter(f => f.endsWith(".sh"))) {
    const run = v => cp.execFileSync("sh", [path.join(dir, f), v], { env: { PATH: "/usr/bin:/bin" } }).toString().trim()
    assert(run("name").length > 0, f + " name")
    assert(/unlock-(stdin|self)/.test(run("caps")), f + " caps")
    assert(["ready", "locked", "signedout", "missing"].includes(run("status")), f + " status")
}
const ask = fs.readFileSync(locate("scripts/passwords/askpass.sh"), "utf8")
assert(/mkfifo -m 600/.test(ask), "the FIFO is private")
const svc = fs.readFileSync(locate("services/PasswordService.qml"), "utf8")
assert(/head -c "\$1" > "\$2"/.test(svc) && /writer\.write\(/.test(svc), "the answer goes through stdin, not argv")
console.log("ok  providers answer name / caps / status; askpass keeps secrets out of argv")

// 7. browse / fill helpers
const B = load("modules/common/functions/PasswordMath.js", "fifoOk, hostOf, siteWord, insecure, fillPayload")
assert(B.fifoOk(rt + "/sekaipop-fill.a1b2c3d4e5f6", rt, "sekaipop-fill"))
assert(!B.fifoOk(rt + "/sekaipop-askpass.a1b2c3d4", rt, "sekaipop-fill"), "each helper only its own FIFOs")
assert(!B.fifoOk(rt + "/sekaipop-fill.a1b2c3d4", rt), "askpass doesn't accept the bridge's")
assert.strictEqual(B.hostOf("https://user:pw@WWW.GitHub.com:443/login?x#y"), "www.github.com")
assert.strictEqual(B.hostOf("not a url"), "")
assert.deepStrictEqual(["accounts.google.com", "www.github.com", "www.bbc.co.uk", "localhost", ""].map(B.siteWord),
    ["google", "github", "bbc", "localhost", ""])
assert(B.insecure("http://example.com/login") && !B.insecure("https://example.com") && !B.insecure("http://localhost:8080/"))
assert.deepStrictEqual(JSON.parse(B.fillPayload("vlk", "p\"w\n1").slice(1)), { username: "vlk", password: "p\"w\n1" })
assert.strictEqual(B.fillPayload("a", "b")[0], "1")
console.log("ok  browser fill: FIFO prefixes, hosts, site words, http warning, reply payload")

// 8. the bridge: the host parses replies, the extension's id is the one the host allows,
//    and the content script takes the address from the browser, not the page
const host = locate("scripts/passwords/browser/host/sekaipop_fill_host.py")
const py = cp.execFileSync("python3", ["-I", "-c", `
import importlib.util, json
s = importlib.util.spec_from_file_location("h", ${JSON.stringify(host)}); h = importlib.util.module_from_spec(s); s.loader.exec_module(h)
print(json.dumps([h.parse_reply(b""), h.parse_reply(b"0"), h.parse_reply(b'1{"username":"u","pass'), h.parse_reply(b'1{"username":"u","password":"p"}'), h.fill("file:///etc/passwd", "")]))
`]).toString()
const [empty, cancelled, partial, full, local] = JSON.parse(py)
assert.strictEqual(empty, null)
assert.deepStrictEqual(cancelled, { ok: false, error: "cancelled" })
assert.strictEqual(partial, null, "half a reply waits for the rest")
assert.deepStrictEqual(full, { ok: true, username: "u", password: "p" })
assert.strictEqual(local.ok, false, "only web pages")
const extDir = path.dirname(locate("scripts/passwords/browser/install.sh")) + "/extension"
const mf = JSON.parse(fs.readFileSync(extDir + "/manifest.json", "utf8"))
assert.strictEqual(mf.browser_specific_settings.gecko.id, "fill@sekaipop")
assert(fs.readFileSync(locate("scripts/passwords/browser/install.sh"), "utf8").includes('"allowed_extensions": ["fill@sekaipop"]'))
JSON.parse(fs.readFileSync(extDir + "/manifest.chromium.json", "utf8"))
assert(/url: sender\.url/.test(fs.readFileSync(extDir + "/background.js", "utf8")), "the frame's real address")
console.log("ok  browser bridge: host replies, extension id, the address comes from the browser")

// 9. the vault screen: sidebar, search, and no secret ever in the list or the details
const V = load("modules/common/functions/VaultMath.js", "parseFolders, parseItems, sidebar, filter, totpLeft, totpText, typeIcon")
const folders = V.parseFolders("f1\tWork\nf2\tMoney\n\tNo Folder\n")
assert.deepStrictEqual(folders.map(f => f.name), ["Money", "Work", "No Folder"], "A to Z, no folder last")
const items = V.parseItems("a1\tlogin\tgithub\tvlk\tf1\t1\t0\nc3\tcard\tVisa\tVisa *1111\tf2\t0\t1\nn2\tnote\tWi-Fi codes\t\t\t0\t0\n")
assert.deepStrictEqual(items.map(i => i.name), ["github", "Visa", "Wi-Fi codes"], "sorted ignoring case")
assert.strictEqual(items[0].user, "vlk")
assert.strictEqual(items[1].user, "", "only logins have a user to type")
assert(items[1].reprompt && items[0].favorite)
const side = V.sidebar(folders, items)
assert.deepStrictEqual(side.filter(e => e.kind === "view").map(e => e.label + ":" + e.count),
    ["All items:3", "Favorites:1", "Logins:1", "Cards:1", "Notes:1", "Money:1", "Work:1", "No Folder:1"], "empty types are left out")
assert.deepStrictEqual(V.filter(items, "all", "VI").map(i => i.name), ["Visa"], "any case")
const pre = V.parseItems("1\tlogin\tMy git\t\t\t0\t0\n2\tlogin\tGitLab\t\t\t0\t0\n3\tlogin\tGitHub\t\t\t0\t0\n")
assert.deepStrictEqual(V.filter(pre, "all", "git").map(i => i.name), ["GitHub", "GitLab", "My git"], "names that start with it first")
assert.deepStrictEqual(V.filter(items, "all", "wi codes").map(i => i.name), ["Wi-Fi codes"], "every word must match")
assert.deepStrictEqual(V.filter(items, "folder:f1", "visa"), [], "a search stays inside the view")
assert.deepStrictEqual(V.filter(items, "folder:", "").map(i => i.name), ["Wi-Fi codes"])
assert.strictEqual(V.totpLeft(0), 30)
assert.strictEqual(V.totpLeft(29500), 1)
assert.strictEqual(V.totpText("492039"), "492 039")
assert.strictEqual(V.typeIcon("nope"), "lock")

const view = locate("scripts/passwords/bitwarden-view.py")
const sample = JSON.stringify([
    { id: "a1", type: 1, name: "GitHub", login: { username: "vlk", password: "SECRETPW", totp: "SEEDSEED", uris: [{ uri: "https://github.com" }] },
      fields: [{ name: "PIN", value: "4321", type: 1 }, { name: "Plan", value: "Pro", type: 0 }] },
    { id: "c3", type: 3, name: "Visa", reprompt: 1, card: { number: "4111111111111111", code: "999", brand: "Visa" } },
    { id: "i4", type: 4, name: "Me", identity: { firstName: "F", ssn: "SSN123" } },
    { id: "s5", type: 5, name: "Key", sshKey: { privateKey: "PRIVATEKEY", publicKey: "ssh-ed25519 AAA" } }])
const runView = (args, input) => cp.execFileSync("python3", ["-I", view, ...args], { input }).toString()
const listed = runView(["items"], sample)
const shownAll = JSON.parse(sample).map(i => runView(["show"], JSON.stringify(i))).join("\n")
for (const s of ["SECRETPW", "SEEDSEED", "4321", "4111111111111111", "999", "SSN123", "PRIVATEKEY"]) {
    assert(!listed.includes(s), s + " is not in the list")
    assert(!shownAll.includes(s), s + " is not in the details")
}
assert(listed.includes("Visa *1111"), "a card shows its last four, as Bitwarden does")
assert.strictEqual(runView(["secret", "field:PIN"], JSON.stringify(JSON.parse(sample)[0])), "4321", "secrets come one at a time")
assert.strictEqual(runView(["secret", "cardCode"], JSON.stringify(JSON.parse(sample)[1])), "999")
const gh = JSON.parse(runView(["show"], JSON.stringify(JSON.parse(sample)[0])))
assert.deepStrictEqual(gh.rows.map(r => r.label + (r.secret ? "*" : "")), ["Username", "Password*", "One-time code*", "Website", "PIN*", "Plan"])
assert(JSON.parse(runView(["show"], JSON.stringify(JSON.parse(sample)[1]))).reprompt, "re-prompt items say so")
console.log("ok  vault screen: sidebar, search, TOTP; no secret in the list or the details")

// 10. the one-call vault (bitwarden-view.py vault) and its parser: folders, items, details,
//     still no secret anywhere
const V2 = load("modules/common/functions/VaultMath.js", "parseVault")
const fakeBin = fs.mkdtempSync(path.join(require("os").tmpdir(), "sekaipop-bw-"))
fs.writeFileSync(path.join(fakeBin, "bw"), `#!/bin/sh
case "$2" in folders) echo '[{"id":"f1","name":"Work"},{"id":null,"name":"No Folder"}]';; items) echo '${sample}';; esac
`, { mode: 0o755 })
const vjson = cp.execFileSync("python3", ["-I", view, "vault"], { env: { PATH: fakeBin + ":/usr/bin:/bin" } }).toString()
fs.rmSync(fakeBin, { recursive: true })
for (const s of ["SECRETPW", "SEEDSEED", "4321", "4111111111111111", "999", "SSN123", "PRIVATEKEY"])
    assert(!vjson.includes(s), s + " is not in the vault answer")
const pv = V2.parseVault(vjson)
assert.deepStrictEqual(pv.folders.map(f => f.name), ["Work", "No Folder"])
assert.deepStrictEqual(pv.items.map(i => i.name), ["GitHub", "Key", "Me", "Visa"])
assert.strictEqual(pv.items[0].user, "vlk")
assert.deepStrictEqual(pv.details.a1.rows.map(r => r.label), ["Username", "Password", "One-time code", "Website", "PIN", "Plan"], "details come with it: a click needs no call")
assert(pv.items.find(i => i.id === "c3").reprompt)
assert.strictEqual(V2.parseVault("nope"), null)
assert.strictEqual(V2.parseVault("{}"), null)
console.log("ok  one-call vault: folders, items and details together, no secrets")

// 11. rbw on the vault screen (rbw-view.py): rbw's untagged `data`, folders by name, no secrets
const rv = locate("scripts/passwords/rbw-view.py")
const runRv = (args, input) => cp.execFileSync("python3", ["-I", rv, ...args], { input: JSON.stringify(input) }).toString()
const rlist = [{ id: "u1", name: "GitHub", user: "vlk", folder: "Work", uris: ["https://github.com"], type: "Login" },
               { id: "u2", name: "Visa", user: null, folder: null, uris: null, type: "Card" }]
const rvault = JSON.parse(runRv(["vault"], rlist))
assert.deepStrictEqual(rvault.folders, [{ id: "Work", name: "Work" }], "rbw names folders: the name is the id")
assert.deepStrictEqual(rvault.items.map(i => [i.type, i.subtitle]), [["login", "vlk"], ["card", ""]])
const rget = { id: "u1", folder: "Work", name: "GitHub", notes: null,
    data: { username: "vlk", password: "SECRETPW", totp: "SEEDSEED", uris: [{ uri: "https://github.com", match_type: null }] },
    fields: [{ name: "PIN", value: "4321", type: "hidden" }], history: [{ last_used_date: "x", password: "OLDPW" }] }
const rshow = runRv(["show"], rget)
for (const sec of ["SECRETPW", "SEEDSEED", "4321", "OLDPW"]) assert(!rshow.includes(sec), sec + " stays out of rbw's details")
assert.deepStrictEqual(JSON.parse(rshow).rows.map(r => r.label + (r.secret ? "*" : "")), ["Username", "Password*", "One-time code*", "Website", "PIN*"])
assert.strictEqual(JSON.parse(runRv(["show"], { id: "n", name: "Wi-Fi", data: null, fields: [], notes: "x" })).type, "note", "a note's data is null")
assert.strictEqual(JSON.parse(runRv(["show"], { id: "c", name: "Visa", data: { number: "4111", code: "9" }, fields: [] })).type, "card")
assert.strictEqual(runRv(["secret", "field:PIN"], rget), "4321")
console.log("ok  rbw vault screen: types from rbw's data, folders by name, no secrets")
