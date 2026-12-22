# Test plan

## Final run: install.sh and wording (2026-12-22)

Kali GNU/Linux Rolling x86_64, Python 3.14.10, Node.js v24.24.0, npm 12.2.3, internet available. No commit, push or `sudo`.

| Command | Result |
|---|---|
| `bash scripts/verify.sh` | 6 `[OK]`, `ALL CHECKS PASSED.`, exit 0 |
| `bash scripts/test-hooks.sh` | `RESULT: 74 passed, 0 failed, 0 skipped`, exit 0 |
| `bash scripts/test-student-install.sh` | `RESULT: 24 passed, 0 failed`, exit 0 |
| `bash scripts/test-install.sh` | `RESULT: 34 passed, 0 failed`, exit 0 |
| `bash scripts/check.sh` | 3 `[OK]`, `Result: all clean.`, exit 0 |

`scripts/test-install.sh` uses a temporary `HOME`, a PATH with no node, npm or semgrep, and real downloads (gitleaks 8.30.1 from GitHub, bandit 1.9.4, pip-audit 2.10.1 and Semgrep 1.190.0 from PyPI with `--only-binary=:all:`):

| Case | Result |
|---|---|
| New Python-only project | exit 0; 16 files copied (hooks, steering, rules, `check.sh`, `.semgrepignore`); no specs, demo-app, docs, tests; gitleaks 8.30.1, bandit and pip-audit installed; Semgrep not installed; `check.sh` exit 0 |
| Second run | exit 0; project and HOME byte-for-byte unchanged; "Already installed", "16 already identical" |
| Conflict (own `scripts/check.sh`) | exit 1; file listed; project and an empty HOME unchanged |
| `--force` | exit 0; backup in `.kss-backup-*` holds the original; the file is the kit's; the next run has no conflict |
| `--dry-run --with-js --with-git-hook` | exit 0; HOME and project still empty |
| Path `my project (copy)/with  spaces` | files copied; hook step exit 1 because it was not a git repository (reported); after `git init`, exit 0 and the hook is installed |
| Wrong checksum (all-zero value in a copy of `install.sh`) | exit 2, "SHA-256 mismatch"; nothing installed in HOME, nothing copied |
| `--with-js` without node on PATH | Semgrep 1.190.0 installed; message "Node.js and/or npm were not found. This script never installs them."; `check.sh` reports `kss-js-eval app.js:1` |
| Commit with the installed hook | clean commit allowed; commit with a random `ghp_` token (made at run time) blocked, `[BLOCKED]  Secrets (gitleaks)`, exit 1, no commit created |

The x64 SHA-256 in `install.sh` matched the real download (the check passed). The arm64 value was copied from the official checksums file and was **not** run.

**Wording.** `check.sh` and the pre-commit hook now both say "N distinct advisories affecting M packages" (pip-audit and `npm audit`). N counts each advisory ID once per lockfile; severity totals use those distinct advisories; M is the number of packages with at least one advisory. Real Next.js lockfile created today in `/tmp` (`next@9.0.0 react@16.9.0 react-dom@16.9.0`, `npm install --package-lock-only --ignore-scripts --legacy-peer-deps`; not committed): `npm audit` metadata `total: 42`, and

```
check.sh:  Total: 41 distinct advisories affecting 42 packages (2 critical, 15 high, 16 moderate, 8 low).
(re-run today after the change: `npm audit` metadata total 42; the earlier per-package count for that lockfile was 142 advisories. The hook output was not re-run on this lockfile.)
```

Other lockfiles tried the same day, `npm audit` total: `next@13.0.0` 2, `next@9.5.0` 83, `next@10.0.0` 46, `next@11.0.0` 22, `next@12.0.0` 21. The project that gave "92 known vulnerabilities" and "41 vulnerable packages" was not on the machine, so it was not re-run and no 41-package project was reproduced. A first version that counted only a package's own advisories gave "35 advisories in 2 packages" for `next@13.0.0`, which hid the packages vulnerable through a dependency; the final version gives each such package the advisories of its dependency, so M equals what npm reports. `demo-app/requirements.txt`: "10 distinct advisories affecting 2 packages". `scripts/test-hooks.sh` was updated to expect the new wording (39 distinct advisories affecting 48 packages in its synthetic lockfile). New tests: one advisory inherited by 3 packages is "1 distinct advisories affecting 3 packages" in `check.sh`, the dependency hook and the pre-commit hook.

**Not verified:** arm64; distributions other than Kali; `install.sh --with-git-hook` into a repository whose `pre-commit` hook already exists (only `install-git-hook.sh`'s refusal is tested elsewhere); transitive Python dependencies of the installed tools are not hash-checked.

## Earlier runs

Run on 2026-12-22 on Kali GNU/Linux Rolling with Python 3.14.10, bandit 1.9.4, pip-audit 2.10.1 and gitleaks 8.30.1. PyPI was reachable. No result is invented. Hook scripts were run by hand with `</dev/null`; they were run inside Kiro IDE in the retest described below.

## Results

| Test | Result |
|---|---|
| `bash scripts/verify.sh` | see "Final run" at the end of this file |
| demo-app with Flask 3.0.0 and Werkzeug 3.0.0 | installed in a temporary venv, started on `127.0.0.1:5000` (`/proc/net/tcp` shows `0100007F:1388` listening), `/search?name=ana` returned `{"results":[[1,"ana"]]}` with HTTP 200, `name=x' OR '1'='1` returned both rows (the injection works), and after stopping the process the port refused connections |
| `bandit -r demo-app` | `B608` in `demo-app/app.py` line 24 |
| `pip-audit -r demo-app/requirements.txt --disable-pip --no-deps -f json` | 17 entries (flask 3.0.0: 2, werkzeug 3.0.0: 15), **10 unique `id` values**, exit 1. `PYSEC-2026-1860` and `PYSEC-2026-3417` are aliases of CVE-2024-49767, so there are 9 distinct CVEs. |
| Hooks on the kit repo (demo-app skipped) | secrets and static analysis: "ran: no findings." JSON, exit 0. Dependencies: no output, exit 0 |
| Hooks on a copy with a random `ghp_` token, `subprocess` with `shell=True` and a vulnerable pin | each printed one JSON `block` object naming the finding (gitleaks `github-pat` at `cfg.txt:1` with the value hidden, bandit B602 and B404, pip-audit IDs), exit 0 |
| **Code execution test:** harmless local package whose `setup.py` writes a marker file, referenced as `harmlesspkg @ file://.../pkg` | Control: `pip-audit -r` without flags **created the marker**. With the hook (`--disable-pip --no-deps`) and with `check.sh`, **no marker was created**, and the dependency was reported as NOT AUDITED. The package is not in the repo. |
| Unpinned requirement (`flask>=3`) | hook says "NOT AUDITED ... pin exact versions", no checksum stored |
| Pinned requirement plus URL requirement | vulnerability finding for the pinned one, and the URL one listed as NOT AUDITED, no checksum stored |
| Clean pinned requirement (`six==1.17.0`, `packaging==25.0`) | no output (the dependency hook stays silent when clean), checksum stored |
| Checksum cache | unchanged `requirements.txt`: no output, pip-audit not run. Edited file with a dead proxy: "DID NOT RUN (tool error, not a finding)", nothing stored. Retry with network: findings reported and checksum stored. |
| Bandit missing from PATH | JSON says "DID NOT RUN (tool error, not a finding)" |
| gitleaks and git-ignored files | In a git repo with an untracked `.env` holding a random token: not ignored, reported. Ignored by `.gitignore`: silent (hook and `check.sh`). Ignored `.env` plus a non-ignored `leak.py`: only `leak.py` reported. `.env` tracked with `git add -f`: reported. No git repo: reported. |
| `scripts/check.sh` | kit repo: 3 `[OK]`, exit 0. Project with findings: exit 1. Tools missing from PATH: exit 2. Requirement not audited: `[ERROR]`, exit 2. |
| README gitleaks block, run as written with `X.Y.Z` replaced by `8.30.1` | In bash and in zsh, with a temporary `HOME`: `gitleaks_8.30.1_linux_x64.tar.gz: OK`, `gitleaks version` printed `8.30.1`, and the working directory was unchanged afterwards. With the tarball corrupted before the check: `FAILED`, the shell stopped before extracting, and `~/.local/bin` was not created. It needed no correction. |

Checksums are stored in `${KSS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter}`, outside the repo. The tests used `KSS_STATE_DIR` pointing to a temporary folder.

## Kiro IDE retest and open items

Retested on 2026-12-22 in Kiro IDE 1.7.61 on Kali, Python 3.14.10, model Auto:

- All three `PostToolUse` hooks fire on file writes and their findings reach the agent: bandit B608, gitleaks `github-pat` with the value hidden, pip-audit PYSEC-2026-2151.
- Steering loads ("Included Steering" is shown).
- **Verified** on 2026-12-22 (Kiro IDE 1.7.61, Kali): the JavaScript/TypeScript checks inside Kiro IDE. This test found the case the earlier SQL rule missed: `const query = `SELECT ... ${x}`; db.query(query)`. The rule was rewritten in taint mode. It follows data inside one function, not across functions or files.
- New SQL examples in `tests/rules/javascript.js` and `.ts` (unsafe: query in a variable, `let` plus `+=`, `.concat`, `{ text: ... }`, multi-line template, class method; safe: placeholders, `+=` with a literal, LIKE value as a parameter, cache key, URL). Known miss: a function that only returns the SQL text is not reported.
- Secrets and static analysis report "ran: no findings." when clean. The dependency hook stays silent when clean or unchanged.
- Files created through shell commands did not trigger any hook. Hooks scan the whole project, so the next file write should catch them. Observed for secrets, not tested for bandit.

Open items:

- `dependencies.json` timeout of 120 s with many `requirements.txt` files or a slow network: not tested.
- Full text of the CWE pages (only the number and title or description were read): not verified.
- Transitive dependencies are not audited by design (see the README).

## Final run (2026-12-22, after all changes)

- `bash scripts/verify.sh`: 4 `[OK]` lines, `ALL CHECKS PASSED.`, exit 0.
- `bash scripts/check.sh` on the kit repo: 3 `[OK]`, `Result: all clean.`, exit 0.
- `secrets.sh` and `static-analysis.sh` on the kit repo: "ran: no findings." JSON, exit 0. `dependencies.sh`: no output, exit 0.
## JavaScript/TypeScript support (2026-12-22)
Environment: Kali, Node.js v24.24.0, npm 12.2.3, Semgrep 1.190.0, Python 3.14.10, bandit 1.9.4, pip-audit 2.10.1, gitleaks 8.30.1. Hooks were run by hand with `</dev/null`, in copies of the kit under `/tmp/kt/*` created with only `.kiro/hooks`, `scripts/hooks`, `scripts/check.sh`, `scripts/rules/javascript.yml` and `.semgrepignore`. The Kiro IDE was not used for these tests. Nothing was committed or pushed, and no `sudo` was used.
### 1. One safe and one unsafe example per rule
`semgrep --test --config scripts/rules --metrics=off --disable-version-check tests/rules` (the examples were first in `scripts/rules` and were moved to `tests/rules`, so a project that copies `scripts/rules` does not receive unsafe code):
```
7/7: ✓ All tests passed
No tests for fixes found.
```
`--json` showed every rule `passed=True` against both `javascript.js` and `javascript.ts`. Through the hook, a project holding the 17 unsafe examples (`ruleid` lines) reported:
```
- kss-js-eval app.js:5 (CWE-95)                          - kss-js-sql-built-from-text app.js:21 (CWE-89)
- kss-js-eval app.js:7 (CWE-95)                          - kss-js-sql-built-from-text app.js:23 (CWE-89)
- kss-js-function-constructor app.js:9 (CWE-95)          - kss-js-sql-built-from-text app.js:25 (CWE-89)
- kss-js-function-constructor app.js:11 (CWE-95)         - kss-js-innerhtml-dynamic app.js:27 / 29 / 31 (CWE-79)
- kss-js-child-process-dynamic-command app.js:13/15/17/19 (CWE-78)
- kss-js-document-write-dynamic app.js:33 (CWE-79)       - kss-js-tls-verification-disabled app.js:35 / 37 (CWE-295)
```
That is 17 findings for 17 unsafe examples. The 17 safe examples: `{"hookSpecificOutput": ... "Static analysis ran: no findings."}`. A TypeScript file with ``cp.execSync(`echo ${name}`)`` (`import * as cp from "node:child_process"`) gave `kss-js-child-process-dynamic-command a.ts:2 (CWE-78)`.
Bugs found and fixed while testing: a `$1` in a rule message was treated by Semgrep as a metavariable and tripled the findings; `metavariable-regex` is anchored at the start of the value; a greedy `.+` in `pattern-regex` made one SQL finding disappear; Semgrep's default ignore list skips `test/`, `tests/` and `*.min.js` (fixed with `.semgrepignore`, then `tests/a.js`, `test/b.js` and `src/e.min.js` were reported).
### 2. Lockfile project with preinstall/postinstall scripts
Project: root `package.json` with `preinstall`, `install`, `postinstall`, `prepare`, `preaudit` and `postaudit` scripts that each `touch` a file in `canary/`, plus a `file:evil` dependency whose `package.json` also has `preinstall` and `postinstall` markers, and a lockfile with `lodash@4.17.15`. Control: `npm run preinstall` created `canary/root-preinstall` (so the markers work); it was deleted. A spy `npm` earlier on `PATH` logged every call and ran the real one.
```
== run 1 (lock changed/new)   -> {"decision": "block", "reason": "Dependency audit FOUND SECURITY ISSUES ...
== run 2 (lock unchanged)     -> (no output)
== every npm invocation recorded:  npm audit --package-lock-only --json
canaries: 0; node_modules present: no
```
The finding text was `- lodash (high): Command Injection in lodash https://github.com/advisories/GHSA-35jh-r3h4-6jhm; Prototype Pollution in lodash https://github.com/advisories/GHSA-p6mc-m468-83gw [fix: lodash@4.18.1]`. `check.sh` on the same project: `[FINDING] Dependencies (pip-audit, npm audit)`, 0 canary files.
### 3. Python-only project without Node or Semgrep on PATH
`env -i HOME=<empty dir> PATH=<dir with symlinks to bash, python3, find, ... bandit, pip-audit, gitleaks only>`:
```
node       (not found)
npm        (not found)
semgrep    (not found)
bandit     /tmp/kt/pybin/bandit
== clean project: check.sh rc=0
[OK]       Static analysis (bandit: Python, Semgrep: JS/TS): no problems found.
[OK]       Dependencies (pip-audit, npm audit): no problems found.
== project with subprocess shell=True: [FINDING] bandit B602 (HIGH) ./app.py:3, rc=1
```
With the same PATH, a project that also has `x.js` and a `package.json` without lockfile gave exit 2: `Semgrep is not installed, so JavaScript/TypeScript files were NOT analyzed ... tool error, not a finding` and `./package.json: NOT AUDITED (no package-lock.json) ... This is not a clean result.` `bash scripts/verify.sh` with that PATH: bandit, pip-audit and gitleaks `[OK]`, then `[SKIP]` for Semgrep and npm, `ALL RUN CHECKS PASSED (2 skipped ...)`, exit 0.
### 4. No network
Run inside `unshare -rn` (user and network namespace; `curl https://registry.npmjs.org/` gave `Could not resolve host`):
```
Dependency audit NOT AUDITED (this is NOT a clean result, and not a vulnerability finding). ...
npm audit failed on ./package-lock.json (exit code 1): NOT AUDITED. Likely no network or the registry is unreachable. This is a tool error, not a finding.
npm warn audit request to https://registry.npmjs.org/-/npm/v1/security/advisories/bulk failed, reason: getaddrinfo EAI_AGAIN registry.npmjs.org
[ERROR]    Dependencies (pip-audit, npm audit) (tool error, not a finding)   (check.sh, rc=2)
```
The state file was empty (0 bytes), so the next run with network reported the finding again. Semgrep on the unsafe project inside the same namespace still reported its findings (it needs no network).
### 5. Other cases
| Case | Result |
|---|---|
| `package.json` without a lockfile | hook: `NOT AUDITED (no package-lock.json) ... not a clean result`; `check.sh` rc=2 |
| `package.json` with only `yarn.lock` | same "not audited" message |
| npm workspace: `packages/a/package.json` with a root `package-lock.json` | covered by the root lock; hook silent, `check.sh` all clean |
| Kit repo: `check.sh`, the three hooks, `verify.sh` | 3 `[OK]`, rc=0; hooks print "ran: no findings." and nothing for dependencies; `verify.sh` 6 `[OK]`, `ALL CHECKS PASSED.` |
Open items: the exact fields `npm audit` sends are not verified; `npm audit` was only tested against `lodash`, one vulnerable package; Semgrep timeout of 100 s inside a 120 s hook timeout on very large repos is untested.
