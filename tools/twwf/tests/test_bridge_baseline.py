"""Neutral bridge admission, using inert regular files in a temporary tree only."""

import tempfile
import unittest
from pathlib import Path

from tools.runner import bridge_baseline as gate
from tools.runner import bridge_guard
from tools.runner.guard_files import digest
from tools.twwf.tests import registered

RUN = "P42a"
MODS = gate.BRIDGE_MODULES
SERVER = (
    *(
        f"{MODS}/{name}"
        for name in ("a.dll", "b.dll", "c.dll", "step2.spec", "step2.maps", "bridge.spec", "carryover.spec")
    ),
    gate.BRIDGE_ENTRY,
)


class BridgeBaseline(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name).resolve()
        self.folder = self.root / MODS
        self.folder.mkdir(mode=0o700)
        self.order = gate.bridge_order(SERVER)
        for name in self.order:
            path = self.root / name
            if name.endswith(".dll"):
                data = b"MZ-inert-" + name.encode()
            elif name.endswith(".maps"):
                data = Path("engine/specs/step2.maps").read_bytes()
            else:
                lines = {"build": "17044257", **gate.BRIDGE_FIELDS[path.name]}
                data = "".join(f"{key}={value}\n" for key, value in lines.items()).encode()
            path.write_bytes(data)
            path.chmod(0o600)
        self.pin = self.root / "pin"
        self.seal()

    def seal(self, lines=None):
        raw = (
            lines
            or (
                f"{RUN} {'0' * 64}\n"
                + "".join(f"{digest((self.root / key).read_bytes())}  {key}\n" for key in self.order)
            ).encode()
        )
        self.pin.unlink(missing_ok=True)
        self.pin.write_bytes(raw)
        self.pin.chmod(0o400)
        self.approval = digest(raw)

    def check(self):
        return gate.bridge_bundle(self.root, SERVER, RUN, self.approval)

    def test_no_fallback_to_server_only_or_noncanonical_header(self):
        self.assertEqual(tuple(self.check()), self.order)
        self.assertRaises(ValueError, gate.bridge_bundle, self.root, SERVER, "P42b", self.approval)
        self.assertRaises(ValueError, gate.bridge_bundle, self.root, SERVER, RUN, "0" * 64)
        lines = self.pin.read_bytes().splitlines(keepends=True)
        for variant in (lines[:-2], [*lines, lines[-1]], [*lines[:-2], lines[-1], lines[-2]]):
            self.seal(b"".join(variant))
            self.assertRaises(ValueError, self.check)
        for variant in (b"\r\n", b" ", b""):
            self.seal(b"".join(lines).rstrip(b"\n") + variant)
            self.assertRaises(ValueError, self.check)

    def test_resealed_disallowed_modes(self):
        for name, before, after in (
            ("client_host.spec", b"build=17044257\n", b""),
            ("client_host.spec", b"held_ground=0", b"held_ground=1"),
            ("client_host.spec", b"scars=0", b"scars=1"),
            ("client_host.spec", b"bridge=1", b"bridge=0"),
            ("client_bridge.spec", b"log_only=1", b"log_only=0"),
            ("carryover.spec", b"schema=7", b"schema=6"),
            ("bridge.spec", b"log_only=1", b"log_only=1\nlog_only=1"),
            ("step2.maps", b"32,2", b"32,1"),
        ):
            path = self.folder / name
            original = path.read_bytes()
            path.write_bytes(original.replace(before, after))
            self.seal()
            self.assertRaises(ValueError, self.check)
            path.write_bytes(original)

    def test_dirty_tree_and_links(self):
        for path in (self.root / "manifest.sha256", self.folder / "workshop.spec", self.folder / "BRIDGE.spec "):
            path.touch()
            self.assertRaises(ValueError, self.check)
            path.unlink()
        self.pin.chmod(0o600)
        self.assertRaises(ValueError, self.check)
        self.pin.chmod(0o400)
        other = self.root.parent / (self.root.name + "-twin")
        other.hardlink_to(self.pin)
        self.addCleanup(other.unlink)
        self.assertRaises(ValueError, self.check)
        self.pin.unlink()
        self.pin.symlink_to(other)
        self.assertRaises(ValueError, self.check)

    def test_refuse_unknown_predecessor_and_incomplete_journal(self):
        self.assertRaises(ValueError, bridge_guard.render, b"different host guard")
        record = {"files": dict.fromkeys((*SERVER, gate.BRIDGE_MARKER))}
        self.assertIsNone(gate.bridge_record(record, SERVER))
        record["bridge_pin"] = self.approval
        self.assertRaises(ValueError, gate.bridge_record, record, SERVER)
        record["bridge_log_id"] = [1, 2]
        self.assertRaises(ValueError, gate.bridge_record, record, SERVER)
        record.update(mod_tops=[], mod_files={}, mod_slot_ids={}, mod_zip=None, mod_sha256=None)
        record["files"] = dict.fromkeys((*self.order, gate.BRIDGE_MARKER))
        self.assertEqual(gate.bridge_record(record, SERVER), self.approval)
        for bad in (None, "12", [1], [1, 2, 3], [True, 1], [1, False], [-1, 1], [1, "2"], [1, 2.0]):
            self.assertRaises(ValueError, gate.bridge_record, dict(record, bridge_log_id=bad), SERVER)
        record["mod_tops"] = ["V2"]
        self.assertRaises(ValueError, gate.bridge_record, record, SERVER)
        del record["bridge_pin"]
        self.assertRaises(ValueError, gate.bridge_record, record, SERVER)

    def staged(self):
        self.pin.unlink()
        marker = self.root / gate.BRIDGE_MARKER
        marker.write_bytes(RUN.encode())
        marker.chmod(0o600)
        files = {}
        for rel in (*self.order, gate.BRIDGE_MARKER):
            path = self.root / rel
            info = path.stat()
            files[rel] = [info.st_dev, info.st_ino, digest(path.read_bytes())]
        return dict(
            run_id=RUN,
            bridge_pin=self.approval,
            bridge_log_id=[1, 2],
            files=files,
            mod_tops=[],
            mod_files={},
            mod_slot_ids={},
            mod_zip=None,
            mod_sha256=None,
        )

    def test_verify_staged_bytes_and_preserve_unapproved_content(self):
        record = self.staged()
        gate.bridge_check(self.root, SERVER, record)
        extra = self.folder / "unknown"
        extra.write_bytes(b"keep")
        self.assertRaises(ValueError, gate.bridge_check, self.root, SERVER, record)
        self.assertEqual(extra.read_bytes(), b"keep")
        extra.unlink()
        entry = self.root / gate.BRIDGE_ENTRY
        original = entry.read_bytes()
        entry.write_bytes(original + b"changed")
        self.assertRaises(ValueError, gate.bridge_check, self.root, SERVER, record)
        entry.write_bytes(original)
        gate.bridge_check(self.root, SERVER, record)

    def test_no_partial_discard_on_late_failure(self):
        files = self.staged()["files"]
        last = self.root / next(reversed(files))
        first = self.root / next(iter(files))
        original = last.read_bytes()
        last.write_bytes(b"keep")
        self.assertRaises(ValueError, gate.bridge_discard, self.root, files)
        self.assertEqual(last.read_bytes(), b"keep")
        self.assertEqual(digest(first.read_bytes()), files[next(iter(files))][2])
        last.write_bytes(original)
        extra = self.folder / "unexpected"
        extra.touch()
        self.assertRaises(ValueError, gate.bridge_discard, self.root, files)
        self.assertTrue(extra.exists())
        extra.unlink()
        for rel, meta in files.items():
            self.assertEqual(digest((self.root / rel).read_bytes()), meta[2])
        gate.bridge_discard(self.root, files)
        self.assertFalse(self.root.exists())

    def test_cleanup_refuses_changed_first_file_or_unknown_sibling(self):
        files = self.staged()["files"]
        sibling = self.root / "keep"
        sibling.touch()
        self.assertRaises(ValueError, gate.bridge_discard, self.root, files)
        sibling.unlink()
        path = self.root / next(iter(files))
        original = path.read_bytes()
        path.write_bytes(b"changed")
        self.assertRaises(ValueError, gate.bridge_discard, self.root, files)
        self.assertEqual(path.read_bytes(), b"changed")
        path.write_bytes(original)
        gate.bridge_discard(self.root, files)
        self.assertFalse(self.root.exists())


load_tests = registered(BridgeBaseline)
