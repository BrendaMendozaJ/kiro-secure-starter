# kiro-secure-starter

[Español](README.es.md)

Kit for coding more securely with Kiro. It includes:

- **Steering** (`.kiro/steering/`): security rules for the agent, each with its source (OWASP 2025 or CWE).
- **Hooks** (`.kiro/hooks/`): after the agent writes a file, gitleaks (secrets), static analysis (bandit for Python, Semgrep for JavaScript/TypeScript) and dependency audits (pip-audit for `requirements.txt`, `npm audit` for `package-lock.json`) run and return their findings to the agent.
- **demo-app/**: a Flask app that is **vulnerable on purpose**, to see how the tools detect flaws.
- **install.sh**: installs the tools in your home folder and copies the checks into your project (see [Install](#install-recommended)). `scripts/test-install.sh` tests it.
- **scripts/verify.sh**: one command that checks the kit works.
- **scripts/check.sh**: one command that checks your own project after manual edits.
- **scripts/test-student-install.sh**: runs the README's copy commands against temporary projects and checks that the copied checks work.
- **scripts/install-git-hook.sh**: optional git pre-commit hook that checks the staged files (see [Optional: git pre-commit hook](#optional-git-pre-commit-hook)). `scripts/test-hooks.sh` tests it.

> **Warning:** `demo-app` is vulnerable on purpose. Use it only on your machine. It listens only on `127.0.0.1`. Do not publish it.

This is a personal learning project. It is not an official AWS or Kiro product.

## Install (recommended)

```bash
git clone https://github.com/BrendaMendozaJ/kiro-secure-starter.git
cd kiro-secure-starter
bash install.sh /path/to/your/project --with-js --with-git-hook
```

Run `bash install.sh /path/to/your/project --dry-run` first to see what it would do; it downloads and writes nothing. Read `install.sh` before you run it: it is a plain script, and nothing in this README asks you to pipe a download into a shell.

```
bash install.sh /path/to/project [--with-js] [--with-git-hook] [--dry-run] [--force]
```

- **Needs:** Linux (tested on x86_64 only), Python 3.11 or newer with `venv` (on Debian, Ubuntu and Kali: `sudo apt install python3-venv python3-pip`, which you run yourself), `curl`, `tar`, `sha256sum` and internet access. The script never uses `sudo`.
- **Tools go in your home folder,** with exact versions: bandit 1.9.4 and pip-audit 2.10.1 in `~/.local/share/kss-venv`, gitleaks 8.30.1 in `~/.local/bin`, and with `--with-js` Semgrep 1.190.0 in `~/.local/share/kss-semgrep-venv`. pip runs with `--only-binary=:all:`, so no package runs setup code while it installs. Only these top-level packages are pinned; the packages they depend on are not hash-checked.
- **gitleaks** is downloaded from the official release. Its SHA-256 for x64 and for arm64 is stored inside `install.sh` (taken from the official `gitleaks_8.30.1_checksums.txt`). If the download does not match, the script stops before it extracts or installs anything.
- **Node.js and npm are never installed.** With `--with-js` the script checks for them and explains what is missing: without npm, `npm audit` cannot run and a `package-lock.json` is reported as NOT AUDITED, never as clean. Install Node.js yourself if you need it.
- **Project files:** it copies only `.kiro/hooks`, `.kiro/steering`, `scripts/hooks`, `scripts/rules`, `scripts/check.sh`, `scripts/install-git-hook.sh` and `.semgrepignore`. It does not copy the specs, `demo-app`, `docs`, `tests` or the kit's test scripts.
- **Conflicts:** if a file in your project exists and differs from the kit's, the script stops before it changes anything (it installs no tool either) and lists the files. `--force` moves each one to `.kss-backup-<date>-<time>/` inside the project, then replaces it. After `--force`, review the `.kss-backup-*` folder and delete it before committing.
- **Running it twice is safe:** identical files and tools already at the pinned version are left alone. Project paths with spaces work.
- `--with-git-hook` also runs `scripts/install-git-hook.sh` in the project (see [Optional: git pre-commit hook](#optional-git-pre-commit-hook)). If the folder is not a git repository, or a `pre-commit` hook already exists, the script says so and exits 1 after installing the rest.
- After it finishes: `cd /path/to/your/project && bash scripts/check.sh`.

`bash scripts/test-install.sh` tests the installer with a temporary `HOME` (it downloads from PyPI and GitHub and takes a few minutes).

## Copy the files by hand (what install.sh copies)

`install.sh` does this copy for you. To do it by hand, copy only the hooks, the steering and the scripts they need. Do not copy the kit's specs. Files with the same name in your project are overwritten.

```bash
PROJECT=/path/to/your/project
mkdir -p "$PROJECT/.kiro" "$PROJECT/scripts"
cp -r .kiro/hooks .kiro/steering "$PROJECT/.kiro/"
cp -r scripts/hooks scripts/rules scripts/check.sh scripts/install-git-hook.sh "$PROJECT/scripts/"
cp .semgrepignore "$PROJECT/"
```

The hooks call `scripts/hooks/*.sh` from the project root, and those scripts use `scripts/hooks/lib.sh`, so the whole `scripts/hooks` folder is needed. `scripts/rules` holds only `javascript.yml`, the rules Semgrep runs; the unsafe examples that test the rules live in the kit's `tests/rules/` and are not copied. Kiro is expected to load the hooks when the session starts. In your project nothing is excluded except `.git`, `.venv`, `venv` and `node_modules`: your own `scripts/` and `tests/` folders are analyzed, and insecure code there is reported. `.semgrepignore` matters for that: without it Semgrep silently skips `test/`, `tests/` and `*.min.js` (its built-in default list); with it, those are scanned.

To check that these exact commands give a working install, run `bash scripts/test-student-install.sh` (or pass `README.es.md`). It extracts the commands from the README, runs them against temporary projects and checks that a clean Python + JavaScript project passes and that insecure JavaScript (in the root, in `scripts/` and in `tests/`) and insecure Python are reported. It needs bandit, Semgrep and gitleaks, and no network.

## Check your project after manual edits

Hooks react to files the agent writes, not to your manual saves. After you edit by hand, run from your project root:

```bash
bash scripts/check.sh
```

It runs gitleaks, bandit (if there are Python files), Semgrep (if there are JavaScript/TypeScript files), pip-audit and `npm audit` on the whole project. Exit codes: 0 clean, 1 findings, 2 a tool or network error or something not audited (not a finding). You can pass a folder: `bash scripts/check.sh /path/to/project`.

## Optional: git pre-commit hook

The Kiro hooks only react to files the agent writes. A git pre-commit hook checks what you are about to commit, whoever wrote it. It is optional. Install it from your project root (a git repository):

```bash
bash scripts/install-git-hook.sh
```

The installer respects `core.hooksPath` and never overwrites an existing `pre-commit` hook: if one exists it changes nothing and prints the line to add to it. To remove the hook, delete the file the installer names.

What it does on every `git commit`:

- It checks the **staged content** (the index), not your working tree: it writes the index to a temporary folder with `git checkout-index` and runs the checks there. A file you fixed on disk but did not `git add` is still checked as staged. The scripts and `scripts/rules` come from your installed kit, never from staged copies.
- **Secrets (gitleaks) and static analysis (bandit, Semgrep) block the commit** when they find something. They also block when the tool is missing or fails, and the message gives the install steps, because a check that did not run cannot approve a commit. Bandit and Semgrep run only if the index has Python or JavaScript/TypeScript files.
- **Dependencies** (pip-audit, `npm audit`) run only when a `requirements.txt`, `package.json` or `package-lock.json` is staged. The hook audits the staged version and the version in `HEAD` and compares them (same file, package and advisory ID). Old vulnerabilities do not block a commit, so you can still commit a change that reduces them.
  - **Blocks** only if the staged version adds an advisory that `HEAD` does not have. Only the new ones are shown.
  - **Warns and lets the commit pass** if every advisory was already in `HEAD`: a short summary by severity, and how many this commit fixes if it fixes some. pip-audit gives no severity, so pip entries show "with no severity given".
  - **Warns, does not block,** when there is no earlier version to compare with (first commit, or a dependency file that is new in this commit): a summary, plus the critical ones. It also only warns if the audit of `HEAD` fails while the staged one works ("comparison not possible"), and if the staged audit cannot run (no network, no lockfile, unpinned requirement).
  - Secrets and static analysis still block, as above.
- The checks for secrets and static analysis scan the whole index, not only the changed files, so an old finding in an unchanged file also blocks.

Limits:

- **`git commit --no-verify` skips the hook.** Anyone can use it, and a hook that is not installed in a clone does nothing.
- **Comments can hide findings:** `# nosec` (bandit), `// nosemgrep` (Semgrep) and `gitleaks:allow` (gitleaks) make the tools ignore a line. A staged `.gitleaks.toml` or `.gitleaksignore` can also allow findings. Review those in code review.
- Static analysis finds known code shapes, not every flaw, and a clean result is not "secure" (see the limits below).

`bash scripts/test-hooks.sh` tests the hook in temporary git repositories (needs bandit, Semgrep, gitleaks and internet).

## Requirements (Kali Linux)

- Python 3.11 or newer (the demo-app was run on 3.14.10)
- `python3`, `python3-venv` and `pip` (`sudo apt install python3 python3-venv python3-pip`)
- `curl`, `tar` and `sha256sum`
- Internet access (pip-audit queries PyPI/OSV; `npm audit` queries the npm registry; installing the tools downloads from PyPI)
- Optional, only for JavaScript/TypeScript projects: Node.js and npm (npm 12 or newer recommended) and Semgrep (step 3). A Python-only project needs neither.
- Kiro (IDE or CLI) to use hooks and steering

## Manual installation (without install.sh)

Use this only if you cannot run `install.sh`. These steps do the same by hand, but they do not pin versions: `install.sh` pins bandit 1.9.4, pip-audit 2.10.1, Semgrep 1.190.0 and gitleaks 8.30.1, installs with `pip --only-binary=:all:` and checks the gitleaks SHA-256 against a value stored in the script.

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

### 3. Install Semgrep (optional, for JavaScript/TypeScript)

Semgrep goes in its own virtual environment, also **outside the repo**:

```bash
python3 -m venv $HOME/.local/share/kss-semgrep-venv
$HOME/.local/share/kss-semgrep-venv/bin/pip install semgrep
$HOME/.local/share/kss-semgrep-venv/bin/semgrep --version
```

The kit's scripts look in that folder. They run Semgrep with `--metrics=off --disable-version-check` (and `SEMGREP_SEND_METRICS=off`, `SEMGREP_ENABLE_VERSION_CHECK=0`) and **only** with `scripts/rules/javascript.yml`, our own 7 rules. No registry rules are downloaded or copied. Do not add `--config auto` or run `semgrep login`: those talk to Semgrep's servers.

### 4. Install gitleaks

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

### 5. Try the demo-app (optional)

```bash
python3 -m venv $HOME/.local/share/kss-demo-venv
$HOME/.local/share/kss-demo-venv/bin/pip install -r demo-app/requirements.txt
$HOME/.local/share/kss-demo-venv/bin/python demo-app/app.py &
sleep 2
curl "http://127.0.0.1:5000/search?name=ana"   # {"results":[[1,"ana"]]}
kill %1
```

### 6. Check everything

```bash
bash scripts/verify.sh
```

It exits 0 only if: bandit finds B608 in `demo-app`, pip-audit reports at least one vulnerability in `demo-app/requirements.txt`, gitleaks detects a random fake secret created in a temporary folder (and deleted), and gitleaks finds nothing in the repo. If a tool is missing, it prints instructions and exits non-zero. If Semgrep or npm is missing, the JavaScript/TypeScript checks print `[SKIP]` and the final line says they were skipped (exit 0, so a Python-only machine can still verify the Python side). With Semgrep installed it also runs `semgrep --test --config scripts/rules` on `tests/rules` (every rule flags its unsafe example and ignores its safe one), and with npm it runs `npm audit` on a throwaway lockfile with a known-vulnerable package (needs internet).

## Hooks: important limits

- Hooks use the `.kiro/hooks/*.json` format with `"version": "v1"`, trigger `PostToolUse`, matcher `write` and a `command` action.
- In our tests with Kiro IDE 1.7.61, `PostFileSave` command hooks ran but their output never reached the agent. A `PostToolUse` hook that exits 0 and prints JSON with `decision` `block` and a `reason` did. The kit uses that form. When a check is clean, the secrets and static analysis hooks report "ran: no findings." to the agent. The dependency hook stays silent when clean or when `requirements.txt` is unchanged.
- The `reason` says whether it is a real finding or a tool error (missing tool, network failure).
- **How vulnerabilities are counted.** Every script, hook and the pre-commit hook says "N distinct advisories affecting M packages". N counts each advisory ID once per lockfile (or requirements file), and the severity totals are based on those distinct advisories. M counts packages: a package that is vulnerable only through a dependency counts with that dependency's advisories, so M is the number of vulnerable packages that `npm audit` reports. The same lockfile gives the same N and M in `check.sh` and in the pre-commit hook. Blocking and warning decisions are unchanged: they still compare advisories per package and ID against `HEAD`.
- **Long lists.** The `reason` that reaches the agent is limited to 2500 characters. Each tool starts with a total line (by severity when the tool gives one), then lists findings with the most severe first (npm: critical, high, moderate, low; bandit: HIGH, MEDIUM, LOW; pip-audit gives no severity, so its list is by package name). For `npm audit`, packages that are vulnerable only through a dependency, or that repeat an advisory already listed, are collapsed into one line with a count (it names at most 10), and a repeated advisory is listed once. If the text is still too long, the least severe findings are dropped at a full line and the last line says how many were left out and to run `bash scripts/check.sh`, which prints the full list in the same order. When npm suggests a fix that is an older version than the one installed, the text says "review manually" instead of recommending it.
- `PostToolUse` runs on every write, so pip-audit runs only when the checksum of a `requirements.txt` changed since the last successful check. Checksums are stored outside the repo, in `${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter/`. An error does not store a checksum, so the next write retries.
- **Dependencies: in this kit, pip-audit never installs or builds anything.** `pip-audit -r` can run package code (for example a `setup.py`) while resolving dependencies; its security model says "If you wouldn't pip install it, you should not pip audit it". Because the hook runs automatically, it uses `--disable-pip --no-deps`. Consequences:
  - Every line in `requirements.txt` must be pinned to an exact version (`name==version`). Unpinned lines give a "pin exact versions" message.
  - URL, path and editable requirements cannot be audited. Any dependency pip-audit skips is reported as **not audited**, never as clean.
  - **Transitive dependencies are not covered.** Only the packages you list are checked. To cover them, list the full resolved set pinned (for example generated by `pip-compile`).
- **Secrets in git-ignored files:** inside a git repo, gitleaks findings in files that `git check-ignore` says are ignored (for example a local `.env`) are skipped. A `.env` that is not ignored, or is tracked, is still reported. Without a git repo, everything is reported.
- **Files created through shell commands did not trigger any hook** in the IDE retest (the matcher is `write`). Hooks scan the whole project, so the next file write should catch them. That was observed for secrets and not tested for bandit. Run `bash scripts/check.sh` after such changes.
- **Static analysis by language.** bandit runs only if the project has `.py` files. Semgrep runs only if it has `.js .jsx .mjs .cjs .ts .tsx .mts .cts` files. A missing tool is an error (never "clean") only for a language the project uses, so a Python-only project works without Node or Semgrep, and a JavaScript-only project works without bandit and pip-audit. If Semgrep is missing in a project with JS/TS files, the hook says "Semgrep is not installed ... NOT analyzed".
- **Semgrep rules** (`scripts/rules/javascript.yml`, 7 rules, each with a CWE link): `eval`, `new Function`, dynamic `child_process` commands, SQL built from text, dynamic `innerHTML`/`outerHTML`/`insertAdjacentHTML`, dynamic `document.write`, and disabled TLS verification. Most match code shapes. The SQL rule follows data inside one function (`const q = `SELECT ... ${id}`; db.query(q)` is detected), not across functions or files. A clean result means "none of these shapes", not "secure". Child-process detection follows `require`/`import` of `child_process`; aliased named imports such as `import { execSync as run }` are not detected.
- **npm: the kit never runs `npm install`, `npm ci`, `npm update` or `npm audit fix`.** Those can run `preinstall`/`postinstall` scripts of packages. The only npm command is `npm audit --package-lock-only --json`, run only when a `package-lock.json` checksum changed since the last audit that ran without a tool error (`check.sh` audits every lockfile). The checksums are stored outside the repo, next to the pip ones (`*.npm.sha256`). A failed audit does not store the checksum, so the next write retries.
- **`package.json` without `package-lock.json` is "not audited", never clean.** The hooks report it once, and again only when that `package.json` changes (the checksum is stored next to the others, `*.npm-nolock.sha256`), so it does not repeat on every write. `scripts/check.sh` always reports it. `yarn.lock` and `pnpm-lock.yaml` are not audited either. A `package.json` in a subfolder is covered by a `package-lock.json` in a parent folder (workspaces).
- **What `npm audit` can and cannot do.** It finds only vulnerabilities that are already known (advisories in the registry). It does not find unknown flaws or a malicious package nobody has reported. It sends data about the dependencies to the registry: the npm docs say it "submits a description of the dependencies configured in your project to your default registry"; in practice this is the package names and versions in the lockfile (we did not verify the exact fields). The registry is `registry.npmjs.org` unless your own npm config (user or global `.npmrc`, environment) says otherwise, so private package names reach that registry. **The project's `.npmrc` is not used:** a project `.npmrc` can set `registry=http://host/${SECRET}/`, and npm would expand the environment variable and send it to that host. The kit therefore copies only `package.json` and `package-lock.json` to a temporary folder and runs the audit there (tested with a local HTTP server: it received no request). Without network the hook reports "NOT AUDITED ... tool error", never clean.
- **Semgrep makes no network request in the kit's scripts** (local rules file, metrics and version check off). It also ran inside a network namespace with no network and gave the same findings.
- Inside the kit repo, static analysis and the dependency check skip `demo-app` and `tests/rules` (the unsafe rule examples) because their flaws are intentional. Your copied project has no such exclusion, and does not have those folders.

## What this kit does not do

A clean result is not proof that your project is secure. The kit does not:

- find flaws nobody has reported, or logic flaws, broken access control or design mistakes. gitleaks, bandit, Semgrep (7 rules of ours), pip-audit and `npm audit` each look for known shapes or known advisories only;
- follow data across functions or files (the SQL rule follows it only inside one function; see the Semgrep rules note above), or check code in languages other than Python and JavaScript/TypeScript;
- audit transitive Python dependencies, `yarn.lock` or `pnpm-lock.yaml`, or hash-check the packages that pip installs for the tools themselves;
- stop `git commit --no-verify`, a clone without the hook, a `# nosec` or `// nosemgrep` comment, or a file the agent did not write through a `write` tool call (use `bash scripts/check.sh`);
- tell you which advisories can actually be exploited in your code. "N distinct advisories affecting M packages" counts what the registries list, not what is reachable.

## Verification status

**Final run, 2026-12-22, Kali GNU/Linux Rolling x86_64, Python 3.14.10, Node.js v24.24.0, npm 12.2.3** (details and real output in [docs/test-plan.md](docs/test-plan.md)):

- `bash scripts/verify.sh`: 6 `[OK]`, `ALL CHECKS PASSED.`, exit 0.
- `bash scripts/test-hooks.sh`: 77 passed, 0 failed. `bash scripts/test-student-install.sh`: 24 passed, 0 failed. `bash scripts/check.sh` on the kit: all clean, exit 0.
- `bash scripts/test-install.sh` (temporary `HOME`, real downloads): 34 passed, 0 failed. It covers a new project, a second run that changes nothing, a conflict that changes nothing, `--force` with a backup, `--dry-run` that writes nothing, a path with spaces, a wrong checksum (nothing installed), a Python-only project, `--with-js` without Node on `PATH`, and a commit blocked by the installed hook.
- Wording: a real Next.js lockfile (`next@9.0.0`, `react@16.9.0`, `react-dom@16.9.0`, created today with `npm install --package-lock-only --ignore-scripts`; npm reports 42 vulnerable packages) gives **"41 distinct advisories affecting 42 packages (2 critical, 15 high, 16 moderate, 8 low)"** in `check.sh` (re-run after the change; the earlier per-package count for a similar lockfile was 142). The pre-commit hook uses the same counting code path for the label and was tested with a synthetic lockfile. The earlier project that gave "92 known vulnerabilities" and "41 vulnerable packages" was not available, so that exact lockfile was **not** re-tested. A project with exactly 41 vulnerable packages was not reproduced.
- `demo-app/requirements.txt`: "10 distinct advisories affecting 2 packages".
- **Not verified:** arm64 (the arm64 SHA-256 is stored but the arm64 download was never run); distributions other than Kali; a `--with-git-hook` install into a repository that already has a different `pre-commit` hook was only tested through `install-git-hook.sh`'s own refusal (exit 1), not through `install.sh`.

Earlier runs, kept for history:

Run on 2026-12-22 on Kali GNU/Linux Rolling with Python 3.14.10, bandit 1.9.4, pip-audit 2.10.1 and gitleaks 8.30.1:

- `bash scripts/verify.sh` exits 0 (bandit finds B608, pip-audit reports vulnerabilities, gitleaks finds 0 secrets in the repo and detects a temporary fake secret).
- `pip-audit` reports 17 findings for `demo-app/requirements.txt` (Flask 3.0.0 and Werkzeug 3.0.0), which are **10 unique vulnerability IDs** (counted from the JSON output).
- The demo-app started with Flask 3.0.0 and Werkzeug 3.0.0 on Python 3.14.10, and `/search?name=ana` returned `{"results":[[1,"ana"]]}`.
- The three hook scripts and `scripts/check.sh` were run by hand with and without findings. A harmless local package whose `setup.py` writes a marker file was audited by the hook: the marker was not created. Details in [docs/test-plan.md](docs/test-plan.md).
- The gitleaks install block was run as written (with `X.Y.Z` replaced by `8.30.1`) in bash and zsh: checksum `OK`, the shell stayed in the same directory.

- **Verified** on 2026-12-22 (Kiro IDE 1.7.61, Kali): the JavaScript/TypeScript checks inside Kiro IDE. This test found a case the earlier SQL rule missed: `const query = `SELECT ... ${x}`; db.query(query)`. The rule was rewritten in taint mode and the cases are in `tests/rules/javascript.js` and `.ts`.
- Retested on 2026-12-22 in Kiro IDE 1.7.61 on Kali (Python 3.14.10, model Auto): all three `PostToolUse` hooks fire on file writes and their findings reach the agent (bandit B608, gitleaks `github-pat` with the value hidden, pip-audit PYSEC-2026-2151). Steering loads (the IDE shows "Included Steering").

**JavaScript/TypeScript support** (added and tested 2026-12-22 on Kali with Node.js v24.24.0, npm 12.2.3 and Semgrep 1.190.0; details and real output in [docs/test-plan.md](docs/test-plan.md)):

- `semgrep --test --config scripts/rules tests/rules`: 7/7 rules pass; each has an unsafe and a safe example in `tests/rules/javascript.js` and `javascript.ts`. Running the hook on a copy with all 17 unsafe examples reported 17 findings, and on the 17 safe ones reported none (that run was done before the variable-based SQL examples were added and was not repeated). Known miss, seen in Kiro IDE: a function that only returns the SQL text, with the query run somewhere else, is not reported.
- A project with a lockfile and `preinstall`/`install`/`postinstall`/`prepare` scripts in the root and in a `file:` dependency: the hook created no marker file and no `node_modules`. A spy `npm` recorded one call: `npm audit --package-lock-only --json`.
- Python-only project with `node`, `npm` and `semgrep` not on `PATH`: `check.sh` and both hooks worked (exit 0 clean, or findings from bandit).
- No network (`unshare -rn`): the hook and `check.sh` report `NOT AUDITED ... tool error` (exit 2) and store no checksum.
- **Not verified:** the exact fields `npm audit` sends to the registry; before 2026-12-22 the JavaScript hooks were only run by hand with `</dev/null` (now also checked in Kiro IDE, see above). Semgrep was installed with `pip`, which downloaded its dependencies from PyPI without hash checking.

**Not verified:** the full text of the CWE pages. See [docs/sources.md](docs/sources.md): in the Python, web and base sections, 20 URLs open, 17 support their rule and 3 only in part (A03:2025 for the pinning rule, Secrets Management, CWE-668). In the JavaScript/TypeScript section, 9 URLs open, 8 support their rule and 1 only in part (CWE-295, which does not mention `rejectUnauthorized`). A URL can appear in both sections.

## License

MIT, Brenda Mendoza. See [LICENSE](LICENSE).
