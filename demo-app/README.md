# demo-app (VULNERABLE, LOCAL USE ONLY)

Flask and SQLite app built **with intentional flaws** to test the kit's tools.

- **Flaw 1:** the `/search` route builds SQL with an f-string. This is a SQL injection. `bandit -r demo-app` reports B608 in `demo-app/app.py` line 24 (checked 2026-12-22).
- **Flaw 2:** `requirements.txt` pins old versions of Flask and Werkzeug. `pip-audit -r demo-app/requirements.txt --disable-pip --no-deps` reports 17 findings for Flask 3.0.0 (2) and Werkzeug 3.0.0 (15), which are **10 unique vulnerability IDs** (counted from `-f json`, checked 2026-12-22). pip-audit lists some IDs more than once, and two of the IDs are aliases of the same CVE (CVE-2024-49767), so there are 9 distinct CVEs. The list changes over time, so run the command for the current numbers.

Do not publish or deploy it. It listens only on `127.0.0.1`.

## Run (optional)

```bash
python3 -m venv /tmp/demo-venv
/tmp/demo-venv/bin/pip install -r demo-app/requirements.txt
/tmp/demo-venv/bin/python demo-app/app.py
```

Flask 3.0.0 and Werkzeug 3.0.0 started on Python 3.14.10 (checked 2026-12-22: `/search?name=ana` returned `{"results":[[1,"ana"]]}`). Flask 2.2.2 does not start on Python 3.14 (`pkgutil.get_loader` was removed). You do not need to run the app to use the kit.
