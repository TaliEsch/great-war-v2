"""Exercise the rendered inventory, observation order and save receipt on inert bytes."""

import ast
import re
import subprocess
import unittest
from unittest.mock import patch

from tools.runner import sector_campaign as guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered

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
