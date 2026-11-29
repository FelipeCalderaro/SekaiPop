#!/bin/sh
# Bitwarden (or Vaultwarden) through rbw, the unofficial client with its own agent
# (pacman -S rbw). `rbw config set email you@example.com` and `rbw login` once in a terminal;
# rbw then asks for the master password with its own pinentry when it is locked, and stays
# unlocked for its `lock_timeout`. Protocol: README.md in this folder.

have() { command -v "$1" >/dev/null 2>&1; }
view="$(dirname "$0")/../rbw-view.py"

case "$1" in
    name) echo "Bitwarden (rbw)" ;;
    caps) echo "unlock-self browse" ;;
    status)
        have rbw || { echo missing; exit 0; }
        if rbw unlocked >/dev/null 2>&1; then echo ready
        elif rbw config show 2>/dev/null | grep -q '"email": *"[^"]'; then echo locked
        else echo signedout; fi
        ;;
    unlock) rbw unlock ;;
    list)
        # rbw has no search of its own: filter by name / user here, case-insensitively.
        rbw list --fields id,name,user 2>/dev/null | awk -F'\t' -v q="$(printf '%s' "${2:-}" | tr '[:upper:]' '[:lower:]')" \
            'q=="" || index(tolower($2 " " $3), q) { print $1 "\t" $2 "\t" $3 }'
        ;;
    get)
        [ -n "$2" ] || exit 2
        # rbw finds an entry by its id (uuid) as well as by name.
        rbw get "$2" 2>/dev/null || { echo "couldn't read that item" >&2; exit 1; }
        ;;
    # ----- the vault screen (Super + Shift + P) -----
    vault) rbw list --raw 2>/dev/null | python3 "$view" vault || { echo "the vault is locked" >&2; exit 1; } ;;
    show)
        [ -n "$2" ] || exit 2
        rbw get --raw "$2" 2>/dev/null | python3 "$view" show || { echo "couldn't read that item" >&2; exit 1; }
        ;;
    secret)
        [ -n "$2" ] && [ -n "$3" ] || exit 2
        case "$3" in
            password) rbw get "$2" 2>/dev/null ;;
            totp) rbw code "$2" 2>/dev/null ;;
            *) rbw get --raw "$2" 2>/dev/null | python3 "$view" secret "$3" ;;
        esac || { echo "couldn't read that" >&2; exit 1; }
        ;;
    lock) rbw lock >/dev/null 2>&1 ;;
    *) echo "usage: $0 name|caps|status|unlock|list [query]|get <id>|vault|show <id>|secret <id> <field>|lock" >&2; exit 2 ;;
esac
