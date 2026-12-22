#!/usr/bin/env bash
# Installs the kit's tools in your home folder and copies the kit's checks into a project (Linux).
#
# Usage: bash install.sh /path/to/project [--with-js] [--with-git-hook] [--dry-run] [--force]
#   --with-js        also install Semgrep (JavaScript/TypeScript analysis). Node.js and npm are never installed.
#   --with-git-hook  also install the git pre-commit hook in the project (it must be a git repository).
#   --dry-run        print what would happen and change nothing (no download, no file written).
#   --force          replace project files that differ from the kit's, after copying them to a backup folder.
#
# Tools (all under $HOME, no sudo; versions are pinned in this file):
#   ~/.local/share/kss-venv          bandit, pip-audit
#   ~/.local/share/kss-semgrep-venv  Semgrep (only with --with-js)
#   ~/.local/bin/gitleaks            from the official release, SHA-256 checked before it is extracted
# pip runs with --only-binary=:all:, so no package runs setup code while it installs. Only the
# top-level packages are pinned; the packages they depend on are not hash-checked.
# Project files: .kiro/hooks, .kiro/steering, scripts/hooks, scripts/rules, scripts/check.sh,
# scripts/install-git-hook.sh and .semgrepignore. If one exists and differs, nothing is changed
# (no tool is installed either) and the files are listed. Running it twice is safe.
# Exit codes: 0 done, 1 stopped by a conflict or a requested step not done, 2 error (nothing was changed
# unless the message says so).
set -u

BANDIT_VERSION="1.9.4"
PIP_AUDIT_VERSION="2.10.1"
SEMGREP_VERSION="1.190.0"
GITLEAKS_VERSION="8.30.1"
# SHA-256 of the release files, copied from the official gitleaks_8.30.1_checksums.txt
# (https://github.com/gitleaks/gitleaks/releases/tag/v8.30.1).
GITLEAKS_SHA256_X64="551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb"
GITLEAKS_SHA256_ARM64="e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080"

usage() { sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; }
err() { echo "ERROR: $*" >&2; }
die() { err "$*"; exit 2; }

TARGET_ARG=""; WITH_JS=0; WITH_HOOK=0; DRY=0; FORCE=0
for a in "$@"; do
  case "$a" in
    -h|--help) usage; exit 0 ;;
    --with-js) WITH_JS=1 ;;
    --with-git-hook) WITH_HOOK=1 ;;
    --dry-run) DRY=1 ;;
    --force) FORCE=1 ;;
    -*) err "Unknown option: $a"; usage >&2; exit 2 ;;
    *) [ -z "$TARGET_ARG" ] || die "Only one project folder is allowed."; TARGET_ARG="$a" ;;
  esac
done
[ -n "$TARGET_ARG" ] || { usage >&2; exit 2; }
[ -d "$TARGET_ARG" ] || die "Not a directory: $TARGET_ARG"
TARGET="$(cd "$TARGET_ARG" && pwd -P)" || die "Cannot enter $TARGET_ARG"
SRC="$(cd "$(dirname "$0")" && pwd -P)"
[ -n "${HOME:-}" ] && [ -d "$HOME" ] || die "HOME is not set to a folder."

# ---- prerequisites (read-only) ---------------------------------------------------------
[ "$(uname -s)" = "Linux" ] || die "This installer supports Linux only."
case "$(uname -m)" in
  x86_64|amd64) ARCH=x64; GITLEAKS_SHA256="$GITLEAKS_SHA256_X64" ;;
  aarch64|arm64) ARCH=arm64; GITLEAKS_SHA256="$GITLEAKS_SHA256_ARM64" ;;
  *) die "Unsupported CPU: $(uname -m). Only x86_64 and arm64 have a pinned gitleaks checksum." ;;
esac
missing=""
for c in python3 curl tar sha256sum cmp find sort mktemp install; do
  command -v "$c" >/dev/null 2>&1 || missing="$missing $c"
done
[ -z "$missing" ] || die "Missing commands:$missing. Install them with your package manager, then run this again."
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' \
  || die "Python 3.11 or newer is required (found $(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])'))."
python3 -c 'import venv, ensurepip' 2>/dev/null \
  || die "The Python venv module is missing. On Debian, Ubuntu or Kali: sudo apt install python3-venv python3-pip (this script does not run sudo)."
for d in .kiro/hooks .kiro/steering scripts/hooks scripts/rules scripts/check.sh scripts/install-git-hook.sh .semgrepignore; do
  [ -e "$SRC/$d" ] || die "This is not the kit folder: $SRC/$d is missing."
done

BIN="$HOME/.local/bin"
VENV="$HOME/.local/share/kss-venv"
SGVENV="$HOME/.local/share/kss-semgrep-venv"

# ---- 1. conflicts: nothing is changed before this check passes ----------------------------
FILES=()
while IFS= read -r -d '' f; do FILES+=("$f"); done < <(cd "$SRC" && {
  find .kiro/hooks .kiro/steering scripts/hooks scripts/rules -type f -print0
  printf '%s\0' scripts/check.sh scripts/install-git-hook.sh .semgrepignore
} | sort -z)

NEW=(); SAME=(); CONFLICT=(); REASON=()
for rel in "${FILES[@]}"; do
  dst="$TARGET/$rel"; why=""
  p="$(dirname "$rel")"; bad_dir=0
  while [ "$p" != "." ] && [ -z "$why" ]; do   # every folder above the file, inside the project
    if [ -L "$TARGET/$p" ]; then why="$p is a symbolic link"
    elif [ -e "$TARGET/$p" ] && [ ! -d "$TARGET/$p" ]; then why="$p is not a folder"; fi
    [ -z "$why" ] || bad_dir=1
    p="$(dirname "$p")"
  done
  # Never write through a linked folder, not even with --force: files would land outside the project.
  [ "$bad_dir" -eq 0 ] || die "$TARGET/$rel: $why. Fix that folder yourself; --force does not replace folders. Nothing was changed."
  if [ -z "$why" ]; then
    if [ -L "$dst" ]; then why="is a symbolic link"
    elif [ -e "$dst" ] && [ ! -f "$dst" ]; then why="is not a regular file"
    elif [ -f "$dst" ]; then
      if cmp -s -- "$SRC/$rel" "$dst"; then SAME+=("$rel"); continue; else why="differs from the kit's file"; fi
    else NEW+=("$rel"); continue
    fi
  fi
  CONFLICT+=("$rel"); REASON+=("$why")
done

TOOL_CONFLICT=""
if [ -e "$BIN/gitleaks" ] || [ -L "$BIN/gitleaks" ]; then
  have="$("$BIN/gitleaks" version 2>/dev/null | head -n 1)"
  [ "$have" = "$GITLEAKS_VERSION" ] || TOOL_CONFLICT="$BIN/gitleaks is not version $GITLEAKS_VERSION (it reports: ${have:-nothing})"
fi

if { [ "${#CONFLICT[@]}" -gt 0 ] || [ -n "$TOOL_CONFLICT" ]; } && [ "$FORCE" -eq 0 ]; then
  echo "Stopped. Nothing was changed. These files differ from the kit's:" >&2
  for i in "${!CONFLICT[@]}"; do echo "  $TARGET/${CONFLICT[$i]}  (${REASON[$i]})" >&2; done
  [ -z "$TOOL_CONFLICT" ] || echo "  $TOOL_CONFLICT" >&2
  echo "Review them, then run again with --force to replace them. --force copies each one to a backup folder first." >&2
  exit 1
fi

# ---- plan ------------------------------------------------------------------------------
echo "Project:  $TARGET"
echo "Tools in: $HOME/.local (versions: bandit $BANDIT_VERSION, pip-audit $PIP_AUDIT_VERSION, gitleaks $GITLEAKS_VERSION$([ "$WITH_JS" -eq 1 ] && echo ", semgrep $SEMGREP_VERSION"))"
echo "Files:    ${#NEW[@]} new, ${#SAME[@]} already identical, ${#CONFLICT[@]} to replace after a backup"
if [ "$DRY" -eq 1 ]; then
  echo "[DRY RUN] Nothing is downloaded or written. It would:"
  echo "  - ensure bandit==$BANDIT_VERSION and pip-audit==$PIP_AUDIT_VERSION in $VENV (pip --only-binary=:all:)"
  [ "$WITH_JS" -eq 1 ] && echo "  - ensure semgrep==$SEMGREP_VERSION in $SGVENV (pip --only-binary=:all:)"
  echo "  - ensure gitleaks $GITLEAKS_VERSION ($ARCH) in $BIN, after a SHA-256 check"
  for rel in "${NEW[@]}"; do echo "  - copy   $TARGET/$rel"; done
  for rel in "${CONFLICT[@]}"; do echo "  - back up and replace   $TARGET/$rel"; done
  [ -z "$TOOL_CONFLICT" ] || echo "  - back up and replace   $BIN/gitleaks"
  [ "$WITH_HOOK" -eq 1 ] && echo "  - run scripts/install-git-hook.sh in the project$(git -C "$TARGET" rev-parse --git-dir >/dev/null 2>&1 || echo ' (it is not a git repository now, so this step would fail)')"
  exit 0
fi

TMP=""; trap '[ -n "$TMP" ] && rm -rf "$TMP"' EXIT
TMP="$(mktemp -d)" || die "Could not create a temporary folder."
BACKUP="$TARGET/.kss-backup-$(date +%Y%m%d-%H%M%S)"
[ ! -e "$BACKUP" ] || BACKUP="$BACKUP-$$"
TOOL_BACKUP="$HOME/.local/share/kss-backup-$(date +%Y%m%d-%H%M%S)-$$"   # outside the project, so it is never committed

# ---- 2. tools ------------------------------------------------------------------------------
pipenv_ok() { # $1 = venv, rest = name==version
  local v="$1"; shift
  [ -x "$v/bin/python" ] || return 1
  "$v/bin/python" - "$@" <<'PY' 2>/dev/null
import sys
from importlib.metadata import version, PackageNotFoundError
for spec in sys.argv[1:]:
    n, _, want = spec.partition("==")
    try:
        if version(n) != want:
            sys.exit(1)
    except PackageNotFoundError:
        sys.exit(1)
PY
}
ensure_venv() { # $1 = venv, rest = name==version
  local v="$1"; shift
  if pipenv_ok "$v" "$@"; then echo "[OK]       Already installed in $v: $*"; return 0; fi
  echo "Installing in $v: $*"
  mkdir -p "$(dirname "$v")" || return 1
  [ -x "$v/bin/python" ] || python3 -m venv "$v" || { err "Could not create the virtual environment $v"; return 1; }
  "$v/bin/python" -m pip install --only-binary=:all: --no-input --disable-pip-version-check --quiet "$@" \
    || { err "pip failed for: $*. Nothing built or ran setup code (--only-binary=:all:). Check your network, then run this again."; return 1; }
  pipenv_ok "$v" "$@" || { err "After install, $v does not have the pinned versions."; return 1; }
  echo "[OK]       Installed in $v: $*"
}
install_gitleaks() {
  if [ -z "$TOOL_CONFLICT" ] && [ -x "$BIN/gitleaks" ]; then echo "[OK]       Already installed: $BIN/gitleaks $GITLEAKS_VERSION"; return 0; fi
  local file="gitleaks_${GITLEAKS_VERSION}_linux_${ARCH}.tar.gz" got
  local url="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/$file"
  echo "Downloading $url"
  curl --proto '=https' --tlsv1.2 -fsSL -o "$TMP/$file" "$url" || { err "Download failed. Nothing was installed for gitleaks."; return 1; }
  got="$(sha256sum "$TMP/$file" | cut -d' ' -f1)"
  if [ "$got" != "$GITLEAKS_SHA256" ]; then
    err "SHA-256 mismatch for $file. Expected $GITLEAKS_SHA256 but got $got. Nothing was extracted or installed."
    return 1
  fi
  echo "[OK]       SHA-256 of $file matches the pinned value."
  mkdir -p "$TMP/gl" && tar -xzf "$TMP/$file" -C "$TMP/gl" gitleaks || { err "Could not extract gitleaks."; return 1; }
  mkdir -p "$BIN" || return 1
  if [ -n "$TOOL_CONFLICT" ]; then
    mkdir -p "$TOOL_BACKUP" && mv -- "$BIN/gitleaks" "$TOOL_BACKUP/gitleaks" || { err "Could not back up $BIN/gitleaks"; return 1; }
    echo "Backed up the old gitleaks to $TOOL_BACKUP/gitleaks"
  fi
  install -m 755 "$TMP/gl/gitleaks" "$BIN/gitleaks" || return 1
  echo "[OK]       Installed $BIN/gitleaks ($("$BIN/gitleaks" version 2>&1 | head -n 1))"
}

# gitleaks first: it is the check that can fail on a bad download, before pip installs anything.
install_gitleaks || exit 2
ensure_venv "$VENV" "bandit==$BANDIT_VERSION" "pip-audit==$PIP_AUDIT_VERSION" || exit 2
if [ "$WITH_JS" -eq 1 ]; then
  ensure_venv "$SGVENV" "semgrep==$SEMGREP_VERSION" || exit 2
fi

# ---- 3. project files ----------------------------------------------------------------------
for rel in "${CONFLICT[@]}"; do
  mkdir -p "$BACKUP/$(dirname "$rel")" && mv -- "$TARGET/$rel" "$BACKUP/$rel" || die "Could not back up $TARGET/$rel. Stopped; files already moved are in $BACKUP."
done
[ "${#CONFLICT[@]}" -eq 0 ] || echo "Backed up ${#CONFLICT[@]} file(s) to $BACKUP"
for rel in "${NEW[@]}" "${CONFLICT[@]}"; do
  mkdir -p "$(dirname "$TARGET/$rel")" && cp -- "$SRC/$rel" "$TARGET/$rel" || die "Could not copy $rel"
done
echo "[OK]       Project files: ${#NEW[@]} copied, ${#CONFLICT[@]} replaced, ${#SAME[@]} already identical."

# ---- 4. optional git hook -----------------------------------------------------------------
rc=0
if [ "$WITH_HOOK" -eq 1 ]; then
  if bash "$TARGET/scripts/install-git-hook.sh" "$TARGET"; then
    echo "[OK]       Git pre-commit hook is installed."
  else
    echo "[NOT DONE] The git pre-commit hook was not installed (see the message above). The rest is installed." >&2
    rc=1
  fi
fi

# ---- 5. what is still missing ----------------------------------------------------------------
if [ "$WITH_JS" -eq 1 ]; then
  if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
    echo "[MISSING]  Node.js and/or npm were not found. This script never installs them."
    echo "           Semgrep is installed, so JavaScript/TypeScript code is analyzed. Without npm, 'npm audit' cannot run:"
    echo "           the checks report package-lock.json as NOT AUDITED (not a clean result). Install Node.js and npm"
    echo "           yourself (your distribution or https://nodejs.org), then run 'bash scripts/check.sh' again."
  fi
else
  echo "[NOTE]     JavaScript/TypeScript: Semgrep was not installed. In a project with JS/TS files the checks report"
  echo "           'Semgrep is not installed' (exit 2, never clean). Run this again with --with-js to add it."
fi
case ":$PATH:" in *":$BIN:"*) ;; *) echo "[NOTE]     $BIN is not in your PATH. The kit's scripts look there themselves; add it only to run gitleaks by hand." ;; esac
echo "Next: cd \"$TARGET\" && bash scripts/check.sh"
exit "$rc"
