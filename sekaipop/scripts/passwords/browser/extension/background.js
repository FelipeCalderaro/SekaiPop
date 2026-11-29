// SekaiPop Fill: the go-between. A password field (content.js) asks; this asks the shell's
// password phone through the native host (sekaipop_fill) with the frame's real address
// (sender.url, never what the page claims) and passes the pick back to that frame.
const api = globalThis.browser || globalThis.chrome

api.runtime.onMessage.addListener((msg, sender, sendResponse) => {
    if (!msg || msg.type !== "sekaipop-fill" || !sender.url)
        return false
    api.runtime.sendNativeMessage("sekaipop_fill", {
        type: "fill",
        url: sender.url,
        title: sender.tab ? sender.tab.title : ""
    }).then(reply => sendResponse(reply || { ok: false, error: "no reply" }),
            err => sendResponse({ ok: false, error: "The SekaiPop bridge isn't installed (" + (err && err.message || err) + ")" }))
    return true     // answered later
})

// The keyboard shortcut (Alt+Shift+P by default; about:addons > Manage shortcuts):
// the frame whose login field has the focus fills it.
api.commands.onCommand.addListener(command => {
    if (command !== "fill")
        return
    api.tabs.query({ active: true, currentWindow: true }).then(tabs => {
        if (tabs[0])
            api.tabs.sendMessage(tabs[0].id, { type: "sekaipop-trigger" }).catch(() => {})
    })
})
