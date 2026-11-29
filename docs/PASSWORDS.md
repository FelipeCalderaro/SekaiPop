# Passwords: the sideways phone and your password manager

Every password the system asks for comes up on the same screen: the shell's phone rises from the
bottom of the screen standing up, as the Quick Panel does, and turns onto its side as it lands,
like the Settings phone. Its screen has the field, what is asking, and, if you use one, your
password manager's entries one click away.

| Asked by | How it reaches the phone |
| --- | --- |
| polkit: `pkexec`, GUI apps asking for admin rights, the keystroke overlay's helper, the WARP switch | the shell is the polkit agent (`PolkitService.qml`) |
| `sudo -A`, and ssh / git with no terminal | `SUDO_ASKPASS` / `SSH_ASKPASS` = `scripts/passwords/askpass.sh` (set in `hypr/hyprland/env.lua`) |

Settings > General > **Passwords**. **Password phone** off brings back the plain card.

Keys: **Enter** sends, **Escape** cancels, the eye shows what you typed. A wrong password shakes the
field and says so in amber.

## Password managers (optional)

Pick one under **Password manager**. The phone then lists the entries matching **Entry for the
system password** (for polkit and sudo; other programs are looked up by their name). Click one and
it is filled in and sent. **Fill by itself** types a single match in for you, and Enter sends it.

| Manager | Needs | Unlocking |
| --- | --- | --- |
| **Bitwarden** (`bitwarden`) | `bitwarden-cli` (`bw`), logged in once: `bw login` | on the phone: a **Unlock Bitwarden** key asks for the master password there; the session lasts **Lock the vault after** minutes |
| **Bitwarden (rbw)** (`rbw`) | `rbw`, set up once: `rbw config set email …`, `rbw login` | rbw's own pinentry (the phone steps aside while it is up); rbw's agent keeps it unlocked |

Nothing secret is written down or put in a command line: the master password goes to the
provider on stdin, the Bitwarden session token lives only in the shell's memory
(`VaultService.session`) and is forgotten when the timer runs out (`ipc call vault lock` forgets it
now), and a password read for a prompt goes straight into it.

### Adding another manager

Drop a script in `sekaipop/scripts/passwords/providers/<id>.sh`; Settings lists it on the next
start. The protocol (`name`, `caps`, `status`, `unlock`, `list`, `get`) is in that folder's
`README.md`. KeePassXC (`keepassxc-cli`), `pass` or 1Password (`op`) fit it.

## Super + Shift + P: the vault on the phone

Opens your password manager's main screen on the sideways phone (as big as the Settings phone),
like the manager's own app:

```
VAULT  Bitwarden · 214 items      ( search…                    )        [lock] [x]
┌ All items  214 ┐  ┌ (key)  GitHub            vlk  ★ ┐  ┌ GitHub   Work · ★          ┐
│ Favorites    9 │  │ (card) Visa         Visa *1111  │  │ USERNAME   vlk         [⧉] │
│ TYPES          │  │ (note) Wi-Fi codes              │  │ PASSWORD   ••••••  [👁] [⧉] │
│ Logins     180 │  │ …                               │  │ CODE       492 039 ▬▬   [⧉] │
│ Cards        3 │  │                                 │  │ WEBSITE    github.com [↗][⧉]│
│ FOLDERS        │  │                                 │  │ NOTES ...                   │
└ Work        31 ┘  └─────────────────────────────────┘  └ [Copy password] [Type it]   ┘
```

- **Sidebar**: All items, Favorites, each item type you have (logins, cards, identities, notes,
  SSH keys) and your folders, with how many each holds.
- **List**: the view picked on the left, narrowed by the search (every word must appear in the
  name or the subtitle; names that start with it come first).
- **Details**: every field of the picked item. Passwords, one-time codes, card numbers and codes,
  hidden custom fields, identity numbers and SSH private keys are read **only when you show or
  copy them** (the list and the details never carry them), and forgotten when you pick something
  else or after 30 seconds. One-time codes show with the time left. Websites open in your browser.
  An item set to *Master password re-prompt* asks for it before showing or copying anything.
- **Logins**: **Type it** (Enter, or a double click) puts the user name, Tab and the password into
  the window you were in (`wtype` from stdin; **Enter after typing** signs in too). **Copy
  password** copies with `wl-copy --sensitive` (cliphist leaves it out of the history) and
  clears it after **Clear a copied password after** (30 s). Every copy button on a secret does
  the same.

Keys: type to search; ↑ ↓ the list; Ctrl+↑ ↓ the sidebar; Enter types the login; Ctrl+C copies
its password, Ctrl+Shift+C its user name; Ctrl+L locks the vault; Escape clears the search, then
closes. Super + Shift + P again closes it too. Play / pause, which had that key, is on
**Super + Shift + O** now (and the media keys).

The main screen needs a manager that can be browsed (the provider's `browse` cap): Bitwarden
through `bw`, or through rbw. **rbw is the faster choice**: `bw` starts Node for every call (about
2.5 s per reveal or copy), while rbw keeps an agent running, so reveals are near-instant. With rbw
the details of an item are read when you pick it, and a re-prompt item isn't asked twice (rbw
doesn't say which items have it). A manager without the cap opens a search with Type it / Copy
password / Copy user instead.

## In the browser: fill password fields from the phone

**What was looked into.** The Bitwarden extension can't hand a field to another program: its
filling lives inside the extension, and the Bitwarden desktop app's "browser integration" only
unlocks the extension (biometrics), it doesn't fill. A page's fields are only reachable from an
extension, so the way to have the phone do it is a small extension of our own talking to the
shell through *native messaging*, the channel KeePassXC-Browser and passff use. Without any
extension, **Super + Shift + P → Type it** already works in the browser (it types into the
focused field), it just doesn't know which site you are on.

**SekaiPop Fill** (`sekaipop/scripts/passwords/browser/`) does the rest:

1. Focus a login field: a small keycap (the shell's block, in its colours) appears at its right
   end. Press it, or **Alt+Shift+P**.
2. The extension asks the native host `sekaipop_fill` with the frame's real address (from the
   browser, not from the page). The host makes a private FIFO and asks the shell, the same
   handshake askpass uses.
3. The phone comes up as **FILL · Sign in to github.com** with your logins for that site
   (Bitwarden matches them by each item's URI rules; managers without matching are searched
   by the site's name). A page served over plain http says so in amber.
4. Your pick goes back to the page: user name and password are put into the fields (with the
   input / change events sites listen for). Nothing is sent anywhere else, and the FIFO is
   removed when the host exits; closing the tab drops the request from the phone.

You can keep the Bitwarden extension for everything else and turn off its own autofill and inline
menu, so the two don't both offer.

### Setting it up

Settings > General > Passwords > **Fill in the browser** registers the native host for Firefox,
Zen and LibreWolf (every place they look: `~/.mozilla`, `~/.config/mozilla`, `~/.zen`,
`~/.config/zen`, `~/.librewolf` / `native-messaging-hosts`) and packs the extension to
`~/.local/share/sekaipop/fill/sekaipop-fill.xpi`. By hand:

```sh
sh sekaipop/scripts/passwords/browser/install.sh host     # the native host
sh sekaipop/scripts/passwords/browser/install.sh pack     # the .xpi
```

Then add the extension to **Zen** (or Firefox):

- **Quick, until the browser restarts**: `about:debugging#/runtime/this-firefox` > *Load Temporary
  Add-on* > the .xpi.
- **To keep it**: release builds of Firefox and Zen only install signed extensions, and the
  `xpinstall.signatures.required` switch doesn't help there. Signing for yourself is free and
  private (unlisted, nobody else sees it): make API keys at addons.mozilla.org > Developer Hub >
  *Manage API keys*, then
  `WEB_EXT_API_KEY=… WEB_EXT_API_SECRET=… sh sekaipop/scripts/passwords/browser/install.sh sign`
  and open the signed .xpi in the browser. (Firefox Developer Edition / Nightly / ESR can instead
  set `xpinstall.signatures.required` to false and install the unsigned one.)

**Chromium, Chrome, Brave, Vivaldi**: `install.sh pack chromium`, then chrome://extensions >
Developer mode > *Load unpacked* > that folder, and `install.sh host --chromium-id <its id>`.

`install.sh status` says where the host is registered and pings it; `install.sh remove` takes it
out. The shortcut can be changed in about:addons > ⚙ > *Manage Extension Shortcuts*.

## askpass, in detail

`askpass.sh` makes a private FIFO (mode 600) in `$XDG_RUNTIME_DIR`, tells the shell where it is
over IPC (`ipc call password ask <fifo> <prompt> <who>`) and reads the answer from it: `1<password>`
or `0` for cancelled (exit 1, so sudo / ssh fall back). The shell only ever writes to FIFOs named
`sekaipop-askpass.*` directly in the runtime dir, and writes through stdin, never an argument.
Requests queue up and are asked one at a time. Without a running shell it exits 1 at once.

## Files and checks

- `services/PasswordService.qml` (the requests), `services/VaultService.qml` (the managers)
- `modules/sekai/polkit/PasswordPhone.qml` (the body and its turn), `PasswordFace.qml` (the screen),
  `PolkitPrompt.qml` (the overlay window), `PolkitDialog.qml` (the old card)
- `scripts/passwords/askpass.sh`, `scripts/passwords/providers/`
- `scripts/passwords/browser/`: `extension/` (SekaiPop Fill), `host/sekaipop_fill_host.py`, `install.sh`
- `node sekaipop/tests/password-test/password_unit.js`
