"""Core tests independent of the game, account and display."""

from collections import Counter
from contextlib import ExitStack, contextmanager
from pathlib import Path
from unittest import TestSuite
from unittest.mock import MagicMock, patch

REPO_ROOT = Path(__file__).resolve().parents[3]


def read_tracked(root: Path = REPO_ROOT):
    """Return a snapshot callback reading tracked repository bytes from root."""
    return lambda _rev, paths: {rel: (root / rel).read_bytes() for rel in paths}


def git_show_local(root: Path = REPO_ROOT):
    """Return a git callback serving `show <rev>:<path>` bytes from root."""

    def _show(*argv: str) -> bytes:
        if argv[:1] == ("show",) and ":" in argv[1]:
            return (root / argv[1].split(":", 1)[1]).read_bytes()
        raise AssertionError(f"unexpected git invocation: {argv!r}")

    return _show


@contextmanager
def isolated_finish(pkg_mod, sandbox: Path, rev: str, *, extra_pkg=None, extra_patches=()):
    """Patch package globals into a disposable sandbox for offline finish.build checks."""
    work_dir = sandbox / "work"
    rev_mock = MagicMock(return_value=rev)
    pkg_fields = {
        "ROOT": sandbox,
        "WORK": work_dir,
        "revision": rev_mock,
        "snapshot": MagicMock(side_effect=read_tracked(REPO_ROOT)),
        "git": MagicMock(side_effect=git_show_local(REPO_ROOT)),
    }
    if extra_pkg:
        pkg_fields.update(extra_pkg)
    with ExitStack() as stack:
        stack.enter_context(patch.multiple(pkg_mod, **pkg_fields))
        stack.enter_context(patch.object(Path, "cwd", return_value=sandbox))
        entered = [stack.enter_context(ctx) for ctx in extra_patches]
        yield work_dir, rev_mock, entered


def _classes(suite):
    for item in suite:
        if isinstance(item, TestSuite):
            yield from _classes(item)
        else:
            yield type(item)


def registered(*cases):
    """Check module discovery against the selected cases without changing its order or filters."""

    def check(loader, tests, _pattern):
        counts = Counter(_classes(tests))
        for case in cases:
            selected = len(loader.getTestCaseNames(case))
            if counts[case] != selected:
                raise ValueError(f"{case.__name__}: discovered {counts[case]} of {selected} selected tests")
        return tests

    return check
