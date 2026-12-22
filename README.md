# kiro-secure-starter

[Español](README.es.md)

Kit for coding more securely with Kiro. It includes:

- **Steering** (`.kiro/steering/`): security rules for the agent, each with its source (OWASP 2025 or CWE).
- **Hooks** (`.kiro/hooks/`): after the agent writes a file, gitleaks (secrets), bandit (static analysis) and pip-audit (dependencies) run and return their findings to the agent.
- **demo-app/**: a Flask app that is **vulnerable on purpose**, to see how the tools detect flaws.
- **scripts/verify.sh**: one command that checks the kit works.
- **scripts/check.sh**: one command that checks your own project after manual edits.

> **Warning:** `demo-app` is vulnerable on purpose. Use it only on your machine. It listens only on `127.0.0.1`. Do not publish it.

This is a personal learning project. It is not an official AWS or Kiro product.

## Requirements (Kali Linux)

- Python 3.11 or newer (the demo-app was run on 3.14.10)
- `python3`, `python3-venv` and `pip` (`sudo apt install python3 python3-venv python3-pip`)
- `curl`, `tar` and `sha256sum`
- Internet access (pip-audit queries PyPI/OSV)
- Kiro (IDE or CLI) to use hooks and steering

## Step-by-step installation

### 1. Clone the kit

```bash
git clone https://github.com/BrendaMendozaJ/kiro-secure-starter.git
cd kiro-secure-starter
```

### 2. Install bandit and pip-audit

The virtual environment goes **outside the repo** so it is not committed by accident.

```bash
python3 -m venv $HOME/.local/share/kss-venv
$HOME/.local/share/kss-venv/bin/pip install bandit pip-audit
$HOME/.local/share/kss-venv/bin/bandit --version
$HOME/.local/share/kss-venv/bin/pip-audit --version
```

### 3. Install gitleaks

Download it **only** from the [official releases](https://github.com/gitleaks/gitleaks/releases). Pick the latest version and replace `X.Y.Z` in the commands (tested with 8.30.1; the file names `gitleaks_X.Y.Z_linux_x64.tar.gz` and `gitleaks_X.Y.Z_checksums.txt` exist for that version). The commands run in a subshell and a temporary folder, so your current directory does not change:

```bash
(
  set -e
  VERSION=X.Y.Z
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  cd "$WORK"
  curl -LO "https://github.com/gitleaks/gitleaks/releases/download/v${VERSION}/gitleaks_${VERSION}_linux_x64.tar.gz"
  curl -LO "https://github.com/gitleaks/gitleaks/releases/download/v${VERSION}/gitleaks_${VERSION}_checksums.txt"
  sha256sum -c --ignore-missing "gitleaks_${VERSION}_checksums.txt"   # must say: OK
  mkdir -p ~/.local/bin
  tar -xzf "gitleaks_${VERSION}_linux_x64.tar.gz" -C ~/.local/bin gitleaks
)
gitleaks version
```

If `sha256sum` does not say `OK`, the subshell stops before extracting: **do not use the file**. If `gitleaks` is not found, add `~/.local/bin` to your `PATH`. The kit's scripts already look in `~/.local/bin` and `~/.local/share/kss-venv/bin`.

### 4. Try the demo-app (optional)

```bash
python3 -m venv $HOME/.local/share/kss-demo-venv
$HOME/.local/share/kss-demo-venv/bin/pip install -r demo-app/requirements.txt
$HOME/.local/share/kss-demo-venv/bin/python demo-app/app.py &
sleep 2
curl "http://127.0.0.1:5000/search?name=ana"   # {"results":[[1,"ana"]]}
kill %1
```

### 5. Check everything

```bash
bash scripts/verify.sh
```

It exits 0 only if: bandit finds B608 in `demo-app`, pip-audit reports at least one vulnerability in `demo-app/requirements.txt`, gitleaks detects a random fake secret created in a temporary folder (and deleted), and gitleaks finds nothing in the repo. If a tool is missing, it prints instructions and exits non-zero.

## Use the kit in your project

Copy only the hooks, the steering and the scripts they need. Do not copy the kit's specs. Files with the same name in your project are overwritten.

```bash
PROJECT=/path/to/your/project
mkdir -p "$PROJECT/.kiro" "$PROJECT/scripts"
cp -r .kiro/hooks .kiro/steering "$PROJECT/.kiro/"
cp -r scripts/hooks scripts/check.sh "$PROJECT/scripts/"
```

The hooks call `scripts/hooks/*.sh` from the project root, and those scripts use `scripts/hooks/lib.sh`, so the whole `scripts/hooks` folder is needed. Kiro is expected to load the hooks when the session starts.

## Check your project after manual edits

Hooks react to files the agent writes, not to your manual saves. After you edit by hand, run from your project root:

```bash
bash scripts/check.sh
```

It runs gitleaks, bandit and pip-audit on the whole project. Exit codes: 0 clean, 1 findings, 2 a tool or network error or something not audited (not a finding). You can pass a folder: `bash scripts/check.sh /path/to/project`.

## Hooks: important limits

- Hooks use the `.kiro/hooks/*.json` format with `"version": "v1"`, trigger `PostToolUse`, matcher `write` and a `command` action.
- In our tests with Kiro IDE 1.7.61, `PostFileSave` command hooks ran but their output never reached the agent. A `PostToolUse` hook that exits 0 and prints JSON with `decision` `block` and a `reason` did. The kit uses that form. When a check is clean, the secrets and static analysis hooks report "ran: no findings." to the agent. The dependency hook stays silent when clean or when `requirements.txt` is unchanged.
- The `reason` says whether it is a real finding or a tool error (missing tool, network failure).
- `PostToolUse` runs on every write, so pip-audit runs only when the checksum of a `requirements.txt` changed since the last successful check. Checksums are stored outside the repo, in `${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter/`. An error does not store a checksum, so the next write retries.
- **Dependencies: in this kit, pip-audit never installs or builds anything.** `pip-audit -r` can run package code (for example a `setup.py`) while resolving dependencies; its security model says "If you wouldn't pip install it, you should not pip audit it". Because the hook runs automatically, it uses `--disable-pip --no-deps`. Consequences:
  - Every line in `requirements.txt` must be pinned to an exact version (`name==version`). Unpinned lines give a "pin exact versions" message.
  - URL, path and editable requirements cannot be audited. Any dependency pip-audit skips is reported as **not audited**, never as clean.
  - **Transitive dependencies are not covered.** Only the packages you list are checked. To cover them, list the full resolved set pinned (for example generated by `pip-compile`).
- **Secrets in git-ignored files:** inside a git repo, gitleaks findings in files that `git check-ignore` says are ignored (for example a local `.env`) are skipped. A `.env` that is not ignored, or is tracked, is still reported. Without a git repo, everything is reported.
- **Files created through shell commands did not trigger any hook** in the IDE retest (the matcher is `write`). Hooks scan the whole project, so the next file write should catch them. That was observed for secrets and not tested for bandit. Run `bash scripts/check.sh` after such changes.
- Inside the kit repo, static analysis and the dependency check skip `demo-app` because its flaws are intentional. Your copied project does not skip anything.

## Verification status

Run on 2026-12-22 on Kali GNU/Linux Rolling with Python 3.14.10, bandit 1.9.4, pip-audit 2.10.1 and gitleaks 8.30.1:

- `bash scripts/verify.sh` exits 0 (bandit finds B608, pip-audit reports vulnerabilities, gitleaks finds 0 secrets in the repo and detects a temporary fake secret).
- `pip-audit` reports 17 findings for `demo-app/requirements.txt` (Flask 3.0.0 and Werkzeug 3.0.0), which are **10 unique vulnerability IDs** (counted from the JSON output).
- The demo-app started with Flask 3.0.0 and Werkzeug 3.0.0 on Python 3.14.10, and `/search?name=ana` returned `{"results":[[1,"ana"]]}`.
- The three hook scripts and `scripts/check.sh` were run by hand with and without findings. A harmless local package whose `setup.py` writes a marker file was audited by the hook: the marker was not created. Details in [docs/test-plan.md](docs/test-plan.md).
- The gitleaks install block was run as written (with `X.Y.Z` replaced by `8.30.1`) in bash and zsh: checksum `OK`, the shell stayed in the same directory.

- Retested on 2026-12-22 in Kiro IDE 1.7.61 on Kali (Python 3.14.10, model Auto): all three `PostToolUse` hooks fire on file writes and their findings reach the agent (bandit B608, gitleaks `github-pat` with the value hidden, pip-audit PYSEC-2026-2151). Steering loads (the IDE shows "Included Steering").

**Not verified:** the full text of the CWE pages. See [docs/sources.md](docs/sources.md): 20 URLs open, 17 support their rule and 3 only in part (A03:2025 for the pinning rule, Secrets Management, CWE-668).

## License

MIT, Brenda Mendoza. See [LICENSE](LICENSE).
