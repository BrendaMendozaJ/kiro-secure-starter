# Design: kiro-secure-starter

## Kit layout

```
.kiro/
  steering/   rules for the agent (3 files)
  hooks/      automatic checks (3 JSON files, v1, PostToolUse)
  specs/      this specification
demo-app/     Flask/SQLite app with intentional flaws
scripts/
  verify.sh   checks that the kit works
  check.sh    checks a project after manual edits
  hooks/      lib.sh (shared checks) and one script per hook
docs/         sources.md and test-plan.md
README.md, README.es.md, LICENSE
```

## Steering

Each file starts with YAML front matter.

| File | Mode | When it loads |
|---|---|---|
| `security-base.md` | `inclusion: always` | Always. It is short to save context. |
| `secure-python.md` | `inclusion: fileMatch`, `fileMatchPattern: "**/*.py"` | When working with Python files. |
| `secure-web.md` | `inclusion: fileMatch` with `**/*.html`, `**/templates/**`, `**/app.py` | When working with web files. |

Kiro's other modes are `manual` and `auto`. The kit does not use them. Each rule cites a source (OWASP 2025 or CWE) listed in `docs/sources.md`.

## Hooks

Finding: in Kiro IDE, `PostFileSave` command hooks ran but their output never reached the agent. A `PostToolUse` command hook with matcher `write` that exits 0 and prints JSON with `decision` `block` and a `reason` did reach it. All three hooks use that pattern.

```json
{
  "version": "v1",
  "hooks": [
    {
      "name": "...",
      "description": "...",
      "trigger": "PostToolUse",
      "matcher": "write",
      "action": { "type": "command", "command": "bash scripts/hooks/<name>.sh" },
      "timeout": 60,
      "enabled": true
    }
  ]
}
```

- The command runs from the project root.
- Clean run: `secrets.sh` and `static-analysis.sh` print JSON with `hookSpecificOutput.additionalContext` "<check> ran: no findings." and exit 0. `dependencies.sh` prints nothing, because a clean result cannot be told from an unchanged `requirements.txt`.
- Findings or tool error: exit 0 and one JSON object `{"decision": "block", "reason": "...", "systemMessage": "..."}`. The `reason` starts with "FOUND SECURITY ISSUES (real findings)" or "DID NOT RUN (tool error, not a finding)" so the agent can tell them apart. It is cut at 2500 characters.
- Hooks do not read the JSON on STDIN; they check the whole project.
- `command` actions are deterministic and use no credits. The kit does not use `agent` actions.

| File | What it does | Tool | Script |
|---|---|---|---|
| `secrets.json` | Looks for secrets | gitleaks | `scripts/hooks/secrets.sh` |
| `static-analysis.json` | Checks Python code | bandit | `scripts/hooks/static-analysis.sh` |
| `dependencies.json` | Checks dependencies | pip-audit | `scripts/hooks/dependencies.sh` |

`scripts/hooks/lib.sh` holds the checks (`run_secrets`, `run_static`, `run_deps`). Each sets `STATUS` (`ok`, `findings` or `error`) and `DETAIL`. `scripts/check.sh` uses the same functions, so hooks and manual checks agree.

How findings are told apart from errors:

- gitleaks: a JSON report file is written. A non-empty report is a finding. A missing or unreadable report with a non-zero exit is an error.
- bandit: JSON on stdout. Results are findings. Output that does not parse is an error. Files bandit could not parse are an error.
- pip-audit: JSON on stdout. A `dependencies` list means pip-audit worked (it may contain vulnerabilities). Anything else, such as a network failure or an unpinned requirement, is an error. A dependency with `skip_reason` is reported as "not audited".
- gitleaks findings in files that `git check-ignore` reports as ignored are skipped. This applies only inside a git work tree. Tracked files are never "ignored" for `check-ignore`, so they are still reported.

### pip-audit and code execution

The pip-audit security model says `pip-audit -r INPUT` is functionally equivalent to `pip install -r INPUT`, so it can run package code. The hook runs automatically, so it uses `--disable-pip --no-deps`. Every requirement must be pinned (`name==version`). URL, path and editable requirements are reported as not audited. Transitive dependencies are not covered. `verify.sh` uses the same flags.

### Dependency checksum cache

`PostToolUse` runs on every write, so `dependencies.sh` runs pip-audit only for a `requirements.txt` whose SHA-256 changed.

- State file: `${KSS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter}/<hash of project path>.sha256`. It is outside the repo.
- Format: one line per file, `checksum<TAB>path`.
- A checksum is stored after pip-audit ran without a tool or network error and audited every dependency, with or without vulnerabilities. Files with unpinned or skipped dependencies store nothing, so they are reported again. A file with findings is reported once, then again after it changes. `check.sh` always audits everything.
- After an error nothing is stored, so the next write retries.
- Entries for deleted files are dropped.

### The kit's own demo-app

`demo-app` is vulnerable on purpose. The scripts skip it only when `.kiro/specs/kiro-secure-starter` exists (the kit repo). A copied project does not have it, so nothing is skipped there.

### Limits

- Files created through shell commands did not trigger any hook in the IDE retest (matcher `write`). Hooks scan the whole project, so the next file write should catch them. Observed for secrets, not tested for bandit.
- File-change triggers respond to changes made by the agent, not manual saves. Use `scripts/check.sh` after manual edits.
- pip-audit needs network (PyPI and OSV). Without it the hook reports a tool error.

## Demo app

- Flask with SQLite. One query builds SQL from text so bandit reports B608.
- `requirements.txt` pins Flask 3.0.0 and Werkzeug 3.0.0, which start on Python 3.14 and still have known vulnerabilities, so pip-audit reports findings.
- It listens only on `127.0.0.1`, never `0.0.0.0`.
- The app README says the flaws are intentional.

## verify.sh

1. Checks that bandit, pip-audit, gitleaks and python3 exist. If one is missing, exits non-zero and names it.
2. Runs bandit on `demo-app` and requires B608.
3. Runs pip-audit (`--disable-pip --no-deps`) on `demo-app/requirements.txt` and requires at least one vulnerability.
4. Creates a random fake secret in `mktemp -d`, checks that gitleaks detects it and deletes it (`trap`).
5. Runs gitleaks on the repo and requires 0 findings.
6. Exits 0 only if all of it passed.

## Decisions

| Decision | Reason |
|---|---|
| `PostToolUse` with JSON `block` | It is the form whose output reached the agent in Kiro IDE. |
| Checksum cache outside the repo | Nothing to commit or ignore, and it works per project. |
| No `.gitleaks.toml` | Use gitleaks defaults, with no exceptions that hide findings. |
| Demo on `127.0.0.1` | The app is vulnerable and must not be exposed to the network. |
| Venv and binaries outside the repo | Avoids committing binaries and secrets by accident. |
| Random temporary test secret | Leaves no secrets, not even fake ones, in the repo. |
| `command` hooks, not `agent` | They are deterministic and use no credits. |
| Unchecked things say "not verified" | No invented results or sources. |
