"""Offline checks; no game, service, X or Wine calls."""

import ast
import io
import unittest
from collections import Counter
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

import numpy as np
from PIL import Image

from tools.maps import isolate
from tools.maps.studio import verify
from tools.maps.studio.verify import field
from tools.twwf.tests import registered

WET_THRESHOLD = 131


class Checks(unittest.TestCase):
    def setUp(self):
        self.quiet = redirect_stdout(io.StringIO())
        self.quiet.__enter__()
        self.addCleanup(self.quiet.__exit__, None, None, None)

    def test_round_trip(self):
        source = field.encode(field.relief())
        reference = (255 * np.interp(source, [source.min(), source.max()], [0, 1])).astype("uint8")
        verify.compare(source, reference)
        for bad in (reference[:-1], np.zeros_like(source), reference[::-1], reference[:, ::-1]):
            with self.assertRaises(ValueError):
                verify.compare(source, bad)

    def test_overview_needs_both_cut_segments(self):
        source = field.encode(field.relief())
        wet = np.asarray(Image.fromarray(source).resize((312, 385))) < WET_THRESHOLD
        baseline = np.ones_like(wet, dtype="int8")
        result = baseline.copy()
        result[wet] = -1
        verify.movement(baseline, result, source)
        result[298:] = 1
        with self.assertRaisesRegex(ValueError, "movement feature"):
            verify.movement(baseline, result, source)

    def test_edges(self):
        raster = field.encode(field.relief())
        graph = field.graph(raster)
        verify.routes(graph, raster)
        # A wet patch near (but not on) a route must invalidate the corridor.
        c, r = field.pixel(300, -9220)
        blocked = raster.copy()
        blocked[r, c] = 55
        with self.assertRaisesRegex(ValueError, "corridor"):
            verify.routes(graph, blocked)
        # Only one remaining connection to Bridge: reachable but fragile.
        graph["edges"] = [e for e in graph["edges"] if e["b"] != "Bridge" or e["a"] == "W_Bridge_N_lip"]
        with self.assertRaisesRegex(ValueError, "depends"):
            verify.routes(graph, raster)

    def test_service(self):
        active = "LoadState=loaded\nActiveState=active\n"
        stopped = active.replace("=active", "=inactive")
        with patch("tools.maps.isolate.sp.run") as run, patch("tools.maps.isolate.sp.check_output") as output:
            output.side_effect = [active, stopped]
            isolate.inkling()
            run.assert_called_once_with(
                ["systemctl", "--no-ask-password", "stop", "llama.service"], check=True, timeout=30
            )
            output.side_effect = [active, active]
            with self.assertRaises(SystemExit):
                isolate.inkling()
            output.side_effect = ["LoadState=not-found\nActiveState=inactive\n"]
            with self.assertRaises(SystemExit):
                isolate.inkling()

    def test_idle(self):
        with patch("tools.maps.isolate.sp.check_output") as output:
            for line in (
                "wine64-preloader game",
                "foo SteamLaunch AppId=123",
                "steam /x/TheGreatWar/game",
                "game.exe",
                "proton run",
            ):
                output.return_value = line
                with self.assertRaises(SystemExit):
                    isolate.idle()
            output.return_value = "python3 tools/maps/studio/isolate.py"
            isolate.idle()

    def test_other_editor(self):
        peer = f"8 1 editor-lock /bin/bash {isolate.LOCK} python3 -I isolate.py\n"
        procs = peer + "9 8 bwrap bwrap\n10 9 wine64 wine64 Public_PGTerrainEditor64.exe"
        with patch("tools.maps.isolate.sp.check_output") as ps, patch("tools.maps.isolate.held") as slot:
            ps.return_value = procs
            slot.return_value = 22
            isolate.idle(11)
            for fd in (11, None):
                slot.return_value = fd
                with self.assertRaises(SystemExit):
                    isolate.idle(11)
            slot.return_value = 22
            for data in (
                procs.replace("10 9", "10 1"),
                procs.replace("python3", "--game"),
                procs.replace("Public_PGTerrainEditor64", "ClientG64"),
                procs + "\n11 1 wine64 wine64 other",
                procs.replace("8 1", "8 9").replace("bash ", "sh "),
            ):
                ps.return_value = data
                with self.assertRaises(SystemExit):
                    isolate.idle(11)

    def test_own_slot(self):
        with patch("tools.maps.isolate.held") as slot:
            slot.side_effect = [11, 11, 11, 22]
            self.assertEqual(isolate.locked(), 11)
            with self.assertRaises(SystemExit):
                isolate.locked()

    def test_no_lock(self):
        with patch("tools.maps.isolate.Path.read_text", return_value=""), patch("tools.maps.isolate.Path.stat") as stat:
            stat.return_value.st_dev = 1
            with self.assertRaises(SystemExit):
                isolate.locked()


class DisplayLifetime(unittest.TestCase):
    def test_process_handles_not_overwritten_by_recipe_arguments(self):
        code = ast.parse(Path(isolate.__file__).with_name("drive.py").read_text())
        stores = Counter(n.id for n in ast.walk(code) if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Store))
        handles = {
            n.targets[0].id
            for n in ast.walk(code)
            if isinstance(n, ast.Assign) and isinstance(n.value, ast.Call) and ast.unparse(n.value.func) == "sp.Popen"
        }
        self.assertEqual(len(handles), 2)
        for variable in handles:
            self.assertEqual(stores[variable], 1, variable)


load_tests = registered(Checks, DisplayLifetime)


if __name__ == "__main__":
    unittest.main()
