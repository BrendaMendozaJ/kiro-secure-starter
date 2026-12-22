#!/usr/bin/env bash
# Optional git pre-commit hook. Install it with: bash scripts/install-git-hook.sh
# Checks the STAGED content, not the working tree: it writes the index to a temporary
# folder (git checkout-index) and runs the kit's checks there. The scripts and the
# Semgrep rules come from this installed kit, never from the staged files.
#   - Secrets (gitleaks) and static analysis (bandit, Semgrep): findings BLOCK the commit.
#     A missing or failing tool also blocks, with install steps.
#   - Dependencies (pip-audit, npm audit) run only when a requirements.txt, package.json or
#     package-lock.json is staged. The staged version is compared with the version in HEAD:
#     the commit is blocked only if it ADDS an advisory that HEAD does not have, and only
#     the new ones are shown. Old vulnerabilities, a file with no version in HEAD (first
#     commit), a failed HEAD audit and network or tool errors only warn.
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
WORK="$(mktemp -d)" || { echo "pre-commit: could not create a temporary directory. Commit blocked." >&2; exit 1; }
HEADDIR=""
trap 'rm -rf "$STAGE" "$WORK" "$HEADDIR"' EXIT
if ! git checkout-index -a -f --prefix="$STAGE/"; then
  echo "pre-commit: could not read the staged files. Commit blocked." >&2
  exit 1
fi
# The committed (HEAD) version of the dependency files, to compare with the staged ones.
# HEAD_STATE: none = no commit yet, ok = extracted, failed = could not be extracted.
HEAD_STATE=none
if [ "$manifest_staged" -eq 1 ] && git rev-parse --verify -q HEAD >/dev/null 2>&1; then
  HEAD_STATE=ok
  HEADDIR="$(mktemp -d)" || HEAD_STATE=failed
  heads=()
  while IFS= read -r -d '' f; do
    case "${f##*/}" in requirements.txt|package.json|package-lock.json) heads+=("$f") ;; esac
  done < <(git ls-tree -r -z --name-only --full-name HEAD)
  if [ "$HEAD_STATE" = ok ] && [ "${#heads[@]}" -gt 0 ]; then
    git archive --format=tar HEAD -- "${heads[@]}" | tar -x -C "$HEADDIR" 2>/dev/null || HEAD_STATE=failed
  fi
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

# ---- Dependencies: compare the staged audit with the audit of HEAD ------------------
# Advisory records (see DEP_ADVISORIES in lib.sh): kind, file, package, id, severity, text.
# An advisory is "the same" when kind, file, package and id are equal.
nlines() { awk 'END { print NR }' "$1"; }
sort_records() { # most severe first, then by package
  awk -F'\t' 'BEGIN { r["critical"]=0; r["high"]=1; r["moderate"]=2; r["medium"]=2; r["low"]=3; r["info"]=4 }
              { printf "%d\t%s\n", ($5 in r) ? r[$5] : 2, $0 }' | sort -s -t $'\t' -k1,1n -k4,4 | cut -f2-
}
npk() { cut -f1,2,3 "$1" | sort -u | awk 'END { print NR }'; }   # packages (per kind and file) in a records file
nadv() { cut -f1,2,4 "$1" | sort -u | awk 'END { print NR }'; }   # distinct advisories (per kind, file and ID)
label() { printf '%s distinct advisories affecting %s packages' "$(nadv "$1")" "$(npk "$1")"; }   # the kit's one wording
fmt_records() { awk -F'\t' '{ printf "- %s (%s): %s [%s]\n", $3, $5, $6, $2 }'; }
sev_summary() {
  awk -F'\t' '!(($1 FS $2 FS $4) in d) { d[$1 FS $2 FS $4] = 1; c[$5]++ }
              END { n = split("critical high moderate medium low info unknown", o, " "); s = ""
                    for (i = 1; i <= n; i++) if (c[o[i]]) s = s (s ? ", " : "") c[o[i]] " " (o[i] == "unknown" ? "with no severity given" : o[i])
                    print s }'
}
only_in_first() { # records of file $1 whose key is not in file $2
  awk -F'\t' 'FILENAME == ARGV[1] { h[$1 FS $2 FS $3 FS $4] = 1; next } !(($1 FS $2 FS $3 FS $4) in h)' "$2" "$1"
}
warn_group() { # $1 = records file, $2 = reason text
  local n files crit
  n="$(nlines "$1")"; [ "$n" -gt 0 ] || return 0
  files="$(cut -f2 "$1" | sort -u | tr '\n' ' ')"
  echo "[WARNING]  Dependencies: $(label "$1") in ${files% } ($(sev_summary < "$1")). $2 The commit is NOT blocked." >&2
  awk -F'\t' '$5 == "critical"' "$1" > "$WORK/crit"
  if [ -s "$WORK/crit" ]; then
    echo "    Critical ones:" >&2
    sort_records < "$WORK/crit" | fmt_records | head -n 20 | sed 's/^/    /' >&2
  fi
  warned=1
}
check_dependencies() {
  local f_aud="$WORK/s.aud" file cls n_new n_rem n_fixed n_old problems
  run_deps all
  printf '%s\n' "$DEP_ADVISORIES" | sed '/^$/d' | sort -u > "$WORK/s.adv"
  printf '%s\n' "$DEP_AUDITED" | sed '/^$/d' | sort -u > "$f_aud"
  problems="$DEP_PROBLEMS"
  : > "$WORK/h.adv"; : > "$WORK/h.aud"
  if [ "$HEAD_STATE" = ok ] && [ -s "$f_aud" ] && [ -n "$(find "$HEADDIR" -type f -print -quit)" ]; then
    ROOT="$HEADDIR"; cd "$HEADDIR" || return 1
    run_deps all
    printf '%s\n' "$DEP_ADVISORIES" | sed '/^$/d' | sort -u > "$WORK/h.adv"
    printf '%s\n' "$DEP_AUDITED" | sed '/^$/d' | sort -u > "$WORK/h.aud"
    ROOT="$STAGE"; cd "$STAGE" || return 1
  fi
  # Sort each staged file's advisories: cmp = HEAD has the file and its audit worked,
  # first = HEAD has no such file, nocmp = HEAD has it but its audit failed.
  : > "$WORK/s.cmp"; : > "$WORK/h.cmp"; : > "$WORK/s.first"; : > "$WORK/s.nocmp"
  while IFS= read -r file; do
    cls=first
    if [ "$HEAD_STATE" = failed ]; then
      cls=nocmp
    elif [ "$HEAD_STATE" = ok ] && [ -e "$HEADDIR/$file" ]; then
      if grep -qxF -- "$file" "$WORK/h.aud"; then cls=cmp; else cls=nocmp; fi
    fi
    F="$file" awk -F'\t' '$2 == ENVIRON["F"]' "$WORK/s.adv" >> "$WORK/s.$cls"
    [ "$cls" = cmp ] && F="$file" awk -F'\t' '$2 == ENVIRON["F"]' "$WORK/h.adv" >> "$WORK/h.cmp"
  done < "$f_aud"
  only_in_first "$WORK/s.cmp" "$WORK/h.cmp" > "$WORK/new.adv"
  only_in_first "$WORK/h.cmp" "$WORK/s.cmp" > "$WORK/fixed.adv"
  only_in_first "$WORK/s.cmp" "$WORK/new.adv" > "$WORK/old.adv"
  n_new="$(nlines "$WORK/new.adv")"; n_rem="$(nlines "$WORK/s.cmp")"; n_fixed="$(nlines "$WORK/fixed.adv")"
  n_old=$((n_rem - n_new))
  local fixed_txt=""
  [ "$n_fixed" -gt 0 ] && fixed_txt=" This commit fixes $(label "$WORK/fixed.adv")."
  if [ "$n_new" -gt 0 ]; then
    echo "[BLOCKED]  Dependencies: this commit ADDS $(label "$WORK/new.adv") that HEAD does not have. Only the new ones are shown:" >&2
    sort_records < "$WORK/new.adv" | fmt_records | head -n 30 | sed 's/^/    /' >&2
    [ "$n_new" -gt 30 ] && echo "    ... $((n_new - 30)) more new ones. Run: bash scripts/check.sh for the full list." >&2
    [ "$n_old" -gt 0 ] && echo "    Other advisories were already in HEAD and are not shown: $(label "$WORK/old.adv").$fixed_txt" >&2
    echo "    Upgrade or remove the new packages and run git add again." >&2
    blocked=1
  elif [ "$n_rem" -gt 0 ]; then
    echo "[WARNING]  Dependencies: $(label "$WORK/s.cmp") remain ($(sev_summary < "$WORK/s.cmp")). All were already in HEAD, so the commit is NOT blocked.$fixed_txt" >&2
    warned=1
  elif [ "$n_fixed" -gt 0 ]; then
    echo "[OK]       Dependencies: this commit fixes $(label "$WORK/fixed.adv"); none remain in the files compared with HEAD."
  fi
  warn_group "$WORK/s.first" "There is no earlier version of the file in HEAD to compare with."
  warn_group "$WORK/s.nocmp" "The comparison with HEAD was not possible (the audit of HEAD failed or HEAD could not be read)."
  if [ -n "$(printf '%s' "$problems" | tr -d '[:space:]')" ]; then
    echo "[WARNING]  Dependencies could not be fully audited (not a finding, the commit is NOT blocked)" >&2
    printf '%s\n' "$problems" | sed '/^$/d' | cut -c1-300 | sed 's/^/    /' >&2
    warned=1
  elif [ "$n_new" -eq 0 ] && [ "$n_rem" -eq 0 ] && [ "$n_fixed" -eq 0 ] && [ ! -s "$WORK/s.first" ] && [ ! -s "$WORK/s.nocmp" ]; then
    echo "[OK]       Dependencies (pip-audit, npm audit): no known vulnerabilities"
  fi
}

run_secrets;  report "Secrets (gitleaks)" block
run_static;   report "Static analysis (bandit, Semgrep)" block
if [ "$manifest_staged" -eq 1 ]; then
  check_dependencies || blocked=1
else
  echo "[SKIP]     Dependencies: no requirements.txt, package.json or package-lock.json is staged."
fi

if [ "$blocked" -eq 1 ]; then
  echo "Commit blocked. Fix the staged files and run git add again. Emergency only: git commit --no-verify skips this check." >&2
  exit 1
fi
[ "$warned" -eq 1 ] && echo "Commit allowed, with the warning above." >&2
exit 0
