#!/usr/bin/env bash
# Installs the optional git pre-commit hook (scripts/hooks/pre-commit.sh) in a git project.
# It respects core.hooksPath and never overwrites an existing hook: if a pre-commit file
# is already there, it changes nothing and tells you how to add the kit's line yourself.
# To remove the hook, delete the file it names.
#
# Usage: bash scripts/install-git-hook.sh [PROJECT_DIR]   (default: the folder that contains scripts/)
# Exit codes: 0 installed (or already installed), 1 nothing changed (existing hook or not a git project), 2 error.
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
if [ ! -f "$ROOT/scripts/hooks/pre-commit.sh" ]; then
  echo "Missing $ROOT/scripts/hooks/pre-commit.sh. Copy the kit's scripts/hooks folder first (see README)." >&2
  exit 2
fi
top="$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" || { echo "$ROOT is not a git repository. Run git init first." >&2; exit 1; }
if [ "$(cd "$top" && pwd -P)" != "$ROOT" ]; then
  echo "$ROOT is inside the git repository $top. Run this script from that repository's root." >&2
  exit 1
fi
# git resolves core.hooksPath and the default .git/hooks (also for worktrees).
hp="$(git -C "$ROOT" rev-parse --git-path hooks)" || exit 2
case "$hp" in /*) ;; *) hp="$ROOT/$hp" ;; esac
hook="$hp/pre-commit"
MARK="# kiro-secure-starter pre-commit hook"

if [ -e "$hook" ] || [ -L "$hook" ]; then
  if [ -f "$hook" ] && [ ! -L "$hook" ] && grep -qF "$MARK" "$hook"; then
    echo "Already installed: $hook"
    exit 0
  fi
  echo "A pre-commit hook already exists: $hook" >&2
  echo "Nothing was changed. To use both, add this line to that file yourself:" >&2
  echo "  bash \"\$(git rev-parse --show-toplevel)/scripts/hooks/pre-commit.sh\" || exit 1" >&2
  exit 1
fi

mkdir -p -- "$hp" || exit 2
# The hook finds the project at commit time, so a shared core.hooksPath works for several repos.
{
  printf '#!/usr/bin/env bash\n'
  printf '%s\n' "$MARK"
  printf 'top="$(git rev-parse --show-toplevel)" || exit 1\n'
  printf 'if [ ! -f "$top/scripts/hooks/pre-commit.sh" ]; then\n'
  printf '  echo "kiro-secure-starter: scripts/hooks/pre-commit.sh not found in $top, check skipped." >&2\n'
  printf '  exit 0\n'
  printf 'fi\n'
  printf 'exec bash "$top/scripts/hooks/pre-commit.sh"\n'
} > "$hook" || exit 2
chmod 755 "$hook" || exit 2
echo "Installed: $hook"
echo "It checks the staged files on every commit. 'git commit --no-verify' skips it."
