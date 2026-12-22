#!/usr/bin/env bash
# Checks a project for secrets (gitleaks), insecure code (bandit for Python, Semgrep for
# JavaScript/TypeScript) and known-vulnerable dependencies (pip-audit, npm audit).
# Bandit and Semgrep run only when the project has files of that language. Run it after you edit files by hand, because the hooks
# only react to files the agent writes.
#
# Usage: bash scripts/check.sh [PROJECT_DIR]   (default: the folder that contains scripts/)
# Exit codes: 0 all clean, 1 findings, 2 a tool or network error, or something not audited.
set -u
if [ $# -gt 1 ] || [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  exit 0
fi
HERE="$(cd "$(dirname "$0")" && pwd -P)"
if [ $# -eq 1 ]; then
  [ -d "$1" ] || { echo "Not a directory: $1" >&2; exit 2; }
  ROOT="$(cd "$1" && pwd -P)"
else
  ROOT="$(cd "$HERE/.." && pwd -P)"
fi
cd "$ROOT" || exit 2
. "$HERE/hooks/lib.sh"

findings=0
errors=0
section() { # $1 = name, rest = function and args
  local name="$1"; shift
  NOT_AUDITED=0
  "$@"
  # Anything not audited counts as a tool problem (exit 2), even if there are also findings.
  if [ "$STATUS" = "findings" ] && [ "$NOT_AUDITED" -gt 0 ]; then errors=$((errors + 1)); fi
  case "$STATUS" in
    ok)       echo "[OK]       $name: no problems found." ;;
    findings) echo "[FINDING]  $name"; printf '%s\n' "$DETAIL" | sed 's/^/           /'; findings=$((findings + 1)) ;;
    *)        echo "[ERROR]    $name (tool error, not a finding)"; printf '%s\n' "$DETAIL" | sed 's/^/           /'; errors=$((errors + 1)) ;;
  esac
}

echo "Checking $ROOT"
section "Secrets (gitleaks)" run_secrets
section "Static analysis (bandit: Python, Semgrep: JS/TS)" run_static
section "Dependencies (pip-audit, npm audit)" run_deps all
echo "Note: pip-audit covers only pinned (name==version) requirements, not transitive ones. npm audit covers package-lock.json only, finds only known issues, and sends package names and versions to the npm registry."

if [ "$errors" -gt 0 ]; then echo "Result: a check could not run. Fix the setup and run again."; exit 2; fi
if [ "$findings" -gt 0 ]; then echo "Result: findings above."; exit 1; fi
echo "Result: all clean."
exit 0
