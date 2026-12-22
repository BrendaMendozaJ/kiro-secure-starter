#!/usr/bin/env bash
# Tests the "Use the kit in your project" instructions of the README, as a student would follow them.
# It extracts the copy commands from the README (the bash block that sets PROJECT=), runs them
# against temporary projects, and checks the copied checks with scripts/check.sh.
# Needs bandit, Semgrep and gitleaks. Needs no network (the test projects have no dependency files).
#
# Usage: bash scripts/test-student-install.sh [README.md ...]   (default: README.md and README.es.md)
# Exit codes: 0 all passed, 1 a test failed, 2 a tool is missing or the commands could not be extracted.
set -u
KIT="$(cd "$(dirname "$0")/.." && pwd -P)"
export PATH="$HOME/.local/bin:$HOME/.local/share/kss-venv/bin:$PATH:$HOME/.local/share/kss-semgrep-venv/bin"
if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  exit 0
fi
for tool in bandit semgrep gitleaks python3; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Missing tool: $tool. See README, Installation." >&2; exit 2; }
done
[ $# -eq 0 ] && set -- README.md README.es.md

W="$(mktemp -d)" || exit 2
trap 'rm -rf "$W"' EXIT
pass=0; fail=0
t() { # $1 = name, $2 = status (0 = pass)
  if [ "$2" -eq 0 ]; then echo "  [PASS] $1"; pass=$((pass + 1)); else echo "  [FAIL] $1"; fail=$((fail + 1)); fi
}

# The first ```bash block that sets PROJECT=, without the PROJECT= line itself.
extract() {
  awk '/^```bash/ {inb=1; buf=""; next}
       /^```/ {if (inb && buf ~ /(^|\n)PROJECT=/) {printf "%s", buf; exit} inb=0; next}
       inb {buf = buf $0 "\n"}' "$1" | grep -v '^PROJECT='
}

check() { # $1 = project dir; sets OUT and RC. Runs the COPIED check.sh, as the student would.
  OUT="$(cd "$1" && KSS_STATE_DIR="$W/state" bash scripts/check.sh 2>&1)"; RC=$?
}

for readme in "$@"; do
  case "$readme" in /*) file="$readme" ;; *) file="$KIT/$readme" ;; esac
  echo "== $readme"
  cmds="$(extract "$file")"
  if [ -z "$cmds" ]; then echo "  Could not extract the copy commands from $readme" >&2; exit 2; fi
  echo "$cmds" | sed 's/^/  | /'
  echo "$cmds" | grep -q 'scripts/rules'; t "copy commands include scripts/rules" $?

  tag="$(basename "$readme" .md)"
  newproj() { # $1 = name: runs the README commands from the kit folder into a new project
    P="$W/$tag-$1"; mkdir -p "$P"
    ( cd "$KIT" && PROJECT="$P" bash -e -c "$cmds" ) >"$W/copy.log" 2>&1 || { cat "$W/copy.log"; return 1; }
  }

  # 1. Copy result: the rules are there, the kit's unsafe examples are not
  newproj copy; t "README commands ran without error" $?
  [ -f "$P/scripts/install-git-hook.sh" ] && [ -f "$P/scripts/hooks/pre-commit.sh" ] && [ -f "$P/scripts/rules/javascript.yml" ] && [ -f "$P/scripts/check.sh" ] && [ -f "$P/scripts/hooks/lib.sh" ] && [ -f "$P/.semgrepignore" ]
  t "rules, hooks, check.sh and .semgrepignore were copied" $?
  [ -z "$(find "$P" -name 'javascript.js' -o -name 'javascript.ts' | head -1)" ] && [ ! -e "$P/tests" ]
  t "no unsafe example files were copied" $?

  # 2. Clean Python + JS project
  newproj clean
  mkdir -p "$P/scripts" "$P/tests"
  printf 'print("hello")\n' > "$P/app.py"
  printf 'def test_ok():\n    return 1 + 1\n' > "$P/tests/test_app.py"
  printf 'const { execFile } = require("child_process");\nexecFile("ls", ["-l"], () => {});\n' > "$P/app.js"
  printf 'console.log("build");\n' > "$P/scripts/build.js"
  printf 'const el = document.body;\nel.textContent = location.hash;\n' > "$P/tests/app.test.js"
  check "$P"
  echo "$OUT" | sed 's/^/    /' | grep -v '^    Note:'
  [ "$RC" -eq 0 ]; t "clean Python + JS project: exit 0 (got $RC)" $?

  # 3. Insecure JavaScript in the root, in scripts/ and in tests/
  newproj js
  mkdir -p "$P/scripts" "$P/tests"
  printf 'eval(req.query.x);\n' > "$P/app.js"
  printf 'const child_process = require("child_process");\nchild_process.exec("ls " + process.argv[2]);\n' > "$P/scripts/build.js"
  printf 'el.innerHTML = location.hash;\n' > "$P/tests/app.test.js"
  check "$P"
  echo "$OUT" | sed 's/^/    /' | grep -v '^    Note:'
  [ "$RC" -eq 1 ]; t "insecure JS: exit 1 (got $RC)" $?
  echo "$OUT" | grep -q 'kss-js-eval app\.js:1'; t "reported: app.js (root)" $?
  echo "$OUT" | grep -q 'kss-js-child-process-dynamic-command scripts/build\.js:2'; t "reported: scripts/build.js" $?
  echo "$OUT" | grep -q 'kss-js-innerhtml-dynamic tests/app\.test\.js:1'; t "reported: tests/app.test.js" $?

  # 4. Insecure Python
  newproj py
  mkdir -p "$P/tests"
  printf 'x = eval(input())\n' > "$P/app.py"
  printf 'y = eval(input())\n' > "$P/tests/test_app.py"
  check "$P"
  echo "$OUT" | sed 's/^/    /' | grep -v '^    Note:'
  [ "$RC" -eq 1 ]; t "insecure Python: exit 1 (got $RC)" $?
  echo "$OUT" | grep -q 'B307.*app\.py:1'; t "reported: app.py (root)" $?
  echo "$OUT" | grep -q 'B307.*tests/test_app\.py:1'; t "reported: tests/test_app.py" $?
done

echo
echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
