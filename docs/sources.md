# Sources

Checked on 2026-12-22 (sandbox clock). Method: pages fetched with `curl` and `web_fetch`.

What the columns mean:

- **Open**: the URL returned content (HTTP 200, after redirects).
- **Supports the rule**: **yes** = I read text or a title on the page that matches the rule. **partial** = the page covers the topic but does not say exactly what the rule says. **not verified** = I could not confirm it.
- For CWE pages I checked the number and the official title (for example "CWE-89: Improper Neutralization of Special Elements used in an SQL Command"). I did not read each page in full.
- The two OWASP Top 10 2025 pages and CWE-250 were read in this revision. Other rows come from the earlier check on the same date and were not re-read.

## Kiro

| Source | Open | Status |
|---|---|---|
| [Hooks](https://kiro.dev/docs/hooks/) | yes (200) | Checked earlier (v1 format, fields, matcher). Only the URL was rechecked. Note: in Kiro IDE, `PostFileSave` command hook output did not reach the agent. A `PostToolUse` command hook that exits 0 and prints JSON with `decision` `block` did. This is an observation from use, not from the docs. |
| [Steering](https://kiro.dev/docs/steering/) | yes (200) | Checked earlier (inclusion `always` and `fileMatch`, `fileMatchPattern`). Only the URL was rechecked. |

## OWASP

| Source | Rule | Open | Supports the rule |
|---|---|---|---|
| [A03:2025 Software Supply Chain Failures](https://top10.owasp.org/2025/A03_2025-Software_Supply_Chain_Failures/) | security-base 4 | yes (200) | yes. The page says you are likely vulnerable if you do not track component versions, if software is "vulnerable, unsupported, or out of date", or if you "do not scan for vulnerabilities regularly". Prevention says to obtain components only from official sources and to monitor CVE, NVD and OSV. |
| same page | secure-python 6 | yes (200) | partial. It supports tracking versions and scanning dependencies for vulnerabilities (what `pip-audit` does). It does not say "pin versions in requirements.txt". It says to "deliberately choose which version of a dependency you use". Pinning is the kit's way to do that. |
| [A05:2025 Injection](https://top10.owasp.org/2025/A05_2025-Injection/) | secure-web 5 | yes (200) | yes. Title "A05 Injection - OWASP Top 10:2025". It lists "Dynamic queries or non-parameterized calls" as a cause and says the preferred defense is a safe API with a parameterized interface. |
| [Secrets Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html) | security-base 1 | yes (200) | partial. It confirms that hardcoded secrets in code are a problem. About environment variables it says they are "generally accessible to all processes" and not recommended unless there is no other method. The rule says "environment variables or a secrets manager". |
| [Input Validation Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Input_Validation_Cheat_Sheet.html) | security-base 2 | yes (200) | yes. Title "Input Validation"; has the section "Allowlist vs Denylist". |
| [SQL Injection Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html) | secure-python 1 | yes (200) | yes. Title "SQL Injection Prevention"; covers prepared statements. |
| [XSS Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross_Site_Scripting_Prevention_Cheat_Sheet.html) | secure-web 1 | yes (200) | yes. Title "Cross Site Scripting Prevention"; has "Output Encoding". Nothing about `|safe` or `Markup`; that part is Jinja advice from the kit, not from the source. |
| [CSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html) | secure-web 4 | yes (200) | yes. Title "Cross-Site Request Forgery Prevention"; has "Synchronizer Token Pattern". |

The 2021 pages (A03:2021 Injection, A06:2021 Vulnerable and Outdated Components) are no longer cited.

## CWE

| Source | Title read | Rule | Open | Supports the rule |
|---|---|---|---|---|
| [CWE-20](https://cwe.mitre.org/data/definitions/20.html) | Improper Input Validation | security-base 2 | yes (200) | yes |
| [CWE-78](https://cwe.mitre.org/data/definitions/78.html) | Improper Neutralization of Special Elements used in an OS Command | secure-python 3 | yes (200) | yes |
| [CWE-79](https://cwe.mitre.org/data/definitions/79.html) | Improper Neutralization of Input During Web Page Generation | secure-web 1 | yes (200) | yes |
| [CWE-89](https://cwe.mitre.org/data/definitions/89.html) | Improper Neutralization of Special Elements used in an SQL Command | secure-python 1 | yes (200) | yes |
| [CWE-94](https://cwe.mitre.org/data/definitions/94.html) | Improper Control of Generation of Code | secure-python 2 (eval, exec) | yes (200) | yes |
| [CWE-209](https://cwe.mitre.org/data/definitions/209.html) | Generation of Error Message Containing Sensitive Information | secure-web 6 | yes (200) | yes |
| [CWE-250](https://cwe.mitre.org/data/definitions/250.html) | Description read in full: "The product performs an operation at a privilege level that is higher than the minimum level required" (page title not captured) | security-base 3 (least privilege) | yes (200) | yes. Its mitigation says to "run your code using the lowest privileges that are required to accomplish the necessary tasks". Read 2026-12-22. |
| [CWE-330](https://cwe.mitre.org/data/definitions/330.html) | Use of Insufficiently Random Values | secure-python 5 | yes (200) | yes |
| [CWE-352](https://cwe.mitre.org/data/definitions/352.html) | Cross-Site Request Forgery | secure-web 4 | yes (200) | yes |
| [CWE-489](https://cwe.mitre.org/data/definitions/489.html) | Active Debug Code | secure-web 3 (debug=True) | yes (200) | yes |
| [CWE-502](https://cwe.mitre.org/data/definitions/502.html) | Deserialization of Untrusted Data | secure-python 2 (pickle) | yes (200) | yes |
| [CWE-668](https://cwe.mitre.org/data/definitions/668.html) | Exposure of Resource to Wrong Sphere | secure-web 2 (127.0.0.1 instead of 0.0.0.0) | yes (200) | partial. The title is general: it covers exposing a resource to the wrong party but does not mention 0.0.0.0. It is the closest category, not a literal citation. |
| [CWE-798](https://cwe.mitre.org/data/definitions/798.html) | Use of Hard-coded Credentials | security-base 1, secure-python 4 | yes (200) | yes |

## Totals

20 non-Kiro URLs are cited (7 OWASP, 13 CWE). All 20 open. 17 support their rule and 3 support it only in part: A03:2025 (for secure-python 6), Secrets Management and CWE-668. NIST SP 800-53 is no longer cited: the text of AC-6 could not be read, and CWE-250 replaced it for the least-privilege rule.

## pip-audit

| Source | Open | Supports |
|---|---|---|
| [pip-audit README, Security Model](https://github.com/pypa/pip-audit) | yes (200) | yes, read 2026-12-22. It says "If you wouldn't pip install it, you should not pip audit it" and that `pip-audit -r INPUT` is functionally equivalent to `pip install -r INPUT`. It documents `--no-deps` (fails if any dependency is not fully pinned) and says pip-audit will not flag "transitive" vulnerabilities exposed through packages. The kit's hooks use `--disable-pip --no-deps` because of this. Not counted in the totals below. |

## Tools

| Source | Status |
|---|---|
| [gitleaks releases](https://github.com/gitleaks/gitleaks/releases) | Checked 2026-12-22: `gitleaks_8.30.1_linux_x64.tar.gz` and `gitleaks_8.30.1_checksums.txt` were downloaded from that page and `sha256sum -c` gave OK (earlier check). In this revision only `gitleaks version` was run: 8.30.1. |
| bandit, pip-audit (PyPI) | Installed in `~/.local/share/kss-venv`: bandit 1.9.4, pip-audit 2.10.1. |
## JavaScript and TypeScript support (added 2026-12-22)
All pages below were fetched and read in this revision (sandbox clock). "Read" means I read the text quoted or summarized. For CWE pages I read the description and the mitigations or examples, not every section. The exact CWE titles were not captured: the pages show an "Alternate Terms" or "Common-Name" field, which is what the rule messages use.
| Source | Used by | Open | Supports the rule |
|---|---|---|---|
| [CWE-95](https://cwe.mitre.org/data/definitions/95.html) | `kss-js-eval`, `kss-js-function-constructor`, steering 6 | yes (200) | yes. Description: the product "does not neutralize or incorrectly neutralizes code syntax before using the input in a dynamic evaluation call (e.g. "eval")". Alternate term "Eval Injection". It names `Function`-style compilation only through "dynamic evaluation call", so `new Function` is an application of the description, not a literal example. |
| [CWE-78](https://cwe.mitre.org/data/definitions/78.html) | `kss-js-child-process-dynamic-command`, steering 7 | yes (200) | yes. Common name "OS Command Injection". Parameterization mitigation: replace a function that invokes a shell with a single string by "a function that requires individual arguments". |
| [CWE-89](https://cwe.mitre.org/data/definitions/89.html) | `kss-js-sql-built-from-text`, steering 8 | yes (200) | yes. Alternate term "SQL Injection". Mitigation: "prepared statements, parameterized queries, or stored procedures". |
| [CWE-79](https://cwe.mitre.org/data/definitions/79.html) | `kss-js-innerhtml-dynamic`, `kss-js-document-write-dynamic`, steering 9 | yes (200) | yes. DOM-based XSS: script that "processes user-supplied data and then injects it back into the web page (such as with dynamic HTML)". The page does not list `innerHTML` or `document.write` by name. |
| [CWE-295](https://cwe.mitre.org/data/definitions/295.html) | `kss-js-tls-verification-disabled`, steering 10 | yes (200) | partial. Description: "The product does not validate, or incorrectly validates, a certificate." It does not mention `rejectUnauthorized` or `NODE_TLS_REJECT_UNAUTHORIZED`; mapping them to it is the kit's reading. |
| [OWASP NPM Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/NPM_Security_Cheat_Sheet.html) | steering 1 to 5 | yes (200) | yes. Section 3: vet third-party modules, add `--ignore-scripts`, consider `ignore-scripts=true` in `.npmrc`, typosquatting incidents (`crossenv`); on npm 10 and earlier `--ignore-scripts` misses the `prepare` script of git dependencies and only npm 11 skips it. Section 2: use `npm ci` to enforce the lockfile. Final Recommendations: verify the package is the one you intend to install. |
| [npm-audit docs (v12)](https://docs.npmjs.com/cli/v12/commands/npm-audit/) | dependency check, README | yes (200) | yes. "submits a description of the dependencies configured in your project to your default registry and asks for a report of known vulnerabilities"; `package-lock-only` option; "npm audit fix runs a full-fledged npm install under the hood"; "By default npm requires a package-lock in order to run the audit". The headings "Audit Endpoints" and "Scrubbing" are in the page but their text was not captured, so the exact fields sent are **not verified**. |
| [npm-install docs (v12)](https://docs.npmjs.com/cli/v12/commands/npm-install/) | steering 3, 4 | yes (200) | yes. `ignore-scripts`: "If true, npm does not run scripts specified in package.json files". `allow-scripts` / `allowScripts` policy; `strict-allow-scripts` "turn[s] the install-script policy from a warning into a hard error ... instead of being blocked with a warning". The page header says "Version 12.2.3 (Latest)". |
| [npm scripts docs (v12)](https://docs.npmjs.com/cli/v12/using-npm/scripts/) | test plan | yes (200) | yes. Lists `preinstall`, `install`, `postinstall` and `prepare` as lifecycle scripts of `npm ci` / install. Used to choose the marker scripts in the lifecycle test. |
| [Kiro steering docs](https://kiro.dev/docs/steering/) | `secure-javascript.md` front matter | yes (200) | yes. `fileMatchPattern` accepts an array of globs. |
Totals for this section: 9 URLs opened, 9 open. 8 support their rule, 1 only in part (CWE-295). The OWASP A03:2025 page was not re-read in this revision (the fetch returned almost no text), so the steering file does not cite it.
## Semgrep
| Source | Status |
|---|---|
| Semgrep 1.190.0 from PyPI | Installed 2026-12-22 with `pip install semgrep` in `~/.local/share/kss-semgrep-venv`. pip did not check hashes. Scans use `--config scripts/rules/javascript.yml`, `--metrics=off`, `--disable-version-check`. No registry rule was downloaded or copied; all 7 rules were written for the kit. Semgrep's CLI help was used for the flags; its online docs were not opened. |
