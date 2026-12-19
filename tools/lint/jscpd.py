"""Offline Vulture and jscpd gate. Invoke via check-clones (verified tools)."""

import json
import os
import re
import subprocess
import sys
import tempfile
import tokenize
from collections import Counter
from importlib import import_module
from pathlib import Path

TOOLS = Path(os.environ["TWWF_CHECK_ENV"]) / "clones"
MIN_LINES = 5
MIN_TOKENS = 50
FORMATS = {".py": "python", ".lua": "lua", ".xml": "markup", ".cpp": "cpp"}
C_FAMILY = {".c", ".h", ".hpp"}
SUPPRESSION = re.compile(r"jscpd\s*:\s*ignore|vulture\s*:\s*ignore|#\s*(?:(?:ruff|flake8)\s*:\s*)?noqa", re.I)


def language(path):
    """Map a source to its scan extension, including extensionless Python."""
    suffix = path.suffix.lower()
    if suffix in FORMATS:
        return suffix
    if suffix in C_FAMILY:
        return ".cpp"
    if suffix in {".pyw", ".pyi"} or path.name in {"game-fixture", "real-game-mod"}:
        return ".py"
    with path.open("rb") as stream:
        if re.match(rb"^#!.*[/\s]python[0-9.]*(?:\s|$)", stream.readline(256)):
            return ".py"
    return None


def sources():
    """Yield physical Git sources only, rejecting ambiguous merge stages."""
    if subprocess.check_output(["git", "ls-files", "-u", "-z"]):
        sys.exit("Unresolved merge: resolve conflicts before checking clones")
    listing = subprocess.check_output(["git", "ls-files", "-z", "--cached", "--", ":(exclude)work"])
    for name in listing.removesuffix(b"\0").split(b"\0"):
        path = Path(os.fsdecode(name))
        if any(p.is_symlink() for p in reversed(path.parents)) or path.is_symlink():
            sys.exit(f"{path}: refusing symlinked source")
        if not path.is_file():
            sys.exit(f"{path}: missing or irregular source")
        if suffix := language(path):
            yield path, suffix


def prepare(folder):
    """Stage decoded source copies and measure bounds before scanning."""
    # Numeric filenames avoid hidden paths, embedded configs, path filters and
    # collisions with extensionless scripts. Preserve original names for Vulture.
    names = {}
    counts = Counter()
    python = []
    max_lines = 0
    max_size = 0
    for path, suffix in sources():
        if suffix == ".py":
            python.append(path)
            with tokenize.open(path) as stream:
                text = stream.read()
        else:
            text = path.read_text(encoding="utf-8-sig")
        if "\0" in text:
            sys.exit(f"{path}: NUL in source")
        for number, line in enumerate(text.splitlines(), 1):
            if SUPPRESSION.search(line):
                sys.exit(f"{path}:{number}: forbidden diagnostic suppression")
        key = f"{len(names):06}{suffix}"
        names[key] = path
        counts[suffix] += 1
        size = (folder / key).write_bytes(text.encode("utf-8"))
        max_size = max(max_size, size)
        max_lines = max(max_lines, text.count("\n") + 1)
    print("Git sources:", dict(counts), flush=True)
    if counts.keys() != FORMATS.keys():
        sys.exit("Expected Python, Lua, XML and C/C++ sources")
    return names, python, ["--max-size", str(max_size + 1), "--max-lines", str(max_lines + 1)]


def dead_code(paths):
    """Report all Vulture confidence levels and propagate invalid input."""
    # Full CLI analysis, including Vulture's built-in library knowledge, but
    # without loading pyproject.toml or allowing user exclusions/ignores.
    sys.path.insert(0, str(TOOLS / "vulture.whl"))
    scanner = import_module("vulture").Vulture()
    scanner.scavenge(paths)
    findings = scanner.get_unused_code(min_confidence=0)
    for finding in findings:
        print(finding.get_report())
    print(f"Vulture: {len(findings)} findings", flush=True)
    return bool(scanner.exit_code or findings)


def scan(scratch, expected, limits, *, inventory):
    """Inventory all inputs or run the clone gate, verifying exact coverage."""
    # weak mode drops comments and whitespace: edits to those cannot hide clones.
    formats = ",".join(FORMATS.values())
    output = "inventory" if inventory else "report"
    (scratch / "config.json").write_text("{}", encoding="ascii")
    result = subprocess.run(
        [
            TOOLS / "jscpd",
            "input",
            "--format",
            formats,
            "--cross-formats",
            formats,
            "--workers",
            "1",
            "--mode",
            "weak",
            "--min-lines",
            "0" if inventory else str(MIN_LINES),
            "--min-tokens",
            "0" if inventory else str(MIN_TOKENS),
            *limits,
            "--summary",
            "--summary-top",
            str(len(expected) + 1),
            "--output",
            output,
            "--config",
            "config.json",
            "--no-gitignore",
            "--fail-on-empty",
            "--exit-code=1",
            "--reporters",
            "json",
            "--no-colors",
        ],
        env={"HOME": scratch, "XDG_CACHE_HOME": scratch, "TMPDIR": scratch},
        cwd=scratch,
        capture_output=True,
        check=False,
    )
    # The pinned CLI announces the explicit config on stderr, even in quiet mode.
    if result.stderr.strip() != b"Using config from config.json":
        sys.exit(f"jscpd: unexpected diagnostics: {result.stderr.decode(errors='replace')}")
    report = json.loads((scratch / output / "jscpd-report.json").read_bytes())
    duplicates = report["duplicates"]
    if result.returncode != int(bool(duplicates)) or len(duplicates) != report["statistics"]["total"]["clones"]:
        sys.exit(f"jscpd: inconsistent report or tool error (exit {result.returncode})")
    files = report["summary"]["files"]
    if (
        report["statistics"]["total"]["sources"] != len(expected)
        or len(files) != len(expected)
        or {item["path"]: item["format"] for item in files} != expected
    ):
        sys.exit(f"jscpd {output}: scanned sources differ from the {len(expected)} expected inputs")
    return files, duplicates


def clones(scratch, names, limits):
    """Check all files, then require the exact subset eligible for clone detection."""
    # jscpd 5.4.3 counts only files reaching BOTH minima in a detection report.
    # A zero-floor inventory also accounts for empty and comment-only sources.
    expected = {key: FORMATS[Path(key).suffix] for key in names}
    files, _ = scan(scratch, expected, limits, inventory=True)
    eligible = {
        item["path"]: item["format"] for item in files if item["lines"] >= MIN_LINES and item["tokens"] >= MIN_TOKENS
    }
    print(f"jscpd: {len(files)} sources, {len(eligible)} meet line and token minima", flush=True)
    _, duplicates = scan(scratch, eligible, limits, inventory=False)
    for pair in duplicates:
        locations = []
        for side in (pair["firstFile"], pair["secondFile"]):
            locations.append(f"{names[side['name']]}:{side['start']}-{side['end']}")
        print("jscpd:", " = ".join(locations), f"({pair['tokens']} tokens)")
    print(f"jscpd: {len(duplicates)} clones (allowed: 0)")
    return bool(duplicates)


def main():
    """Run both checks in one private, disposable workspace."""
    with tempfile.TemporaryDirectory(prefix="twwf-clones-", dir="/tmp") as directory:
        scratch = Path(directory)
        inputs = scratch / "input"
        inputs.mkdir()
        names, python, limits = prepare(inputs)
        unused = dead_code(python)
        copied = clones(scratch, names, limits)
        sys.exit(int(unused or copied))


if __name__ == "__main__":
    main()
