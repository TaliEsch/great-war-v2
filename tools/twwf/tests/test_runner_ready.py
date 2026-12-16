"""Synthetic session status only. Never access an actual Steam client or its files."""

import runpy
import tempfile
import time
import unittest
from pathlib import Path

from tools.twwf import thermal
from tools.twwf.tests import registered

GUARD = runpy.run_path(str(Path(__file__).resolve().parents[2] / "runner/game-ready"))
OFFLINE = GUARD["offline"]
STAMP = "2026-12-16 06:32:33"
HEADER = f"[{STAMP}] Client version: 1234\n"
LOGGED_OFF = "[Logged Off, 0, 0] LogOff()"
REPORT = "[AppID 2109370] Failed sync [login=false][offlineMode=true]"


class ReadyTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.start = time.mktime(time.strptime(STAMP, "%Y-%m-%d %H:%M:%S"))

    def check(self, report=REPORT, event=LOGGED_OFF, offset=0):
        for name, line in [("cloud", report), ("connection", event)]:
            (self.root / f"{name}_log.txt").write_text(HEADER + f"[{STAMP}] {line}\n")
        OFFLINE(self.root, self.start + offset, self.start + 100)

    def test_cutoff_and_pause(self):
        pause = self.root / "pause"
        pause.write_text("0")
        sensor = self.root / "Tctl"
        api = {"read": thermal.read, "sensor": lambda: sensor}
        for value in ["0", "92000", "unknown"]:
            sensor.write_text(value)
            with self.assertRaises(RuntimeError):
                GUARD["permit"](pause, api)
        sensor.write_text("91999")
        GUARD["permit"](pause, api)
        pause.write_text(str(int(time.time()) + 3600))
        with self.assertRaises(ValueError):
            GUARD["permit"](pause, api)

    def test_network_is_not_an_account(self):
        self.check(event=LOGGED_OFF + f"\n[{STAMP}] Connectivity test: result=Connected")
        for event in ["[Logged On, 0, 0]", LOGGED_OFF + f"\n[{STAMP}] LogOn()", LOGGED_OFF + "\n" + HEADER]:
            with self.assertRaises(ValueError):
                self.check(event=event)

    def test_no_stale_positive(self):
        for offset in [1, -91]:
            with self.assertRaises(ValueError):
                self.check(offset=offset)
        for report in [
            REPORT.replace("true", "false"),
            REPORT.replace("false", "true"),
            REPORT.replace("2109370", "100"),
            REPORT + f"\n[{STAMP}] [offlineMode=false]",
            REPORT + "\n" + HEADER,
        ]:
            with self.assertRaises(ValueError):
                self.check(report)


load_tests = registered(ReadyTest)
