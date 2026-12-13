from importlib.metadata import version

import patchorder


def test_package_imports() -> None:
    assert patchorder.__name__ == "patchorder"


def test_package_is_installed_with_a_version() -> None:
    assert version("patchorder")
