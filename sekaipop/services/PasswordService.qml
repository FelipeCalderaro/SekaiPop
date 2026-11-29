pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../modules/common/functions/PasswordMath.js" as PWM

// Every password the system (or you) asks for, in one place, so they all come up on the same
// screen: the sideways phone (modules/sekai/polkit/PasswordPhone.qml, docs/PASSWORDS.md).
//
// Where they come from, most pressing first:
//   polkit    pkexec and every GUI app asking for admin rights (PolkitService.qml). The
//             keystroke overlay's helper, the WARP switch and the like go through here.
//   askpass   `sudo -A`, and ssh / git with no terminal: scripts/passwords/askpass.sh (set as
//             SUDO_ASKPASS / SSH_ASKPASS in hypr/hyprland/env.lua) hands over a private FIFO
//             and this writes the answer into it. One at a time, in order.
//   fill      a password field in the browser: the SekaiPop Fill extension asks through its
//             native host (scripts/passwords/browser/), which hands over a FIFO the same way;
//             the phone lists the logins for that site and the pick goes back as username +
//             password, which the extension types into the page.
//   browse    Super + Shift + P: the vault itself, to search; the pick is typed into the window
//             you were in (wtype), or copied (wl-copy --sensitive: cliphist skips it, and it is
//             cleared after `passwords.clearSeconds`).
//
// The screen only talks to this: title / message / prompt / failed / busy, submit() / cancel(),
// and for fill / browse `picking` with fill() / type() / copy().
// While the vault's own unlock window is up (rbw's pinentry) the screen steps aside (`aside`).
//
//   qs -c sekaipop ipc call password ask <fifo> <prompt> <who>     (askpass.sh does this)
//   qs -c sekaipop ipc call password fill <fifo> <url> <title>     (the browser host does this)
//   qs -c sekaipop ipc call password toggleBrowse                  (Super + Shift + P)
Singleton {
    id: root

    // ===== the queues =====
    property var asks: []            // [{ fifo, prompt, who }]
    property var fills: []           // [{ fifo, url, title }]
    property bool browsing: false
    property var target: null        // the window Super + Shift + P was pressed in: { address, title, cls }
    property bool writing: false     // an answer is going into a FIFO

    readonly property string source: PolkitService.active ? "polkit"
        : root.asks.length ? "askpass"
        : root.fills.length ? "fill"
        : root.browsing ? "browse" : ""
    readonly property bool active: root.source !== ""
    readonly property bool picking: root.source === "fill" || root.source === "browse"
    readonly property var ask: root.asks.length ? root.asks[0] : null
    readonly property var fillReq: root.fills.length ? root.fills[0] : null
    readonly property string fillHost: root.fillReq ? PWM.hostOf(root.fillReq.url) : ""

    readonly property string title: root.source === "askpass" && root.ask ? PWM.askTitle(root.ask.who, root.ask.prompt)
        : root.source === "fill" ? "Sign in to " + (root.fillHost || "this page")
        : root.source === "browse" ? "Passwords"
        : "Authentication required"
    readonly property string message: root.source === "polkit" ? PolkitService.message
        : root.source === "askpass" && root.ask ? PWM.askMessage(root.ask.who, root.ask.prompt)
        : root.source === "fill" && root.fillReq ? (PWM.insecure(root.fillReq.url) ? "⚠ Not a secure page (http). " : "") + (root.fillReq.title || root.fillReq.url)
        : root.source === "browse" ? (root.target && root.target.title ? "For: " + root.target.title : "Search your vault, then type or copy")
        : ""
    // The word on the plate: ADMIN (polkit), SUDO, KEY (an ssh passphrase), ASK, FILL, VAULT.
    readonly property string badge: root.source === "askpass" && root.ask ? PWM.askBadge(root.ask.who, root.ask.prompt)
        : root.source === "fill" ? "FILL" : root.source === "browse" ? "VAULT" : "ADMIN"
    readonly property string prompt: root.source === "polkit" ? PolkitService.prompt : root.picking ? "Search" : "Password"
    readonly property bool passwordMode: root.source === "polkit" ? PolkitService.passwordMode : !root.picking
    readonly property bool interactionAvailable: root.source === "polkit" ? PolkitService.interactionAvailable : !root.writing
    readonly property bool failed: root.source === "polkit" && PolkitService.failed
    // What this request is, in a word: the password manager looks for an entry by it
    // (passwords.entry for the system; the program's name for askpass; the site for fill).
    readonly property string kind: root.source === "askpass" ? (root.ask ? root.ask.who || "" : "")
        : root.source === "fill" ? "site" : root.source === "browse" ? "browse" : "system"

    // Kept true for a moment after the request ends, so the phone can go away with a
    // motion instead of vanishing (PolkitPrompt holds its window on this).
    property bool shown: false
    onActiveChanged: {
        if (root.active) {
            hold.stop()
            root.shown = true
        } else {
            hold.restart()
        }
    }
    Timer { id: hold; interval: 320; onTriggered: root.shown = root.active }

    // The vault's own unlock window is up: the screen hides and lets go of the keyboard.
    property bool aside: false

    // ----- polkit / askpass -----
    function submit(text) {
        if (root.source === "polkit")
            PolkitService.submit(text)
        else if (root.source === "askpass")
            root.answer(root.ask.fifo, "1" + text, "asks")
    }

    function cancel() {
        if (root.source === "polkit")
            PolkitService.cancel()
        else if (root.source === "askpass")
            root.answer(root.ask.fifo, "0", "asks")
        else if (root.source === "fill")
            root.answer(root.fillReq.fifo, "0", "fills")
        else if (root.source === "browse")
            root.browsing = false
    }

    // ----- fill: the picked login goes back to the browser -----
    function fill(item) {
        if (root.source !== "fill" || root.writing)
            return
        const fifo = root.fillReq.fifo
        VaultService.fetch(item, secret => {
            if (root.fillReq && root.fillReq.fifo === fifo)
                root.answer(fifo, PWM.fillPayload(item.user, secret), "fills")
        })
    }

    // ----- browse: type it into the window you were in, or copy it -----
    function type(item) {
        if (root.source !== "browse")
            return
        const win = root.target
        VaultService.fetch(item, secret => {
            root.browsing = false
            typer.user = item.user || ""
            typer.secret = secret
            // after the phone has turned away and the window has the keyboard again
            typeSoon.address = win ? win.address : ""
            typeSoon.restart()
        })
    }
    Timer {
        id: typeSoon
        property string address: ""
        interval: 360
        onTriggered: {
            // wtype reads the password from stdin (`-`), so it never shows in `ps`.
            // Focus the window first, user name, Tab, password[, Enter].
            const enter = SettingsService.flag("passwords.typeEnter") ? "wtype -k Return; " : ""
            typer.exec(["sh", "-c",
                '[ -n "$1" ] && hyprctl dispatch focuswindow "address:$1" >/dev/null 2>&1; sleep 0.08; '
                + 'IFS= read -r u; IFS= read -r p; '
                + 'if [ -n "$u" ]; then printf %s "$u" | wtype -; wtype -k Tab; fi; '
                + 'printf %s "$p" | wtype -; ' + enter,
                "sh", typeSoon.address])
        }
    }
    Process {
        id: typer
        property string user: ""
        property string secret: ""
        stdinEnabled: true
        onStarted: {
            typer.write(typer.user.replace(/\n/g, " ") + "\n" + typer.secret + "\n")
            typer.user = ""
            typer.secret = ""
        }
    }

    // what: "password" | "username". The password copy is marked sensitive (cliphist leaves it
    // out of the history) and cleared after `passwords.clearSeconds`.
    function copy(item, what) {
        if (what === "username") {
            root.toClipboard(item.user || "", false)
            return
        }
        VaultService.fetch(item, secret => {
            root.toClipboard(secret, true)
            clearClip.restart()
            root.browsing = false
        })
    }
    // Any secret from the vault screen: sensitive (cliphist skips it) and cleared later.
    function copySecret(text) {
        root.toClipboard(text, true)
        clearClip.restart()
    }
    function toClipboard(text, sensitive) {
        copier.secret = text
        copier.exec(["sh", "-c", 'head -c "$1" | wl-copy ' + (sensitive ? "--sensitive " : ""), "sh", String(PWM.utf8Length(text))])
    }
    Process {
        id: copier
        property string secret: ""
        stdinEnabled: true
        onStarted: {
            copier.write(copier.secret)
            copier.secret = ""
        }
    }
    Timer {
        id: clearClip
        interval: Math.max(5, SettingsService.get("passwords.clearSeconds")) * 1000
        onTriggered: Quickshell.execDetached(["wl-copy", "--clear"])
    }

    function openBrowse() {
        if (root.browsing)
            return
        winProc.exec(["hyprctl", "activewindow", "-j"])
    }
    Process {
        id: winProc
        stdout: StdioCollector {
            onStreamFinished: {
                let w = null
                try {
                    const j = JSON.parse(text)
                    if (j && j.address)
                        w = { address: j.address, title: j.title || "", cls: j.class || "" }
                } catch (e) {}
                root.target = w
                root.browsing = true
            }
        }
    }

    // Writes the reply into a FIFO through stdin, never through an argument (an argument
    // shows in `ps`), then drops that request from its queue.
    function answer(fifo, payload, queue) {
        if (root.writing)
            return
        root.writing = true
        writer.queue = queue
        writer.payload = payload
        // (timeout: a reader that went away must not leave this stuck)
        writer.exec(["timeout", "5", "sh", "-c", '[ -p "$2" ] && head -c "$1" > "$2"', "sh", String(PWM.utf8Length(payload)), fifo])
    }

    Process {
        id: writer
        property string payload: ""
        property string queue: ""
        stdinEnabled: true
        onStarted: {
            writer.write(writer.payload)
            writer.payload = ""
        }
        onExited: {
            root.writing = false
            if (writer.queue === "asks")
                root.asks = root.asks.slice(1)
            else if (writer.queue === "fills")
                root.fills = root.fills.slice(1)
        }
    }

    // A request whose asker went away (askpass killed, the browser tab closed: its FIFO is
    // gone) drops off the phone by itself.
    Timer {
        running: root.source === "askpass" || root.source === "fill"
        repeat: true
        interval: 1500
        onTriggered: {
            const req = root.source === "askpass" ? root.ask : root.fillReq
            if (!req)
                return
            const fifo = req.fifo
            alive.queue = root.source === "askpass" ? "asks" : "fills"
            alive.fifo = fifo
            alive.exec(["test", "-p", fifo])
        }
    }
    Process {
        id: alive
        property string queue: ""
        property string fifo: ""
        onExited: code => {
            if (code === 0 || root.writing)
                return
            if (alive.queue === "asks")
                root.asks = root.asks.filter(a => a.fifo !== alive.fifo)
            else
                root.fills = root.fills.filter(f => f.fifo !== alive.fifo)
        }
    }

    IpcHandler {
        target: "password"

        // askpass.sh: someone needs a password. Only FIFOs askpass.sh makes are accepted, so this
        // can never be used to write a password into an arbitrary file.
        function ask(fifo: string, prompt: string, who: string): void {
            if (!PWM.fifoOk(fifo, Quickshell.env("XDG_RUNTIME_DIR"), "sekaipop-askpass"))
                return
            root.asks = root.asks.concat([{ fifo: fifo, prompt: prompt, who: who }])
        }
        // The browser bridge: a password field on `url` wants a login.
        function fill(fifo: string, url: string, title: string): void {
            if (!PWM.fifoOk(fifo, Quickshell.env("XDG_RUNTIME_DIR"), "sekaipop-fill"))
                return
            root.fills = root.fills.concat([{ fifo: fifo, url: url, title: title }])
        }
        function browse(): void { root.openBrowse() }
        function toggleBrowse(): void {
            if (root.browsing) root.browsing = false
            else root.openBrowse()
        }
        function cancel(): void { root.cancel() }
    }
}
