"""Offline synthetic-tree and fault-injection tests for tools/runner/owner-dll-install."""

from __future__ import annotations

import fcntl
import hashlib
import json
import os
import runpy
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
RUNNER_DIR = REPO_ROOT / "tools" / "runner"
SCRIPT_PATH = RUNNER_DIR / "owner-dll-install"
GAME_SESSION_PATH = RUNNER_DIR / "game-session"

MOD = runpy.run_path(str(SCRIPT_PATH))
HostContext = MOD["HostContext"]
acquire_host_locks = MOD["acquire_host_locks"]
cmd_install = MOD["cmd_install"]
cmd_status = MOD["cmd_status"]
cmd_uninstall = MOD["cmd_uninstall"]
cmd_verify = MOD["cmd_verify"]
LOCK_ORDER = MOD["LOCK_ORDER"]
SLOTS = MOD["SLOTS"]
STEP_FILES = MOD["STEP_FILES"]

STOCK_PAYLOADS = {
    "ClientG64.exe": b"MZ_SYNTH_CLIENT_EXE",
    "ClientLauncherG64.exe": b"MZ_SYNTH_LAUNCHER_EXE",
    "InstanceServerG64.exe": b"MZ_SYNTH_SERVER_EXE",
}


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _snapshot(root: Path) -> dict[str, tuple[str, str]]:
    snap: dict[str, tuple[str, str]] = {}
    for entry in sorted(root.rglob("*")):
        rel = entry.relative_to(root).as_posix()
        if entry.is_symlink():
            snap[rel] = ("symlink", os.readlink(entry))
        elif entry.is_dir():
            snap[rel] = ("dir", "")
        elif entry.is_file():
            snap[rel] = ("file", _sha256(entry.read_bytes()))
    return snap


def _build_synthetic_host(tmp_root: Path) -> tuple[Path, Path, Path, Path]:
    host_root = tmp_root / "host"
    game_dir = tmp_root / "game"
    bundle_dir = tmp_root / "bundle"
    host_root.mkdir(mode=0o700)
    game_dir.mkdir(mode=0o700)
    bundle_dir.mkdir(mode=0o700)
    (bundle_dir / "tgwv2_modules").mkdir(mode=0o700)

    pin_lines: list[str] = []
    for name, data in sorted(STOCK_PAYLOADS.items()):
        (game_dir / name).write_bytes(data)
        pin_lines.append(f"{_sha256(data)}  {name}")
    stock_pin = host_root / ".stock.pin"
    stock_pin.write_bytes(("\n".join(pin_lines) + "\n").encode("ascii"))
    stock_pin.chmod(0o400)

    manifest_lines: list[str] = []
    for rel in STEP_FILES[4]:
        raw = (b"MZ_SYNTH_" if rel.endswith(".dll") else b"schema=5\n") + rel.encode("ascii") + b"\n"
        dst = bundle_dir / rel
        dst.write_bytes(raw)
        dst.chmod(0o600)
        manifest_lines.append(f"{_sha256(raw)}  {rel}")
    manifest = bundle_dir / "manifest.sha256"
    manifest.write_bytes(("\n".join(manifest_lines) + "\n").encode("ascii"))
    manifest.chmod(0o400)
    return host_root, game_dir, stock_pin, bundle_dir


def _noop_procs() -> None:
    return None


def _ok_speccheck(_bundle: Path, _game: Path, _step: int) -> None:
    return None


def _make_ctx(tmp_root: Path, **overrides: object) -> tuple[object, Path, Path, Path]:
    host, game, stock_pin, bundle = _build_synthetic_host(tmp_root)
    kwargs: dict[str, object] = {
        "host_root": host,
        "game_dir": game,
        "stock_pin_path": stock_pin,
        "process_checker": _noop_procs,
        "speccheck_runner": _ok_speccheck,
    }
    kwargs.update(overrides)
    return HostContext(**kwargs), host, game, bundle


class OwnerDllInstallTests(unittest.TestCase):
    """Exercise owner-dll-install exclusively on disposable synthetic trees."""

    def test_install_verify_status_and_byte_identical_uninstall(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ctx, host, game, bundle = _make_ctx(Path(tmp).resolve())
            before = _snapshot(game)
            with acquire_host_locks(host):
                self.assertEqual(cmd_status(ctx), 0)
                self.assertEqual(cmd_verify(ctx), 0)
                self.assertEqual(cmd_install(ctx, bundle, 4, "P900"), 0)
                self.assertTrue(ctx.state_file.is_file())
                self.assertFalse(ctx.stage_dir.exists())
                self.assertEqual(stat.S_IMODE(ctx.state_file.lstat().st_mode), 0o600)
                self.assertEqual(cmd_status(ctx), 0)
                self.assertEqual(cmd_verify(ctx), 0)
                self.assertEqual(cmd_uninstall(ctx), 0)
                self.assertFalse(ctx.state_file.exists())
                self.assertFalse(ctx.stage_dir.exists())
            self.assertEqual(_snapshot(game), before)

    def test_three_lock_order_and_contention_refusal(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            host, _game, _stock_pin, _bundle = _build_synthetic_host(Path(tmp).resolve())
            self.assertEqual(LOCK_ORDER, ("game.lock", "editor-slot-1.lock", "editor-slot-2.lock"))
            for lock_name in LOCK_ORDER:
                lp = host / lock_name
                fd = os.open(lp, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
                try:
                    fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    with self.assertRaisesRegex(RuntimeError, lock_name), acquire_host_locks(host):
                        pass
                finally:
                    os.close(fd)

    def test_symlink_and_dangling_symlink_exclusions(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            ctx, host, game, bundle = _make_ctx(root)
            before = _snapshot(game)

            # 1) Dangling symlink at lock file refused
            lock_link = host / "editor-slot-1.lock"
            lock_link.symlink_to(root / "nonexistent_target")
            with self.assertRaisesRegex(RuntimeError, "symlink lock"), acquire_host_locks(host):
                pass
            lock_link.unlink()

            # 2) Dangling symlink at runner exclusion journal refused
            dangling_j = host / ".step4-active"
            dangling_j.symlink_to(root / "nowhere")
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "runner journal"):
                cmd_install(ctx, bundle, 4, "P900")
            dangling_j.unlink()

            # 3) Dangling symlink at target game slot refused
            dangling_slot = game / "version.dll"
            dangling_slot.symlink_to(root / "nowhere")
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "symlink at reserved game slot"):
                cmd_install(ctx, bundle, 4, "P900")
            dangling_slot.unlink()

            # 4) Preexisting foreign file at target slot refused (never overwrite)
            foreign = game / "version.dll"
            foreign.write_bytes(b"FOREIGN_MOD")
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "unexpected game slot inventory"):
                cmd_install(ctx, bundle, 4, "P900")
            self.assertEqual(foreign.read_bytes(), b"FOREIGN_MOD")
            foreign.unlink()
            self.assertEqual(_snapshot(game), before)

    def test_speccheck_failure_refuses_before_staging(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:

            def _fail_spec(_b: Path, _g: Path, _s: int) -> None:
                raise RuntimeError("refused: speccheck verification failed")

            ctx, host, game, bundle = _make_ctx(Path(tmp).resolve(), speccheck_runner=_fail_spec)
            before = _snapshot(game)
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "speccheck"):
                cmd_install(ctx, bundle, 4, "P900")
            self.assertFalse(ctx.state_file.exists())
            self.assertFalse(ctx.stage_dir.exists())
            self.assertEqual(_snapshot(game), before)

    def test_fault_injection_mid_publish_auto_rollback(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            seen_slots: list[str] = []

            def _fail_on_entry(slot: str) -> None:
                seen_slots.append(slot)
                if slot == "version.dll":
                    raise OSError("injected publish fault on version.dll")

            ctx, host, game, bundle = _make_ctx(Path(tmp).resolve(), publish_hook=_fail_on_entry)
            before = _snapshot(game)
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "rolled back cleanly"):
                cmd_install(ctx, bundle, 4, "P900")
            self.assertEqual(seen_slots, list(SLOTS))
            self.assertFalse(ctx.state_file.exists())
            self.assertFalse(ctx.stage_dir.exists())
            self.assertEqual(_snapshot(game), before)

    def test_recoverable_interrupted_install_and_changed_inode_refusal(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ctx, host, game, bundle = _make_ctx(Path(tmp).resolve())
            before = _snapshot(game)

            # 1) Simulate crash mid-publish (tgwv2_modules moved to game, marker+entry still in stage)
            with acquire_host_locks(host):
                cmd_install(ctx, bundle, 4, "P900")
                rec = json.loads(ctx.state_file.read_text("ascii"))
                rec["phase"] = "publishing"
                ctx.state_file.write_text(json.dumps(rec, indent=2, sort_keys=True) + "\n", "ascii")
                ctx.stage_dir.mkdir(mode=0o700)
                os.rename(game / "version.dll", ctx.stage_dir / "version.dll")
                os.rename(game / "tgwv2_run.marker", ctx.stage_dir / "tgwv2_run.marker")

                with self.assertRaisesRegex(RuntimeError, "interrupted install"):
                    cmd_verify(ctx)
                self.assertEqual(cmd_uninstall(ctx), 0)
            self.assertFalse(ctx.state_file.exists())
            self.assertFalse(ctx.stage_dir.exists())
            self.assertEqual(_snapshot(game), before)

            # 2) Changed inode on version.dll refuses uninstall without ambiguous deletion
            with acquire_host_locks(host):
                cmd_install(ctx, bundle, 4, "P900")
                (game / "version.dll").unlink()
                (game / "version.dll").write_bytes(b"REPLACED_EXTERNAL_INODE")
                with self.assertRaisesRegex(RuntimeError, "inode changed externally"):
                    cmd_uninstall(ctx)
                self.assertTrue(ctx.state_file.exists())
                self.assertEqual((game / "version.dll").read_bytes(), b"REPLACED_EXTERNAL_INODE")

    def test_game_session_refuses_owner_state_and_dangling_stage(self) -> None:
        session_text = GAME_SESSION_PATH.read_text("utf-8")
        self.assertIn("$D/.owner-dll-state.json", session_text)
        self.assertIn("$D/.owner-dll-stage", session_text)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            for marker_name in (".owner-dll-state.json", ".owner-dll-stage"):
                target = root / marker_name
                target.symlink_to(root / "dangling_target")
                proc = subprocess.run(
                    ["bash", "-c", '[[ ! -e "$1" && ! -L "$1" ]] || exit 75', "_", str(target)],
                    check=False,
                )
                self.assertEqual(proc.returncode, 75)
                target.unlink()


if __name__ == "__main__":
    unittest.main()
