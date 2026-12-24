"""Synthetic evidence and branch identities only. Never edit the live ledger."""

import json
import os
import subprocess
import unittest
from contextlib import redirect_stderr, redirect_stdout
from copy import deepcopy
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory

from tools.twwf import ledger

AT = "2026-12-18T12:46:48Z"
NEW = {
    "verified_in_game": True,
    "evaluator": "E21",
    "utc": "2026-12-17T01:02:03Z",
    "evidence": "docs/tests/eval.md#visit",
}
BLANK = dict(verified_in_game=False, evaluator=None, utc=None, evidence=None)


class LedgerTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        docs = self.root / "docs/tests"
        docs.mkdir(parents=True)
        (docs / "preparation.md").write_text("### P5 · one order settled\nSynthetic.\n")
        self.note = docs / "eval.md"
        self.note.write_text("## Visit\nE21 inspected at 2026-12-17T01:02:03Z.\n")
        rows = {key: BLANK.copy() for key in ledger.MECHANICS}
        rows["supply_order_size"] = ledger.P5.copy()
        self.data = {"mechanics": rows, "pending_tests": {"deep_front": "2026-12-16T08:12:00Z"}}
        self.base = deepcopy(self.data)
        self.rows = rows
        self.source = self.root / "features.json"
        self.source.write_text(json.dumps(self.data))
        self.progress = self.root / "PROGRESS.md"
        self.progress.write_bytes(b"# Day 2\r\n\r\n**Mechanics verified in-game: 9**\r\n\r\nHistory")

    def validate(self):
        return ledger.validate(self.data, ledger.utc(AT), self.root)

    def cli(self, *args, at=AT):
        out = StringIO()
        with redirect_stdout(out), redirect_stderr(StringIO()):
            ledger.main(["--at", at, *args], self.root)
        return out.getvalue()

    def fixture_git(self, *args):
        """Only the temporary repository, without inherited Git settings or hooks."""
        return subprocess.check_output(
            ["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", *args],
            cwd=self.root,
            env={"PATH": os.environ["PATH"], "HOME": str(self.root), "GIT_CONFIG_NOSYSTEM": "1"},
            text=True,
        ).strip()

    def commit_base(self, data=None):
        if data is not None:
            self.source.write_text(json.dumps(data))
            self.fixture_git("add", "features.json")
        self.fixture_git("commit", "-q", "--allow-empty", "-m", "fixture")
        return self.fixture_git("rev-parse", "HEAD")

    def test_cli_git_base_and_branch(self):
        self.fixture_git("init", "-q", "--template=", "--object-format=sha1")
        empty = self.commit_base()
        self.assertIsNone(ledger.base_data(empty, self.root))
        self.cli("--write")
        self.cli("--check", "--base", empty, "--branch=w/W44")
        base = self.commit_base(self.base)
        self.rows["better_ai"] = NEW.copy()
        self.source.write_text(json.dumps(self.data))
        self.cli("--write")
        self.assertEqual(ledger.base_data(base, self.root), self.base)
        self.assertRaises(SystemExit, self.cli, "--check", "--base", empty, "--branch=w/E21")
        self.assertRaises(SystemExit, self.cli, "--check", "--base", base, "--branch=untrusted")
        self.cli("--check", "--base", base, "--branch=w/E21")
        advanced = self.commit_base(self.data)
        self.cli("--check", "--base", advanced, "--branch=w/W44")

    def test_bad_base_is_not_bootstrap(self):
        self.fixture_git("init", "-q", "--template=", "--object-format=sha1")
        for bad in ["HEAD", "", "0" * 40, "a" * 39, "--help"]:
            self.assertRaises(SystemExit, self.cli, "--base", bad, "--branch=w/W44")
        for bad in [
            {},
            {"mechanics": self.rows},
            {"pending_tests": {}},
            dict(self.base, pending_tests=[]),
            dict(self.base, mechanics={"deep_front": {}}),
        ]:
            sha = self.commit_base(bad)
            self.source.write_text(json.dumps(self.data))
            self.assertRaises(ValueError, ledger.base_data, sha, self.root)
            self.assertRaises(SystemExit, self.cli, "--base", sha, "--branch=w/W44")

    def test_evidence_root_aliases(self):
        alias = self.root / "alias"
        alias.symlink_to(self.root, target_is_directory=True)
        for root in [alias, Path(os.path.relpath(self.root))]:
            self.assertIn("Synthetic.", ledger.proof(root, ledger.P5["evidence"]))

    def test_inventory_schema_and_duplicates(self):
        self.assertEqual(len(self.rows), 14)
        for key in ["map", "test_helper", "logistics", ""]:
            self.rows[key] = self.rows.pop("better_ai")
            self.assertRaises(ValueError, self.validate)
            self.rows["better_ai"] = self.rows.pop(key)
        for value in [
            None,
            {},
            dict(BLANK, extra=1),
            dict(BLANK, verified_in_game=0),
            dict(BLANK, verified_in_game="false"),
            dict(BLANK, evaluator="E1"),
            dict(BLANK, evidence="x"),
            dict(BLANK, verified_in_game=True),
        ]:
            self.rows["better_ai"] = value
            self.assertRaises(ValueError, self.validate)
        raw = self.source.read_text()
        for key in ("mechanics", "better_ai", "utc"):
            self.source.write_text(raw.replace(f'"{key}":', f'"{key}": null, "{key}":', 1))
            self.assertRaises(SystemExit, self.cli)

    def test_links_dates_and_evaluators(self):
        self.rows["rail_logistics"] = NEW.copy()
        self.assertEqual(set(self.validate()), {"rail_logistics", "supply_order_size"})
        for key, bad in {
            "evidence": [
                None,
                "/tmp/eval.md",
                "https://host/a",
                "docs/tests/../eval.md",
                "work/file",
                "docs/tests/note.md",
                "docs/tests/eval.md#absent",
                "docs/tests/eval.md#",
            ],
            "utc": [
                None,
                0,
                AT,
                "2026-12-17",
                "2026-02-29T01:02:03Z",
                "2026-12-17T01:02:03+00:00",
                "2026-12-17T01:02:03.000Z",
                "2026-12-19T00:00:00Z",
            ],
            "evaluator": [None, "P21", "E2", "E0", "E021", "E21\n", "lead", ledger.P5["evaluator"]],
        }.items():
            for value in bad:
                with self.subTest(key=key, value=value):
                    self.rows["rail_logistics"] = {**NEW, key: value}
                    self.assertRaises(ValueError, self.validate)
        self.rows["rail_logistics"] = NEW.copy()
        self.rows["better_ai"] = NEW.copy()
        self.assertRaises(ValueError, self.validate)
        self.rows["better_ai"] = BLANK.copy()
        for body in ["", "## Visit\n## Next\nE21 2026-12-17T01:02:03Z", self.note.read_text() * 2]:
            self.note.write_text(body)
            self.assertRaises(ValueError, self.validate)
        other = self.note.rename(self.root / "actual.md")
        self.note.symlink_to(other)
        self.assertRaises(ValueError, self.validate)

    def test_exact_historical_exception_not_a_role(self):
        ledger.check_changes(None, self.data, "w/W44")
        self.rows["supply_order_size"]["utc"] = "2026-12-16T12:46:49Z"
        self.assertRaises(ValueError, self.validate)
        self.assertRaises(ValueError, ledger.check_changes, None, self.data, "w/W44")
        self.rows["supply_order_size"] = BLANK.copy()
        self.rows["better_ai"] = ledger.P5.copy()
        self.assertRaises(ValueError, self.validate)
        self.assertRaises(ValueError, ledger.check_changes, self.base, self.data, "w/E1")

    def test_evaluator_gate_and_no_clock_reset(self):
        ledger.check_changes(self.base, self.data, "untrusted")
        self.rows["better_ai"] = NEW.copy()
        self.assertRaises(ValueError, ledger.check_changes, None, self.data, "w/E21")
        for branch in [
            "lead/E21",
            "w/W21",
            "w/P21",
            "w/E2",
            "w/E021",
            "w/E21/x",
            "w/E21\n",
            "fork:w/E21",
            "untrusted",
            "",
        ]:
            self.assertRaises(ValueError, ledger.check_changes, self.base, self.data, branch)
        ledger.check_changes(self.base, self.data, "w/E21")
        before = deepcopy(self.data)
        self.rows["better_ai"]["utc"] = AT
        for branch in ["w/W44", "w/E21"]:
            self.assertRaises(ValueError, ledger.check_changes, before, self.data, branch)
        self.rows["better_ai"] = BLANK.copy()
        self.assertRaises(ValueError, ledger.check_changes, before, self.data, "w/W44")
        self.data["pending_tests"]["deep_front"] = AT
        self.assertRaises(ValueError, ledger.check_changes, self.base, self.data, "w/E21")
        for key in ["supply_order_size", "unknown"]:
            self.data["pending_tests"] = {key: AT}
            self.assertRaises(ValueError, self.validate)

    def test_latest_evidence_not_order_or_test_start(self):
        self.rows["battle_variety"] = NEW.copy()
        self.source.write_text(json.dumps(self.data, sort_keys=True))
        result = self.cli()
        self.assertIn("verified in-game: 2**", result)
        self.assertIn("48 h after that result: **2026-12-19T01:02:03Z**", result)
        self.assertNotIn("flags stalls", result)
        self.assertNotIn("Growth", result)
        self.assertIn("Deep Front test: OVERDUE", result)

    def test_retraction_and_zero_count(self):
        self.rows["supply_order_size"] = BLANK.copy()
        ledger.check_changes(self.base, self.data, "w/E1")
        line, status = ledger.report(self.validate(), {}, ledger.utc(AT))
        self.assertIn("verified in-game: 0**", line)
        self.assertIn("No verified evidence.", line)
        self.assertNotIn("48 h", line)
        self.assertEqual(status, "")
        del self.rows["supply_order_size"]
        self.assertRaises(ValueError, ledger.check_changes, self.base, self.data, "w/E1")

    def test_cli_drift_and_utc_boundaries(self):
        self.assertRaises(SystemExit, self.cli, "--check")
        before = self.progress.read_bytes()
        result = self.cli("--write")
        self.assertIn("48 h after that result: **2026-12-18T12:46:48Z**", result)
        self.assertIn("Deep Front test due **2026-12-18T08:12:00Z**", result)
        self.assertNotIn("Growth", result)
        self.assertIn("Deep Front test: OVERDUE", result)
        self.assertEqual(
            self.progress.read_bytes(),
            before.replace(b"**Mechanics verified in-game: 9**", result.splitlines()[0].encode()),
        )
        for stamp, status in [
            ("08:11:59", "open"),
            ("08:12:00", "DUE"),
            ("12:46:47", "OVERDUE"),
            ("12:46:49", "OVERDUE"),
        ]:
            report = self.cli("--check", at=f"2026-12-18T{stamp}Z")
            self.assertEqual(report.splitlines(), [result.splitlines()[0], "Deep Front test: " + status])
        for arg in ["--branch=w/E21", "--base=HEAD"]:
            self.assertRaises(SystemExit, self.cli, arg)
        for raw in [before * 2, b"no marker", b"\n" * 11 + before]:
            self.progress.write_bytes(raw)
            self.assertRaises(SystemExit, self.cli, "--write")
            self.assertEqual(self.progress.read_bytes(), raw)
