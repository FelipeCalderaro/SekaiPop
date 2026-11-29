#!/bin/sh

# The browser bridge for SekaiPop Fill (docs/PASSWORDS.md, "In the browser"): lets the browser
# extension in ./extension ask the password phone for a site's login.
#
#   install.sh host [--chromium-id <id>]   register the native host (sekaipop_fill) with the
#                                          Firefox family: Firefox, Zen, LibreWolf; and with
#                                          Chromium / Chrome / Brave / Vivaldi when you give the
#                                          extension's id (chrome://extensions shows it)
#   install.sh pack [firefox|chromium]     an .xpi to install or sign (Firefox family), or an
#                                          unpacked folder to "Load unpacked" (Chromium family)
#   install.sh sign                        sign the .xpi for yourself on addons.mozilla.org
#                                          (unlisted, free) so release Firefox / Zen keep it:
#                                          needs WEB_EXT_API_KEY / WEB_EXT_API_SECRET (AMO >
#                                          Developer Hub > API keys) and npx (nodejs)
#   install.sh status | remove

here=$(cd "$(dirname "$0")" && pwd)
hostbin="$here/host/sekaipop_fill_host.py"
name=sekaipop_fill
out="${XDG_DATA_HOME:-$HOME/.local/share}/sekaipop/fill"

ff_dirs="$HOME/.mozilla/native-messaging-hosts
$HOME/.config/mozilla/native-messaging-hosts
$HOME/.zen/native-messaging-hosts
${XDG_CONFIG_HOME:-$HOME/.config}/zen/native-messaging-hosts
$HOME/.librewolf/native-messaging-hosts"
cr_dirs="${XDG_CONFIG_HOME:-$HOME/.config}/chromium/NativeMessagingHosts
${XDG_CONFIG_HOME:-$HOME/.config}/google-chrome/NativeMessagingHosts
${XDG_CONFIG_HOME:-$HOME/.config}/BraveSoftware/Brave-Browser/NativeMessagingHosts
${XDG_CONFIG_HOME:-$HOME/.config}/vivaldi/NativeMessagingHosts"

say() { printf '%s\n' "$*"; }

write_manifest() { # dir allowed-json-line
    mkdir -p "$1" || return
    cat > "$1/$name.json" <<JSON
{
    "name": "$name",
    "description": "SekaiPop password phone (docs/PASSWORDS.md)",
    "path": "$hostbin",
    "type": "stdio",
    $2
}
JSON
    say "  $1/$name.json"
}

case "$1" in
    host)
        chmod +x "$hostbin"
        command -v python3 >/dev/null || { say "needs python3"; exit 1; }
        say "Native host for the Firefox family:"
        printf '%s\n' "$ff_dirs" | while IFS= read -r d; do
            write_manifest "$d" '"allowed_extensions": ["fill@sekaipop"]'
        done
        if [ "$2" = "--chromium-id" ] && [ -n "$3" ]; then
            case "$3" in *[!a-p]*|"") say "that doesn't look like an extension id (32 letters a-p)"; exit 2 ;; esac
            say "Native host for the Chromium family (extension $3):"
            printf '%s\n' "$cr_dirs" | while IFS= read -r d; do
                write_manifest "$d" "\"allowed_origins\": [\"chrome-extension://$3/\"]"
            done
        fi
        say ""
        say "Next: add the extension (install.sh pack), then restart the browser once."
        ;;
    pack)
        mkdir -p "$out"
        if [ "${2:-firefox}" = chromium ]; then
            rm -rf "$out/chromium" && cp -r "$here/extension" "$out/chromium" \
                && mv "$out/chromium/manifest.chromium.json" "$out/chromium/manifest.json" || exit 1
            say "$out/chromium"
            say "chrome://extensions > Developer mode > Load unpacked > that folder; then"
            say "  sh $0 host --chromium-id <the id it shows>"
        else
            command -v zip >/dev/null 2>&1 || command -v python3 >/dev/null || { say "needs zip or python3"; exit 1; }
            rm -f "$out/sekaipop-fill.xpi"
            (cd "$here/extension" && python3 -c 'import sys,zipfile,os
z=zipfile.ZipFile(sys.argv[1],"w",zipfile.ZIP_DEFLATED)
for root,_,files in os.walk("."):
    for f in files:
        if f=="manifest.chromium.json": continue
        p=os.path.join(root,f); z.write(p,os.path.relpath(p,"."))
z.close()' "$out/sekaipop-fill.xpi") || exit 1
            say "$out/sekaipop-fill.xpi"
            say "Zen / Firefox: about:debugging#/runtime/this-firefox > Load Temporary Add-on > that file"
            say "(gone after a restart: sign it once with 'install.sh sign' to keep it)."
        fi
        ;;
    sign)
        [ -n "$WEB_EXT_API_KEY" ] && [ -n "$WEB_EXT_API_SECRET" ] || { say "set WEB_EXT_API_KEY and WEB_EXT_API_SECRET (addons.mozilla.org > Developer Hub > Manage API keys)"; exit 2; }
        command -v npx >/dev/null || { say "needs npx (nodejs)"; exit 1; }
        mkdir -p "$out/signed"
        tmp=$(mktemp -d) && cp -r "$here/extension/." "$tmp/" && rm -f "$tmp/manifest.chromium.json"
        npx --yes web-ext sign --channel=unlisted --source-dir "$tmp" --artifacts-dir "$out/signed" || exit 1
        rm -rf "$tmp"
        say "Signed: $(ls -t "$out/signed"/*.xpi | head -1)"
        say "Open it in Zen / Firefox (drag it onto a window) to install it for good."
        ;;
    status)
        printf '%s\n%s\n' "$ff_dirs" "$cr_dirs" | while IFS= read -r d; do
            [ -f "$d/$name.json" ] && say "installed: $d/$name.json"
        done
        printf '{"type":"ping"}' | python3 -c 'import sys,struct;d=sys.stdin.buffer.read();sys.stdout.buffer.write(struct.pack("=I",len(d))+d)' \
            | "$hostbin" | tail -c +5; echo
        ;;
    remove)
        printf '%s\n%s\n' "$ff_dirs" "$cr_dirs" | while IFS= read -r d; do
            [ -f "$d/$name.json" ] && rm -f "$d/$name.json" && say "removed $d/$name.json"
        done
        ;;
    *)
        sed -n '3,19p' "$0" | sed 's/^# \{0,1\}//'
        exit 2
        ;;
esac
