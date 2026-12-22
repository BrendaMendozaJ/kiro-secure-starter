#!/usr/bin/env bash
# PostToolUse hook (matcher "write"): audits requirements.txt (pip-audit) and package-lock.json (npm audit --package-lock-only), only when a file's checksum changed since the last successful check.
# Clean run: prints nothing. Findings or tool errors: exit 0 and print JSON with
# decision "block", which is the form that reaches the agent in Kiro IDE.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd -P)"
cd "$ROOT" || exit 0
. "$ROOT/scripts/hooks/lib.sh"
run_deps changed
hook_report "Dependency audit"
exit 0
