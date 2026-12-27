"""Execute the renderer in a temporary home, with an inert Python-only stand-in for the host."""

import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.runner import bridge_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered
from tools.twwf.tests import test_bridge_baseline as baseline

# Independent anchors from the predecessor, not an echo of the replacement strings.
# No system paths, binaries, platform services, external calls or real settings.
TEMPLATE = rb"""import argparse, json, os, re, stat, shutil
from pathlib import Path
from tools.runner import guard_files
from tools.runner.guard_files import regular, digest, require, move, sync
from tools.twwf.tests.test_bridge_baseline import SERVER as STEP4_LIBS, RUN
FILES = vars(guard_files)
ROOT = Path(__file__).parent
PRIVATE, MAX_PATH, MAX_SETTINGS_BYTES = 0o700, 1024, 4096
MODULES, MARKER, ENTRY = SLOTS = ('tgwv2_modules', 'tgwv2_run.marker', 'version.dll')
STATE_FILE, SETTINGS_BACKUP, STAGE_DIR, COPY2_EVIDENCE, game, mods_dir, settings_path, tmp_dst = (
    ROOT / name for name in ('journal', 'backup', 'stage', 'proof', 'tree', 'mods', 'data', 'restore'))
for directory in (COPY2_EVIDENCE, game, mods_dir): directory.mkdir(mode=PRIVATE)
SHA256_RE = re.compile('[0-9a-f]{64}')
RUN_ID_RE = re.compile('P[0-9]+a')
def identity(p): return [p.stat().st_dev, p.stat().st_ino]
def read_bundle_manifest(bundle): raise AssertionError('unexpected legacy import')
def copy1_idle_status(): return True, ''
def write_exclusive(path, data, mode=0o600):
    with path.open('xb') as f: f.write(data)
    path.chmod(mode)
def backup_settings(): write_exclusive(SETTINGS_BACKUP, settings_path.read_bytes())
def restore():
    orig_mode, backup_bytes = 0o600, SETTINGS_BACKUP.read_bytes()
    if os.path.lexists(tmp_dst):
        tmp_dst.unlink()
    try:
        write_exclusive(tmp_dst, backup_bytes, mode=orig_mode)
        os.replace(tmp_dst, settings_path)
        sync(settings_path.parent)
    finally:
        if os.path.lexists(tmp_dst):
            tmp_dst.unlink()
def cmd_install(bundle, run_id, mod_zip, mod_sha: str | None) -> int:
    payload = read_bundle_manifest(bundle)
    settings_meta = backup_settings()
    log_dir = COPY2_EVIDENCE / run_id / 'loader'
    log_dir.parent.mkdir(mode=PRIVATE, parents=True, exist_ok=True)
    log_dir.mkdir(mode=PRIVATE, exist_ok=True)
    path = 'Z:' + str(log_dir).replace('/', '\\')
    payload[MARKER] = f'enable=1\nstep=4\nrun_id={run_id}\nlog_dir={path}\n'.encode()
    STAGE_DIR.mkdir(mode=PRIVATE)
    mod_files = {}
    try:
        (STAGE_DIR / MODULES).mkdir(mode=PRIVATE)
        for name, data in payload.items(): write_exclusive(STAGE_DIR / name, data)
        staged_loader = {rel:[*identity(STAGE_DIR / rel), digest(payload[rel])] for rel in (*STEP4_LIBS, MARKER)}
        record = dict(files=staged_loader, run_id=run_id, log_dir=str(log_dir), mod_tops=[], mod_files={},
                      mod_slot_ids={}, mod_sha256=None, mod_zip=None, slot_ids={k:identity(STAGE_DIR/k) for k in SLOTS})
        write_exclusive(STATE_FILE, json.dumps(record).encode())
        for slot in SLOTS:
            move(STAGE_DIR / slot, game / slot)
        STAGE_DIR.rmdir()
    except Exception:
        if not os.path.lexists(STATE_FILE): raise AssertionError('legacy cleanup')
        raise
    for rel, want in mod_files.items(): raise AssertionError(rel)
    return 0
def check_stock_inventory(tree, expect_installed): require(not expect_installed and not any(tree.iterdir()))
def status():
    if not STATE_FILE.exists():
        check_stock_inventory(game, expect_installed=False)
def cmd_verify():
    if not STATE_FILE.exists():
        require(not os.path.lexists(SETTINGS_BACKUP))
        check_stock_inventory(game, expect_installed=False)
        return
    record = json.loads(STATE_FILE.read_bytes())
    for rel, meta in record["files"].items():
        require([*identity(game / rel), digest((game / rel).read_bytes())] == meta)
def withdraw():
    if not STATE_FILE.exists():
        require(not os.path.lexists(SETTINGS_BACKUP))
        check_stock_inventory(game, expect_installed=False)
        return
    record = json.loads(STATE_FILE.read_bytes())
    STAGE_DIR.mkdir(mode=PRIVATE, exist_ok=True)
    # Withdraw version.dll FIRST
    for slot in reversed(SLOTS):
        if (game/slot).exists(): move(game/slot, STAGE_DIR/slot)
    if record["mod_tops"]: raise AssertionError('mods')
    c1_idle = True
    if c1_idle: restore()
    shutil.rmtree(STAGE_DIR)
    STATE_FILE.unlink()
    SETTINGS_BACKUP.unlink()
def main(argv):
    parser = argparse.ArgumentParser()
    ins = parser.add_subparsers(dest='cmd').add_parser('install')
    ins.add_argument('--loader-only', action='store_true')
    ins.add_argument('--bundle', type=Path)
    args = parser.parse_args(argv)
    if args.cmd == 'install':
        args.mod_sha256 = None
        if args.loader_only:
            return cmd_install(args.bundle, RUN, None,
            args.mod_sha256,
            )
        raise AssertionError('missing guard')
"""


def render(template):
    with patch.object(bridge_guard, "PREDECESSOR", digest(template)):
        return bridge_guard.render(template)


class Host(unittest.TestCase):
    def setUp(self):
        bundle = baseline.BridgeBaseline()
        bundle.setUp()
        self.addCleanup(bundle.doCleanups)
        self.args = ["install", "--bundle", str(bundle.root), "--bridge-pin-sha256", bundle.approval]
        host = tempfile.TemporaryDirectory()
        self.addCleanup(host.cleanup)
        script = Path(host.name).resolve() / "synthetic.py"
        script.write_bytes(render(TEMPLATE))
        self.api = runpy.run_path(str(script))
        self.api["settings_path"].write_bytes(b"initial")

    def test_one_anchor_required(self):
        anchor = b"    args = parser.parse_args(argv)"
        self.assertRaises(ValueError, render, TEMPLATE + anchor)
        self.assertRaises(ValueError, render, TEMPLATE.replace(anchor, b""))

    def test_cli_and_interrupted_stage(self):
        api = self.api
        run = api["main"]
        self.assertRaises(ValueError, run, self.args)
        self.assertRaises(ValueError, run, [*self.args[:-1], "bad", "--loader-only"])
        api["STAGE_DIR"].mkdir()
        for name in ("status", "cmd_verify", "withdraw"):
            self.assertRaisesRegex(ValueError, "no staging journal", api[name])
        self.assertRaisesRegex(ValueError, "no staging journal", run, [*self.args, "--loader-only"])
        self.assertFalse(api["SETTINGS_BACKUP"].exists())

    def test_interrupted_publish_then_withdraw(self):
        api = self.api
        swap = api["move"]
        seen = []

        def interrupt(src, dst):
            seen.append(dst.name)
            if dst.name == api["ENTRY"]:
                raise OSError("publication interrupted")
            swap(src, dst)

        with patch.dict(api["main"].__globals__, move=interrupt):
            self.assertRaisesRegex(OSError, "publication interrupted", api["main"], [*self.args, "--loader-only"])
        self.assertEqual(seen, list(api["SLOTS"]))
        self.assertTrue(api["STATE_FILE"].exists())
        self.assertFalse((api["game"] / api["ENTRY"]).exists())
        api["withdraw"]()
        api["cmd_verify"]()
        self.assertFalse(api["STATE_FILE"].exists())

    def test_restore_blocker_keeps_journal_backup_and_unknown_bytes(self):
        api = self.api
        self.assertEqual(api["main"]([*self.args, "--loader-only"]), 0)
        api["cmd_verify"]()
        api["tmp_dst"].write_bytes(b"unrelated")
        api["settings_path"].write_bytes(b"changed")
        self.assertRaisesRegex(ValueError, "restore blocked", api["withdraw"])
        self.assertEqual(api["tmp_dst"].read_bytes(), b"unrelated")
        self.assertEqual(api["settings_path"].read_bytes(), b"changed")
        self.assertEqual(api["SETTINGS_BACKUP"].read_bytes(), b"initial")
        self.assertTrue(api["STATE_FILE"].exists())
        self.assertFalse(any(api["game"].iterdir()))
        api["tmp_dst"].unlink()
        api["withdraw"]()
        self.assertEqual(api["settings_path"].read_bytes(), b"initial")
        api["cmd_verify"]()


load_tests = registered(Host)
