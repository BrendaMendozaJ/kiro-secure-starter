#!/usr/bin/env bash
# Shared checks for the kit's hooks and for scripts/check.sh. Source it; do not run it.
#
# Callers must set ROOT (absolute project path) and cd into it before calling a
# run_* function. Each run_* function sets two variables:
#   STATUS  ok | findings | error
#             findings = the tool ran and reported problems in the project
#             error    = the tool is missing or failed (not a finding)
#   DETAIL  text for the reader (empty when STATUS is ok)

# The Semgrep venv goes last on purpose: its python and pip must not shadow the system ones.
export PATH="$HOME/.local/bin:$HOME/.local/share/kss-venv/bin:$PATH:$HOME/.local/share/kss-semgrep-venv/bin"

STATUS="error"
DETAIL=""
IGNORED_SECRET_FILES=0   # run_secrets: findings skipped because git ignores the file
NOT_AUDITED=0   # run_deps: number of files with unpinned/skipped/failed audits
# Filled by run_deps for scripts/hooks/pre-commit.sh, which compares two audits:
DEP_ADVISORIES=""   # one line per advisory: kind<TAB>file<TAB>package<TAB>id<TAB>severity<TAB>text
DEP_AUDITED=""      # files whose audit ran without a tool error, one per line
DEP_PROBLEMS=""     # only the "not audited" and tool error text, without the findings

# The kit's own demo-app is vulnerable on purpose, so the kit repo skips it.
# A student's project has no .kiro/specs/kiro-secure-starter, so nothing is skipped there.
is_kit_repo() {
  # pre-commit.sh sets KSS_IS_KIT (0 or 1) because it scans a temporary copy of the index.
  [ -n "${KSS_IS_KIT:-}" ] && { [ "$KSS_IS_KIT" = 1 ]; return; }
  [ -d "$ROOT/.kiro/specs/kiro-secure-starter" ]
}
# Folder with the kit's Semgrep rules. pre-commit.sh points it at the INSTALLED rules,
# because ROOT is then a temporary copy of the staged files.
rules_dir() { printf '%s' "${KSS_RULES_DIR:-$ROOT/scripts/rules}"; }

tail_text() { printf '%s' "$1" | tail -n 15 | cut -c1-300; }

# ---------------------------------------------------------------- secrets
run_secrets() {
  STATUS="error"; DETAIL=""
  if ! command -v gitleaks >/dev/null 2>&1; then
    DETAIL="gitleaks is not installed. Follow the README section 'Install gitleaks'."
    return
  fi
  local tmp rc err parsed
  tmp="$(mktemp -d)" || { DETAIL="Could not create a temporary directory."; return; }
  gitleaks detect --no-git --source . --redact --no-banner \
    --report-format json --report-path "$tmp/report.json" >/dev/null 2>"$tmp/err"
  rc=$?
  err="$(cat "$tmp/err" 2>/dev/null)"
  parsed="$(python3 - "$tmp/report.json" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(2)
if not isinstance(data, list):
    sys.exit(2)
for f in data:
    print("%s\t%s\t%s" % (f.get("RuleID"), f.get("File"), f.get("StartLine")))
PY
)"
  local prc=$?
  rm -rf "$tmp"
  if [ "$prc" -ne 0 ] || { [ "$rc" -ne 0 ] && [ -z "$parsed" ]; }; then
    DETAIL="gitleaks failed to run (exit code $rc). This is a tool error, not a finding.
$(tail_text "$err")"
    return
  fi
  # Inside a git repo, skip findings in files that git ignores (for example a local .env).
  # A file that is NOT ignored, or a project without git, is always reported.
  local in_git=0 rule file line lines="" count=0 ignored=0
  git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 && in_git=1
  # Staged files (pre-commit.sh) are never skipped: a force-added ignored file is committed.
  [ "${KSS_STAGED:-0}" = 1 ] && in_git=0
  while IFS=$'\t' read -r rule file line; do
    [ -z "$rule" ] && continue
    if [ "$in_git" -eq 1 ] && git -C "$ROOT" check-ignore -q -- "$file" 2>/dev/null; then
      ignored=$((ignored + 1)); continue
    fi
    lines="$lines
- $rule in $file:$line (secret value hidden)"
    count=$((count + 1))
  done <<< "$parsed"
  IGNORED_SECRET_FILES=$ignored
  if [ "$count" -gt 0 ]; then
    STATUS="findings"
    DETAIL="gitleaks found possible secrets:$lines
Remove the value from the file, read it from an environment variable, and rotate it if it was real."
  else
    STATUS="ok"
  fi
}

# ---------------------------------------------------------- file discovery
# Prints, NUL separated, the project files that match the find tests in "$@".
# Skips VCS and dependency folders at any depth. In the kit repo it also skips
# demo-app and tests/rules, whose flaws are intentional. A student's project skips
# nothing else: its scripts/ and tests/ folders are analyzed like any other folder.
project_find() {
  local prune=(-name .git -o -name .venv -o -name venv -o -name node_modules)
  is_kit_repo && prune+=(-o -path ./demo-app -o -path ./tests/rules)
  find . \( "${prune[@]}" \) -prune -o -type f \( "$@" \) -print0
}
project_has() { # true if at least one file matches the find tests in "$@"
  local first=""
  IFS= read -r -d '' first < <(project_find "$@")
  [ -n "$first" ]
}
PY_TESTS=(-name '*.py')
JS_TESTS=(-name '*.js' -o -name '*.jsx' -o -name '*.mjs' -o -name '*.cjs' -o -name '*.ts' -o -name '*.tsx' -o -name '*.mts' -o -name '*.cts')
# ---------------------------------------------------------- static analysis
# run_static analyzes each language only when the project has files of that language:
# bandit for Python, Semgrep (our own rules, scripts/rules/javascript.yml) for JS/TS.
# A missing tool is an error only for a language the project actually uses.
run_static() {
  STATUS="error"; DETAIL=""
  local n_find=0 n_err=0 out=""
  if project_has "${PY_TESTS[@]}"; then
    _static_python
    case "$STATUS" in findings) n_find=$((n_find + 1)) ;; ok) ;; *) n_err=$((n_err + 1)) ;; esac
    [ -n "$DETAIL" ] && out="$DETAIL"
  fi
  if project_has "${JS_TESTS[@]}"; then
    _static_js
    case "$STATUS" in findings) n_find=$((n_find + 1)) ;; ok) ;; *) n_err=$((n_err + 1)) ;; esac
    [ -n "$DETAIL" ] && out="${out:+$out
}$DETAIL"
  fi
  DETAIL="$out"
  if [ "$n_find" -gt 0 ]; then STATUS="findings"
  elif [ "$n_err" -gt 0 ]; then STATUS="error"
  else STATUS="ok"; fi
}
_static_python() {
  STATUS="error"; DETAIL=""
  if ! command -v bandit >/dev/null 2>&1; then
    DETAIL="bandit is not installed, so Python files were NOT analyzed. Follow the README section 'Install bandit and pip-audit'. This is a tool error, not a finding."
    return
  fi
  local excludes="./.git,./.venv,./venv,./node_modules"
  is_kit_repo && excludes="$excludes,./demo-app"
  local tmp rc parsed prc
  tmp="$(mktemp -d)" || { DETAIL="Could not create a temporary directory."; return; }
  bandit -r . -x "$excludes" -f json -q >"$tmp/out" 2>"$tmp/err"
  rc=$?
  parsed="$(python3 - "$tmp/out" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(2)
results = data.get("results", [])
errors = data.get("errors", [])
LEVEL = {"HIGH": 0, "MEDIUM": 1, "LOW": 2}
def key(r):
    return (LEVEL.get(r.get("issue_severity"), 1), LEVEL.get(r.get("issue_confidence"), 1),
            str(r.get("filename")), r.get("line_number") or 0, str(r.get("test_id")))
results = sorted(results, key=key)
if results:
    n = {k: sum(1 for r in results if r.get("issue_severity") == k) for k in LEVEL}
    print("Total: %d issue(s) (%d HIGH, %d MEDIUM, %d LOW). Listed by severity, HIGH first." % (
        len(results), n["HIGH"], n["MEDIUM"], n["LOW"]))
for r in results:
    print("- %s (%s severity) %s:%s %s" % (
        r.get("test_id"), r.get("issue_severity"),
        r.get("filename"), r.get("line_number"), r.get("issue_text")))
for e in errors:
    print("- could not analyze %s: %s" % (e.get("filename"), e.get("reason")))
if results:
    sys.exit(1)
sys.exit(3 if errors else 0)
PY
)"
  prc=$?
  local err
  err="$(cat "$tmp/err" 2>/dev/null)"
  rm -rf "$tmp"
  case "$prc" in
    0) STATUS="ok" ;;
    1) STATUS="findings"
       DETAIL="bandit found possible security issues:
$parsed
Read each line and apply the rules in .kiro/steering/secure-python.md." ;;
    3) DETAIL="bandit could not analyze some files. This is a tool error, not a finding:
$parsed" ;;
    *) DETAIL="bandit failed to run (exit code $rc). This is a tool error, not a finding.
$(tail_text "$err")" ;;
  esac
}
# Semgrep runs with our rules file only (no registry, no --config auto), with metrics
# and version checks off, so it makes no network request.
_static_js() {
  STATUS="error"; DETAIL=""
  local rules; rules="$(rules_dir)/javascript.yml"
  if ! command -v semgrep >/dev/null 2>&1; then
    DETAIL="Semgrep is not installed, so JavaScript/TypeScript files were NOT analyzed. Follow the README section 'Install Semgrep'. This is a tool error, not a finding."
    return
  fi
  if [ ! -f "$rules" ]; then
    DETAIL="scripts/rules/javascript.yml is missing, so JavaScript/TypeScript files were NOT analyzed. Copy scripts/rules/javascript.yml from the kit. This is a tool error, not a finding."
    return
  fi
  local excl=(--exclude .git --exclude .venv --exclude venv --exclude node_modules)
  is_kit_repo && excl+=(--exclude demo-app --exclude tests/rules)
  local tmp rc parsed prc err
  tmp="$(mktemp -d)" || { DETAIL="Could not create a temporary directory."; return; }
  SEMGREP_SEND_METRICS=off SEMGREP_ENABLE_VERSION_CHECK=0 timeout 100 \
    semgrep scan --config "$rules" --metrics=off --disable-version-check \
    --json --quiet "${excl[@]}" . >"$tmp/out" 2>"$tmp/err"
  rc=$?
  parsed="$(python3 - "$tmp/out" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
    results = data["results"]
    errors = data["errors"]
except Exception:
    sys.exit(2)
LEVEL = {"ERROR": 0, "WARNING": 1, "INFO": 2}
def sev(r):
    return str(r["extra"].get("severity", "WARNING")).upper()
results = sorted(results, key=lambda r: (LEVEL.get(sev(r), 1), r["check_id"], r["path"], r["start"]["line"]))
if results:
    by_rule = {}
    for r in results:
        rid = r["check_id"].split(".")[-1]
        by_rule[rid] = by_rule.get(rid, 0) + 1
    print("Total: %d finding(s): %s. Listed by severity, then rule." % (
        len(results), ", ".join("%d %s" % (c, k) for k, c in sorted(by_rule.items(), key=lambda kv: (-kv[1], kv[0])))))
for r in results:
    cwe = r["extra"].get("metadata", {}).get("cwe", "no CWE")
    if isinstance(cwe, list):
        cwe = ", ".join(str(c) for c in cwe)
    print("- %s %s:%s (%s, %s)" % (r["check_id"].split(".")[-1], r["path"], r["start"]["line"], sev(r), cwe))
for e in errors:
    print("- could not analyze %s: %s" % (e.get("path", "?"), " ".join(str(e.get("message", "")).split())[:200]))
if results:
    sys.exit(1)
sys.exit(3 if errors else 0)
PY
)"
  prc=$?
  err="$(cat "$tmp/err" 2>/dev/null)"
  rm -rf "$tmp"
  case "$prc" in
    0) STATUS="ok" ;;
    1) STATUS="findings"
       DETAIL="Semgrep found possible security issues:
$parsed
Each rule id has its explanation and fix in scripts/rules/javascript.yml. Apply .kiro/steering/secure-javascript.md." ;;
    3) DETAIL="Semgrep could not analyze some files. This is a tool error, not a finding:
$parsed" ;;
    *) DETAIL="Semgrep failed to run (exit code $rc). This is a tool error, not a finding.
$(tail_text "$err")" ;;
  esac
}
# ------------------------------------------------------------- dependencies
# Python part. Usage: run_pip_deps changed   (hooks: audit only requirements.txt files whose checksum changed)
#        run_pip_deps all       (check.sh: audit every requirements.txt)
# Checksums live outside the repo: ${KSS_STATE_DIR:-${XDG_STATE_HOME:-~/.local/state}/kiro-secure-starter}
# A checksum is stored only after pip-audit ran without a tool or network error
# (with or without vulnerabilities found) and every dependency was audited, so
# errors and skipped dependencies are retried on the next write.
# Transitive dependencies are NOT covered: pip-audit runs with --disable-pip --no-deps
# so it never installs or builds packages (setup.py can run code). Pin exact versions.
run_pip_deps() {
  local mode="${1:-changed}"
  STATUS="error"; DETAIL=""

  local base key state
  base="${KSS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter}"
  key="$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)"
  state="$base/$key.sha256"

  declare -A old=()
  if [ -f "$state" ]; then
    local h p
    while IFS=$'\t' read -r h p; do
      [ -n "$h" ] && [ -n "$p" ] && old["$p"]="$h"
    done < "$state"
  fi

  local find_args=(. -name requirements.txt -not -path "./.git/*" -not -path "./.venv/*" \
                   -not -path "./venv/*" -not -path "./node_modules/*")
  is_kit_repo && find_args+=(-not -path "./demo-app/*")
  local files=() f
  while IFS= read -r -d '' f; do files+=("$f"); done < <(find "${find_args[@]}" -print0 | sort -z)

  if [ "${#files[@]}" -eq 0 ]; then
    STATUS="ok"
    return
  fi
  # pip-audit is needed only when the project has a requirements.txt.
  if ! command -v pip-audit >/dev/null 2>&1; then
    DETAIL="pip-audit is not installed, so requirements.txt was NOT audited. Follow the README section 'Install bandit and pip-audit'. This is a tool error, not a finding."
    NOT_AUDITED=1
    DEP_PROBLEMS="$DEP_PROBLEMS
$DETAIL"
    return
  fi

  declare -A new=()
  local n_find=0 n_err=0 n_skip=0 out="" errs="" skips="" adv
  local tab=$'\t'
  local tmp hash rc res prc errtxt
  tmp="$(mktemp -d)" || { DETAIL="Could not create a temporary directory."; return; }

  for f in "${files[@]}"; do
    hash="$(sha256sum "$f" | cut -d' ' -f1)"
    if [ "$mode" != "all" ] && [ "${old[$f]:-}" = "$hash" ]; then
      new["$f"]="$hash"          # unchanged since the last successful check
      continue
    fi
    # Security: "pip-audit -r" can run package code (setup.py) while resolving
    # dependencies. --disable-pip --no-deps never installs or builds anything,
    # so every requirement must be pinned (name==version).
    timeout 100 pip-audit -r "$f" --disable-pip --no-deps -f json --progress-spinner off \
      >"$tmp/out" 2>"$tmp/err"
    rc=$?
    errtxt="$(cat "$tmp/err" 2>/dev/null)"
    res="$(python3 - "$tmp/out" "$f" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
    deps = data["dependencies"]
except Exception:
    sys.exit(2)
vulns = skipped = 0
lines = []
pkgs = set()
ids = set()   # distinct advisory IDs in this file (one ID inherited by several packages counts once)
for d in sorted(deps, key=lambda x: str(x.get("name"))):
    if "skip_reason" in d:
        skipped += 1
        print("SKIP- %s: NOT AUDITED (%s)" % (d.get("name"), d["skip_reason"]))
        continue
    seen = {}   # one line per vulnerability ID: repeated IDs are removed
    for v in d.get("vulns", []):
        seen.setdefault(v["id"], v.get("fix_versions") or [])
    for vid, fixes in sorted(seen.items()):
        vulns += 1
        pkgs.add(d["name"])
        ids.add(vid)
        text = "%s==%s: %s (fixed in: %s)" % (d["name"], d["version"], vid, ", ".join(fixes) or "no fix listed")
        lines.append("VULN- " + text)
        # machine-readable record for pre-commit.sh (pip-audit gives no severity)
        print("ADV\tpip\t%s\t%s\t%s\tunknown\t%s" % (" ".join(str(sys.argv[2]).split()), d["name"], " ".join(str(vid).split()), " ".join(text.split())))
if vulns:
    # pip-audit gives no severity, so the list is ordered by package name.
    print("VULN  %s: %d distinct advisories affecting %d packages" % (sys.argv[2], len(ids), len(pkgs)))
    print("\n".join(lines))
sys.exit((1 if vulns else 0) | (4 if skipped else 0))
PY
)"
    prc=$?
    adv="$(printf '%s\n' "$res" | grep "^ADV$tab")"
    res="$(printf '%s\n' "$res" | grep -v "^ADV$tab")"
    if [ "$prc" -ne 2 ]; then
      DEP_AUDITED="$DEP_AUDITED
$f"
      [ -n "$adv" ] && DEP_ADVISORIES="$DEP_ADVISORIES
$(printf '%s\n' "$adv" | sed 's/^ADV\t//')"
    fi
    if [ "$prc" -eq 2 ]; then
      n_err=$((n_err + 1))
      if printf '%s' "$errtxt" | grep -q "not pinned"; then
        errs="$errs
$f: NOT AUDITED. Every requirement must be pinned to an exact version (name==version), because pip-audit runs without resolving dependencies. Pin exact versions, for example flask==3.0.0. Details:
$(printf '%s' "$errtxt" | grep "not pinned" | cut -c1-200)"
      else
        errs="$errs
pip-audit failed on $f (exit code $rc). Likely a network problem or an unsupported requirement line. This is a tool error, not a finding.
$(tail_text "$errtxt")"
      fi
      continue
    fi
    if [ $((prc & 4)) -ne 0 ]; then
      n_skip=$((n_skip + 1))
      skips="$skips
$(printf '%s\n' "$res" | grep '^SKIP-' | sed 's/^SKIP-/-/')"
    else
      new["$f"]="$hash"          # fully audited; remember this checksum
    fi
    if [ $((prc & 1)) -ne 0 ]; then
      n_find=$((n_find + 1))
      out="$out
$(printf '%s\n' "$res" | grep '^VULN' | sed 's/^VULN- /- /; s/^VULN  //')"
    fi
  done
  rm -rf "$tmp"

  if [ "$mode" != "all" ]; then
    mkdir -p "$base" 2>/dev/null && {
      local f2
      for f2 in "${!new[@]}"; do printf '%s\t%s\n' "${new[$f2]}" "$f2"; done | sort -k2 > "$state.tmp" \
        && mv "$state.tmp" "$state"
    }
  fi

  # Never report "clean" when something was not audited.
  DETAIL=""
  [ "$n_find" -gt 0 ] && DETAIL="pip-audit found known vulnerabilities:$out
Upgrade each package to a fixed version."
  [ "$n_skip" -gt 0 ] && DETAIL="$DETAIL
Some dependencies were NOT AUDITED (this is not a clean result):$skips"
  [ "$n_err" -gt 0 ] && DETAIL="$DETAIL
$errs"
  [ "$n_skip" -gt 0 ] && DEP_PROBLEMS="$DEP_PROBLEMS
Some pip dependencies were NOT AUDITED (this is not a clean result):$skips"
  DEP_PROBLEMS="$DEP_PROBLEMS$errs"
  DETAIL="${DETAIL#"${DETAIL%%[![:space:]]*}"}"
  if [ "$n_err" -gt 0 ] || [ "$n_skip" -gt 0 ]; then
    STATUS="error"
    [ "$n_find" -gt 0 ] && STATUS="findings"
    # findings win for the hook label, but the text still lists what was not audited
  elif [ "$n_find" -gt 0 ]; then
    STATUS="findings"
  else
    STATUS="ok"
  fi
  NOT_AUDITED=$((n_err + n_skip))
}

# ------------------------------------------------------------ npm dependencies
# run_npm_deps changed|all. Same mode meaning as run_pip_deps.
# The kit NEVER runs npm install, npm ci, npm update or npm audit fix: those can run
# lifecycle scripts of packages (preinstall, postinstall). The only npm command it runs is
#   npm audit --package-lock-only --json
# and only for a package-lock.json whose checksum changed (hooks) or for every one (check.sh).
# npm audit sends package names and versions from the lockfile to the registry (default
# registry.npmjs.org, or the one in YOUR npm config; the project's .npmrc is NOT read,
# because the audit runs on a temporary copy of package-lock.json and package.json).
# It only finds KNOWN issues.
# A package.json with no package-lock.json in its folder or a parent folder is NOT AUDITED,
# never clean. Hooks report it once and again only when the file changes; check.sh always
# reports it. yarn.lock and pnpm-lock.yaml are not audited either.
run_npm_deps() {
  local mode="${1:-changed}"
  STATUS="ok"; DETAIL=""; NOT_AUDITED=0
  local locks=() manifests=() f
  while IFS= read -r -d '' f; do locks+=("$f"); done < <(project_find -name package-lock.json | sort -z)
  while IFS= read -r -d '' f; do manifests+=("$f"); done < <(project_find -name package.json | sort -z)
  if [ "${#locks[@]}" -eq 0 ] && [ "${#manifests[@]}" -eq 0 ]; then
    return
  fi
  local base key state nlstate
  base="${KSS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter}"
  key="$(printf '%s' "$ROOT" | sha256sum | cut -c1-16)"
  state="$base/$key.npm.sha256"
  nlstate="$base/$key.npm-nolock.sha256"   # checksums of package.json files already reported as having no lockfile
  declare -A old=() new=() nlold=() nlnew=()
  local h p hash
  if [ -f "$state" ]; then
    while IFS=$'\t' read -r h p; do
      [ -n "$h" ] && [ -n "$p" ] && old["$p"]="$h"
    done < "$state"
  fi
  if [ -f "$nlstate" ]; then
    while IFS=$'\t' read -r h p; do
      [ -n "$h" ] && [ -n "$p" ] && nlold["$p"]="$h"
    done < "$nlstate"
  fi
  # package.json files that no package-lock.json covers (own folder or a parent folder).
  # Hook mode reports each one once, and again only when its checksum changes.
  # check.sh (mode all) always reports them.
  local unaudited="" n_unaudited=0 dir covered
  for f in "${manifests[@]}"; do
    dir="$(dirname "$f")"; covered=0
    while :; do
      [ -f "$dir/package-lock.json" ] && { covered=1; break; }
      [ "$dir" = "." ] && break
      dir="$(dirname "$dir")"
    done
    if [ "$covered" -eq 0 ]; then
      hash="$(sha256sum "$f" | cut -d' ' -f1)"
      nlnew["$f"]="$hash"
      if [ "$mode" != "all" ] && [ "${nlold[$f]:-}" = "$hash" ]; then
        continue                  # already reported with this content
      fi
      n_unaudited=$((n_unaudited + 1))
      unaudited="$unaudited
- $f: NOT AUDITED (no package-lock.json). Only package-lock.json is audited; yarn.lock and pnpm-lock.yaml are not. This is not a clean result."
    fi
  done
  local n_find=0 n_err=0 out="" errs="" tmp rc res prc errtxt ad adv
  local tab=$'\t'
  tmp="$(mktemp -d)" || { STATUS="error"; DETAIL="Could not create a temporary directory."; return; }
  for f in "${locks[@]}"; do
    hash="$(sha256sum "$f" | cut -d' ' -f1)"
    if [ "$mode" != "all" ] && [ "${old[$f]:-}" = "$hash" ]; then
      new["$f"]="$hash"          # unchanged since the last successful audit
      continue
    fi
    if ! command -v npm >/dev/null 2>&1; then
      n_err=$((n_err + 1))
      errs="$errs
$f: NOT AUDITED. npm is not installed. This is a tool error, not a finding."
      continue
    fi
    # Security: a project .npmrc can set registry=http://host/${SECRET}/ and npm would
    # expand environment variables and send the request there. So the audit runs in a
    # fresh temporary folder that holds only a copy of package-lock.json and package.json.
    # No project .npmrc is read (your user and global npm config still apply).
    ad="$(mktemp -d "$tmp/audit.XXXXXX")" || { n_err=$((n_err + 1)); errs="$errs
$f: NOT AUDITED. Could not create a temporary directory."; continue; }
    cp -- "$f" "$ad/package-lock.json"
    [ -f "$(dirname "$f")/package.json" ] && cp -- "$(dirname "$f")/package.json" "$ad/package.json"
    # Update notifier and fund messages are switched off through the environment so the
    # command that runs is exactly: npm audit --package-lock-only --json
    ( cd "$ad" && NPM_CONFIG_UPDATE_NOTIFIER=false NPM_CONFIG_FUND=false \
        timeout 100 npm audit --package-lock-only --json ) >"$tmp/out" 2>"$tmp/err" </dev/null
    rc=$?
    errtxt="$(cat "$tmp/err" 2>/dev/null)"
    res="$(python3 - "$tmp/out" "$ad/package-lock.json" "$f" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(2)
if not isinstance(d, dict):
    sys.exit(2)
if "error" in d:
    e = d["error"] if isinstance(d["error"], dict) else {}
    print("%s %s" % (e.get("code", ""), " ".join(str(e.get("summary", "")).split())[:200]))
    sys.exit(2)
try:
    total = d["metadata"]["vulnerabilities"]["total"]
except Exception:
    sys.exit(2)
import re
ORDER = ["critical", "high", "moderate", "low", "info"]
def rank(s):
    return ORDER.index(s) if s in ORDER else 2
# Advisories: counted once per advisory ID (distinct), the same count the pre-commit hook uses. Packages
# are counted separately: a package counts when it has at least one advisory, of its own or inherited. A package that
# is vulnerable only through a dependency has the advisories of that dependency (followed through "via"),
# so every vulnerable package that npm counts has at least one advisory.
vul = d.get("vulnerabilities", {})
def eff(name, stack=()):
    out = {}
    v = vul.get(name)
    if not isinstance(v, dict) or name in stack:
        return out
    for x in v.get("via", []):
        if isinstance(x, dict):
            k = str(x.get("url") or x.get("source") or x.get("title"))
            out[k] = (str(x.get("severity") or v.get("severity") or "unknown").lower(), "%s %s" % (x.get("title"), x.get("url")))
        elif isinstance(x, str):
            out.update(eff(x, stack + (name,)))
    return out
recs = set()
for name in vul:
    for k, (sv, _) in eff(name).items():
        recs.add((name, k, sv))
distinct = {}   # advisory key -> severity, each advisory once however many packages inherit it
for _, k, sv in sorted(recs, key=lambda r: (rank(r[2]) if r[2] in ORDER else 2)):
    distinct.setdefault(k, sv)
bysev = {}
for sv in distinct.values():
    bysev[sv] = bysev.get(sv, 0) + 1
counts = ", ".join("%d %s" % (bysev[s], s) for s in ORDER + ["unknown"] if bysev.get(s))
print("Total: %d distinct advisories affecting %d packages%s. Listed by severity, critical first; a package that is vulnerable only through a dependency is counted in one line." % (len(distinct), len(set(r[0] for r in recs)), " (" + counts + ")" if counts else ""))
# Installed versions from the lockfile, to spot a suggested fix that is OLDER than what is installed.
inst = {}
try:
    lock = json.load(open(sys.argv[2]))
    for k, p in lock.get("packages", {}).items():
        if "node_modules/" in k and isinstance(p, dict) and p.get("version"):
            inst.setdefault(k.rsplit("node_modules/", 1)[1], []).append(str(p["version"]))
except Exception:
    pass
def vt(s):
    m = re.match(r"(\d+)\.(\d+)\.(\d+)", str(s))
    return tuple(int(x) for x in m.groups()) if m else None
def installed_newest(name):
    vs = [vt(x) for x in inst.get(name, [])]
    vs = [x for x in vs if x]
    return max(vs) if vs else None
def fixtext(fix):
    if isinstance(fix, dict):
        f, cur = vt(fix.get("version")), installed_newest(fix.get("name"))
        if f and cur and f < cur:
            return "fix: review manually (npm suggests %s@%s, which is older than the installed %s)" % (
                fix.get("name"), fix.get("version"), ".".join(str(x) for x in cur))
        return "fix: %s@%s%s" % (fix.get("name"), fix.get("version"), " (major change)" if fix.get("isSemVerMajor") else "")
    return "fix: available" if fix else "fix: none known"
seen = set()          # advisories already listed under a more severe or earlier package
direct, indirect = [], []
for name, v in sorted(d.get("vulnerabilities", {}).items(), key=lambda kv: (rank(kv[1].get("severity")), kv[0])):
    advs, local = [], set()
    for x in v.get("via", []):
        if not isinstance(x, dict):
            continue
        key = str(x.get("url") or x.get("source") or x.get("title"))
        if key in seen or key in local:
            continue
        local.add(key)
        advs.append("%s %s" % (x.get("title"), x.get("url")))
    seen |= local
    if not advs:
        indirect.append((rank(v.get("severity")), name))   # no advisory of its own, or only repeated ones
        continue
    titles = "; ".join(advs[:2]) + (" (+%d more advisories)" % (len(advs) - 2) if len(advs) > 2 else "")
    direct.append((rank(v.get("severity")), 0, name, "- %s (%s): %s [%s]" % (name, v.get("severity"), titles, fixtext(v.get("fixAvailable")))))
entries = list(direct)
if indirect:
    indirect.sort()
    best = ORDER[indirect[0][0]] if indirect[0][0] < len(ORDER) else "moderate"
    by = ", ".join("%d %s" % (sum(1 for r, _ in indirect if r == i), ORDER[i]) for i in range(len(ORDER)) if any(r == i for r, _ in indirect))
    names = ", ".join(n for _, n in indirect[:10]) + (" (+%d more)" % (len(indirect) - 10) if len(indirect) > 10 else "")
    entries.append((indirect[0][0], 1, "", "- (%s) %d package(s) are indirect (through a dependency) or repeat an advisory listed above [%s]: %s. Fix the packages listed above first." % (best, len(indirect), by, names)))
for e in sorted(entries, key=lambda e: (e[0], e[1], e[2])):
    print(e[3])
# Machine-readable records for pre-commit.sh: one per advisory a package has of its own.
def clean(s):
    return " ".join(str(s).split())
for name in sorted(vul):
    for k, (sv, text) in sorted(eff(name).items()):
        print("ADV\tnpm\t%s\t%s\t%s\t%s\t%s" % (clean(sys.argv[3]), clean(name), clean(k), clean(sv), clean(text)))
sys.exit(1 if total else 0)
PY
)"
    prc=$?
    adv="$(printf '%s\n' "$res" | grep "^ADV$tab")"
    res="$(printf '%s\n' "$res" | grep -v "^ADV$tab")"
    if [ "$prc" -ne 2 ]; then
      DEP_AUDITED="$DEP_AUDITED
$f"
      [ -n "$adv" ] && DEP_ADVISORIES="$DEP_ADVISORIES
$(printf '%s\n' "$adv" | sed 's/^ADV\t//')"
    fi
    if [ "$prc" -eq 2 ]; then
      n_err=$((n_err + 1))
      errs="$errs
npm audit failed on $f (exit code $rc): NOT AUDITED. Likely no network or the registry is unreachable. This is a tool error, not a finding.
$(printf '%s\n%s' "$res" "$(tail_text "$errtxt")" | sed '/^$/d' | cut -c1-300)"
      continue
    fi
    new["$f"]="$hash"            # audited without a tool error; remember this checksum
    if [ "$prc" -eq 1 ]; then
      n_find=$((n_find + 1))
      out="$out
$f:
$res"
    fi
  done
  rm -rf "$tmp"
  if [ "$mode" != "all" ]; then
    mkdir -p "$base" 2>/dev/null && {
      local f2
      for f2 in "${!new[@]}"; do printf '%s\t%s\n' "${new[$f2]}" "$f2"; done | sort -k2 > "$state.tmp" \
        && mv "$state.tmp" "$state"
      for f2 in "${!nlnew[@]}"; do printf '%s\t%s\n' "${nlnew[$f2]}" "$f2"; done | sort -k2 > "$nlstate.tmp" \
        && mv "$nlstate.tmp" "$nlstate"
    }
  fi
  DETAIL=""
  [ "$n_find" -gt 0 ] && DETAIL="npm audit found known vulnerabilities (known issues only; it cannot find unknown ones):$out
Ask the user before changing dependencies. Never run npm install or npm audit fix without --ignore-scripts."
  [ "$n_unaudited" -gt 0 ] && DETAIL="$DETAIL
Some npm projects were NOT AUDITED (this is not a clean result):$unaudited"
  [ "$n_err" -gt 0 ] && DETAIL="$DETAIL
$errs"
  [ "$n_unaudited" -gt 0 ] && DEP_PROBLEMS="$DEP_PROBLEMS
Some npm projects were NOT AUDITED (this is not a clean result):$unaudited"
  DEP_PROBLEMS="$DEP_PROBLEMS$errs"
  DETAIL="${DETAIL#"${DETAIL%%[![:space:]]*}"}"
  NOT_AUDITED=$((n_err + n_unaudited))
  if [ "$n_find" -gt 0 ]; then STATUS="findings"
  elif [ "$NOT_AUDITED" -gt 0 ]; then STATUS="error"
  else STATUS="ok"; fi
}
# ------------------------------------------------------- dependencies (all kinds)
# Runs the pip-audit and npm audit checks and merges the results.
run_deps() {
  local mode="${1:-changed}" s1 d1 n1
  DEP_ADVISORIES=""; DEP_AUDITED=""; DEP_PROBLEMS=""
  NOT_AUDITED=0; run_pip_deps "$mode"; s1="$STATUS"; d1="$DETAIL"; n1="$NOT_AUDITED"
  NOT_AUDITED=0; run_npm_deps "$mode"
  NOT_AUDITED=$((NOT_AUDITED + n1))
  if [ "$s1" = "findings" ] || [ "$STATUS" = "findings" ]; then STATUS="findings"
  elif [ "$s1" = "error" ] || [ "$STATUS" = "error" ]; then STATUS="error"
  else STATUS="ok"; fi
  DETAIL="${d1:+$d1
}$DETAIL"
}
# ------------------------------------------------------------ hook output
# PostToolUse output that reaches the agent: exit 0 and print JSON with decision "block".
#
# The reason is limited to 2500 characters. Instead of cutting in the middle of a line, it keeps
# every line that does not start with "- " (headers, totals, advice) and fills the rest with
# finding lines ("- ..."), most severe first. The severity is the first "(critical", "(high",
# "(moderate", "(medium", "(low", "(info", "(error" or "(warning" in the line; a line without
# one counts as medium. The kept lines stay in their original order, and a last line says how
# many findings were left out and to run scripts/check.sh, which prints the full list.
emit_block() { # $1 = short message for the user, $2 = reason for the agent
  python3 -c '
import json, re, sys
LIMIT = 2500
SEV = {"critical": 0, "high": 1, "error": 1, "moderate": 2, "medium": 2, "warning": 2, "low": 3, "info": 4}
def rank(line):
    m = re.search(r"\((critical|high|moderate|medium|low|info|error|warning)\b", line, re.I)
    return SEV[m.group(1).lower()] if m else 2
def is_item(line):
    return line.startswith("- ")
def fit(text):
    if len(text) <= LIMIT:
        return text
    lines = text.split("\n")
    items = [i for i, l in enumerate(lines) if is_item(l)]
    fixed = sum(len(l) + 1 for l in lines if not is_item(l))
    budget = LIMIT - 260 - fixed
    keep, used = set(), 0
    for i in sorted(items, key=lambda i: (rank(lines[i]), i)):
        if used + len(lines[i]) + 1 > budget:
            break
        keep.add(i)
        used += len(lines[i]) + 1
    out = [(i, l) for i, l in enumerate(lines) if i in keep or not is_item(l)]
    omitted = len(items) - len(keep)
    other = 0
    def note():
        n = "... %d more finding(s) omitted (the most severe are shown first)" % omitted
        if other:
            n += " and %d other line(s) cut" % other
        return n + ". Run: bash scripts/check.sh for the full list."
    while out and len("\n".join(l for _, l in out)) + len(note()) + 1 > LIMIT:
        i, l = out.pop()
        if is_item(l):
            omitted += 1
        else:
            other += 1
    return "\n".join(l for _, l in out) + "\n" + note()
print(json.dumps({"decision": "block", "reason": fit(sys.argv[2]), "systemMessage": sys.argv[1]}))
' "$1" "$2"
}

# When STATUS is ok, tells the agent the check ran clean.
hook_report() { # $1 = check name
  case "$STATUS" in
    ok) # Dependencies stay silent: "ok" there can also mean "unchanged".
      if [ "$1" != "Dependency audit" ]; then
        printf '{"hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": "%s ran: no findings."}}\n' "$1"
      fi ;;
    findings) emit_block "$1 found security issues." \
      "$1 FOUND SECURITY ISSUES (real findings). Report them to the user and offer a fix:
$DETAIL" ;;
    error)
      if [ "${NOT_AUDITED:-0}" -gt 0 ]; then
        emit_block "$1: some dependencies were not audited." \
          "$1 NOT AUDITED (this is NOT a clean result, and not a vulnerability finding). Tell the user what to fix:
$DETAIL"
      else
        emit_block "$1 could not run." \
          "$1 DID NOT RUN (tool error, not a finding). Tell the user so they can fix the setup:
$DETAIL"
      fi ;;
  esac
}
