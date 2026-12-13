#!/usr/bin/env bash
# PatchOrder — project bootstrap.
#
# Creates every missing folder and file of the project skeleton, then runs
# `make setup` and `make check`. Idempotent: an existing file is NEVER
# overwritten, so you can re-run it at any time.
#
# Usage (from the repo root):  bash scripts/bootstrap.sh
# Options (env vars):          SKIP_CHECK=1  -> do not run make setup/check

set -euo pipefail

# --- Where are we? -----------------------------------------------------------
if [[ ! -f pyproject.toml ]]; then
  echo "error: run this script from the repo root (pyproject.toml not found)" >&2
  exit 1
fi

# Distribution name from pyproject.toml (e.g. "patchorder" or "patch-order"),
# and the importable module name (hyphens -> underscores, PEP 8).
DIST_NAME="$(sed -n 's/^name *= *"\(.*\)"/\1/p' pyproject.toml | head -n1)"
if [[ -z "$DIST_NAME" ]]; then
  echo "error: could not read [project].name from pyproject.toml" >&2
  exit 1
fi
PKG="${DIST_NAME//-/_}"
echo "==> project: $DIST_NAME (module: $PKG)"

created=0
skipped=0

# write_if_missing <path>   (content comes from stdin)
write_if_missing() {
  local path="$1"
  if [[ -e "$path" ]]; then
    echo "    skip   $path (already exists)"
    skipped=$((skipped + 1))
    cat >/dev/null            # drain stdin
  else
    mkdir -p "$(dirname "$path")"
    cat >"$path"
    echo "    create $path"
    created=$((created + 1))
  fi
}

# --- 1. Folders --------------------------------------------------------------
echo "==> folders"
SUBPKGS=(ingest core retrieval agent eval)
DIRS=(
  "src/$PKG"
  dags dbt
  tests/unit tests/integration
  deploy/compose deploy/helm deploy/terraform
  docs/adr
  data models scripts
)
for sub in "${SUBPKGS[@]}"; do DIRS+=("src/$PKG/$sub"); done
for d in "${DIRS[@]}"; do mkdir -p "$d"; done

# Git does not track empty folders: a .gitkeep keeps the skeleton visible
# on GitHub until real files arrive. data/ and models/ stay ignored.
for d in dags dbt tests/integration deploy/compose deploy/helm deploy/terraform; do
  if [[ -z "$(ls -A "$d")" ]]; then : >"$d/.gitkeep"; fi
done

# --- 2. Python sub-packages --------------------------------------------------
echo "==> python sub-packages"
for sub in "${SUBPKGS[@]}"; do
  # here-string (not a pipe) so the counters are updated in this shell
  write_if_missing "src/$PKG/$sub/__init__.py" <<<"\"\"\"$sub layer of $DIST_NAME.\"\"\""
done
write_if_missing "src/$PKG/cli.py" <<EOF
"""Command-line entry point (filled in during phase 4)."""
EOF

# --- 3. Tooling files --------------------------------------------------------
echo "==> tooling"

# Makefile: recipes MUST start with a tab, so it is written with printf.
if [[ -e Makefile ]]; then
  echo "    skip   Makefile (already exists)"; skipped=$((skipped + 1))
else
  printf '%s\n' \
    '.PHONY: setup lint test check' '' \
    'setup:' $'\tuv sync' $'\tuv run pre-commit install' '' \
    'lint:' $'\tuv run ruff check .' $'\tuv run ruff format --check .' $'\tuv run mypy' '' \
    'test:' $'\tuv run pytest' '' \
    'check: lint test' >Makefile
  echo "    create Makefile"; created=$((created + 1))
fi

write_if_missing .pre-commit-config.yaml <<'EOF'
repos:
  - repo: https://github.com/astral-sh/ruff-pre-commit
    rev: v0.8.0
    hooks:
      - id: ruff
        args: [--fix]
      - id: ruff-format
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v5.0.0
    hooks:
      - id: check-yaml
      - id: end-of-file-fixer
      - id: trailing-whitespace
      - id: check-added-large-files
  - repo: local
    hooks:
      - id: mypy
        name: mypy
        entry: uv run mypy
        language: system
        types: [python]
        pass_filenames: false
EOF

# .gitignore: `uv init` already creates one, so instead of skipping it we
# append only the entries that are missing (never remove anything).
touch .gitignore
added_ignores=()
for entry in .venv/ __pycache__/ '*.pyc' .mypy_cache/ .pytest_cache/ .ruff_cache/ \
             .env data/ models/ '*.gguf' .DS_Store; do
  if ! grep -qxF -- "$entry" .gitignore; then
    # make sure the file ends with a newline before appending
    [[ -s .gitignore && -n "$(tail -c1 .gitignore)" ]] && echo >>.gitignore
    echo "$entry" >>.gitignore
    added_ignores+=("$entry")
  fi
done
if ((${#added_ignores[@]})); then
  echo "    update .gitignore (+ ${added_ignores[*]})"
else
  echo "    skip   .gitignore (already complete)"
fi

# --- 4. Docs -----------------------------------------------------------------
echo "==> docs"
write_if_missing README.md <<EOF
# PatchOrder

PatchOrder takes an SBOM and tells you which vulnerabilities to fix first, and why.
Every priority comes from deterministic rules (KEV, EPSS, CVSS, SSVC); a local LLM
explains the result, and every claim it makes cites a verifiable fact.

> Status: early development — see \`docs/journal.md\` for progress.

## Quick start

\`\`\`bash
make setup   # install dependencies and git hooks
make check   # lint, type-check and test
\`\`\`

## License

Apache-2.0
EOF

write_if_missing docs/adr/0000-template.md <<'EOF'
# ADR-NNNN: <short title of the decision>

- Status: proposed | accepted | superseded by ADR-XXXX
- Date: YYYY-MM-DD

## Context
What problem are we solving? What constraints apply (hardware, licences, time)?

## Decision
What we chose, in one or two sentences.

## Alternatives considered
- Option A — why not
- Option B — why not

## Consequences
What gets easier, what gets harder, what we will need to revisit.
EOF

write_if_missing docs/journal.md <<EOF
# Engineering journal

## Session 1 — $(date +%Y-%m-%d) — Project bootstrap

**What I built**
-

**What I learned** (in my own words)
- Why a \`src/\` layout:
- What \`uv.lock\` guarantees:
- \`.pre-commit-config.yaml\` vs \`pre-commit install\`:

**Decisions** (link the ADR if any)
-

**Open questions / next time**
-
EOF

# --- 5. License --------------------------------------------------------------
echo "==> license"
if [[ -e LICENSE ]]; then
  echo "    skip   LICENSE (already exists)"; skipped=$((skipped + 1))
elif curl -fsSL https://www.apache.org/licenses/LICENSE-2.0.txt -o LICENSE; then
  echo "    create LICENSE (Apache-2.0)"; created=$((created + 1))
else
  rm -f LICENSE
  echo "    WARN   could not download LICENSE — add Apache-2.0 by hand" >&2
fi

echo "==> done: $created created, $skipped already there"

# --- 6. Install hooks and run every check ------------------------------------
if [[ "${SKIP_CHECK:-0}" != "1" ]]; then
  if [[ ! -d .git ]]; then git init -q && echo "==> git repository initialised"; fi
  echo "==> make setup && make check"
  make setup
  make check
fi
