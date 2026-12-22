#!/usr/bin/env bash
# PostToolUse hook (matcher "write"): scans the project for secrets with gitleaks.
# Clean run: tells the agent there are no findings. Findings or tool errors: exit 0 and print JSON with
# decision "block", which is the form that reaches the agent in Kiro IDE.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd -P)"
cd "$ROOT" || exit 0
. "$ROOT/scripts/hooks/lib.sh"
run_secrets
hook_report "Secrets scan"
exit 0
