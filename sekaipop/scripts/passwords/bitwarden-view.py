#!/usr/bin/env python3
"""Shapes `bw` JSON for the vault screen (bitwarden.sh browse verbs; protocol in README.md).

    bitwarden-view.py folders  < bw list folders     id<TAB>name per line ("" = no folder)
    bitwarden-view.py items    < bw list items       id<TAB>type<TAB>name<TAB>subtitle<TAB>folder<TAB>fav<TAB>reprompt
    bitwarden-view.py show     < bw get item <id>    one JSON object, every secret left OUT
    bitwarden-view.py secret <field> < bw get item   one secret value (cardNumber, cardCode,
                                                     sshPrivate, field:<name>)
    bitwarden-view.py vault                          runs `bw list folders` and `bw list items`
                                                     side by side (each bw start costs ~2.5 s)
                                                     and prints one JSON: folders, and every
                                                     item with its details, secrets left OUT

The list and the details never carry a password, a card number, a code or a hidden field:
those are asked for one at a time (`secret`), when you reveal or copy them.
"""
import json
import subprocess
import sys

TYPES = {1: "login", 2: "note", 3: "card", 4: "identity", 5: "ssh"}


def clean(s):
    return str(s or "").replace("\t", " ").replace("\n", " ").strip()


def subtitle(i):
    t = i.get("type")
    if t == 1:
        return (i.get("login") or {}).get("username") or ""
    if t == 3:
        c = i.get("card") or {}
        num = c.get("number") or ""
        return ((c.get("brand") or "Card") + (" *" + num[-4:] if len(num) >= 4 else "")).strip()
    if t == 4:
        d = i.get("identity") or {}
        return " ".join(x for x in [d.get("firstName"), d.get("lastName")] if x) or d.get("email") or ""
    if t == 5:
        return (i.get("sshKey") or {}).get("keyFingerprint") or ""
    return ""


def show(i):
    t = i.get("type")
    out = {
        "id": i.get("id"), "type": TYPES.get(t, "other"), "name": i.get("name") or "",
        "folder": i.get("folderId") or "", "favorite": bool(i.get("favorite")),
        "reprompt": i.get("reprompt") == 1, "notes": i.get("notes") or "",
        "revised": i.get("revisionDate") or "", "rows": [],
    }
    rows = out["rows"]

    def row(label, value=None, secret=None, kind="text"):
        if value or secret:
            rows.append({"label": label, "value": str(value or ""), "secret": secret or "", "kind": kind})

    if t == 1:
        lg = i.get("login") or {}
        row("Username", lg.get("username"))
        if lg.get("password"):
            row("Password", secret="password")
        if lg.get("totp"):
            row("One-time code", secret="totp", kind="totp")
        for u in lg.get("uris") or []:
            row("Website", u.get("uri"), kind="url")
    elif t == 3:
        c = i.get("card") or {}
        row("Cardholder", c.get("cardholderName"))
        row("Brand", c.get("brand"))
        if c.get("number"):
            row("Number", "•••• " + str(c["number"])[-4:], secret="cardNumber")
        if c.get("expMonth") or c.get("expYear"):
            row("Expires", "%s / %s" % (c.get("expMonth") or "--", c.get("expYear") or "----"))
        if c.get("code"):
            row("Security code", secret="cardCode")
    elif t == 4:
        d = i.get("identity") or {}
        name = " ".join(x for x in [d.get("title"), d.get("firstName"), d.get("middleName"), d.get("lastName")] if x)
        row("Name", name)
        for key, label in [("username", "Username"), ("company", "Company"), ("email", "Email"), ("phone", "Phone")]:
            row(label, d.get(key))
        addr = ", ".join(x for x in [d.get("address1"), d.get("address2"), d.get("address3"), d.get("city"),
                                      d.get("state"), d.get("postalCode"), d.get("country")] if x)
        row("Address", addr)
        for key, label in [("ssn", "Social security number"), ("passportNumber", "Passport"), ("licenseNumber", "License")]:
            if d.get(key):
                row(label, secret="identity:" + key)
    elif t == 5:
        k = i.get("sshKey") or {}
        row("Public key", k.get("publicKey"))
        row("Fingerprint", k.get("keyFingerprint"))
        if k.get("privateKey"):
            row("Private key", secret="sshPrivate")
    for f in i.get("fields") or []:
        ft = f.get("type")
        if ft == 1:
            row(f.get("name") or "Hidden", secret="field:" + (f.get("name") or ""))
        elif ft == 2:
            row(f.get("name") or "Field", "Yes" if str(f.get("value")).lower() == "true" else "No")
        elif ft == 0:
            row(f.get("name") or "Field", f.get("value"))
    return out


def secret(i, field):
    if field == "cardNumber":
        return (i.get("card") or {}).get("number") or ""
    if field == "cardCode":
        return (i.get("card") or {}).get("code") or ""
    if field == "sshPrivate":
        return (i.get("sshKey") or {}).get("privateKey") or ""
    if field.startswith("identity:"):
        return (i.get("identity") or {}).get(field[9:]) or ""
    if field.startswith("field:"):
        for f in i.get("fields") or []:
            if (f.get("name") or "") == field[6:]:
                return f.get("value") or ""
    return ""


def vault():
    # Both at once, straight from pipes: the raw lists hold every secret, so they never touch disk.
    pf = subprocess.Popen(["bw", "list", "folders"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    pi = subprocess.Popen(["bw", "list", "items"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    items_raw = pi.communicate()[0]
    folders_raw = pf.communicate()[0]
    if pi.returncode != 0:
        sys.exit(1)
    try:
        items, folders = json.loads(items_raw), json.loads(folders_raw or b"[]")
    except ValueError:
        sys.exit(1)
    del items_raw
    out = {"folders": [{"id": f.get("id") or "", "name": clean(f.get("name"))} for f in folders], "items": []}
    for i in items:
        out["items"].append({"id": i["id"], "type": TYPES.get(i.get("type"), "other"), "name": clean(i.get("name")),
                             "subtitle": clean(subtitle(i)), "folder": i.get("folderId") or "",
                             "favorite": bool(i.get("favorite")), "reprompt": i.get("reprompt") == 1,
                             "detail": show(i)})
    print(json.dumps(out))


def main():
    verb = sys.argv[1] if len(sys.argv) > 1 else ""
    if verb == "vault":
        vault()
        return
    try:
        data = json.load(sys.stdin)
    except ValueError:
        sys.exit(1)
    if verb == "folders":
        for f in data:
            print("%s\t%s" % (f.get("id") or "", clean(f.get("name"))))
    elif verb == "items":
        for i in data:
            print("\t".join([i["id"], TYPES.get(i.get("type"), "other"), clean(i.get("name")), clean(subtitle(i)),
                             i.get("folderId") or "", "1" if i.get("favorite") else "0",
                             "1" if i.get("reprompt") == 1 else "0"]))
    elif verb == "show":
        print(json.dumps(show(data)))
    elif verb == "secret" and len(sys.argv) > 2:
        sys.stdout.write(secret(data, sys.argv[2]))
    else:
        sys.exit(2)


if __name__ == "__main__":
    main()
