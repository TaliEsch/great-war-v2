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
FORMATS = {".py": "python", ".lua": "lua", ".xml": "markup"}
SUPPRESSION = re.compile(r"jscpd\s*:\s*ignore|vulture\s*:\s*ignore|#\s*noqa", re.I)


def language(path):
    suffix = path.suffix.lower()
    if suffix in FORMATS:
        return suffix
    if suffix in {".pyw", ".pyi"} or path.name in {"game-fixture", "real-game-mod"}:
        return ".py"
    with path.open("rb") as stream:
        if re.match(rb"^#!.*[/\s]python[0-9.]*(?:\s|$)", stream.readline(256)):
            return ".py"
    return None


def sources():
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
    # Numeric filenames avoid hidden paths, embedded configs, path filters and
    # collisions with extensionless scripts. Preserve original names for Vulture.
    names = {}
    counts = Counter()
    python = []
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
        (folder / key).write_text(text, encoding="utf-8")
    print("Git sources:", dict(counts), flush=True)
    if counts.keys() != FORMATS.keys():
        sys.exit("Expected Python, Lua and XML sources")
    return names, python


def dead_code(paths):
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


def clones(scratch, names):
    # weak mode drops comments and whitespace: edits to those cannot hide clones.
    formats = ",".join(FORMATS.values())
    largest = max(path.stat().st_size for path in (scratch / "input").iterdir())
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
            "5",
            "--min-tokens",
            "50",
            "--max-size",
            str(largest + 1),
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
    report = json.loads((scratch / "report/jscpd-report.json").read_bytes())
    duplicates = report["duplicates"]
    if result.returncode != int(bool(duplicates)) or len(duplicates) != report["statistics"]["total"]["clones"]:
        sys.exit(f"jscpd: inconsistent report or tool error (exit {result.returncode})")
    for pair in duplicates:
        locations = []
        for side in (pair["firstFile"], pair["secondFile"]):
            locations.append(f"{names[side['name']]}:{side['start']}-{side['end']}")
        print("jscpd:", " = ".join(locations), f"({pair['tokens']} tokens)")
    print(f"jscpd: {len(duplicates)} clones (allowed: 0)")
    return bool(duplicates)


def main():
    with tempfile.TemporaryDirectory(prefix="twwf-clones-", dir="/tmp") as directory:
        scratch = Path(directory)
        inputs = scratch / "input"
        inputs.mkdir()
        names, python = prepare(inputs)
        unused = dead_code(python)
        copied = clones(scratch, names)
        sys.exit(int(unused or copied))


if __name__ == "__main__":
    main()
