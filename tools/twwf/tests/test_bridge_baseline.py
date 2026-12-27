"""Neutral bridge admission, using inert regular files in a temporary tree only."""

import tempfile
import unittest
from pathlib import Path

from tools.runner import bridge_baseline as gate
from tools.runner import bridge_guard
from tools.runner.guard_files import digest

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
        record["mod_tops"] = ["V2"]
        self.assertRaises(ValueError, gate.bridge_record, record, SERVER)
        del record["bridge_pin"]
        self.assertRaises(ValueError, gate.bridge_record, record, SERVER)
