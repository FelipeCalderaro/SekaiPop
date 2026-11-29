# Password manager providers

Each `<id>.sh` here is one password manager the phone's password screen can fill from
(VaultService.qml, docs/PASSWORDS.md). Settings lists every file in this folder; drop a new one in
to add a manager. A provider is a POSIX `sh` script answering these verbs:

| Verb | Prints | Notes |
| --- | --- | --- |
| `name` | its display name (`Bitwarden`) | |
| `caps` | words, space separated: `unlock-stdin` (the master password is typed on the phone and given on stdin) or `unlock-self` (the manager asks itself, e.g. its own pinentry); `match` if it answers `match`; `browse` if it answers the vault screen's verbs | |
| `status` | one word: `ready`, `locked`, `signedout` (needs a login in a terminal first) or `missing` (not installed) | |
| `unlock` | with `unlock-stdin`: reads the master password on stdin, prints a session token (or nothing). Exit 0 on success | |
| `list [query]` | one item per line: `id<TAB>name<TAB>username` | logins only |
| `match <url>` | like `list`, the logins saved for that web address (optional, with the `match` cap; without it the phone searches by the site's name) | browser fill |
| `get <id> [username]` | the password, on stdout, nothing else | |
| `vault` | one JSON: `{"folders": [{id, name}], "items": [{id, type, name, subtitle, folder, favorite, reprompt, detail}]}`, `detail` being what `show` prints. **No secrets**. One call, so the screen opens fast (each `bw` start costs ~2.5 s) | vault screen, with the `browse` cap |
| `show <id>` (when `vault` gives no `detail`) | asked when an item is picked (rbw does this: its agent answers fast) | vault screen |
| `folders` | `id<TAB>name` per line (`""` id = no folder) | vault screen (older form of `vault`) |
| `items` | `id<TAB>type<TAB>name<TAB>subtitle<TAB>folder<TAB>favorite(0/1)<TAB>reprompt(0/1)`; type is login, note, card, identity or ssh. **No secrets** | vault screen |
| `show <id>` | one JSON object: `id type name folder favorite reprompt notes rows[]`, each row `{label, value, secret, kind}` (`secret` names the field to ask for; `kind` text, url or totp). **No secrets** | vault screen |
| `secret <id> <field>` | one secret: `password`, `totp` (the current code), or a field `show` named | vault screen |
| `verify` | the master password on stdin again (a re-prompt item); may print a new session token | vault screen |
| `lock` | locks the vault now | vault screen |

Rules: never take a secret as an argument (they show in `ps`), only on stdin; never write one to
disk; exit non-zero with a short reason on stderr when something fails. A session token from
`unlock` is kept in the shell's memory only and handed back in `$SEKAIPOP_VAULT_SESSION`.
