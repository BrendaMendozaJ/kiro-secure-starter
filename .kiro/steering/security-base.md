---
inclusion: always
---
# Base security

Short rules for the whole project. Each rule has its source. Source status is in `docs/sources.md`.

1. Do not write secrets (keys, tokens, passwords) in code, docs or examples. Not even fake ones. Read them from environment variables or a secrets manager. Source: [CWE-798](https://cwe.mitre.org/data/definitions/798.html) and [OWASP Secrets Management](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html).
2. Validate all external input before using it. Source: [OWASP Input Validation](https://cheatsheetseries.owasp.org/cheatsheets/Input_Validation_Cheat_Sheet.html) and [CWE-20](https://cwe.mitre.org/data/definitions/20.html).
3. Use least privilege: grant only the permissions that are needed. Source: [CWE-250](https://cwe.mitre.org/data/definitions/250.html).
4. Check dependencies before adding them and keep them updated. Source: [OWASP A03:2025 Software Supply Chain Failures](https://top10.owasp.org/2025/A03_2025-Software_Supply_Chain_Failures/).
5. If you cannot check something, say "not verified". Do not invent results or sources.
