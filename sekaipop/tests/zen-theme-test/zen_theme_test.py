#!/usr/bin/env python3
"""python3 -B tests/zen-theme-test/zen_theme_test.py   (run from the sekaipop folder)

scripts/theming/zen-theme.py (the "zen" App colours target), through app-theme.sh, in a throwaway
Zen folder (SEKAIPOP_ZEN_ROOTS): apply writes our css, one @import block at the top of an existing
userChrome.css and the pref in user.js, twice gives one block; revert gives the user's files back
byte for byte and deletes files only it created; status on / off / missing.
"""
import os
import subprocess
import sys
import tempfile
import unittest

TOP = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SH = os.path.join(TOP, "scripts", "theming", "app-theme.sh")


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


class ZenTheme(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = os.path.join(self.tmp.name, "zen")
        self.a = os.path.join(self.root, "a.Default")
        self.b = os.path.join(self.root, "b.Other")
        os.makedirs(os.path.join(self.a, "chrome"))
        os.makedirs(self.b)
        with open(os.path.join(self.root, "profiles.ini"), "w") as f:
            f.write("[General]\nVersion=2\n\n[Profile0]\nName=A\nIsRelative=1\nPath=a.Default\n\n"
                    "[Profile1]\nName=B\nIsRelative=1\nPath=b.Other\nDefault=1\n\n[Install1]\nDefault=a.Default\n")
        self.mine = "#nav-bar { color: red; }\n"
        with open(os.path.join(self.a, "chrome", "userChrome.css"), "w") as f:
            f.write(self.mine)
        with open(os.path.join(self.a, "user.js"), "w") as f:
            f.write('user_pref("a", 1);')       # no final newline
        self.env = dict(os.environ, SEKAIPOP_ZEN_ROOTS=self.root, PATH="/usr/bin:/bin")

    def tearDown(self):
        self.tmp.cleanup()

    def run_sh(self, *args):
        return subprocess.run(["sh", SH, *args], env=self.env, capture_output=True, text=True)

    def test_apply_revert_status(self):
        self.assertEqual(self.run_sh("status", "zen").stdout.strip(), "off")
        cols = ["bg=#101020", "fg=#f0f0f0", "accent=#39c5bb", "surface=#202030", "ptLine=#ffffff"]
        for _ in range(2):
            r = self.run_sh("apply", "zen", *cols)
            self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.run_sh("status", "zen").stdout.strip(), "on")
        self.assertIn("zen=on", self.run_sh("status").stdout)

        for p in (self.a, self.b):
            uc = read(os.path.join(p, "chrome", "userChrome.css"))
            self.assertTrue(uc.startswith("/* sekaipop: managed block"), uc)
            self.assertEqual(uc.count("@import"), 1)
            self.assertEqual(read(os.path.join(p, "user.js")).count("legacyUserProfileCustomizations"), 1)
            c = read(os.path.join(p, "chrome", "sekaipop-zen.css"))
            self.assertIn("--zen-primary-color: #39c5bb !important", c)
            self.assertIn("--zen-main-browser-background: #101020 !important", c)
            self.assertNotIn("%(", c)
        self.assertTrue(read(os.path.join(self.a, "chrome", "userChrome.css")).endswith(self.mine))
        self.assertIn('user_pref("a", 1);\n//', read(os.path.join(self.a, "user.js")))

        self.assertEqual(self.run_sh("revert", "zen").returncode, 0)
        self.assertEqual(read(os.path.join(self.a, "chrome", "userChrome.css")), self.mine)
        self.assertEqual(read(os.path.join(self.a, "user.js")), 'user_pref("a", 1);\n')
        self.assertFalse(os.path.exists(os.path.join(self.a, "chrome", "sekaipop-zen.css")))
        self.assertFalse(os.path.exists(os.path.join(self.b, "user.js")))
        self.assertFalse(os.path.exists(os.path.join(self.b, "chrome", "userChrome.css")))
        self.assertEqual(self.run_sh("status", "zen").stdout.strip(), "off")

    def test_missing(self):
        self.env["SEKAIPOP_ZEN_ROOTS"] = os.path.join(self.tmp.name, "none")
        script = os.path.join(TOP, "scripts", "theming", "zen-theme.py")
        # an empty PATH: no zen-browser to find
        r = subprocess.run([sys.executable, "-B", script, "status"], env=dict(self.env, PATH=self.tmp.name),
                           capture_output=True, text=True)
        self.assertEqual(r.stdout.strip(), "missing")
        self.assertEqual(self.run_sh("apply", "zen", "bg=#000000").returncode, 3)


if __name__ == "__main__":
    unittest.main()
