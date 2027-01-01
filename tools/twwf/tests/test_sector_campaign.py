"""Exercise the rendered inventory, observation order and save receipt on inert bytes."""

import ast
import re
import runpy
import subprocess
import tempfile
import unittest
from contextlib import ExitStack
from pathlib import Path
from unittest.mock import patch

from tools.runner import named_slot
from tools.runner import sector_campaign as guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered, test_named_slot

SESSION = (
    rb"[[ $result =~ ^host=[01]\ module=[01]\ bridge=[01]\ spec=[01]\ maps=[01]\ "
    rb"bridge_spec=[01]\ carryover_spec=[01]\ entry=[01]\ marker=[01]$ ]]"
)
EXTENSION = rb"""
config = (('server', f"{MODULES}/carryover.spec", ENTRY), ("entry", "marker"))
path = f"{target}\\step{step}-4294967295.log"
"""
FIXTURE = rb"pattern = rb'([0-9a-f]{64}  [\w./-]+\n){8}'"


def render(name, data):
    with patch.object(guard, name.upper(), digest(data)):
        return getattr(guard, name)(data)


class SectorCampaign(unittest.TestCase):
    def test_exact_predecessor_and_one_anchor(self):
        for name, data in (("extension", EXTENSION), ("session", SESSION), ("fixture", FIXTURE)):
            with self.subTest(name=name):
                with self.assertRaises(ValueError):
                    getattr(guard, name)(data)
                for source in (b"", data + b"\n" + data):
                    with self.assertRaises(ValueError):
                        render(name, source)

    def test_all_extension_anchors_are_unique(self):
        for anchor in (rb'f"{MODULES}/carryover.spec", ENTRY)', b'"entry", "marker"', rb"\\step{step}-4294967295.log"):
            self.assertEqual(EXTENSION.count(anchor), 1)
            for replacement in (b"", anchor * 2):
                with self.subTest(anchor=anchor, replacement=replacement), self.assertRaises(ValueError):
                    render("extension", EXTENSION.replace(anchor, replacement))

    def test_named_extension_lifetime(self):
        data = test_named_slot.TEMPLATE + EXTENSION
        with patch.object(named_slot, "EXTENSION", digest(data)):
            code = render("extension", named_slot.extension(data))
        self.assertIn(b"select.select([fd, control], [], [])", code)
        self.assertNotIn(b"deadline", code)
        self.assertIn(b"0|[1-9]", code)

    def test_named_session_receipt(self):
        with patch.object(named_slot, "SESSION", digest(b"inert")):
            code = guard.session(named_slot.session(b"inert"))
        (line,) = (line.strip() for line in code.splitlines() if b"[[ $result =~ ^host=" in line)
        self.assertEqual(line, render("session", SESSION) + b" || return 1")

    def test_named_fixture_engine_identity(self):
        with tempfile.TemporaryDirectory() as temp, ExitStack() as stack:
            root = Path(temp).resolve()
            base = (
                f"U=${{TWWF_GUARD_U:-{root}/sandbox/users/local}}\n"
                f"S=${{TWWF_GUARD_S:-{root}/snapshot}}\n"
                f"ACF=${{TWWF_ACF:-{root}/sandbox/apps/build}}\n"
            ).encode()
            with patch.object(named_slot, "FIXTURE", digest(base)):
                script = named_slot.fixture(base)
            target = root / "game-fixture"
            target.write_bytes(render("fixture", script))
            api = runpy.run_path(str(target))
            pin = root / ".step4" / "pin"
            pin.parent.mkdir(mode=0o700)
            seal = digest(b"zip")
            rows = [f"{digest(name.encode())}  {name}\n".encode() for name in guard.ORDER]
            for sequence in (rows, rows[:8], rows[::-1], rows + rows[-1:]):
                pin.unlink(missing_ok=True)
                body = b"".join(sequence)
                pin.write_bytes(f"P241a {seal}\n".encode() + body)
                pin.chmod(0o400)
                if sequence == rows:
                    self.assertEqual(api["engine_hash"](stack, "P241a", seal), digest(body))
                else:
                    with self.assertRaises(api["RefusalError"]):
                        api["engine_hash"](stack, "P241a", seal)

    def test_watches_match_session(self):
        code = render("extension", EXTENSION)
        self.assertIn(rb"\\client-step{step}-4294967295.log", code)
        payload, observations = ast.parse(code).body[0].value.elts
        self.assertEqual(tuple(ast.literal_eval(node) for node in payload.elts[3:]), guard.CLIENT)
        labels = (
            "host",
            "module",
            "bridge",
            "spec",
            "maps",
            "bridge_spec",
            "carryover_spec",
            *ast.literal_eval(observations),
        )
        self.assertEqual(len(labels), len(guard.ORDER) + 1)
        self.assertEqual(len(set(labels)), len(labels))
        code = render("session", SESSION)
        rows = [f"{key}={i % 2}" for i, key in enumerate(labels)]
        for receipt in (rows, rows[:8] + rows[-1:], rows[:-1], [*rows, "other=1"], rows[::-1]):
            result = subprocess.run(["bash", "-c", b"result=$1; " + code, "guard", " ".join(receipt)], check=False)
            self.assertEqual(result.returncode, int(receipt != rows))

    def test_fixture_is_the_exact_pin_body(self):
        code = render("fixture", FIXTURE)
        pattern = ast.literal_eval(ast.parse(code).body[0].value)
        rows = [digest(name.encode()).encode() + b"  " + name.encode() + b"\n" for name in guard.ORDER]
        body = b"".join(rows)
        self.assertIsNotNone(re.fullmatch(pattern, body))
        for wrong in (
            b"".join(rows[:8]),
            b"".join(rows[::-1]),
            body[:-1],
            body + rows[-1],
            body.replace(b"client_bridge.spec", b"client_bridgeXspec"),
            body.replace(b"client_host.spec", b"workshop.spec"),
            body.replace(rows[-1], rows[-2]),
        ):
            self.assertIsNone(re.fullmatch(pattern, wrong))


load_tests = registered(SectorCampaign)
