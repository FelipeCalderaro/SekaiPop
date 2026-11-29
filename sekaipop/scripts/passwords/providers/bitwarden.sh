#!/bin/sh
# Bitwarden through its official CLI, `bw` (pacman -S bitwarden-cli). Log in once in a terminal
# (`bw login`); the phone then unlocks the vault with your master password when it needs to.
# The session token lives only in the shell's memory ($SEKAIPOP_VAULT_SESSION -> BW_SESSION).
# Protocol: README.md in this folder.

[ -n "$SEKAIPOP_VAULT_SESSION" ] && export BW_SESSION="$SEKAIPOP_VAULT_SESSION"
have() { command -v "$1" >/dev/null 2>&1; }
view="$(dirname "$0")/../bitwarden-view.py"

case "$1" in
    name) echo "Bitwarden" ;;
    caps) echo "unlock-stdin match browse" ;;
    status)
        have bw || { echo missing; exit 0; }
        s=$(bw status 2>/dev/null | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("status",""))
except Exception: print("")')
        case "$s" in
            unlocked) echo ready ;;
            locked) echo locked ;;
            unauthenticated) echo signedout ;;
            *) echo missing ;;
        esac
        ;;
    unlock)
        have bw || { echo "bw is not installed" >&2; exit 1; }
        IFS= read -r SEKAIPOP_BW_PW || [ -n "$SEKAIPOP_BW_PW" ] || exit 1
        export SEKAIPOP_BW_PW
        key=$(bw unlock --raw --passwordenv SEKAIPOP_BW_PW 2>/dev/null) || { echo "wrong master password" >&2; exit 1; }
        unset SEKAIPOP_BW_PW
        [ -n "$key" ] || { echo "wrong master password" >&2; exit 1; }
        printf '%s\n' "$key"
        # Pull new and changed items in the background, with the new session.
        (BW_SESSION="$key" bw sync >/dev/null 2>&1 &)
        ;;
    list)
        bw list items --search "${2:-}" 2>/dev/null | python3 -c 'import json,sys
try: items=json.load(sys.stdin)
except Exception: sys.exit(1)
for i in items:
    if i.get("type")!=1: continue
    clean=lambda s:(s or "").replace("\t"," ").replace("\n"," ")
    print("\t".join([i["id"], clean(i.get("name")), clean((i.get("login") or {}).get("username"))]))' || { echo "the vault is locked" >&2; exit 1; }
        ;;
    match)
        # The logins whose URIs match a web address, by each item's own match rule (Bitwarden's).
        [ -n "$2" ] || exit 2
        bw list items --url "$2" 2>/dev/null | python3 -c 'import json,sys
try: items=json.load(sys.stdin)
except Exception: sys.exit(1)
for i in items:
    if i.get("type")!=1: continue
    clean=lambda s:(s or "").replace("\t"," ").replace("\n"," ")
    print("\t".join([i["id"], clean(i.get("name")), clean((i.get("login") or {}).get("username"))]))' || { echo "the vault is locked" >&2; exit 1; }
        ;;
    get)
        [ -n "$2" ] || exit 2
        bw get password "$2" 2>/dev/null || { echo "couldn't read that item" >&2; exit 1; }
        ;;
    # ----- the vault screen (Super + Shift + P) -----
    vault) python3 "$view" vault || { echo "the vault is locked" >&2; exit 1; } ;;
    folders) bw list folders 2>/dev/null | python3 "$view" folders || { echo "the vault is locked" >&2; exit 1; } ;;
    items) bw list items 2>/dev/null | python3 "$view" items || { echo "the vault is locked" >&2; exit 1; } ;;
    show)
        [ -n "$2" ] || exit 2
        bw get item "$2" 2>/dev/null | python3 "$view" show || { echo "couldn't read that item" >&2; exit 1; }
        ;;
    secret)
        [ -n "$2" ] && [ -n "$3" ] || exit 2
        case "$3" in
            password) bw get password "$2" 2>/dev/null ;;
            totp) bw get totp "$2" 2>/dev/null ;;
            *) bw get item "$2" 2>/dev/null | python3 "$view" secret "$3" ;;
        esac || { echo "couldn't read that" >&2; exit 1; }
        ;;
    # The master password again (an item marked "master password re-prompt"): a fresh unlock
    # proves it, and its session replaces the old one.
    verify)
        IFS= read -r SEKAIPOP_BW_PW || [ -n "$SEKAIPOP_BW_PW" ] || exit 1
        export SEKAIPOP_BW_PW
        key=$(bw unlock --raw --passwordenv SEKAIPOP_BW_PW 2>/dev/null) && [ -n "$key" ] || { echo "wrong master password" >&2; exit 1; }
        printf '%s\n' "$key"
        ;;
    lock) bw lock >/dev/null 2>&1 ;;
    *) echo "usage: $0 name|caps|status|unlock|list [query]|match <url>|get <id>|vault|folders|items|show <id>|secret <id> <field>|verify|lock" >&2; exit 2 ;;
esac
