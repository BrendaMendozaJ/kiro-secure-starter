#!/usr/bin/env bash
# Tests the npm audit isolation, the "package.json without lockfile" noise rule and the
# optional git pre-commit hook. Everything runs in temporary folders and temporary git repos;
# this repo is not touched. Needs bandit, Semgrep, gitleaks, python3, npm and internet
# (npm audit must find lodash 4.17.15). The no-network cases use "unshare -rn".
#
# Usage: bash scripts/test-hooks.sh [A|B|C]   (A = npm audit isolation and noise, B = pre-commit hook,
#        C = long findings lists, D = pre-commit dependency comparison with HEAD only, default: all)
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
if [ "$SEL" = all ] || [ "$SEL" = B ] || [ "$SEL" = D ]; then
  echo "== B. git pre-commit hook (D = its dependency comparison)"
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

  if [ "$SEL" != D ]; then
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
  [ "$RC" -eq 0 ] && has "WARNING]  Dependencies" && has "no earlier version"; t "new lockfile with lodash 4.17.15 (no file in HEAD): warns, not blocked (see part D)" $?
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
  fi   # SEL != D

  # ---------------------------------------------------------- PART D
  echo " -- D. dependencies: block only advisories that HEAD does not have (needs internet)"
  mklock() { # $1 = dir, rest = name@version: package.json and package-lock.json with those packages
    python3 -c '
import json, sys
d = sys.argv[1]
deps = {}
pk = {"": {"name": "p", "version": "1.0.0", "dependencies": deps}}
for a in sys.argv[2:]:
    n, v = a.rsplit("@", 1)
    deps[n] = v
    pk["node_modules/" + n] = {"version": v, "resolved": "https://registry.npmjs.org/%s/-/%s-%s.tgz" % (n, n, v)}
json.dump({"name": "p", "version": "1.0.0", "lockfileVersion": 3, "requires": True, "packages": pk}, open(d + "/package-lock.json", "w"))
json.dump({"name": "p", "version": "1.0.0", "private": True, "dependencies": deps}, open(d + "/package.json", "w"))' "$@"
  }
  headcommit() { git -C "$R" add -A; git -C "$R" commit -q --no-verify -m head; }

  mkrepo d1; base; mklock "$R" lodash@4.17.15 minimist@0.0.8; headcommit
  printf '\n' >> "$R/package.json"; git -C "$R" add package.json; commit; show 8
  [ "$RC" -eq 0 ] && has "WARNING]  Dependencies" && has "All were already in HEAD" && ! has "BLOCKED"; t "unchanged vulnerabilities: warns with a summary, commit passes" $?
  has "critical" && has "high"; t "the summary is by severity" $?

  mkrepo d2; base; mklock "$R" lodash@4.17.15 minimist@0.0.8; headcommit
  mklock "$R" lodash@4.17.15; git -C "$R" add package.json package-lock.json; commit; show 8
  [ "$RC" -eq 0 ] && has "This commit fixes" && ! has "BLOCKED"; t "fewer vulnerabilities: passes and says how many were fixed" $?
  mkrepo d2b; base; mklock "$R" lodash@4.17.15; headcommit
  mklock "$R" lodash@4.17.21; git -C "$R" add package.json package-lock.json; commit; show 6
  [ "$RC" -eq 0 ] && has "fixes" && ! has "BLOCKED"; t "all fixed (lodash 4.17.21): passes" $?

  mkrepo d3; base; mklock "$R" lodash@4.17.15; headcommit
  mklock "$R" lodash@4.17.15 minimist@0.0.8; git -C "$R" add package.json package-lock.json; commit; show 10
  [ "$RC" -eq 1 ] && has "BLOCKED]  Dependencies" && has "minimist" && [ "$(heads)" = 2 ]; t "one new vulnerable package: blocked" $?
  ! printf '%s' "$OUT" | grep -q '^ *- lodash'; t "only the new advisories are listed (lodash is not)" $?
  has "already in HEAD and are not shown"; t "says how many old ones are not shown" $?

  mkrepo d4; mklock "$R" lodash@4.17.15 minimist@0.0.8; git -C "$R" add package.json package-lock.json; commit; show 10
  [ "$RC" -eq 0 ] && has "no earlier version" && has "Critical ones" && has "minimist" && [ "$(heads)" = 1 ]; t "first commit: warns, lists the critical ones, not blocked" $?

  if [ "$NONET" -eq 1 ]; then
    mkrepo d5; base; mklock "$R" lodash@4.17.15; headcommit
    mklock "$R" lodash@4.17.15 minimist@0.0.8; git -C "$R" add package.json package-lock.json
    OUT="$(cd "$R" && unshare -rn git commit -q -m x 2>&1)"; RC=$?; show 8
    [ "$RC" -eq 0 ] && has "WARNING]  Dependencies could not be fully audited" && ! has "BLOCKED"; t "no network: warns, not blocked" $?
  else
    echo "  [SKIP] unshare -rn not available"; skipped=$((skipped + 1))
  fi

  # HEAD audit fails, staged audit works: a stand-in npm answers only for locks that contain "zz-marker".
  mkdir -p "$W/fakebin2"
  printf '#!/bin/sh\nif grep -q zz-marker package-lock.json; then cat "$KSS_FAKE_AUDIT"; else echo "{\\"error\\":{\\"code\\":\\"ENOTFOUND\\",\\"summary\\":\\"offline\\"}}"; exit 1; fi\n' > "$W/fakebin2/npm"; chmod 755 "$W/fakebin2/npm"
  python3 -c '
import json
v = {"zz-marker": {"name": "zz-marker", "severity": "high", "isDirect": True, "via": [{"source": 1, "name": "zz-marker", "title": "Test advisory", "url": "https://example.invalid/adv/1", "severity": "high"}], "fixAvailable": True}}
print(json.dumps({"auditReportVersion": 2, "vulnerabilities": v, "metadata": {"vulnerabilities": {"critical": 0, "high": 1, "moderate": 0, "low": 0, "info": 0, "total": 1}}}))' > "$W/fake-audit.json"
  mkrepo d6; base; mklock "$R" lodash@4.17.15; headcommit
  mklock "$R" lodash@4.17.15 zz-marker@1.0.0; git -C "$R" add package.json package-lock.json
  OUT="$(cd "$R" && PATH="$W/fakebin2:$PATH" KSS_FAKE_AUDIT="$W/fake-audit.json" git commit -q -m x 2>&1)"; RC=$?; show 8
  [ "$RC" -eq 0 ] && has "comparison with HEAD was not possible" && has "1 distinct advisories affecting 1 packages" && ! has "BLOCKED"; t "HEAD audit fails, staged works: warns that the comparison was not possible" $?

  # one advisory inherited by 3 packages: the pre-commit label counts it once
  python3 -c '
import json
a = {"source": 1, "name": "zz-marker", "title": "Shared advisory", "url": "https://example.invalid/adv/shared", "severity": "high"}
v = {"zz-marker": {"name": "zz-marker", "severity": "high", "isDirect": False, "via": [a], "fixAvailable": True}}
for n in ("zz-mid-1", "zz-mid-2"):
    v[n] = {"name": n, "severity": "high", "isDirect": True, "via": ["zz-marker"], "fixAvailable": True}
print(json.dumps({"auditReportVersion": 2, "vulnerabilities": v, "metadata": {"vulnerabilities": {"critical": 0, "high": 3, "moderate": 0, "low": 0, "info": 0, "total": 3}}}))' > "$W/fake-audit3.json"
  mkrepo d7; base; mklock "$R" lodash@4.17.15; headcommit
  mklock "$R" lodash@4.17.15 zz-marker@1.0.0; git -C "$R" add package.json package-lock.json
  OUT="$(cd "$R" && PATH="$W/fakebin2:$PATH" KSS_FAKE_AUDIT="$W/fake-audit3.json" git commit -q -m x 2>&1)"; RC=$?; show 8
  [ "$RC" -eq 0 ] && has "1 distinct advisories affecting 3 packages in ./package-lock.json (1 high)" && ! has "BLOCKED"; t "pre-commit: one advisory inherited by 3 packages is 1 advisory affecting 3 packages" $?
  # pip
  mkrepo p1; base; printf 'flask==3.0.0\n' > "$R/requirements.txt"; headcommit
  printf 'flask==3.0.0\nurllib3==1.24.1\n' > "$R/requirements.txt"; git -C "$R" add requirements.txt; commit; show 10
  [ "$RC" -eq 1 ] && has "BLOCKED]  Dependencies" && has "urllib3" && ! printf '%s' "$OUT" | grep -q '^ *- flask'; t "pip: one new vulnerable package blocked, only the new ones shown" $?
  mkrepo p2; base; printf 'flask==3.0.0\n' > "$R/requirements.txt"; headcommit
  printf '# pinned\nflask==3.0.0\n' > "$R/requirements.txt"; git -C "$R" add requirements.txt; commit; show 6
  [ "$RC" -eq 0 ] && has "All were already in HEAD"; t "pip: unchanged vulnerabilities pass with a warning" $?

  # secrets and static analysis still block
  mkrepo s1; base; mklock "$R" lodash@4.17.15; headcommit
  printf '\n' >> "$R/package.json"; w config.txt "token = \"$TOK\""$'\n'; git -C "$R" add package.json config.txt; commit; show 8
  [ "$RC" -eq 1 ] && has "BLOCKED]  Secrets" && has "WARNING]  Dependencies"; t "a secret still blocks while old dependency vulnerabilities only warn" $?
fi

# ============================================================== PART C
if [ "$SEL" = all ] || [ "$SEL" = C ]; then
  echo "== C. Long findings lists: the agent must see the most severe ones"
  reason() { python3 -c 'import json,sys;print(json.load(sys.stdin)["reason"])'; }
  sorted_sev() { # $1 = file: npm finding lines must go critical, high, moderate, low, info
    python3 -c '
import re, sys
R = {"critical": 0, "high": 1, "moderate": 2, "low": 3, "info": 4}
s = [R[m.group(1)] for l in open(sys.argv[1]) for m in [re.match(r"- \S+ \((critical|high|moderate|low|info)\)", l)] if m]
sys.exit(0 if s and s == sorted(s) else 1)' "$1"
  }
  newproj() { # $1 = name: a copy of the kit hooks, rules and check.sh. Sets P.
    P="$W/c-$1"; mkdir -p "$P/scripts"
    cp -r "$KIT/scripts/hooks" "$KIT/scripts/rules" "$KIT/scripts/check.sh" "$P/scripts/"
  }

  echo " -- npm audit: 39 distinct advisories affecting 48 packages, the critical ones sort last alphabetically"
  newproj npm
  printf '{"name":"big","version":"1.0.0","private":true}\n' > "$P/package.json"
  printf '{"name":"big","version":"1.0.0","lockfileVersion":3,"requires":true,"packages":{"":{"name":"big","version":"1.0.0"},"node_modules/zz-next":{"version":"14.2.0"}}}\n' > "$P/package-lock.json"
  python3 -c '
import json
v = {}
def adv(i):
    return {"source": i, "name": "p", "title": "Advisory %d" % i, "url": "https://example.invalid/adv/%d" % i, "severity": "high"}
for i in range(1, 38):
    n = "aa-pkg-%02d" % i
    v[n] = {"name": n, "severity": "high" if i % 2 else "moderate", "isDirect": True, "via": [adv(i)], "fixAvailable": True}
v["aa-pkg-02"]["via"] = [adv(1)]   # the same advisory as aa-pkg-01: listed once
for n in ("zz-cross-spawn", "zz-fast-xml-parser"):
    v[n] = {"name": n, "severity": "critical", "isDirect": True, "via": [adv(100 + len(n))], "fixAvailable": {"name": n, "version": "7.0.0", "isSemVerMajor": False}}
v["zz-next"] = {"name": "zz-next", "severity": "critical", "isDirect": True, "via": [adv(300)], "fixAvailable": {"name": "zz-next", "version": "9.3.3", "isSemVerMajor": True}}
for i in range(8):
    n = "ii-dep-%d" % i
    v[n] = {"name": n, "severity": "high", "isDirect": False, "via": ["zz-next"], "fixAvailable": True}
c = {s: sum(1 for x in v.values() if x["severity"] == s) for s in ("critical", "high", "moderate")}
c.update({"info": 0, "low": 0, "total": len(v)})
print(json.dumps({"auditReportVersion": 2, "vulnerabilities": v, "metadata": {"vulnerabilities": c}}))' > "$W/audit.json"
  mkdir -p "$W/fakebin"; printf '#!/bin/sh\ncat "$KSS_FAKE_AUDIT"\n' > "$W/fakebin/npm"; chmod 755 "$W/fakebin/npm"
  (cd "$P" && PATH="$W/fakebin:$PATH" KSS_FAKE_AUDIT="$W/audit.json" KSS_STATE_DIR="$W/stC" bash scripts/hooks/dependencies.sh </dev/null) | reason > "$W/hook.txt"
  (cd "$P" && PATH="$W/fakebin:$PATH" KSS_FAKE_AUDIT="$W/audit.json" KSS_STATE_DIR="$W/stC2" bash scripts/check.sh "$P" 2>&1) > "$W/check.txt"
  OUT="$(cat "$W/hook.txt")"; show 9; echo "      | ... ($(wc -m < "$W/hook.txt") characters in total)"
  [ "$(wc -m < "$W/hook.txt")" -le 2500 ]; t "hook text is at most 2500 characters" $?
  grep -c 'zz-next (critical)\|zz-cross-spawn (critical)\|zz-fast-xml-parser (critical)' "$W/hook.txt" | grep -qx 3; t "all 3 critical packages are in the hook text" $?
  sed -n '/^Total:/{n;p}' "$W/hook.txt" | grep -q '(critical)'; t "totals come first, then a critical package" $?
  grep -q '^Total: 39 distinct advisories affecting 48 packages' "$W/hook.txt"; t "total line uses the kit wording: 39 distinct advisories affecting 48 packages" $?
  sorted_sev "$W/hook.txt"; t "hook text is sorted by severity" $?
  grep -q 'more finding(s) omitted.*bash scripts/check.sh' "$W/hook.txt"; t "ends with the omitted count and the check.sh hint" $?
  [ "$(tail -n 1 "$W/hook.txt" | cut -c1-3)" = "..." ] && ! tail -n 2 "$W/hook.txt" | head -n 1 | grep -q '\.\.\.$'; t "the text was cut at a full line" $?
  grep -q 'review manually (npm suggests zz-next@9.3.3, which is older than the installed 14.2.0)' "$W/hook.txt"; t "older suggested fix says: review manually" $?
  grep -q 'zz-cross-spawn (critical).*fix: zz-cross-spawn@7.0.0' "$W/hook.txt"; t "a newer fix is still recommended" $?
  [ "$(grep -c 'example.invalid/adv/1\b' "$W/check.txt")" -eq 1 ]; t "an advisory shared by two packages is listed once" $?
  [ "$(grep -c '^ *- [a-z]' "$W/check.txt")" -gt "$(grep -c '^- ' "$W/hook.txt")" ]; t "check.sh lists more than the hook text does" $?
  grep -c 'aa-pkg-[0-9]* (' "$W/check.txt" | grep -qx 36; t "check.sh lists all 36 aa-pkg packages with their own advisory (+3 critical)" $?
  grep -q 'indirect (through a dependency)' "$W/check.txt" && grep -c '(.*) 9 package' "$W/check.txt" | grep -qx 1; t "check.sh: 8 indirect + 1 repeated advisory in one line with a count" $?
  sed 's/^ *//' "$W/check.txt" | sorted_sev /dev/stdin; t "check.sh list is sorted the same way" $?
  [ "$(grep -n 'zz-' "$W/check.txt" | head -1 | cut -d: -f2- | grep -c critical)" -eq 1 ]; t "check.sh: the first listed package is a critical one" $?

  echo " -- npm audit: one advisory inherited by 3 packages counts as 1 advisory affecting 3 packages"
  newproj inh
  printf '{"name":"inh","version":"1.0.0","private":true}\n' > "$P/package.json"
  printf '{"name":"inh","version":"1.0.0","lockfileVersion":3,"requires":true,"packages":{"":{"name":"inh","version":"1.0.0"}}}\n' > "$P/package-lock.json"
  python3 -c '
import json
a = {"source": 1, "name": "zz-base", "title": "Shared advisory", "url": "https://example.invalid/adv/shared", "severity": "critical"}
v = {"zz-base": {"name": "zz-base", "severity": "critical", "isDirect": False, "via": [a], "fixAvailable": True}}
for n in ("zz-mid-1", "zz-mid-2"):
    v[n] = {"name": n, "severity": "critical", "isDirect": True, "via": ["zz-base"], "fixAvailable": True}
print(json.dumps({"auditReportVersion": 2, "vulnerabilities": v, "metadata": {"vulnerabilities": {"critical": 3, "high": 0, "moderate": 0, "low": 0, "info": 0, "total": 3}}}))' > "$W/audit-inh.json"
  (cd "$P" && PATH="$W/fakebin:$PATH" KSS_FAKE_AUDIT="$W/audit-inh.json" KSS_STATE_DIR="$W/stI" bash scripts/check.sh "$P" 2>&1) > "$W/check.txt"
  (cd "$P" && PATH="$W/fakebin:$PATH" KSS_FAKE_AUDIT="$W/audit-inh.json" KSS_STATE_DIR="$W/stI2" bash scripts/hooks/dependencies.sh </dev/null) | reason > "$W/hook.txt"
  OUT="$(cat "$W/check.txt")"; show 5
  grep -q 'Total: 1 distinct advisories affecting 3 packages (1 critical)' "$W/check.txt"; t "check.sh: 1 distinct advisories affecting 3 packages (1 critical)" $?
  grep -q 'Total: 1 distinct advisories affecting 3 packages (1 critical)' "$W/hook.txt"; t "hook: the same total" $?
  echo " -- bandit: 45 MEDIUM findings and 2 HIGH ones in files that sort last"
  newproj py
  for i in $(seq -w 1 45); do printf 'x = eval(input())\n' > "$P/f$i.py"; done
  printf 'import hashlib\nhashlib.md5(b"x")\n' > "$P/zz1.py"; printf 'import hashlib\nhashlib.md5(b"y")\n' > "$P/zz2.py"
  (cd "$P" && bash scripts/hooks/static-analysis.sh </dev/null) | reason > "$W/hook.txt"
  OUT="$(cat "$W/hook.txt")"; show 6
  [ "$(wc -m < "$W/hook.txt")" -le 2500 ] && [ "$(grep -c 'B324 (HIGH severity)' "$W/hook.txt")" -eq 2 ]; t "both HIGH findings are in the hook text (at most 2500 characters)" $?
  grep -q '^Total: 47 issue(s) (2 HIGH, 45 MEDIUM, 0 LOW)' "$W/hook.txt" && grep -q 'more finding(s) omitted' "$W/hook.txt"; t "totals first; omitted count present" $?
  (cd "$P" && bash scripts/check.sh "$P" 2>&1) > "$W/check.txt"
  [ "$(grep -c 'B307 (MEDIUM' "$W/check.txt")" -eq 45 ] && [ "$(grep -c 'B324 (HIGH' "$W/check.txt")" -eq 2 ]; t "check.sh lists all 47 findings" $?
  [ "$(grep -n 'B3' "$W/check.txt" | head -1 | grep -c B324)" -eq 1 ]; t "check.sh: HIGH first" $?

  echo " -- Semgrep: 45 findings"
  newproj js; cp "$KIT/.semgrepignore" "$P/"
  for i in $(seq -w 1 45); do mkdir -p "$P/src/modules/feature-number-$i/handlers"; printf 'eval(req.query.x);\n' > "$P/src/modules/feature-number-$i/handlers/f.js"; done
  (cd "$P" && bash scripts/hooks/static-analysis.sh </dev/null) | reason > "$W/hook.txt"
  OUT="$(cat "$W/hook.txt")"; show 5
  [ "$(wc -m < "$W/hook.txt")" -le 2500 ] && grep -q '^Total: 45 finding(s): 45 kss-js-eval' "$W/hook.txt" && grep -q 'more finding(s) omitted' "$W/hook.txt"; t "totals first, at most 2500 characters, omitted count" $?
  (cd "$P" && bash scripts/check.sh "$P" 2>&1) > "$W/check.txt"
  [ "$(grep -c 'kss-js-eval src/modules' "$W/check.txt")" -eq 45 ]; t "check.sh lists all 45" $?

  echo " -- pip-audit: totals first (needs internet)"
  newproj pip; cp "$KIT/demo-app/requirements.txt" "$P/"
  (cd "$P" && KSS_STATE_DIR="$W/stP" bash scripts/hooks/dependencies.sh </dev/null) | reason > "$W/hook.txt"
  OUT="$(cat "$W/hook.txt")"; show 5
  grep -q '[0-9]* distinct advisories affecting [0-9]* packages' "$W/hook.txt" && [ "$(grep -n "distinct advisories" "$W/hook.txt" | cut -d: -f1)" -lt "$(grep -n '^- ' "$W/hook.txt" | head -1 | cut -d: -f1)" ]; t "total line comes before the first vulnerability" $?
fi

echo
echo "RESULT: $pass passed, $fail failed, $skipped skipped"
[ "$fail" -eq 0 ]
