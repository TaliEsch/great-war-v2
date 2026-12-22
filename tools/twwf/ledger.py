"""Offline campaign evidence, growth and first-test clocks. Never grants credit."""

import argparse
import json
import re
import subprocess
from datetime import UTC, datetime, timedelta

from .package import ROOT, git
from .validation import label, require, unique

MECHANICS = {
    "deep_front",
    "battle_variety",
    "home_front_choices",
    "offensive_preparation",
    "seasons_and_mud",
    "better_ai",
    "rail_logistics",
    "lessons_and_doctrine",
    "fair_difficulty",
    "supply_order_size",
    "depot_delay",
    "frontline_upkeep",
    "research_labs",
    "supply_unlock_fee",
}
P5 = {
    "verified_in_game": True,
    "evidence": "docs/tests/preparation.md#p5--one-order-settled",
    "utc": "2026-12-16T12:46:48Z",
    "evaluator": "historical:lead@3b2ecf0",
}
PREFIX = "**Mechanics verified in-game: "
WINDOW = timedelta(hours=48)
ACTIVE_SLOTS = 2
HEADER_LINES = 10


def utc(value):
    """Require canonical whole-second UTC, including a real calendar date."""
    require(
        re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z", label(value)),
        f"expected YYYY-MM-DDTHH:MM:SSZ: {value}",
    )
    return datetime.fromisoformat(value[:-1] + "+00:00")


def proof(root, link):
    """Only local test notes; fragments use simple, unformatted ATX headings."""
    require(
        re.fullmatch(r"docs/tests/[A-Za-z0-9_-]+\.md(#[a-z0-9_-]+)?", label(link)), f"invalid evidence link: {link}"
    )
    name, _, anchor = link.partition("#")
    path = root.resolve() / name
    require(path.resolve() == path and path.is_file(), f"missing or indirect evidence: {name}")
    body = path.read_text(encoding="utf-8")
    if anchor:
        sections = re.split(r"^#{1,6} +(.+)$", body, flags=re.MULTILINE)
        matches = [
            text
            for title, text in zip(sections[1::2], sections[2::2], strict=True)
            if re.sub(r"[^a-z0-9_ -]", "", title.lower().strip()).replace(" ", "-") == anchor
        ]
        require(len(matches) == 1, f"missing or ambiguous evidence heading: {link}")
        body = matches[0]
    require(body.strip(), f"empty evidence: {link}")
    return body


def inventory(data):
    """Check both trees structurally without looking up old evidence in a new checkout."""
    require(isinstance(data, dict) and data.keys() == {"mechanics", "pending_tests"}, "invalid ledger")
    rows, pending = data["mechanics"], data["pending_tests"]
    require(isinstance(rows, dict) and rows.keys() <= MECHANICS and rows, "invalid mechanic inventory")
    require(isinstance(pending, dict) and pending.keys() <= rows.keys(), "invalid pending tests")
    for start in pending.values():
        utc(start)
    for key, row in rows.items():
        require(
            isinstance(row, dict) and row.keys() == P5.keys() and type(row["verified_in_game"]) is bool,
            f"invalid row: {key}",
        )
    return rows, pending


def validate(data, now, root=ROOT):
    """Check the full inventory and return verified rows keyed by stable ID."""
    rows, pending = inventory(data)
    require(rows.keys() == MECHANICS, "incomplete mechanic inventory")
    verified = {}
    used = set()
    for key, row in rows.items():
        link, stamp, evaluator = row["evidence"], row["utc"], row["evaluator"]
        if not row["verified_in_game"]:
            require((link, stamp, evaluator) == (None, None, None), f"unverified metadata: {key}")
            continue
        require(utc(stamp) <= now, f"future evidence: {key}")
        text = proof(root, link)
        require(link not in used, f"repeated proof: {link}")
        used.add(link)
        if key != "supply_order_size" or row != P5:
            require(
                re.fullmatch(r"E[1-9][0-9]*", label(evaluator))
                and stamp in text
                and re.search(rf"\b{evaluator}\b", text),
                f"need evaluator and dated proof: {key}",
            )
        verified[key] = row
    require(len(pending) <= ACTIVE_SLOTS and not pending.keys() & verified.keys(), "invalid pending test slots")
    for key, start in pending.items():
        require(utc(start) <= now, f"future implementation: {key}")
    return verified


def check_changes(previous, current, branch):
    """Compare validated current data with the base tree, not commit messages or local refs."""
    rows = current["mechanics"]
    if previous is None:
        require(
            {k: v for k, v in rows.items() if v["verified_in_game"]} == {"supply_order_size": P5},
            "only the original P5 settlement may bootstrap the ledger",
        )
        return
    require(previous["mechanics"].keys() <= rows.keys(), "cannot remove or rename mechanic IDs")
    for key, row in rows.items():
        old = previous["mechanics"].get(key)
        was_verified = old and old["verified_in_game"]
        if old == row or not (was_verified or row["verified_in_game"]):
            continue
        require(re.fullmatch(r"w/E[1-9][0-9]*", branch), f"{key}: evaluator branch required")
        if not row["verified_in_game"]:
            continue
        require(branch == "w/" + row["evaluator"], f"{key}: evaluator mismatch")
        if was_verified:
            require(old["utc"] == row["utc"], f"{key}: re-evaluation cannot restart growth")
    for key, start in previous["pending_tests"].items():
        require(current["pending_tests"].get(key, start) <= start, f"{key}: test clock moved later")


def base_data(sha, root=ROOT):
    """Distinguish initial ledger adoption from missing history or a corrupt base."""
    require(re.fullmatch("[0-9a-f]{40}", sha), "expected full base SHA")
    repo = ("-C", str(root.resolve()))
    entry = git(*repo, "ls-tree", sha + "^{commit}", "--", "features.json")
    if not entry:
        return None
    require(entry.startswith(b"100644 blob "), "expected regular ledger in base")
    data = json.loads(git(*repo, "cat-file", "blob", sha + ":features.json"), object_pairs_hook=unique)
    inventory(data)
    return data


def report(verified, pending, now):
    """Separate stable Markdown from time-dependent diagnostics."""
    line = f"{PREFIX}{len(verified)}** ([ledger](features.json)). "
    clocks = {}
    if verified:
        key = max(verified, key=lambda k: (verified[k]["utc"], k))
        last = verified[key]
        title = "P5 Supply order" if last == P5 else key.replace("_", " ")
        line += f"Latest: [{title}]({last['evidence']}) at {last['utc']}. "
        clocks["Growth"] = utc(last["utc"]) + WINDOW
    else:
        line += "Growth due now; no verified evidence. "
    for key, start in sorted(pending.items()):
        clocks[key.replace("_", " ").title() + " test"] = utc(start) + WINDOW
    status = [] if verified else ["Growth: OVERDUE"]
    for name, due in clocks.items():
        line += f"{name} due **{due:%Y-%m-%dT%H:%M:%SZ}**. "
        state = "OVERDUE" if now > due else "DUE" if now == due else "open"
        status.append(f"{name}: {state}")
    return line + "Claude flags stalls to the owner.", "; ".join(status)


def progress(path, line, write):
    """Replace only the existing top summary, preserving all other bytes."""
    require(not path.is_symlink(), "indirect PROGRESS.md")
    text = path.read_bytes().decode("utf-8")
    matches = list(re.finditer("^" + re.escape(PREFIX) + r"[^\r\n]*", text, re.MULTILINE))
    require(
        len(matches) == 1 and text.count("\n", 0, matches[0].start()) < HEADER_LINES,
        "expected exactly one top PROGRESS ledger line",
    )
    match = matches[0]
    if match.group() != line:
        require(write, "PROGRESS.md drift; run python3 -B -m tools.twwf.ledger --write")
        path.write_bytes((text[: match.start()] + line + text[match.end() :]).encode("utf-8"))


def main(argv=None, root=ROOT):
    """Validate the evidence ledger and optionally check or refresh its summary."""
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="refuse PROGRESS drift")
    mode.add_argument("--write", action="store_true", help="refresh the top PROGRESS line")
    parser.add_argument("--at", type=utc, help="clock in YYYY-MM-DDTHH:MM:SSZ")
    parser.add_argument("--base", help="PR base commit SHA")
    parser.add_argument("--branch", help="verified same-repository head ref or untrusted")
    args = parser.parse_args(argv)
    try:
        now = args.at or datetime.now(UTC)
        source = root / "features.json"
        require(not source.is_symlink(), "indirect features.json")
        data = json.loads(source.read_text(encoding="utf-8"), object_pairs_hook=unique)
        verified = validate(data, now, root)
        require((args.base is None) == (args.branch is None), "pair --base and --branch")
        if args.base is not None:
            check_changes(base_data(args.base, root), data, args.branch)
        line, status = report(verified, data["pending_tests"], now)
        print(line)
        print(status)
        if args.check or args.write:
            progress(root / "PROGRESS.md", line, args.write)
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
