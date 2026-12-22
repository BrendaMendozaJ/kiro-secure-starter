---
inclusion: fileMatch
fileMatchPattern: ["**/*.js", "**/*.jsx", "**/*.mjs", "**/*.cjs", "**/*.ts", "**/*.tsx", "**/*.mts", "**/*.cts", "**/package.json"]
---
# Secure JavaScript and TypeScript
Source status is in `docs/sources.md`. All sources below opened on 2026-12-22. CWE-295 supports rule 10 only in part: it does not mention `rejectUnauthorized`.

## Packages
1. Ask the user before adding any package, including dev dependencies. Say what it is for and whether Node.js or the platform already does it. Source: [OWASP NPM Security Cheat Sheet, section 3](https://cheatsheetseries.owasp.org/cheatsheets/NPM_Security_Cheat_Sheet.html), which says to "vet and perform due-diligence on third-party modules you install".
2. Check the exact package name before you propose it, one character at a time, and confirm it with `npm view <name>` (publisher, repository, last release). Never copy an install command from a README or a chat without this check. Source: the same cheat sheet cites the `crossenv` typosquatting incident and says to verify "that this is indeed the package you are intending to install".
3. Do not run `npm install`, `npm ci`, `npm update` or `npm audit fix` without `--ignore-scripts`. Dependencies can run `preinstall`, `install` and `postinstall` scripts as your user. Source: the same cheat sheet (section 3 and Final Recommendations) and the [npm-install docs](https://docs.npmjs.com/cli/v12/commands/npm-install/), where `ignore-scripts` "does not run scripts specified in package.json files". The kit's hooks never run any of these commands.
4. Prefer npm 12 or newer. Check with `npm --version`. The npm 12 docs describe an `allowScripts` policy: install scripts of dependencies that are not approved are "blocked with a warning", and `strict-allow-scripts` turns that into an error. The cheat sheet says that on npm 10 and earlier `--ignore-scripts` still misses the `prepare` script of git dependencies, and only npm 11 skips it. Source: [npm-install docs (v12)](https://docs.npmjs.com/cli/v12/commands/npm-install/) and the cheat sheet, section 3. Also consider `ignore-scripts=true` in the project's `.npmrc`.
5. Commit `package-lock.json` and install from it with `npm ci --ignore-scripts`. Without a lockfile the kit reports the project as not audited. Source: cheat sheet, section 2 "Enforce the lockfile".

## Code
Each rule below matches a Semgrep rule in `scripts/rules/javascript.yml`. The rules cover only these code shapes, so follow the others in this list even when no check reports them.
6. No `eval()` and no `new Function()` on a value that is not a literal. Use `JSON.parse` or a lookup table. Source: [CWE-95](https://cwe.mitre.org/data/definitions/95.html) (rules `kss-js-eval`, `kss-js-function-constructor`).
7. Run programs with `execFile()` or `spawn()`, a fixed program name and an argument array, without `shell: true`. Do not pass built strings to `exec()` or `execSync()`. Source: [CWE-78](https://cwe.mitre.org/data/definitions/78.html), which says to replace a function that takes one command string with a function that "requires individual arguments" (rule `kss-js-child-process-dynamic-command`).
8. SQL: use placeholders and pass values as a separate array. Do not build the statement with template literals or `+`. Source: [CWE-89](https://cwe.mitre.org/data/definitions/89.html), which recommends "prepared statements, parameterized queries, or stored procedures" (rule `kss-js-sql-built-from-text`).
9. Write text with `textContent`. Do not assign non-literal values to `innerHTML`, `outerHTML`, `insertAdjacentHTML` or `document.write`. Source: [CWE-79](https://cwe.mitre.org/data/definitions/79.html), which describes DOM-based XSS as script that "processes user-supplied data and then injects it back into the web page (such as with dynamic HTML)" (rules `kss-js-innerhtml-dynamic`, `kss-js-document-write-dynamic`).
10. Never turn off TLS verification (`rejectUnauthorized: false`, `NODE_TLS_REJECT_UNAUTHORIZED=0`). Trust a private CA with the `ca` option. Source: [CWE-295](https://cwe.mitre.org/data/definitions/295.html) (rule `kss-js-tls-verification-disabled`).

## Limits of the checks
- Most Semgrep rules match code shapes. The SQL rule follows data inside one function: `const q = `SELECT ... ${id}`; db.query(q)` is detected. It does not follow data across functions or files. A clean result means "none of these shapes", not "secure".
- `npm audit` finds only vulnerabilities that are already known. It sends data about the dependencies in `package-lock.json` to the npm registry (in practice names and versions; the exact fields are not verified). See the README.
- A `package.json` without `package-lock.json` is reported as not audited, never as clean. `yarn.lock` and `pnpm-lock.yaml` are not audited.
