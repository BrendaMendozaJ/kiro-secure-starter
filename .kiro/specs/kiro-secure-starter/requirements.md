# Requirements: kiro-secure-starter

This kit helps you write more secure code with Kiro. It includes rules (steering), hooks, a demo app with intentional flaws, and scripts that check everything.

EARS keywords (WHEN, WHILE, IF, THEN, THE SYSTEM SHALL) are in capitals. The rest is plain English.

Verification status: see `docs/test-plan.md`. Hooks were retested inside Kiro IDE 1.7.61 on 2026-12-22.

## Requirement 1: Security rules (steering)

**Story:** As a person coding with Kiro, I want the agent to follow clear security rules, so I do not repeat common mistakes.

1. THE SYSTEM SHALL include three files in `.kiro/steering/`: `security-base.md`, `secure-python.md` and `secure-web.md`.
2. THE SYSTEM SHALL set `security-base.md` to `inclusion: always` and keep it short.
3. WHEN a `.py` file is opened, THE SYSTEM SHALL load `secure-python.md` through `inclusion: fileMatch` with `fileMatchPattern` for `**/*.py`.
4. WHEN a web file (HTML, templates or `app.py`) is opened, THE SYSTEM SHALL load `secure-web.md` through `inclusion: fileMatch`.
5. THE SYSTEM SHALL cite at least one source (OWASP or CWE) for each rule in the three files.
6. WHERE a rule cites the OWASP Top 10, THE SYSTEM SHALL cite the 2025 edition and `docs/sources.md` SHALL record whether the page supports the rule.

## Requirement 2: Verification hooks

**Story:** As a person coding, I want checks to run on their own when the agent writes files, so I learn about problems early.

1. THE SYSTEM SHALL include three files in `.kiro/hooks/`: `secrets.json`, `static-analysis.json` and `dependencies.json`.
2. THE SYSTEM SHALL write each hook with `"version": "v1"`, `trigger` equal to `PostToolUse`, `matcher` equal to `write`, and an `action` of type `command`.
3. WHEN a check is clean, THE SYSTEM SHALL exit 0. `secrets.sh` and `static-analysis.sh` SHALL print JSON telling the agent "ran: no findings.". `dependencies.sh` SHALL print nothing.
4. WHEN a check has findings or its tool fails, THE SYSTEM SHALL exit 0 and print JSON with `decision` set to `block`, a `reason` for the agent and a `systemMessage`. This is the form that reached the agent in Kiro IDE. `PostFileSave` command hooks ran but their output did not reach the agent.
5. THE SYSTEM SHALL tell findings apart from tool or network errors in the `reason` text.
6. WHEN `dependencies.sh` runs, THE SYSTEM SHALL run pip-audit only on a `requirements.txt` whose SHA-256 checksum changed since the last successful check.
   1. THE SYSTEM SHALL run pip-audit with `--disable-pip --no-deps`, so no package code (such as a `setup.py`) runs.
   2. IF a requirement is not pinned to an exact version, THEN THE SYSTEM SHALL report "pin exact versions".
   3. IF pip-audit marks a dependency with `skip_reason`, THEN THE SYSTEM SHALL report it as "not audited" and SHALL NOT report the result as clean or store the checksum.
   4. THE SYSTEM SHALL document in both READMEs that transitive dependencies are not covered.
7. THE SYSTEM SHALL store those checksums outside the repository and SHALL NOT store a checksum after a tool or network error.
8. THE SYSTEM SHALL print hook messages in English.
9. THE SYSTEM SHALL document that hooks react to files the agent writes and not to manual saves, and that files created through shell commands did not trigger them in the IDE retest.
10. WHERE the project is a git repository, THE SYSTEM SHALL skip gitleaks findings in files that `git check-ignore` reports as ignored, and SHALL report findings in files that are not ignored. Without a git repository, THE SYSTEM SHALL report everything.
11. IF a hook behavior has not been tested inside Kiro IDE, THEN THE SYSTEM SHALL mark it "not verified".

## Requirement 3: Vulnerable demo app

**Story:** As a person learning, I want a small app with known flaws, to see how the tools detect them.

1. THE SYSTEM SHALL include `demo-app/app.py` (Flask with SQLite), `demo-app/requirements.txt` and `demo-app/README.md`.
2. WHEN `bandit -r demo-app` runs, THE SYSTEM SHALL produce at least one B608 finding (SQL built from text).
3. WHEN `pip-audit -r demo-app/requirements.txt` runs, THE SYSTEM SHALL report at least one known vulnerability.
4. WHILE the app is running, THE SYSTEM SHALL listen only on `127.0.0.1`.
5. THE SYSTEM SHALL explain in `demo-app/README.md` that the flaws are intentional and the app must not be published.
6. THE SYSTEM SHALL document the number of unique vulnerability IDs in `pip-audit -f json` output, not the number of entries.

## Requirement 4: Verification and project check scripts

**Story:** As a person using the kit, I want one command that proves the kit works and one that checks my own project.

1. WHEN `bash scripts/verify.sh` runs, THE SYSTEM SHALL check that bandit finds B608, pip-audit finds at least one vulnerability and gitleaks finds nothing in the repository.
2. WHEN the secrets test runs, THE SYSTEM SHALL create a random fake secret in a `mktemp -d` directory, check that gitleaks detects it and delete it when done.
3. IF a tool (bandit, pip-audit or gitleaks) is missing, THEN THE SYSTEM SHALL exit non-zero with a clear message naming the tool.
4. THE SYSTEM SHALL exit 0 only if all checks pass.
5. WHEN `bash scripts/check.sh [DIR]` runs, THE SYSTEM SHALL run gitleaks, bandit and pip-audit on the project and exit 0 if clean, 1 on findings, and 2 on a tool or network error or when something was not audited.

## Requirement 5: Install with the README only

**Story:** As a new person, I want to install the kit by following only the README.

1. THE SYSTEM SHALL describe in `README.md` (English) and `README.es.md` (Spanish, same content) the steps to install bandit, pip-audit and gitleaks, with the venv outside the repository.
2. WHEN gitleaks is downloaded, THE SYSTEM SHALL say it comes only from the official releases, is verified with `sha256sum -c`, and SHALL leave the user in their original directory.
3. THE SYSTEM SHALL explain how to copy only `.kiro/hooks`, `.kiro/steering`, `scripts/hooks` and `scripts/check.sh` into another project, without the kit's specs.
4. THE SYSTEM SHALL include an MIT license in the name of Brenda Mendoza.

## Requirement 6: Sources and honesty

**Story:** As a reader, I want to know where each rule comes from and what was really tested.

1. THE SYSTEM SHALL list in `docs/sources.md` every source used (OWASP, CWE, Kiro documentation) with its link.
2. IF a fact or result could not be checked, THEN THE SYSTEM SHALL mark it "not verified" and not invent it.
3. THE SYSTEM SHALL record in `docs/test-plan.md` which tests were run, with the real error when one failed.

## Requirement 7: No secrets in the repository

**Story:** As the person responsible for the repo, I want secrets never to be committed.

1. WHEN gitleaks scans the repository, THE SYSTEM SHALL report 0 findings.
2. THE SYSTEM SHALL NOT include real or fake secrets in files, docs or copied output.
3. THE SYSTEM SHALL NOT include a `.gitleaks.toml` file.
4. THE SYSTEM SHALL keep binaries and virtual environments outside the repository.

## Requirement 8: Language

1. THE SYSTEM SHALL write hook messages, steering, docs, specs, comments and file names in English.
2. THE SYSTEM SHALL provide `README.md` in English and `README.es.md` in Spanish with the same content.
