// SekaiPop Fill, in the page: a small keycap on login fields (the shell's block: outline,
// pale ring, hard shadow straight down; it drops onto its shadow when pressed). Press it, or
// Alt+Shift+P, and the SekaiPop phone comes up with your logins for this site; the one you
// pick is typed into the user name and password fields here.
(() => {
    const api = globalThis.browser || globalThis.chrome
    const valueSetter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set

    const visible = el => {
        const r = el.getBoundingClientRect()
        return r.width > 0 && r.height > 0 && getComputedStyle(el).visibility !== "hidden"
    }
    const isPassword = el => el instanceof HTMLInputElement && el.type === "password"
    const isUserish = el => el instanceof HTMLInputElement && /^(text|email|tel)$/i.test(el.type)

    // The login fields around one: the password, and the visible text field before it.
    function loginFields(el) {
        const scope = el.form || el.closest("form") || document
        const inputs = Array.from(scope.querySelectorAll("input")).filter(visible)
        let pass = isPassword(el) ? el : inputs.find(isPassword) || null
        let user = null
        const upto = pass ? inputs.indexOf(pass) : inputs.indexOf(el)
        for (let i = upto - 1; i >= 0; i--) {
            if (isUserish(inputs[i])) { user = inputs[i]; break }
        }
        if (!pass && isUserish(el)) user = el      // a user name page with the password on the next step
        return { user, pass }
    }
    const wanted = el => isPassword(el) || (isUserish(el) && (loginFields(el).pass !== null
        || /user|login|email|account|identifier/i.test([el.name, el.id, el.autocomplete, el.placeholder].join(" "))))

    function put(el, value) {
        if (!el) return
        el.focus()
        valueSetter.call(el, value)
        el.dispatchEvent(new Event("input", { bubbles: true }))
        el.dispatchEvent(new Event("change", { bubbles: true }))
    }

    // ----- the keycap -----
    const host = document.createElement("sekaipop-fill")
    const root = host.attachShadow({ mode: "closed" })
    root.innerHTML = `
<style>
  :host { all: initial; position: fixed; z-index: 2147483647; display: none; }
  button {
    all: unset; box-sizing: border-box; width: 26px; height: 26px; cursor: pointer;
    border-radius: 8px; border: 2.5px solid #555473; background: linear-gradient(90deg, #00ffcb, #04feee);
    box-shadow: inset 0 0 0 1.5px #ffffffcc, 0 3px 0 #555473;
    display: grid; place-items: center;
    transition: transform 260ms cubic-bezier(.34,1.9,.64,1), box-shadow 260ms cubic-bezier(.34,1.9,.64,1);
  }
  button:hover { filter: brightness(1.06); }
  button:active { transform: translateY(3px); box-shadow: inset 0 0 0 1.5px #ffffffcc, 0 0 0 #555473; transition-duration: 80ms; }
  button.busy svg { animation: spin 900ms linear infinite; }
  button.miss { background: #ffb74d; }
  @keyframes spin { to { transform: rotate(360deg); } }
</style>
<button title="Fill from the SekaiPop phone (Alt+Shift+P)" aria-label="Fill from the SekaiPop phone">
  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#555473" stroke-width="2.6" stroke-linecap="round">
    <circle cx="8" cy="12" r="4"/><path d="M12 12h9M18 12v4M21 12v3"/>
  </svg>
</button>`
    const btn = root.querySelector("button")
    let field = null
    let busy = false

    function place() {
        if (!field || !field.isConnected || !visible(field)) { host.style.display = "none"; return }
        const r = field.getBoundingClientRect()
        host.style.display = "block"
        host.style.left = Math.round(r.right - 26 - 6) + "px"
        host.style.top = Math.round(r.top + (r.height - 26) / 2 - 1) + "px"
    }
    function show(el) {
        field = el
        if (!host.isConnected) (document.body || document.documentElement).appendChild(host)
        place()
    }
    function hide() { if (!busy) { field = null; host.style.display = "none" } }

    async function request() {
        const target = field || (wanted(document.activeElement) ? document.activeElement : null)
        if (!target || busy) return
        busy = true
        btn.classList.add("busy")
        btn.classList.remove("miss")
        let reply = null
        try {
            reply = await api.runtime.sendMessage({ type: "sekaipop-fill" })
        } catch (e) {
            reply = { ok: false, error: String(e) }
        }
        busy = false
        btn.classList.remove("busy")
        if (reply && reply.ok) {
            const f = loginFields(target)
            if (f.user && reply.username) put(f.user, reply.username)
            if (f.pass) put(f.pass, reply.password)
            else if (!f.user) put(target, reply.password)
            hide()
        } else if (reply && reply.error !== "cancelled" && reply.error !== "closed") {
            btn.classList.add("miss")
            btn.title = "SekaiPop: " + (reply.error || "couldn't fill")
        }
    }

    btn.addEventListener("mousedown", e => e.preventDefault())    // keep the field's focus
    btn.addEventListener("click", e => { e.preventDefault(); e.stopPropagation(); request() })
    document.addEventListener("focusin", e => { if (wanted(e.target)) show(e.target) }, true)
    document.addEventListener("focusout", () => setTimeout(() => {
        if (!busy && !wanted(document.activeElement)) hide()
    }, 150), true)
    window.addEventListener("scroll", place, true)
    window.addEventListener("resize", place)

    api.runtime.onMessage.addListener(msg => {
        if (msg && msg.type === "sekaipop-trigger" && document.hasFocus() && wanted(document.activeElement)) {
            field = document.activeElement
            request()
        }
    })
})()
