#!/usr/bin/env bash
# PostToolUse hook (matcher "write"): analyzes Python with bandit and JavaScript/TypeScript with Semgrep, each only when such files exist.
# Clean run: tells the agent there are no findings. Findings or tool errors: exit 0 and print JSON with
# decision "block", which is the form that reaches the agent in Kiro IDE.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd -P)"
cd "$ROOT" || exit 0
. "$ROOT/scripts/hooks/lib.sh"
run_static
hook_report "Static analysis"
exit 0
