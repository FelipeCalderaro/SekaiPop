#!/bin/sh
# Every test, one command (run from anywhere):
#
#   sh sekaipop/tests/run.sh            all of them
#   sh sekaipop/tests/run.sh lyrics     only tests whose path contains "lyrics"
#   sh sekaipop/tests/run.sh -q         only failures and the total
#
# Node *_test.js / *_unit.js (the Lua ones run through their .js), Python *_test.py, and the
# suite scripts (analyzer-test/run-tests.sh, plugin-widgets-test/run.sh). Exit 1 if any fails.
# A suite whose tools aren't installed (qmltestrunner, aubio...) says so and is skipped.

cd "$(dirname "$0")/.." || exit 2
quiet=0; filter=""
for a in "$@"; do case "$a" in -q) quiet=1 ;; *) filter="$a" ;; esac; done

pass=0; fail=0; skip=0; failed=""
run() {   # name, command...
    name="$1"; shift
    case "$name" in *"$filter"*) ;; *) return ;; esac
    out=$("$@" 2>&1); code=$?
    if [ "$code" = 77 ]; then
        skip=$((skip + 1)); [ "$quiet" = 1 ] || printf '  skip  %s\n' "$name"
    elif [ "$code" = 0 ]; then
        pass=$((pass + 1)); [ "$quiet" = 1 ] || printf '  ok    %s\n' "$name"
    else
        fail=$((fail + 1)); failed="$failed $name"
        printf '  FAIL  %s\n' "$name"
        printf '%s\n' "$out" | grep -E "Error|FAIL|assert|Traceback" | grep -v "^    at " | head -4 | sed 's/^/          /'
    fi
}

for f in tests/*/*_test.js tests/*/*_unit.js; do
    case "$f" in tests/analyzer-test/chart_test.js) continue ;; esac   # a helper of run-tests.sh (takes a file)
    run "$f" node "$f"
done
for f in tests/*/*_test.py; do
    run "$f" python3 -B "$f"
done
need() { for t in "$@"; do command -v "$t" >/dev/null 2>&1 || return 1; done; }
suite() {   # name, tools..., -- script
    name="$1"; shift; tools=""
    while [ "$1" != "--" ]; do tools="$tools $1"; shift; done; shift
    if need $tools; then run "$name" sh "$@"; else run "$name" sh -c 'exit 77'; fi
}
suite tests/analyzer-test/run-tests.sh python3 node -- tests/analyzer-test/run-tests.sh
suite tests/plugin-widgets-test/run.sh qmltestrunner qml python3 -- tests/plugin-widgets-test/run.sh
find tests scripts -name __pycache__ -type d -exec rm -rf {} + 2>/dev/null

printf '\n%s passed, %s failed, %s skipped\n' "$pass" "$fail" "$skip"
[ "$fail" = 0 ] || { printf 'failed:%s\n' "$failed"; exit 1; }
