"""Guards the project skeleton: fails as soon as a required file or folder disappears.

Runs with every `make check`, in pre-commit and later in CI, so the structure
described in the README can never silently drift.
"""

import tomllib
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]


def _module_name() -> str:
    """Importable module name, derived from [project].name (hyphens -> underscores)."""
    with (ROOT / "pyproject.toml").open("rb") as f:
        name: str = tomllib.load(f)["project"]["name"]
    return name.replace("-", "_")


PKG = _module_name()

REQUIRED_DIRS = [
    f"src/{PKG}",
    *(f"src/{PKG}/{sub}" for sub in ("ingest", "core", "retrieval", "agent", "eval")),
    "dags",
    "dbt",
    "tests/unit",
    "tests/integration",
    "deploy/compose",
    "deploy/helm",
    "deploy/terraform",
    "docs/adr",
]

REQUIRED_FILES = [
    "pyproject.toml",
    "uv.lock",
    ".python-version",
    ".pre-commit-config.yaml",
    ".gitignore",
    "Makefile",
    "README.md",
    "LICENSE",
    "docs/journal.md",
    "docs/adr/0000-template.md",
    f"src/{PKG}/__init__.py",
    f"src/{PKG}/cli.py",
    *(f"src/{PKG}/{sub}/__init__.py" for sub in ("ingest", "core", "retrieval", "agent", "eval")),
]

# Entries that must stay out of git: data, models and secrets.
REQUIRED_GITIGNORE = [".venv/", "data/", "models/", "*.gguf", ".env"]


@pytest.mark.parametrize("path", REQUIRED_DIRS)
def test_required_dir_exists(path: str) -> None:
    assert (ROOT / path).is_dir(), f"missing folder: {path}"


@pytest.mark.parametrize("path", REQUIRED_FILES)
def test_required_file_exists(path: str) -> None:
    assert (ROOT / path).is_file(), f"missing file: {path}"


def test_gitignore_protects_data_models_and_secrets() -> None:
    lines = {line.strip() for line in (ROOT / ".gitignore").read_text().splitlines()}
    missing = [entry for entry in REQUIRED_GITIGNORE if entry not in lines]
    assert not missing, f".gitignore is missing: {missing}"


def test_python_version_is_pinned_to_312() -> None:
    assert (ROOT / ".python-version").read_text().strip().startswith("3.12")


def test_quality_tools_are_configured() -> None:
    with (ROOT / "pyproject.toml").open("rb") as f:
        tool = tomllib.load(f).get("tool", {})
    for section in ("ruff", "mypy", "pytest"):
        assert section in tool, f"[tool.{section}] missing from pyproject.toml"


def test_makefile_recipes_use_tabs() -> None:
    """make refuses recipes indented with spaces: catch it before make does."""
    for n, line in enumerate((ROOT / "Makefile").read_text().splitlines(), start=1):
        if line.startswith(" ") and line.strip():
            pytest.fail(f"Makefile line {n} is indented with spaces, not a tab")
