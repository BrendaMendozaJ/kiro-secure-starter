# Test plan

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
