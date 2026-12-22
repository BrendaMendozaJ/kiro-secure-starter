#!/usr/bin/env bash
# Tests the npm audit isolation, the "package.json without lockfile" noise rule and the
# optional git pre-commit hook. Everything runs in temporary folders and temporary git repos;
# this repo is not touched. Needs bandit, Semgrep, gitleaks, python3, npm and internet
# (npm audit must find lodash 4.17.15). The no-network cases use "unshare -rn".
#
# Usage: bash scripts/test-hooks.sh [A|B]   (A = part A only, B = pre-commit only, default: both)
# Set KSS_TEST_LIB=/path/to/lib.sh to run part A against another copy of lib.sh.
# Exit codes: 0 all passed, 1 a test failed, 2 a tool is missing.
set -u
KIT="$(cd "$(dirname "$0")/.." && pwd -P)"
export PATH="$HOME/.local/bin:$HOME/.local/share/kss-venv/bin:$PATH:$HOME/.local/share/kss-semgrep-venv/bin"
if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  exit 0
fi
SEL="${1:-all}"
for tool in bandit semgrep gitleaks python3 npm git; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Missing tool: $tool. See README, Installation." >&2; exit 2; }
done
LIB="${KSS_TEST_LIB:-$KIT/scripts/hooks/lib.sh}"
W="$(mktemp -d)" || exit 2
SRV=""
trap '[ -n "$SRV" ] && kill "$SRV" 2>/dev/null; rm -rf "$W"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
pass=0; fail=0; skipped=0
t() { if [ "$2" -eq 0 ]; then echo "  [PASS] $1"; pass=$((pass + 1)); else echo "  [FAIL] $1"; fail=$((fail + 1)); fi; }
show() { printf '%s\n' "$OUT" | head -n "${1:-12}" | cut -c1-200 | sed 's/^/      | /'; }
has() { printf '%s' "$OUT" | grep -qF -- "$1"; }

lodash_project() { # $1 = dir: package.json and package-lock.json with lodash 4.17.15
  mkdir -p "$1"
  printf '{"name":"kss-probe","version":"1.0.0","private":true,"dependencies":{"lodash":"4.17.15"}}\n' > "$1/package.json"
  printf '{"name":"kss-probe","version":"1.0.0","lockfileVersion":3,"requires":true,"packages":{"":{"name":"kss-probe","version":"1.0.0","dependencies":{"lodash":"4.17.15"}},"node_modules/lodash":{"version":"4.17.15","resolved":"https://registry.npmjs.org/lodash/-/lodash-4.17.15.tgz"}}}\n' > "$1/package-lock.json"
}
npm_fn() { # $1 = project dir, $2 = changed|all: runs run_npm_deps from LIB; sets OUT
  OUT="$(KSS_STATE_DIR="$W/state" bash -c '. "$1"; ROOT="$2"; cd "$ROOT"; run_npm_deps "$3"; echo "STATUS=$STATUS NOT_AUDITED=$NOT_AUDITED"; printf "%s\n" "$DETAIL"' _ "$LIB" "$1" "$2" 2>&1)"
}

# ============================================================== PART A
if [ "$SEL" = all ] || [ "$SEL" = A ]; then
  echo "== A1. A project .npmrc must not redirect npm audit"
  PORT="$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')"
  SECRET="$(python3 -c 'import secrets;print(secrets.token_hex(8))')"
  mkdir -p "$W/empty"
  python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$W/empty" >"$W/srv.log" 2>&1 &
  SRV=$!
  sleep 1
  P="$W/a1"; lodash_project "$P"
  printf 'registry=http://127.0.0.1:%s/${KSS_TEST_SECRET}/\n' "$PORT" > "$P/.npmrc"
  # Control: plain npm audit in the project folder DOES leak, so the test setup is valid.
  ( cd "$P" && KSS_TEST_SECRET="$SECRET" npm_config_fetch_retries=0 NPM_CONFIG_UPDATE_NOTIFIER=false \
      timeout 60 npm audit --package-lock-only --json >/dev/null 2>&1 )
  grep -q "$SECRET" "$W/srv.log"; t "control: plain npm audit sent the secret to the local server" $?
  : > "$W/srv.log"
  OUT="$(cd "$P" && KSS_TEST_SECRET="$SECRET" KSS_STATE_DIR="$W/state" bash -c '. "$1"; ROOT="$2"; cd "$ROOT"; run_npm_deps all; echo "STATUS=$STATUS"; printf "%s\n" "$DETAIL"' _ "$LIB" "$P" 2>&1)"
  show 6
  [ ! -s "$W/srv.log" ]; t "run_npm_deps: the local server received no request" $?
  has "STATUS=findings" && has "lodash"; t "run_npm_deps: lodash 4.17.15 still found" $?
  python3 -c 'import urllib.request,sys;urllib.request.urlopen("http://127.0.0.1:%s/control" % sys.argv[1])' "$PORT" 2>/dev/null
  grep -q control "$W/srv.log"; t "control: the server log does record requests" $?
  kill "$SRV" 2>/dev/null; SRV=""

  echo "== A2. package.json without lockfile: once in hook mode, always in check.sh"
  P="$W/a2"; mkdir -p "$P"
  printf '{"name":"nolock","version":"1.0.0","private":true}\n' > "$P/package.json"
  npm_fn "$P" changed; has "NOT AUDITED (no package-lock.json)"; t "hook mode, 1st run: reported" $?
  npm_fn "$P" changed; show 3; has "STATUS=ok" && ! has "NOT AUDITED"; t "hook mode, 2nd run: silent (ok)" $?
  npm_fn "$P" changed; has "STATUS=ok"; t "hook mode, 3rd run: still silent" $?
  printf '{"name":"nolock","version":"1.0.1","private":true}\n' > "$P/package.json"
  npm_fn "$P" changed; has "NOT AUDITED (no package-lock.json)"; t "hook mode after package.json changed: reported again" $?
  npm_fn "$P" changed; has "STATUS=ok"; t "hook mode, next run: silent again" $?
  npm_fn "$P" all; has "NOT AUDITED (no package-lock.json)"; t "run_npm_deps all: reported" $?
  npm_fn "$P" all; has "NOT AUDITED (no package-lock.json)"; t "run_npm_deps all, again: reported again" $?
  OUT="$(KSS_STATE_DIR="$W/state" bash "$KIT/scripts/check.sh" "$P" 2>&1)"; RC=$?
  show 8
  [ "$RC" -eq 2 ] && has "NOT AUDITED (no package-lock.json)"; t "check.sh after the hook ran: reports it, exit 2 (got $RC)" $?
  OUT="$(KSS_STATE_DIR="$W/state" bash "$KIT/scripts/check.sh" "$P" 2>&1)"; RC=$?
  [ "$RC" -eq 2 ] && has "NOT AUDITED (no package-lock.json)"; t "check.sh again: reports it again" $?
fi

# ============================================================== PART B
if [ "$SEL" = all ] || [ "$SEL" = B ]; then
  echo "== B. git pre-commit hook"
  TOK="ghp_$(python3 -c 'import secrets,string;a=string.ascii_letters+string.digits;print("".join(secrets.choice(a) for _ in range(36)))')"
  NONET=0; unshare -rn true 2>/dev/null && NONET=1
  mkrepo() { # $1 = name, $2 = "noinstall" to skip the installer. Sets R. Installs the COPIED kit files.
    R="$W/repo-$1"; mkdir -p "$R/scripts"
    git -C "$R" init -q -b main
    git -C "$R" config user.name t; git -C "$R" config user.email t@example.com; git -C "$R" config commit.gpgsign false
    printf 'scripts/\n.semgrepignore\n' >> "$R/.git/info/exclude"
    cp -r "$KIT/scripts/hooks" "$KIT/scripts/rules" "$KIT/scripts/check.sh" "$KIT/scripts/install-git-hook.sh" "$R/scripts/"
    cp "$KIT/.semgrepignore" "$R/"
    [ "${2:-}" = noinstall ] || bash "$R/scripts/install-git-hook.sh" "$R" >/dev/null
  }
  base() { printf 'notes\n' > "$R/README.md"; git -C "$R" add README.md; git -C "$R" commit -q --no-verify -m base; }
  heads() { git -C "$R" rev-list --count HEAD 2>/dev/null || echo 0; }
  commit() { # runs git commit in $R; sets OUT and RC. Extra args go to git commit.
    OUT="$(cd "$R" && git commit -q -m x "$@" 2>&1)"; RC=$?
  }
  w() { printf '%s' "$2" > "$R/$1"; }   # w FILE CONTENT

  echo " -- first commit (no HEAD), clean Python + JS, then a second clean commit"
  mkrepo first; w app.py $'print("hello")\n'; w app.js $'const { execFile } = require("child_process");\nexecFile("ls", ["-l"], () => {});\n'
  git -C "$R" add app.py app.js; commit; show 6
  [ "$RC" -eq 0 ] && [ "$(heads)" = 1 ]; t "first commit allowed (exit $RC)" $?
  has "[SKIP]     Dependencies"; t "no manifest staged: dependencies skipped" $?
  w app.py $'print("hello again")\n'; git -C "$R" add app.py; commit
  [ "$RC" -eq 0 ] && [ "$(heads)" = 2 ]; t "second clean commit allowed" $?

  echo " -- secret"
  mkrepo secret; base; w config.txt "token = \"$TOK\""$'\n'; git -C "$R" add config.txt; commit; show 8
  [ "$RC" -eq 1 ] && [ "$(heads)" = 1 ] && has "BLOCKED]  Secrets"; t "secret blocks the commit" $?
  ! has "$TOK"; t "the secret value is not printed" $?
  mkrepo envfile; base; printf '.env\n' > "$R/.gitignore"; w .env "token = \"$TOK\""$'\n'
  git -C "$R" add .gitignore; git -C "$R" add -f .env; commit
  [ "$RC" -eq 1 ] && has "BLOCKED]  Secrets"; t "secret in a git-ignored file that was force-added blocks" $?

  echo " -- insecure Python / JavaScript"
  mkrepo py; base; w app.py $'x = eval(input())\n'; git -C "$R" add app.py; commit; show 8
  [ "$RC" -eq 1 ] && has "B307" && [ "$(heads)" = 1 ]; t "insecure Python blocks (B307)" $?
  mkrepo js; base; w app.js $'eval(req.query.x);\n'; git -C "$R" add app.js; commit; show 8
  [ "$RC" -eq 1 ] && has "kss-js-eval" && [ "$(heads)" = 1 ]; t "insecure JavaScript blocks (kss-js-eval)" $?
  mkrepo tamper; base; : > "$R/scripts/rules/javascript.yml"; git -C "$R" add -f scripts/rules/javascript.yml
  cp "$KIT/scripts/rules/javascript.yml" "$R/scripts/rules/javascript.yml"
  [ "$(git -C "$R" show :scripts/rules/javascript.yml | wc -c)" -eq 0 ]; t "setup: the staged rules file is empty" $?
  w app.js $'eval(req.query.x);\n'; git -C "$R" add app.js; commit
  [ "$RC" -eq 1 ] && has "kss-js-eval"; t "staged (empty) copy of the rules is ignored; installed rules used" $?

  echo " -- staged content, not the working tree"
  mkrepo idx; base; w app.py $'x = eval(input())\n'; git -C "$R" add app.py; w app.py $'print("fixed on disk only")\n'; commit; show 6
  [ "$RC" -eq 1 ] && has "B307"; t "fixed on disk but insecure in the index: blocked" $?
  mkrepo idx2; base; w app.py $'print("clean")\n'; git -C "$R" add app.py; w app.py $'x = eval(input())\n'; commit
  [ "$RC" -eq 0 ]; t "insecure on disk but clean in the index: allowed (exit $RC)" $?
  mkrepo all; base; w app.py $'print("clean")\n'; git -C "$R" add app.py; git -C "$R" commit -q --no-verify -m a
  w app.py $'x = eval(input())\n'; commit -a
  [ "$RC" -eq 1 ] && has "B307"; t "git commit -a (temporary index): blocked" $?

  echo " -- deleted file, names with spaces"
  mkrepo del; base; w app.py $'x = eval(input())\n'; git -C "$R" add app.py; git -C "$R" commit -q --no-verify -m bad
  git -C "$R" rm -q app.py; commit; show 6
  [ "$RC" -eq 0 ] && [ "$(heads)" = 3 ]; t "commit that deletes the insecure file: allowed (exit $RC)" $?
  mkrepo sp1; base; w "my app.py" $'x = eval(input())\n'; git -C "$R" add "my app.py"; commit; show 6
  [ "$RC" -eq 1 ] && has "my app.py"; t "insecure file with a space in its name: blocked and named" $?
  mkrepo sp2; base; mkdir -p "$R/dir with space"; w "dir with space/my file.py" $'print("ok")\n'; git -C "$R" add -A; commit
  [ "$RC" -eq 0 ]; t "clean file with spaces in folder and name: allowed" $?

  echo " -- dependencies"
  mkrepo dep1; base; lodash_project "$R"; git -C "$R" add package.json package-lock.json; commit; show 8
  [ "$RC" -eq 1 ] && has "lodash" && has "BLOCKED]  Dependencies"; t "staged lockfile with lodash 4.17.15: blocked" $?
  if [ "$NONET" -eq 1 ]; then
    mkrepo dep2; base; lodash_project "$R"; git -C "$R" add package.json package-lock.json
    OUT="$(cd "$R" && unshare -rn git commit -q -m x 2>&1)"; RC=$?; show 8
    [ "$RC" -eq 0 ] && has "WARNING" && has "NOT AUDITED"; t "no network, manifest staged: warns, commit allowed (exit $RC)" $?
    w app.py $'print("change")\n'; git -C "$R" add app.py
    OUT="$(cd "$R" && unshare -rn git commit -q -m y 2>&1)"; RC=$?; show 6
    [ "$RC" -eq 0 ] && ! has "WARNING" && has "[SKIP]     Dependencies"; t "no network, no manifest staged: no audit, no warning" $?
  else
    echo "  [SKIP] unshare -rn not available: no-network cases not run"; skipped=$((skipped + 2))
  fi

  echo " -- missing tools"
  mkrepo tools; base; w app.py $'print("clean")\n'; git -C "$R" add app.py
  OUT="$(cd "$R" && PATH=/usr/bin:/bin HOME="$W/nohome" git commit -q -m x 2>&1)"; RC=$?; show 14
  [ "$RC" -eq 1 ] && has "gitleaks is not installed" && has "bandit is not installed"; t "gitleaks and bandit missing: blocked" $?
  has "Install gitleaks" && has "Install bandit"; t "the message has install steps" $?

  echo " -- installer"
  mkrepo ex noinstall; printf '#!/bin/sh\necho mine\n' > "$R/.git/hooks/pre-commit"; chmod 755 "$R/.git/hooks/pre-commit"
  before="$(cksum < "$R/.git/hooks/pre-commit")"
  OUT="$(bash "$R/scripts/install-git-hook.sh" "$R" 2>&1)"; RC=$?; show 4
  [ "$RC" -eq 1 ] && [ "$before" = "$(cksum < "$R/.git/hooks/pre-commit")" ]; t "existing hook is not overwritten" $?
  mkrepo again; OUT="$(bash "$R/scripts/install-git-hook.sh" "$R" 2>&1)"; RC=$?
  [ "$RC" -eq 0 ] && has "Already installed"; t "second install is a no-op" $?
  mkrepo hp noinstall; git -C "$R" config core.hooksPath .githooks; bash "$R/scripts/install-git-hook.sh" "$R" >/dev/null
  [ -x "$R/.githooks/pre-commit" ] && [ ! -e "$R/.git/hooks/pre-commit" ]; t "core.hooksPath is respected" $?
  base; w app.py $'x = eval(input())\n'; git -C "$R" add app.py; commit
  [ "$RC" -eq 1 ] && has "B307"; t "the hook in core.hooksPath blocks" $?
  mkrepo nv; base; w app.py $'x = eval(input())\n'; git -C "$R" add app.py; commit --no-verify
  [ "$RC" -eq 0 ]; t "--no-verify skips the hook (documented)" $?
fi

echo
echo "RESULT: $pass passed, $fail failed, $skipped skipped"
[ "$fail" -eq 0 ]
