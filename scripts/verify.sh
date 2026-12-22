#!/usr/bin/env bash
# Verifies the kit. Exit 0 only if every check that ran passed. The JavaScript/TypeScript
# checks (Semgrep, npm) are skipped, and reported as [SKIP], when those tools are missing,
# so a Python-only machine can still verify the Python side.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2
export PATH="$HOME/.local/bin:$HOME/.local/share/kss-venv/bin:$PATH:$HOME/.local/share/kss-semgrep-venv/bin"

TMP=""
cleanup() { [ -n "$TMP" ] && rm -rf "$TMP"; }
trap cleanup EXIT

failures=0
skipped=0
skip() { echo "[SKIP]  $1"; skipped=$((skipped + 1)); }
ok()   { echo "[OK]    $1"; }
bad()  { echo "[FAIL]  $1" >&2; failures=$((failures + 1)); }

# 1. Tools
missing=0
for h in bandit pip-audit gitleaks python3; do
  if ! command -v "$h" >/dev/null 2>&1; then
    echo "[MISSING] Tool not found: '$h'." >&2
    missing=1
  fi
done
if [ "$missing" -eq 1 ]; then
  echo "" >&2
  echo "Install what is missing by following the 'Installation' section of README.md:" >&2
  echo "  - bandit and pip-audit: python3 -m venv $HOME/.local/share/kss-venv && $HOME/.local/share/kss-venv/bin/pip install bandit pip-audit" >&2
  echo "  - gitleaks: download it from the official releases and verify it with sha256sum -c (see README.md)." >&2
  echo "Then run again: bash scripts/verify.sh" >&2
  exit 3
fi

# 2. bandit must report B608 in demo-app
if bandit -r demo-app -f json -q 2>/dev/null | python3 -c '
import json, sys
d = json.load(sys.stdin)
sys.exit(0 if any(r.get("test_id") == "B608" for r in d.get("results", [])) else 1)'; then
  ok "bandit found B608 (SQL built from text) in demo-app."
else
  bad "bandit did NOT find B608 in demo-app. Check demo-app/app.py."
fi

# 3. pip-audit must report at least one vulnerability
if pip-audit -r demo-app/requirements.txt --disable-pip --no-deps -f json 2>/dev/null | python3 -c '
import json, sys
d = json.load(sys.stdin)
n = sum(len(x.get("vulns", [])) for x in d.get("dependencies", []))
sys.exit(0 if n >= 1 else 1)'; then
  ok "pip-audit reported at least one vulnerability in demo-app/requirements.txt."
else
  bad "pip-audit did NOT report vulnerabilities (or there is no network). It needs internet to query PyPI/OSV."
fi

# 4. gitleaks must detect a random fake secret created now
TMP="$(mktemp -d)"
suffix="$(python3 -c 'import secrets,string;a=string.ascii_letters+string.digits;print("".join(secrets.choice(a) for _ in range(36)))')"
printf 'token = "ghp_%s"\n' "$suffix" > "$TMP/probe.txt"
gitleaks detect --no-git --source "$TMP" --redact --no-banner >/dev/null 2>&1
code=$?
if [ "$code" -eq 1 ]; then
  ok "gitleaks detected the temporary fake secret (exit code 1)."
elif [ "$code" -eq 0 ]; then
  bad "gitleaks did NOT detect the temporary fake secret. Check your gitleaks version."
else
  bad "gitleaks failed with exit code $code (not a detection). Check the version and flags."
fi
rm -rf "$TMP"; TMP=""

# 5. gitleaks on the repo: 0 findings
if gitleaks detect --no-git --source "$ROOT" --redact --no-banner >/dev/null 2>&1; then
  ok "gitleaks: 0 findings in the repository."
else
  bad "gitleaks found secrets in the repo (or failed). Run: gitleaks detect --no-git --source . --redact"
fi

# 6. JavaScript/TypeScript static analysis (optional: needs Semgrep). Runs our own rules on
#    tests/rules/javascript.js and .ts: every "ruleid" line must be reported, every "ok" line must not.
if command -v semgrep >/dev/null 2>&1; then
  if SEMGREP_SEND_METRICS=off SEMGREP_ENABLE_VERSION_CHECK=0 semgrep --test --config scripts/rules --metrics=off --disable-version-check tests/rules >/dev/null 2>&1; then
    ok "Semgrep: every rule in scripts/rules/javascript.yml flags its unsafe example and ignores its safe one (tests/rules)."
  else
    bad "Semgrep rule tests failed. Run: semgrep --test --config scripts/rules --metrics=off --disable-version-check tests/rules"
  fi
else
  skip "Semgrep not installed: JavaScript/TypeScript rule tests not run. See README, 'Install Semgrep'."
fi
# 7. npm audit on a throwaway lockfile with a known-vulnerable package (optional: needs npm and internet).
#    Only "npm audit --package-lock-only --json" runs. Nothing is installed and no script can run.
if command -v npm >/dev/null 2>&1; then
  TMP="$(mktemp -d)"
  printf '{"name":"kss-probe","version":"1.0.0","private":true,"dependencies":{"lodash":"4.17.15"}}\n' > "$TMP/package.json"
  printf '{"name":"kss-probe","version":"1.0.0","lockfileVersion":3,"requires":true,"packages":{"":{"name":"kss-probe","version":"1.0.0","dependencies":{"lodash":"4.17.15"}},"node_modules/lodash":{"version":"4.17.15","resolved":"https://registry.npmjs.org/lodash/-/lodash-4.17.15.tgz"}}}\n' > "$TMP/package-lock.json"
  if (cd "$TMP" && NPM_CONFIG_UPDATE_NOTIFIER=false timeout 100 npm audit --package-lock-only --json 2>/dev/null) | python3 -c '
import json, sys
d = json.load(sys.stdin)
sys.exit(0 if "error" not in d and d["metadata"]["vulnerabilities"]["total"] >= 1 else 1)'; then
    ok "npm audit reported a known vulnerability in a throwaway lockfile (lodash 4.17.15)."
  else
    bad "npm audit did NOT report vulnerabilities (or there is no network). It needs internet to query the npm registry."
  fi
  rm -rf "$TMP"; TMP=""
else
  skip "npm not installed: npm audit check not run."
fi
if [ "$failures" -eq 0 ]; then
  if [ "$skipped" -gt 0 ]; then
    echo "ALL RUN CHECKS PASSED ($skipped skipped, see [SKIP] lines; JavaScript/TypeScript support was not fully verified)."
  else
    echo "ALL CHECKS PASSED."
  fi
  exit 0
fi
echo "$failures check(s) failed." >&2
exit 1
