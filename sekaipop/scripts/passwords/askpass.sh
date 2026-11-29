#!/bin/sh

# The shell's askpass: `SUDO_ASKPASS` / `SSH_ASKPASS` (set in hypr/hyprland/env.lua). Instead of a
# terminal prompt or a stray dialog, the password is asked on the shell's sideways phone
# (PasswordService.qml), where a password manager can fill it (docs/PASSWORDS.md).
#
#   askpass.sh [prompt]        prints the password, or exits 1 if it was cancelled
#
# How it gets the answer without ever putting it in an argument: it makes a private FIFO in
# $XDG_RUNTIME_DIR (mode 600), tells the shell where it is over IPC, and reads the reply from
# it: "1<password>" or "0" (cancelled). The shell only writes to FIFOs named like these, there.
# No shell running (or it doesn't answer within 5 minutes): exits 1, so sudo / ssh fall back.

prompt="${1:-Password:}"
dir="${XDG_RUNTIME_DIR:-}"
[ -n "$dir" ] && [ -d "$dir" ] || exit 1
command -v qs >/dev/null 2>&1 || exit 1

fifo=$(mktemp -u "$dir/sekaipop-askpass.XXXXXXXX") || exit 1
mkfifo -m 600 "$fifo" || exit 1
trap 'rm -f "$fifo"' EXIT INT TERM HUP

# Who is asking (sudo, ssh, git...), for the phone to say.
who=$(ps -o comm= -p "$PPID" 2>/dev/null | tr -d '[:space:]')

qs -c "${qsConfig:-sekaipop}" ipc call password ask "$fifo" "$prompt" "${who:-a program}" >/dev/null 2>&1 || exit 1

reply=$(timeout 300 cat "$fifo") || exit 1
case "$reply" in
    1*) printf '%s\n' "${reply#1}" ;;
    *) exit 1 ;;
esac
