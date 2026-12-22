#!/usr/bin/env bash
# Optional git pre-commit hook. Install it with: bash scripts/install-git-hook.sh
# Checks the STAGED content, not the working tree: it writes the index to a temporary
# folder (git checkout-index) and runs the kit's checks there. The scripts and the
# Semgrep rules come from this installed kit, never from the staged files.
#   - Secrets (gitleaks) and static analysis (bandit, Semgrep): findings BLOCK the commit.
#     A missing or failing tool also blocks, with install steps.
#   - Dependencies (pip-audit, npm audit) run only when a requirements.txt, package.json or
#     package-lock.json is staged. Known vulnerabilities block. A network or tool error
#     only warns.
# Skip it with: git commit --no-verify. Comments such as nosec, nosemgrep and
# gitleaks:allow in the code can hide findings from the tools.
# Exit codes: 0 commit allowed, 1 commit blocked.
set -u
HERE="$(cd "$(dirname "$0")" && pwd -P)"
ROOT="$(cd "$HERE/../.." && pwd -P)"
cd "$ROOT" || exit 1
. "$HERE/lib.sh"

# Facts about the real project, read before ROOT points at the temporary copy.
if is_kit_repo; then export KSS_IS_KIT=1; else export KSS_IS_KIT=0; fi
export KSS_RULES_DIR="$ROOT/scripts/rules"
export KSS_STAGED=1
INSTALLED_SEMGREPIGNORE="$ROOT/.semgrepignore"

manifest_staged=0
while IFS= read -r -d '' f; do
  case "${f##*/}" in requirements.txt|package.json|package-lock.json) manifest_staged=1 ;; esac
done < <(git diff --cached --name-only -z --diff-filter=ACMRT)

STAGE="$(mktemp -d)" || { echo "pre-commit: could not create a temporary directory. Commit blocked." >&2; exit 1; }
trap 'rm -rf "$STAGE"' EXIT
if ! git checkout-index -a -f --prefix="$STAGE/"; then
  echo "pre-commit: could not read the staged files. Commit blocked." >&2
  exit 1
fi
# Git sets GIT_DIR and GIT_INDEX_FILE for hooks. The checks must not see the real repo.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars) GIT_PREFIX 2>/dev/null
# Semgrep: use the installed .semgrepignore (without it Semgrep skips tests/ silently).
[ -f "$INSTALLED_SEMGREPIGNORE" ] && cp -- "$INSTALLED_SEMGREPIGNORE" "$STAGE/.semgrepignore"

ROOT="$STAGE"
cd "$ROOT" || exit 1

blocked=0
warned=0
install_steps() { # prints install steps for tools named in DETAIL
  case "$DETAIL" in *gitleaks\ is\ not\ installed*)
    echo "    Install gitleaks: README, section 'Install gitleaks' (download from the official releases and check it with sha256sum -c)." ;; esac
  case "$DETAIL" in *bandit\ is\ not\ installed*)
    echo "    Install bandit: python3 -m venv \$HOME/.local/share/kss-venv && \$HOME/.local/share/kss-venv/bin/pip install bandit pip-audit" ;; esac
  case "$DETAIL" in *Semgrep\ is\ not\ installed*)
    echo "    Install Semgrep: python3 -m venv \$HOME/.local/share/kss-semgrep-venv && \$HOME/.local/share/kss-semgrep-venv/bin/pip install semgrep" ;; esac
  case "$DETAIL" in *javascript.yml\ is\ missing*)
    echo "    Copy scripts/rules/javascript.yml from the kit." ;; esac
}
report() { # $1 = name, $2 = "block" (errors block) or "warn" (errors only warn)
  case "$STATUS" in
    ok) echo "[OK]       $1" ;;
    findings)
      echo "[BLOCKED]  $1: findings in the staged files" >&2
      printf '%s\n' "$DETAIL" | sed 's/^/    /' >&2
      blocked=1 ;;
    *)
      if [ "$2" = "block" ]; then
        echo "[BLOCKED]  $1 could not run (tool error, not a finding). A check that did not run cannot approve the commit." >&2
        printf '%s\n' "$DETAIL" | sed 's/^/    /' >&2
        install_steps >&2
        blocked=1
      else
        echo "[WARNING]  $1 could not be completed (not a finding, the commit is NOT blocked)" >&2
        printf '%s\n' "$DETAIL" | sed 's/^/    /' >&2
        warned=1
      fi ;;
  esac
}

run_secrets;  report "Secrets (gitleaks)" block
run_static;   report "Static analysis (bandit, Semgrep)" block
if [ "$manifest_staged" -eq 1 ]; then
  run_deps all; report "Dependencies (pip-audit, npm audit)" warn
else
  echo "[SKIP]     Dependencies: no requirements.txt, package.json or package-lock.json is staged."
fi

if [ "$blocked" -eq 1 ]; then
  echo "Commit blocked. Fix the staged files and run git add again. Emergency only: git commit --no-verify skips this check." >&2
  exit 1
fi
[ "$warned" -eq 1 ] && echo "Commit allowed, with the warning above." >&2
exit 0
