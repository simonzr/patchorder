# Engineering journal

## Session 1 — 2026-12-13 — Project bootstrap

**What I built**
- Public repo `simonzr/patchorder`, `src/` layout managed by uv (`uv.lock` committed).
- Quality gate: ruff (lint + format), mypy strict, pytest; same checks in pre-commit and `make check`.
- `tests/unit/test_structure.py` guards the skeleton (folders, `.gitignore`, Makefile tabs).
- Docker Desktop VM capped: ~10 GB RAM, 3 CPUs (`docker info`).

**What I learned** (in my own words)
- Why a `src/` layout: the package is not importable just because I run Python from the repo
  root. Tests have to import the *installed* package, so a packaging mistake (a missing module, a
  wrong build config) breaks the tests instead of breaking users. It also keeps tests, scripts and
  data out of the package.
- What `uv.lock` guarantees: `pyproject.toml` declares ranges (`pytest>=9.2.0`); `uv.lock` pins
  the exact version and hash of every dependency, transitive ones included. It is committed, so
  my laptop, CI and anyone cloning the repo get the same environment (`uv sync`). Upgrading is an
  explicit act (`uv lock --upgrade`) that shows up in a diff.
- `.pre-commit-config.yaml` vs `pre-commit install`: the config file says *which* hooks run, at
  which pinned versions; it is versioned and shared. `pre-commit install` writes the script into
  `.git/hooks/pre-commit`, which git never commits or clones, so every clone must run it once
  (`make setup` does). Config without install = nothing runs on commit.
- Quality tools: ruff lints and formats (replaces flake8, isort, black); mypy `strict` checks
  types without running the code; pytest runs the tests; pre-commit runs the fast checks before
  each commit, `make check` runs everything.
- Why a public repo from day one: the commit history is the proof of the work (steady,
  incremental progress instead of one final dump). Being public also forces good hygiene from the
  first commit: licence, no secrets, data and models kept out by `.gitignore`.

**Decisions** (link the ADR if any)
-

**Open questions / next time**
-
