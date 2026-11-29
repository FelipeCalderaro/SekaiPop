#!/usr/bin/env python3
"""Shapes rbw's JSON for the vault screen (rbw.sh browse verbs; protocol in providers/README.md).

    rbw-view.py vault  < rbw list --raw         {"folders": [...], "items": [...]} (no details:
                                                 rbw's agent answers `show` quickly)
    rbw-view.py show   < rbw get --raw <id>      one item's details, every secret left OUT
    rbw-view.py secret <field> < rbw get --raw   one secret (cardNumber, cardCode, sshPrivate,
                                                 identity:<key>, field:<name>)

rbw's `get --raw` has no type key: `data` is the bare body of the entry's kind (Login: username /
password / totp / uris; Card: number / code...; Identity: first_name...; SshKey: private_key...;
a note: null). rbw names folders, it has no folder ids: the name is the id here.
"""
import json
import sys

LIST_TYPES = {"Login": "login", "Note": "note", "Card": "card", "Identity": "identity", "SSH Key": "ssh"}


def clean(s):
    return str(s or "").replace("\t", " ").replace("\n", " ").strip()


def kind(data):
    if not isinstance(data, dict):
        return "note"
    if "password" in data or "uris" in data:
        return "login"
    if "number" in data or "cardholder_name" in data:
        return "card"
    if "first_name" in data or "passport_number" in data:
        return "identity"
    if "private_key" in data or "fingerprint" in data:
        return "ssh"
    return "other"


def vault(items):
    folders = sorted({i.get("folder") for i in items if i.get("folder")})
    out = {"folders": [{"id": f, "name": clean(f)} for f in folders], "items": []}
    for i in items:
        t = LIST_TYPES.get(i.get("type") or "", "other")
        out["items"].append({"id": i["id"], "type": t, "name": clean(i.get("name")),
                             "subtitle": clean(i.get("user")) if t == "login" else "",
                             "folder": i.get("folder") or "", "favorite": False, "reprompt": False})
    return out


def show(e):
    d = e.get("data")
    t = kind(d)
    d = d if isinstance(d, dict) else {}
    out = {"id": e.get("id"), "type": t, "name": e.get("name") or "", "folder": e.get("folder") or "",
           "favorite": False, "reprompt": False, "notes": e.get("notes") or "", "revised": "", "rows": []}
    rows = out["rows"]

    def row(label, value=None, secret=None, kind="text"):
        if value or secret:
            rows.append({"label": label, "value": str(value or ""), "secret": secret or "", "kind": kind})

    if t == "login":
        row("Username", d.get("username"))
        if d.get("password"):
            row("Password", secret="password")
        if d.get("totp"):
            row("One-time code", secret="totp", kind="totp")
        for u in d.get("uris") or []:
            row("Website", u.get("uri") if isinstance(u, dict) else u, kind="url")
    elif t == "card":
        row("Cardholder", d.get("cardholder_name"))
        row("Brand", d.get("brand"))
        if d.get("number"):
            row("Number", "•••• " + str(d["number"])[-4:], secret="cardNumber")
        if d.get("exp_month") or d.get("exp_year"):
            row("Expires", "%s / %s" % (d.get("exp_month") or "--", d.get("exp_year") or "----"))
        if d.get("code"):
            row("Security code", secret="cardCode")
    elif t == "identity":
        row("Name", " ".join(x for x in [d.get("title"), d.get("first_name"), d.get("middle_name"), d.get("last_name")] if x))
        for key, label in [("username", "Username"), ("email", "Email"), ("phone", "Phone")]:
            row(label, d.get(key))
        row("Address", ", ".join(x for x in [d.get("address1"), d.get("address2"), d.get("address3"), d.get("city"),
                                             d.get("state"), d.get("postal_code"), d.get("country")] if x))
        for key, label in [("ssn", "Social security number"), ("passport_number", "Passport"), ("license_number", "License")]:
            if d.get(key):
                row(label, secret="identity:" + key)
    elif t == "ssh":
        row("Public key", d.get("public_key"))
        row("Fingerprint", d.get("fingerprint"))
        if d.get("private_key"):
            row("Private key", secret="sshPrivate")
    for f in e.get("fields") or []:
        ft = f.get("type")
        if ft == "hidden":
            row(f.get("name") or "Hidden", secret="field:" + (f.get("name") or ""))
        elif ft == "boolean":
            row(f.get("name") or "Field", "Yes" if str(f.get("value")).lower() == "true" else "No")
        elif ft in ("text", None) and f.get("value"):
            row(f.get("name") or "Field", f.get("value"))
    return out


def secret(e, field):
    d = e.get("data") if isinstance(e.get("data"), dict) else {}
    if field == "cardNumber":
        return d.get("number") or ""
    if field == "cardCode":
        return d.get("code") or ""
    if field == "sshPrivate":
        return d.get("private_key") or ""
    if field.startswith("identity:"):
        return d.get(field[9:]) or ""
    if field.startswith("field:"):
        for f in e.get("fields") or []:
            if (f.get("name") or "") == field[6:]:
                return f.get("value") or ""
    return ""


def main():
    verb = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        data = json.load(sys.stdin)
    except ValueError:
        sys.exit(1)
    if verb == "vault":
        print(json.dumps(vault(data)))
    elif verb == "show":
        print(json.dumps(show(data)))
    elif verb == "secret" and len(sys.argv) > 2:
        sys.stdout.write(secret(data, sys.argv[2]))
    else:
        sys.exit(2)


if __name__ == "__main__":
    main()
