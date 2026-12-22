---
inclusion: fileMatch
fileMatchPattern: "**/*.py"
---
# Secure Python

Source status is in `docs/sources.md`.

1. SQL queries: use parameters (`?`), never f-strings or concatenation. Source: [CWE-89](https://cwe.mitre.org/data/definitions/89.html) and [OWASP SQL Injection Prevention](https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html).
2. Do not use `eval`, `exec` or `pickle` on data you do not control. Source: [CWE-94](https://cwe.mitre.org/data/definitions/94.html) and [CWE-502](https://cwe.mitre.org/data/definitions/502.html).
3. System commands: use `subprocess.run([...])` with a list and without `shell=True`. Source: [CWE-78](https://cwe.mitre.org/data/definitions/78.html).
4. Do not leave secrets in code; use `os.environ`. Source: [CWE-798](https://cwe.mitre.org/data/definitions/798.html).
5. For security-relevant random values use `secrets`, not `random`. Source: [CWE-330](https://cwe.mitre.org/data/definitions/330.html).
6. Pin versions in `requirements.txt` and run `pip-audit`. Source: [OWASP A03:2025 Software Supply Chain Failures](https://top10.owasp.org/2025/A03_2025-Software_Supply_Chain_Failures/).
