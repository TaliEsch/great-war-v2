"""Execute every splice of the live-preview guard under one disposable, inert root."""

import runpy
import stat
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.runner import grid_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered
from tools.twwf.tests import test_grid_bundle as fixture

# Implement just the predecessor contract. No directory creation in write_exclusive,
# no external processes, no game paths. Independent anchors, not renderer output.
HOST = rb"""import argparse, json, os, re, stat, zipfile
from pathlib import Path
from types import SimpleNamespace
from tools.runner.bridge_baseline import (BRIDGE_ENTRY, BRIDGE_FIELDS, BRIDGE_MODULES, NEUTRAL_TABLE,
    bridge_directory, bridge_names, bridge_order, bridge_read, bridge_spec)
from tools.runner.guard_files import digest, regular, move, require, sync
from tools.twwf.tests.test_bridge_baseline import SERVER as STEP4_LIBS
COPY2_ROOT = Path(__file__).parent
PRIVATE, MAX_PATH, MAX_SETTINGS_BYTES = 0o700, 1024, 4096
STOCK = {'base':'inert'}
MODULES, MARKER, ENTRY = SLOTS = ('tgwv2_modules', 'tgwv2_run.marker', 'version.dll')
STATE_FILE, SETTINGS_BACKUP, STAGE_DIR, COPY2_EVIDENCE, game, mods_dir, settings = (
    COPY2_ROOT / name for name in ('journal', 'backup', 'stage', 'proof', 'tree', 'mods', 'settings'))
for d in game, mods_dir: d.mkdir(mode=PRIVATE)
SHA256_RE = re.compile('[0-9a-f]{64}')
RUN_ID_RE = re.compile('P[1-9][0-9]*[a-z]?')
subprocess = SimpleNamespace(run=lambda *a, **kw: SimpleNamespace(returncode=1, stderr=b''))
def ensure_copy2_idle(): pass
def copy1_idle_status(): return True, ''
def verify_copy2_targets(): return game, mods_dir
def verify_settings_path(): return settings
def identity(p): return [p.stat().st_dev, p.stat().st_ino]
def read_bundle_manifest(bundle): raise AssertionError('legacy')
def _check_no_symlinks_under(root,path):
    require(path.parent == root and not path.is_symlink())
    return path
def check_interrupted_stage(): require(not STAGE_DIR.exists())
def check_stock_inventory(tree, expect_installed):
    require(set(p.name for p in tree.iterdir()) == (set(SLOTS) if expect_installed else set()))
    return STOCK
def write_exclusive(path, data, mode=0o600):
    with path.open('xb') as handle: handle.write(data)
    path.chmod(mode)
def backup_settings():
    raw = settings.read_bytes()
    write_exclusive(SETTINGS_BACKUP, raw)
    return dict(path=str(settings), backup=str(SETTINGS_BACKUP), size=len(raw), mode=0o600, sha256=digest(raw))
def cmd_verify():
    record = json.loads(STATE_FILE.read_bytes())
    require(check_stock_inventory(game, expect_installed=True) == record["stock"])
    raise AssertionError('legacy')
def cmd_uninstall() -> int:
    record = json.loads(STATE_FILE.read_bytes())
    STAGE_DIR.mkdir(mode=PRIVATE, exist_ok=True)
    baseline = bridge_record(record, STEP4_LIBS) is not None
    raise AssertionError('legacy')
def main(argv):
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest='cmd')
    sub.add_parser("uninstall")
    ins = sub.add_parser('install')
    ins.add_argument('--loader-only', action='store_true')
    ins.add_argument('--bundle', type=Path)
    ins.add_argument('--mod', type=Path)
    for opt in ('--run-id','--mod-sha256','--bridge-pin-sha256'): ins.add_argument(opt)
    args = parser.parse_args(argv)
    if args.cmd:
        if args.cmd == "uninstall":
            return cmd_uninstall()
    raise AssertionError('legacy')
"""


def render(host):
    with patch.object(grid_guard, "BASELINE", digest(host)):
        return grid_guard.render(host)


class Stager(unittest.TestCase):
    def setUp(self):
        kit = fixture.GridAdmission()
        kit.setUp()
        self.addCleanup(kit.doCleanups)
        bundle, pin = kit.admit()
        self.args = [
            "install",
            "--run-id",
            fixture.RUN,
            "--bundle",
            str(bundle),
            "--mod",
            str(kit.archive),
            "--mod-sha256",
            kit.pin,
            "--grid-pin-sha256",
            pin,
        ]
        home = tempfile.TemporaryDirectory()
        self.addCleanup(home.cleanup)
        self.root = Path(home.name).resolve()
        host = self.root / "synthetic.py"
        host.write_bytes(render(HOST))
        self.api = runpy.run_path(str(host))
        self.main = self.api["main"]
        self.pfx = self.root / "pfx"
        self.pfx.mkdir()
        self.pfx.chmod(0o775)
        self.registry = self.pfx / "user.reg"
        self.off = fixture.FRONT + fixture.OFF + fixture.BACK
        self.registry.write_bytes(self.off)
        self.registry.chmod(0o664)
        self.api["write_exclusive"](self.api["settings"], b"original")

    def stock(self):
        for key in ("STATE_FILE", "SETTINGS_BACKUP", "STAGE_DIR"):
            self.assertFalse(self.api[key].exists())
        for key in ("game", "mods_dir"):
            self.assertEqual(list(self.api[key].iterdir()), [])
        self.assertEqual(self.api["settings"].read_bytes(), b"original")
        self.assertEqual(self.registry.read_bytes(), self.off)
        self.assertEqual(stat.S_IMODE(self.registry.stat().st_mode), 0o664)

    def test_verified_round_trip(self):
        self.assertEqual(self.main(self.args), 0)
        self.assertEqual(self.api["cmd_verify"](), 0)
        for child in self.api["mods_dir"].rglob("*"):
            self.assertEqual(stat.S_IMODE(child.stat().st_mode), 0o700 if child.is_dir() else 0o600)
        self.api["settings"].write_bytes(b"changed")
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stock()

    def test_unexpected_selection(self):
        self.main(self.args)
        on = fixture.FRONT + fixture.ON + fixture.BACK
        self.registry.write_bytes(on)
        with self.assertRaises(ValueError):
            self.main(["uninstall"])
        self.assertFalse((self.api["game"] / self.api["ENTRY"]).exists())
        self.assertEqual(self.registry.read_bytes(), on)
        self.assertEqual(self.main(["uninstall", "--unexpected-grid-exit"]), 0)
        self.stock()
        backup = self.pfx / (".grid-before-" + fixture.RUN)
        self.assertEqual(backup.read_bytes(), on)
        self.assertEqual(stat.S_IMODE(backup.stat().st_mode), 0o600)

    def interrupt(self, name, target=None):
        def move(src, dest):
            self.api["move"](src, dest)
            if dest.name == name and (target is None or dest.parent == target):
                raise OSError("interrupted")

        return patch.dict(self.main.__globals__, move=move)

    def test_publish_rollback(self):
        with self.interrupt(self.api["MARKER"], self.api["game"]), self.assertRaisesRegex(OSError, "interrupted"):
            self.main(self.args)
        self.stock()

    def test_publish_and_withdraw_interrupted(self):
        with self.interrupt(self.api["MARKER"]), self.assertRaisesRegex(OSError, "interrupted"):
            self.main(self.args)
        self.assertTrue(self.api["STATE_FILE"].is_file())
        self.assertFalse((self.api["game"] / self.api["ENTRY"]).exists())
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stock()

    def test_renamed_before_journal_removed(self):
        self.main(self.args)
        with self.interrupt("withdrawn"), self.assertRaisesRegex(OSError, "interrupted"):
            self.main(["uninstall"])
        self.assertTrue(self.api["STATE_FILE"].is_file())
        self.assertEqual(self.main(["uninstall"]), 0)
        self.stock()

    def test_wrong_host_and_conflicting_modes(self):
        anchor = b"    args = parser.parse_args(argv)"
        for wrong in (HOST + anchor, HOST.replace(anchor, b"")):
            self.assertRaises(ValueError, render, wrong)
        for mode in (["--loader-only"], ["--bridge-pin-sha256", "0" * 64]):
            self.assertRaises(ValueError, self.main, [*self.args, *mode])
        self.stock()


load_tests = registered(Stager)
