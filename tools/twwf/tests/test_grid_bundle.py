"""Bellicourt admission and Mod Manager recovery. Inert data under disposable roots only."""

import io
import tempfile
import unittest
import zipfile
from pathlib import Path

from tools.runner import grid_bundle as grid
from tools.runner import grid_guard, grid_selection
from tools.runner.guard_files import digest, regular
from tools.twwf.tests import registered
from tools.twwf.tests.test_bridge_baseline import MODS, RUN, SERVER

HEADER = grid_selection.GRID_SECTION + b" 1850000000\n#time=deadbeef\n"
OFF = HEADER + b'"EnabledModCount"=dword:00000000\n'
ON = HEADER + (
    b'"EnabledModCount"=dword:00000001\n"EnabledMods"=hex:01,02,03,04\n'
    b'"ModLoadOrderCount"=dword:00000002\n"ModLoadOrder"=hex:01,02,03,04,\\\n  05,06,07,08\n'
)
FRONT = b"[a] 23\nfoo\n\n"
BACK = b"\n[b] 24\nbar\xff\n"


def synthetic_zip(files, mode=0o100600):
    records = {**files, "REVISION.txt": b"9" * 40 + b"\n", "INSTALL.md": b"test"}
    manifest = "".join(f"{digest(data)}  {name}\n" for name, data in sorted(records.items()))
    records["SHA256SUMS"] = manifest.encode()
    raw = io.BytesIO()
    with zipfile.ZipFile(raw, "w") as archive:
        for name, body in sorted(records.items()):
            item = zipfile.ZipInfo(name)
            item.external_attr = mode << 16
            archive.writestr(item, body)
    return raw.getvalue()


class GridAdmission(unittest.TestCase):
    def setUp(self):
        room = tempfile.TemporaryDirectory()
        self.addCleanup(room.cleanup)
        self.root = Path(room.name).resolve()
        self.files = dict.fromkeys(grid.GRID_FILES, b"V2_TEST inert")
        self.archive = self.root / "fixture.zip"
        self.raw = synthetic_zip(self.files)
        self.archive.write_bytes(self.raw)
        self.pin = digest(self.raw)

    def test_one_closed_tree(self):
        self.assertEqual(grid.grid_archive(self.archive, self.pin), self.files)
        with self.assertRaises(ValueError):
            grid.grid_archive(self.archive, "1" * 64)
        for extra in ("V2_TEST/Data/XML/Campaign.xml", "V2/test", "V2_TEST/Data/../x", "version.dll"):
            with self.assertRaises(ValueError):
                grid.grid_unpack(synthetic_zip({**self.files, extra: b"x"}))
        with self.assertRaises(ValueError):
            grid.grid_unpack(synthetic_zip(self.files, 0o120600))
        with self.assertRaises(ValueError):
            grid_guard.render(b"old or altered host")

    def test_disk_tree(self):
        hashes = {}
        for name, data in self.files.items():
            path = self.root / name
            for parent in reversed(path.relative_to(self.root).parents):
                (self.root / parent).mkdir(mode=0o700, exist_ok=True)
            path.write_bytes(data)
            hashes[name] = digest(data)
        tree = self.root / grid.GRID_MOD
        grid.grid_mod_tree(tree, hashes)
        path.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            grid.grid_mod_tree(tree, hashes)
        path.write_bytes(data)
        (tree / "Data" / "extra").mkdir()
        with self.assertRaises(ValueError):
            grid.grid_mod_tree(tree, hashes)

    def admit(self, **changes):
        folder = self.root / "payload"
        (folder / MODS).mkdir(mode=0o700, parents=True, exist_ok=True)
        folder.chmod(0o700)
        blobs = {}
        for name in grid.grid_order(SERVER):
            path = folder / name
            raw = b"MZ-inert"
            if name.endswith(".maps"):
                raw = Path("engine/specs/step2.maps").read_bytes()
            if name.endswith(".spec"):
                fields = {"build": "17044257", **grid.grid_fields()[path.name], **changes.get(path.name, {})}
                raw = "".join(f"{k}={v}\n" for k, v in fields.items()).encode()
            blobs[name] = raw
            path.write_bytes(raw)
            path.chmod(0o600)
        data = grid.grid_pin(RUN, self.pin, {k: digest(v) for k, v in blobs.items()})
        pin = folder / "pin"
        pin.unlink(missing_ok=True)
        pin.write_bytes(data)
        pin.chmod(0o400)
        self.assertEqual(grid.grid_loader(folder, SERVER, RUN, self.pin, digest(data)), blobs)
        return folder, digest(data)

    def test_run_archive_and_loader_are_bound(self):
        folder, seal = self.admit()
        for args in (("P44", self.pin, seal), (RUN, digest(b"other"), seal), (RUN, self.pin, digest(b"changed"))):
            with self.assertRaises(ValueError):
                grid.grid_loader(folder, SERVER, *args)
        (folder / MODS / "workshop.spec").touch()
        with self.assertRaises(ValueError):
            grid.grid_loader(folder, SERVER, RUN, self.pin, seal)

    def test_live_modes_even_when_repinned(self):
        for name, fields in grid.grid_fields().items():
            if "log_only" in fields:
                with self.subTest(name=name), self.assertRaises(ValueError):
                    self.admit(**{name: {"log_only": "1"}})
        for key, value in (("enable_scars", "1"), ("enable_held_ground", "0"), ("enable_future", "0")):
            with self.assertRaises(ValueError):
                self.admit(**{"client_host.spec": {key: value}})

    def test_registry_limit_precedes_parsing(self):
        path = self.root / "inert.reg"
        path.write_bytes(FRONT + OFF + BACK)
        self.assertEqual(grid_selection.grid_disabled(regular(path, grid_selection.GRID_REG_LIMIT)), OFF)
        with path.open("ab") as out:
            out.truncate(grid_selection.GRID_REG_LIMIT + 1)
        with self.assertRaises(ValueError):
            regular(path, grid_selection.GRID_REG_LIMIT)

    def test_only_this_section(self):
        snap = grid_selection.grid_disabled(FRONT + OFF + BACK)
        self.assertEqual(snap, OFF)
        repaired = grid_selection.grid_repaired(FRONT + ON + BACK, snap)
        self.assertEqual(repaired, FRONT + OFF + BACK)
        with self.assertRaises(ValueError):
            grid_selection.grid_repaired(FRONT + ON + BACK, ON)
        for body in (ON, b"", HEADER, OFF + OFF, OFF + OFF.lower(), OFF[:-2], OFF + b"unknown\n", OFF + ON):
            with self.assertRaises(ValueError):
                grid_selection.grid_disabled(FRONT + body + BACK)


load_tests = registered(GridAdmission)
