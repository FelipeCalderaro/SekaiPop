#!/usr/bin/env python3
"""python3 tests/mcp-test/sekaipop_mcp_test.py: scripts/mcp/sekaipop-mcp.py over stdio with a stand-in `qs` that
prints its arguments: the tool list, a call's ipc command, an action passed as the function, a bad choice refused."""
import json
import os
import subprocess
import sys
import tempfile

TOP = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
with tempfile.TemporaryDirectory() as d:
    fake = os.path.join(d, "qs")
    with open(fake, "w") as f:
        # lists answer like the shell (a theme list, a preset per line); anything else echoes what it was called with
        f.write('#!/bin/sh\ncase "$*" in *"theme list") echo "vs mmj";; *"presets list") printf "First One\\nNazuna Nanakusa\\n";; *) echo "$*";; esac\n')
    os.chmod(fake, 0o755)
    msgs = [{"jsonrpc": "2.0", "id": 1, "method": "tools/list"},
            {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "theme_set", "arguments": {"id": "mmj"}}},
            {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "focus_mode", "arguments": {"action": "toggle"}}},
            {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {"name": "volume", "arguments": {"action": "rm -rf"}}},
            {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "theme_set", "arguments": {"id": "custom_nazuna_theme"}}},
            {"jsonrpc": "2.0", "id": 6, "method": "tools/call", "params": {"name": "preset_apply", "arguments": {"name": "nazuna nanakusa"}}},
            {"jsonrpc": "2.0", "method": "notifications/initialized"}]
    out = subprocess.run([sys.executable, os.path.join(TOP, "scripts/mcp/sekaipop-mcp.py")], env=dict(os.environ, SEKAIPOP_QS=fake),
                         input="\n".join(json.dumps(m) for m in msgs) + "\n", capture_output=True, text=True, timeout=30).stdout
    r = [json.loads(l) for l in out.splitlines()]
    assert len(r) == 6, r  # the notification gets no answer
    names = {t["name"] for t in r[0]["result"]["tools"]}
    assert {"theme_set", "screenshot", "windows"} <= names and not any("vault" in n or "clip" in n for n in names)
    assert r[1]["result"]["content"][0]["text"] == "-c sekaipop ipc call theme set mmj"
    assert r[2]["result"]["content"][0]["text"] == "-c sekaipop ipc call focus toggle"
    assert r[3]["result"]["isError"] and "must be one of" in r[3]["result"]["content"][0]["text"]
    assert r[4]["result"]["isError"] and "there are: vs, mmj" in r[4]["result"]["content"][0]["text"]  # no silent "ok"
    assert r[5]["result"]["content"][0]["text"] == "-c sekaipop ipc call presets apply Nazuna Nanakusa"  # its real name
print("sekaipop-mcp: ok")
