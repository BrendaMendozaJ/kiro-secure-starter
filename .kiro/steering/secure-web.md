---
inclusion: fileMatch
fileMatchPattern: ["**/*.html", "**/templates/**", "**/app.py"]
---
# Secure web

Source status is in `docs/sources.md`.

1. Escape all user data when displaying it (XSS). Do not use `|safe` or `Markup` with external data. Source: [CWE-79](https://cwe.mitre.org/data/definitions/79.html) and [OWASP XSS Prevention](https://cheatsheetseries.owasp.org/cheatsheets/Cross_Site_Scripting_Prevention_Cheat_Sheet.html).
2. Listen on `127.0.0.1` in development, not on `0.0.0.0`. Source: [CWE-668](https://cwe.mitre.org/data/definitions/668.html).
3. Do not enable `debug=True` on servers others can reach. Source: [CWE-489](https://cwe.mitre.org/data/definitions/489.html).
4. Protect forms that change data with a CSRF token. Source: [CWE-352](https://cwe.mitre.org/data/definitions/352.html) and [OWASP CSRF Prevention](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html).
5. Use parameterized queries in every route that touches the database. Source: [OWASP A05:2025 Injection](https://top10.owasp.org/2025/A05_2025-Injection/).
6. Do not show internal errors to the user. Source: [CWE-209](https://cwe.mitre.org/data/definitions/209.html).
