# Engineering journal

## Session 1 — 2026-12-13 — Project bootstrap

**What I built**
- Public repo `simonzr/patchorder`, `src/` layout managed by uv (`uv.lock` committed).
- Quality gate: ruff (lint + format), mypy strict, pytest; same checks in pre-commit and `make check`.
- `tests/unit/test_structure.py` guards the skeleton (folders, `.gitignore`, Makefile tabs).
- Docker Desktop VM capped: ~10 GB RAM, 3 CPUs (`docker info`).

**What I learned** (in my own words)
- Why a `src/` layout:
- What `uv.lock` guarantees:
- `.pre-commit-config.yaml` vs `pre-commit install`:

**Decisions** (link the ADR if any)
-

**Open questions / next time**
-
