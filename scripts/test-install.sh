#!/usr/bin/env bash
# Tests install.sh with a temporary HOME and temporary projects (this repo and your real HOME are not touched).
# Cases: new project, second run, conflict, --force backup, --dry-run, path with spaces, wrong checksum,
# Python-only, --with-js without Node on PATH, and a commit blocked by the installed git hook.
# Needs internet (PyPI, GitHub releases), python3 with venv, curl, tar, git. The run takes a few minutes.
# It runs with a PATH that has no node, npm or semgrep, so those can only come from the temporary HOME.
#
# Usage: bash scripts/test-install.sh
# Exit codes: 0 all passed, 1 a test failed, 2 a command is missing.
set -u
KIT="$(cd "$(dirname "$0")/.." && pwd -P)"
if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  exit 0
fi
W="$(mktemp -d)" || exit 2
trap 'rm -rf "$W"' EXIT
pass=0; fail=0
t() { if [ "$2" -eq 0 ]; then echo "  [PASS] $1"; pass=$((pass + 1)); else echo "  [FAIL] $1"; fail=$((fail + 1)); fi; }
show() { printf '%s\n' "$OUT" | cut -c1-220 | sed 's/^/      | /'; }
has() { printf '%s' "$OUT" | grep -qF -- "$1"; }
tree() { (cd "$1" && find . -type f -print0 | sort -z | xargs -0 -r sha256sum; find . -printf '%p %m\n' | sort) | sha256sum | cut -d' ' -f1; }

# A PATH with only the commands the installer and the checks need: no node, npm, semgrep.
BIN="$W/bin"; mkdir -p "$BIN"
for c in bash env python3 curl tar gzip sha256sum cmp find sort mktemp install git uname dirname basename cat sed awk grep \
         head tail cut tr date mkdir mv cp rm chmod timeout wc ls ln sleep xargs readlink realpath tee diff touch \
         id uniq tac comm printf expr rmdir stat which ssh; do
  p="$(command -v "$c" 2>/dev/null)" && [ -x "$p" ] && ln -sf "$p" "$BIN/$c"
done
for c in python3 curl tar git; do command -v "$c" >/dev/null 2>&1 || { echo "Missing command: $c" >&2; exit 2; }; done
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
run() { # $1 = HOME folder, rest = install.sh arguments; sets OUT and RC
  local h="$1"; shift
  OUT="$(HOME="$h" KSS_STATE_DIR="$W/state" PATH="$BIN" bash "${INSTALL:-$KIT/install.sh}" "$@" 2>&1)"; RC=$?
}
newdir() { mkdir -p "$W/$1" && printf '%s' "$W/$1"; }

H1="$(newdir home1)"
P1="$(newdir proj1)"

echo " -- 1. new project, Python only (real downloads: gitleaks, bandit, pip-audit)"
run "$H1" "$P1"; show
[ "$RC" -eq 0 ]; t "exit 0 (got $RC)" $?
[ -f "$P1/scripts/check.sh" ] && [ -f "$P1/scripts/hooks/lib.sh" ] && [ -f "$P1/scripts/rules/javascript.yml" ] \
  && [ -f "$P1/.kiro/hooks/secrets.json" ] && [ -f "$P1/.kiro/steering/security-base.md" ] && [ -f "$P1/.semgrepignore" ]; t "hooks, steering, rules, check.sh and .semgrepignore were copied" $?
[ ! -e "$P1/demo-app" ] && [ ! -e "$P1/docs" ] && [ ! -e "$P1/tests" ] && [ ! -e "$P1/.kiro/specs" ] && [ ! -e "$P1/install.sh" ] \
  && [ ! -e "$P1/scripts/verify.sh" ] && [ ! -e "$P1/scripts/test-hooks.sh" ]; t "no specs, demo-app, docs, tests or test scripts were copied" $?
[ -x "$H1/.local/bin/gitleaks" ] && [ "$("$H1/.local/bin/gitleaks" version)" = "8.30.1" ]; t "gitleaks 8.30.1 is in the temporary HOME" $?
"$H1/.local/share/kss-venv/bin/bandit" --version | grep -q '1\.9\.4' && "$H1/.local/share/kss-venv/bin/pip-audit" --version | grep -q '2\.10\.1'; t "bandit 1.9.4 and pip-audit 2.10.1 are installed" $?
[ ! -e "$H1/.local/share/kss-semgrep-venv" ]; t "Semgrep is not installed without --with-js" $?
has "Run this again with --with-js"; t "the output says how to add JavaScript support" $?
printf 'print("hello")\n' > "$P1/app.py"
OUT="$(cd "$P1" && HOME="$H1" KSS_STATE_DIR="$W/state" PATH="$BIN" bash scripts/check.sh 2>&1)"; RC=$?
[ "$RC" -eq 0 ]; t "check.sh on the Python-only project, with no node or semgrep on PATH: exit 0 (got $RC)" $?
rm -f "$P1/app.py"

echo " -- 2. second run changes nothing"
before="$(tree "$P1")"; hbefore="$(tree "$H1")"
run "$H1" "$P1"; show
[ "$RC" -eq 0 ] && [ "$before" = "$(tree "$P1")" ]; t "exit 0 and the project is byte-for-byte the same" $?
[ "$hbefore" = "$(tree "$H1")" ]; t "the temporary HOME is unchanged" $?
has "already identical" && has "Already installed"; t "the output says the files and tools were already there" $?

echo " -- 3. a target file differs: stop before changing anything (fresh HOME and fresh project)"
H2="$(newdir home2)"; P2="$(newdir proj2)"; mkdir -p "$P2/scripts"
printf 'my own check script\n' > "$P2/scripts/check.sh"
before="$(tree "$P2")"
run "$H2" "$P2"; show
[ "$RC" -eq 1 ]; t "exit 1 (got $RC)" $?
has "scripts/check.sh" && has "differs"; t "the differing file is listed" $?
[ "$before" = "$(tree "$P2")" ] && [ -z "$(ls -A "$H2")" ]; t "nothing was changed in the project, and nothing was installed in HOME" $?

echo " -- 4. --force backs up, then replaces"
run "$H2" "$P2" --force; show
[ "$RC" -eq 0 ]; t "exit 0 (got $RC)" $?
b="$(find "$P2" -maxdepth 1 -name '.kss-backup-*' | head -n 1)"
[ -n "$b" ] && [ "$(cat "$b/scripts/check.sh" 2>/dev/null)" = "my own check script" ]; t "the backup holds the original file" $?
cmp -s "$KIT/scripts/check.sh" "$P2/scripts/check.sh"; t "the project file is now the kit's file" $?
run "$H2" "$P2"
[ "$RC" -eq 0 ]; t "a run after --force has no conflict (exit 0)" $?

echo " -- 5. --dry-run changes nothing (fresh HOME and fresh project)"
H3="$(newdir home3)"; P3="$(newdir proj3)"
run "$H3" "$P3" --dry-run --with-js --with-git-hook; show | head -n 14
[ "$RC" -eq 0 ] && [ -z "$(ls -A "$H3")" ] && [ -z "$(ls -A "$P3")" ]; t "exit 0, HOME and project are still empty" $?
has "DRY RUN"; t "the output says it is a dry run" $?

echo " -- 6. project path with spaces"
PS="$W/my project (copy)/with  spaces"; mkdir -p "$PS"
run "$H1" "$PS" --with-git-hook; show | tail -n 6
[ "$RC" -eq 1 ] && [ -f "$PS/scripts/hooks/pre-commit.sh" ] && [ -f "$PS/.semgrepignore" ]; t "files copied; exit 1 only because the folder is not a git repository (got $RC)" $?
has "not a git repository"; t "the missing git repository is reported, not hidden" $?
git -C "$PS" init -q && run "$H1" "$PS" --with-git-hook
[ "$RC" -eq 0 ] && [ -x "$PS/.git/hooks/pre-commit" ]; t "second run in a git repository installs the hook (exit $RC)" $?

echo " -- 7. wrong checksum stops before installing anything"
K="$(newdir kitcopy)"
cp -r "$KIT/install.sh" "$KIT/.kiro" "$KIT/scripts" "$KIT/.semgrepignore" "$K/"
sed -i 's/^\(GITLEAKS_SHA256_[A-Z0-9]*=\)".*"/\1"0000000000000000000000000000000000000000000000000000000000000000"/' "$K/install.sh"
H4="$(newdir home4)"; P4="$(newdir proj4)"
INSTALL="$K/install.sh" run "$H4" "$P4"; show
[ "$RC" -eq 2 ]; t "exit 2 (got $RC)" $?
has "SHA-256 mismatch"; t "the message says the checksum does not match" $?
[ -z "$(find "$H4" -type f | head -n 1)" ] && [ ! -e "$H4/.local/bin/gitleaks" ] && [ -z "$(ls -A "$P4")" ]; t "no file was installed in HOME or copied to the project" $?

echo " -- 8. --with-js without node and npm on PATH"
P5="$(newdir proj5)"
run "$H1" "$P5" --with-js; show | tail -n 8
[ "$RC" -eq 0 ] && "$H1/.local/share/kss-semgrep-venv/bin/semgrep" --version | grep -q '^1\.190\.0'; t "Semgrep 1.190.0 is installed, exit 0 (got $RC)" $?
has "Node.js and/or npm were not found" && has "never installs them"; t "the output explains what is missing" $?
command -v node >/dev/null 2>&1 && PATH="$BIN" command -v node >/dev/null 2>&1; [ $? -ne 0 ]; t "the installer did not put node on PATH" $?
printf 'eval(req.query.x);\n' > "$P5/app.js"
OUT="$(cd "$P5" && HOME="$H1" KSS_STATE_DIR="$W/state" PATH="$BIN" bash scripts/check.sh 2>&1)"; RC=$?
[ "$RC" -eq 1 ] && has "kss-js-eval app.js:1"; t "check.sh from the installed copy reports insecure JavaScript (exit $RC)" $?

echo " -- 9. a commit is blocked by the installed hook"
P6="$(newdir proj6)"; git -C "$P6" init -q
run "$H1" "$P6" --with-git-hook; show | tail -n 3
[ "$RC" -eq 0 ] && [ -x "$P6/.git/hooks/pre-commit" ]; t "installed with --with-git-hook (exit $RC)" $?
G() { (cd "$P6" && HOME="$H1" KSS_STATE_DIR="$W/state" PATH="$BIN" git -c user.name=t -c user.email=t@example.invalid "$@" 2>&1); }
G add -A >/dev/null; OUT="$(G commit -q -m "clean kit files")"; RC=$?
[ "$RC" -eq 0 ]; t "a clean commit is allowed (exit $RC)" $?
[ "$RC" -eq 0 ] || show
printf 'token = ghp_%s\n' "$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 36)" > "$P6/cfg.txt"
G add cfg.txt >/dev/null; OUT="$(G commit -q -m "add token")"; RC=$?; show
[ "$RC" -ne 0 ] && has "BLOCKED"; t "a commit with a random token is blocked (exit $RC)" $?
[ "$(git -C "$P6" rev-list --count HEAD)" -eq 1 ]; t "the blocked commit was not created" $?

echo
echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
