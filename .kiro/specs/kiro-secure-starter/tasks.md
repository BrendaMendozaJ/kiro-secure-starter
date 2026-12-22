# Tasks: kiro-secure-starter

- [ ] 1. Prepare the environment: venv outside the repo, bandit, pip-audit and gitleaks with checksum (Requirements 5, 7).
- [x] 2. Write the spec: requirements.md, design.md and tasks.md.
- [x] 3. Write the three steering files with a source per rule, OWASP 2025 (Requirements 1, 6).
- [x] 4. Write the three `PostToolUse` hooks and `scripts/hooks/lib.sh` (Requirement 2). Retested in Kiro IDE 1.7.61 on 2026-12-22.
- [x] 5. Create `demo-app` with B608, vulnerable dependencies and `127.0.0.1` only (Requirement 3).
- [x] 6. Write `scripts/verify.sh` with a random temporary secret (Requirements 4, 7).
- [x] 7. Write `scripts/check.sh` for a student's own project (Requirement 4).
- [x] 8. Write `README.md`, `README.es.md` and `LICENSE` (Requirement 5).
- [x] 9. Write `docs/sources.md` and `docs/test-plan.md`, marking what is not verified (Requirement 6).
- [x] 10. Check that there are no secrets and that `.gitleaks.toml` does not exist (Requirement 7).
