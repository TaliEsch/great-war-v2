"""Run serial mutations against a private export of reviewed master code."""

import signal
import subprocess
import sys
from importlib import import_module
from pathlib import Path

from tools.lint.mutation_scope import CORE, EXPORT, PYTHON, Edit, changed, git, lua_edits, snapshot
from tools.lint.nightly import save

PY_TEST = (sys.executable, "-B", "-E", "-s", "-m", "unittest", "tools.maps.tests.test_variant")
LUA_TEST = (str(Path(sys.executable).with_name("lua5.1")), "tools/lua/front_memory.lua")
MAX_SURVIVORS = 20


def python_edits(source, lines):
    """Use mutmut's operator swaps, not its tree-copying CLI or worker pool."""
    cst = import_module("libcst")
    metadata = import_module("libcst.metadata")
    operator_swap_op = import_module("mutmut.node_mutation").operator_swap_op
    tree = metadata.MetadataWrapper(cst.parse_module(source))
    positions = tree.resolve(metadata.PositionProvider)
    offsets = [0]
    for line in source.splitlines(keepends=True):
        offsets.append(offsets[-1] + len(line))
    for node in positions:
        if isinstance(node, (cst.BooleanOperation, cst.ComparisonTarget, cst.BinaryOperation)):
            span = positions[node.operator]
            start, end = span.start, span.end
            if start.line in lines and not isinstance(node.operator, cst.BitOr):
                old = source[offsets[start.line - 1] + start.column : offsets[end.line - 1] + end.column]
                for replacement in operator_swap_op(node):
                    new = tree.module.code_for_node(replacement.operator).strip()
                    yield Edit(start.line, start.column, old, new)


class ReplayTimeoutError(TimeoutError):
    """A replay exceeded its CPU allowance, not an external kill."""


def replay(test, root):
    # RLIMIT_CPU, unlike a wall timeout in the stopped child, excludes pauses.
    command = ["/usr/bin/prlimit", "--cpu=30:31", "--", *test]
    env = {"PATH": "/usr/bin", "HOME": str(root), "TMPDIR": str(root), "OPENBLAS_NUM_THREADS": "1"}
    result = subprocess.run(command, cwd=root, env=env, capture_output=True, check=False)
    if result.returncode == -signal.SIGXCPU:
        raise ReplayTimeoutError("replay exceeded 30 CPU seconds")
    if result.returncode not in (0, 1):
        raise RuntimeError(f"replay exit {result.returncode}: {result.stderr[-200:]!r}")
    return result


def exercise(root, path, edits, report):
    """Require a clean baseline before counting kills or survivors."""
    target = root / path
    test = LUA_TEST if path in CORE else PY_TEST
    baseline = replay(test, root)
    if baseline.returncode:
        raise RuntimeError(f"{path}: baseline failed: {baseline.stderr[-200:]!r}")
    source = target.read_text()
    for edit in edits:
        report["current"] = f"{path}:{edit.line}:{edit.column + 1} {edit.old} -> {edit.new}"
        save(root.parent / "progress.json", report)
        target.write_text(edit.apply(source))
        try:
            survived = replay(test, root).returncode == 0
        except ReplayTimeoutError:
            report["timed_out"] += 1
            survived = False
        finally:
            target.write_text(source)
        description = report.pop("current")
        report["tested"] += 1
        if survived:
            report["survived"] += 1
            if len(report["examples"]) < MAX_SURVIVORS:
                report["examples"].append(description)
        save(root.parent / "progress.json", report)


def campaign(repo, scratch, base, report):
    """Pin both trees once, then replay changed targets with fresh interpreters."""
    tip = git(repo, "rev-parse", "--verify", "refs/heads/master^{commit}").strip()
    report["revision"] = tip
    if base:
        git(repo, "merge-base", "--is-ancestor", base, tip)
    prior = snapshot(repo, base, CORE + PYTHON) if base else {}
    files = snapshot(repo, tip, EXPORT)
    root = scratch / "export"
    root.mkdir()
    for path in EXPORT:
        destination = root / path
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(files[path])
    for path in CORE + PYTHON:
        source = files[path]
        lines = changed(prior.get(path, ""), source)
        if lines:
            report["changed"][path] = len(lines)
            generate = lua_edits if path in CORE else python_edits
            exercise(root, path, generate(source, lines), report)
    report["status"] = "complete" if report["changed"] else "no changes"


def main(repo, scratch, base):
    report = {"status": "partial", "changed": {}, "tested": 0, "timed_out": 0, "survived": 0, "examples": []}
    try:
        campaign(repo, scratch, base, report)
    except TimeoutError as exc:
        report.update(status="timeout", error=str(exc))
    except Exception as exc:
        report.update(status="error", error=f"{type(exc).__name__}: {exc}"[:300])
        raise
    finally:
        save(scratch / "progress.json", report)


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
