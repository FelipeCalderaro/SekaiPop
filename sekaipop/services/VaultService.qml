pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import "../modules/common/functions/PasswordMath.js" as PWM
import "../modules/common/functions/VaultMath.js" as VM

// The password manager the phone's password screen fills from (docs/PASSWORDS.md). Optional:
// `passwords.provider` "" = none, "auto" = the first one whose tool is installed. A provider is a script in scripts/passwords/providers/
// (protocol in its README.md); every one there is listed in Settings, so adding a manager is
// adding a file. Bitwarden (`bw`) and rbw ship.
//
// Secrets never go through arguments or files: the master password is written to the
// provider's stdin, the session token it hands back lives only in `session` (memory) and is
// forgotten after `passwords.lockMinutes`, and a password read for a prompt goes straight to it.
Singleton {
    id: root

    readonly property string dir: Directories.script("passwords/providers")
    readonly property string choice: SettingsService.get("passwords.provider") ?? "auto"
    readonly property string provider: root.choice !== "auto" ? root.choice
        : ((root.providers.find(p => p.installed) || {}).id || "")
    readonly property bool enabled: root.provider !== ""

    property var providers: []          // [{ id, name }] found in `dir`
    property string name: ""            // the chosen one's display name
    property string caps: ""
    property string status: ""          // ready | locked | signedout | missing | "" (not asked yet)
    property string error: ""
    property var items: []              // the last search: [{ id, name, user }]
    property bool busy: false

    property string session: ""         // memory only
    readonly property bool unlockOnPhone: root.caps.indexOf("unlock-stdin") >= 0

    function path(id) { return root.dir + "/" + id + ".sh" }

    // ----- what the screen calls -----
    function refresh() {
        if (!root.enabled)
            return
        root.error = ""
        statusProc.run(["sh", root.path(root.provider), "status"])
    }

    function search(query) {
        if (!root.enabled || root.status !== "ready")
            return
        root.busy = true
        listProc.run(["sh", root.path(root.provider), "list", query || ""])
    }

    // The logins for a web address: the manager's own matching when it has it (`match` cap),
    // else a search by the site's name.
    readonly property bool matches: root.caps.indexOf("match") >= 0
    function forUrl(url) {
        if (!root.enabled || root.status !== "ready")
            return
        root.busy = true
        if (root.matches)
            listProc.run(["sh", root.path(root.provider), "match", url])
        else
            listProc.run(["sh", root.path(root.provider), "list", PWM.siteWord(PWM.hostOf(url))])
    }

    // ----- the vault screen (Super + Shift + P), for providers with the `browse` cap -----
    readonly property bool browses: root.caps.indexOf("browse") >= 0
    property var folders: []            // [{ id, name }]
    property var vault: []              // every item, no secrets: [{ id, type, name, subtitle, user, folder, favorite, reprompt }]
    property var detail: null           // the item on the right, no secrets (bitwarden-view.py show)
    property bool loadingVault: false
    property bool loadingDetail: false

    // Kept in memory (no secrets in it) until the vault locks, so the screen opens at once the
    // next time; it is read again in the background each time the screen opens.
    property var details: ({})
    readonly property bool hasVault: root.vault.length > 0 || root.folders.length > 0
    function loadVault() {
        if (!root.enabled || root.status !== "ready" || !root.browses)
            return
        root.loadingVault = true
        vaultProc.run(["sh", root.path(root.provider), "vault"])
    }
    function show(id) {
        root.detail = null
        if (!id)
            return
        // from the copy `vault` brought (instant); else ask the provider
        if (root.details[id]) {
            root.detail = root.details[id]
            return
        }
        root.loadingDetail = true
        detailProc.wanted = id
        detailProc.run(["sh", root.path(root.provider), "show", id])
    }
    // One secret of one item (password, totp, cardNumber, field:<name>...) -> done(value).
    // One at a time: a reveal and the one-time code can be asked together.
    property var secretQueue: []
    function secret(id, field, done) {
        root.secretQueue = root.secretQueue.concat([{ id: id, field: field, done: done }])
        root.pumpSecret()
    }
    function pumpSecret() {
        if (secretProc.running || secretProc.then || root.secretQueue.length === 0)
            return
        const q = root.secretQueue[0]
        root.secretQueue = root.secretQueue.slice(1)
        secretProc.then = q.done
        secretProc.run(["sh", root.path(root.provider), "secret", q.id, q.field])
    }
    // The master password again, for an item marked "re-prompt" -> done(ok).
    function verify(master, done) {
        verifyProc.then = done
        verifyProc.secret = master + "\n"
        verifyProc.run(["sh", root.path(root.provider), "verify"])
    }
    function lockNow() {
        Quickshell.execDetached(["sh", root.path(root.provider), "lock"])
        root.lock()
    }

    Job {
        id: vaultProc
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => {
            root.loadingVault = false
            const v = code === 0 ? VM.parseVault(out) : null
            if (!v) {
                root.error = err || "Couldn't read the vault"
                if (/locked/i.test(err)) root.refresh()
                return
            }
            root.folders = v.folders
            root.details = v.details
            root.vault = v.items
        }
    }
    Job {
        id: detailProc
        property string wanted: ""
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => {
            root.loadingDetail = false
            let d = null
            try { d = code === 0 ? JSON.parse(out) : null } catch (e) {}
            if (d && d.id === detailProc.wanted)
                root.detail = d
        }
    }
    Job {
        id: secretProc
        property var then: null
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => {
            const cb = secretProc.then
            secretProc.then = null
            if (code === 0 && cb)
                cb(out.replace(/\n$/, ""))
            else
                root.error = err || "Couldn't read that"
            root.pumpSecret()
        }
    }
    Job {
        id: verifyProc
        property var then: null
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => {
            const cb = verifyProc.then
            verifyProc.then = null
            if (code === 0 && out.trim() !== "") {
                root.session = out.trim()
                autoLock.restart()
            }
            if (cb)
                cb(code === 0)
        }
    }

    // The master password typed on the phone (`unlock-stdin` providers).
    function unlock(master) {
        root.busy = true
        root.error = ""
        unlockProc.secret = master + "\n"
        unlockProc.run(["sh", root.path(root.provider), "unlock"])
    }

    // A provider that asks by itself (rbw's pinentry): the password screen steps aside meanwhile.
    function unlockSelf() {
        root.busy = true
        root.error = ""
        PasswordService.aside = true
        selfProc.run(["sh", root.path(root.provider), "unlock"])
    }

    // Reads one item's password and hands it to `done(secret)`.
    function fetch(item, done) {
        root.busy = true
        getProc.then = done
        getProc.run(["sh", root.path(root.provider), "get", item.id, item.user || ""])
    }

    function lock() {
        root.session = ""
        root.items = []
        root.vault = []
        root.folders = []
        root.details = ({})
        root.detail = null
        root.refresh()
    }

    // ----- the processes -----
    // A provider call: done(code, out, err) once it has exited AND both its outputs are in
    // (the exit can arrive before the last of stdout).
    component Job: Process {
        id: job
        property int code: -1
        property string out: ""
        property string err: ""
        property int parts: 0
        property string secret: ""      // written to stdin as it starts, then forgotten
        signal done(int code, string out, string err)
        // A call made while one is still running waits for it (the newest waiting one wins):
        // restarting a running process mixed the two runs' signals up and `done` never came,
        // which left the vault on "Opening…" for good.
        property var waiting: null
        function run(cmd) {
            if (job.running || job.parts > 0) {
                job.waiting = cmd
                return
            }
            job.parts = 0
            job.code = -1
            job.out = ""
            job.err = ""
            job.exec(cmd)
        }
        function part() {
            if (++job.parts < 3)
                return
            job.parts = 0
            job.done(job.code, job.out, job.err)
            if (job.waiting) {
                const next = job.waiting
                job.waiting = null
                job.run(next)
            }
        }
        stdinEnabled: true
        onStarted: {
            job.write(job.secret)
            job.secret = ""
        }
        stdout: StdioCollector { onStreamFinished: { job.out = text; job.part() } }
        stderr: StdioCollector { onStreamFinished: { job.err = text.trim(); job.part() } }
        onExited: code => { job.code = code; job.part() }
    }

    Job {
        id: statusProc
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => root.status = out.trim()
    }

    Job {
        id: listProc
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => {
            root.busy = false
            root.items = code === 0 ? PWM.parseItems(out, 8) : []
            if (code !== 0)
                root.error = err
        }
    }

    Job {
        id: unlockProc
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => {
            root.busy = false
            if (code === 0) {
                const token = out.trim()
                if (token !== "")
                    root.session = token
                autoLock.restart()
                root.refresh()
            } else {
                root.error = err || "Couldn't unlock"
            }
        }
    }

    Job {
        id: selfProc
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        onDone: (code, out, err) => {
            root.busy = false
            PasswordService.aside = false
            if (code !== 0)
                root.error = "Not unlocked"
            root.refresh()
        }
    }

    Job {
        id: getProc
        environment: ({ SEKAIPOP_VAULT_SESSION: root.session })
        property var then: null
        onDone: (code, out, err) => {
            root.busy = false
            const cb = getProc.then
            getProc.then = null
            if (code === 0 && cb)
                cb(PWM.cleanSecret(out))
            else
                root.error = err || "Couldn't read that item"
        }
    }

    // Forget the session after a while (the vault locks again).
    Timer {
        id: autoLock
        interval: Math.max(1, SettingsService.get("passwords.lockMinutes")) * 60000
        onTriggered: root.lock()
    }

    // ----- the providers there are -----
    Process {
        id: scan
        running: true
        command: ["sh", "-c", 'for f in "$1"/*.sh; do [ -f "$f" ] || continue; printf "%s\\t%s\\t%s\\n" "$(basename "$f" .sh)" "$(sh "$f" name)" "$(sh "$f" status)"; done', "sh", root.dir]
        stdout: StdioCollector {
            onStreamFinished: root.providers = text.trim().split("\n").filter(l => l.indexOf("\t") > 0)
                .map(l => l.split("\t")).map(c => ({ id: c[0], name: c[1], installed: (c[2] || "missing") !== "missing" }))
        }
    }

    // The chosen provider's name and abilities (and a fresh status) whenever it changes.
    onProviderChanged: Qt.callLater(root.describe)
    Component.onCompleted: root.describe()
    function describe() {
        root.session = ""
        root.items = []
        root.status = ""
        root.name = ""
        root.caps = ""
        if (root.enabled) {
            describeProc.exec(["sh", "-c", 'sh "$1" name; sh "$1" caps', "sh", root.path(root.provider)])
            root.refresh()
        }
    }
    Process {
        id: describeProc
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n")
                root.name = (l[0] || "").trim()
                root.caps = (l[1] || "").trim()
            }
        }
    }

    // ----- the browser bridge (scripts/passwords/browser/install.sh) -----
    property string bridgeMessage: ""
    property bool bridgeBusy: bridgeProc.running
    function setupBrowser() {
        root.bridgeMessage = ""
        bridgeProc.run(["sh", "-c", 'sh "$1" host >/dev/null && sh "$1" pack', "sh", Directories.script("passwords/browser/install.sh")])
    }
    Job {
        id: bridgeProc
        onDone: (code, out, err) => {
            const lines = out.trim().split("\n")
            root.bridgeMessage = code === 0
                ? "Ready. Load " + lines[0].replace(Quickshell.env("HOME"), "~") + " in about:debugging (Load Temporary Add-on), or sign it to keep it"
                : (err || out.trim() || "Couldn't set it up")
        }
    }

    IpcHandler {
        target: "vault"
        function status(): string { return root.provider + ": " + root.status }
        function lock(): void { root.lock() }
    }
}
