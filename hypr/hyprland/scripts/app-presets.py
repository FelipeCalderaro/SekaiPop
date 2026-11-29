#!/usr/bin/env python3
# Moved into the shell: sekaipop/scripts/layouts/app-presets.py (the dock's Layouts tool uses it).
import os
import sys

target = os.path.expanduser("~/.config/quickshell/%s/scripts/layouts/app-presets.py" % os.environ.get("qsConfig", "sekaipop"))
os.execvp("python3", ["python3", target] + sys.argv[1:])
