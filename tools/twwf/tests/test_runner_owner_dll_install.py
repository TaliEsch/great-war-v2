"""Offline synthetic-tree and fault-injection tests for tools/runner/owner-dll-install."""

from __future__ import annotations

import fcntl
import hashlib
import json
import os
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from tools.twwf.tests import registered

REPO_ROOT = Path(__file__).resolve().parents[3]
RUNNER_DIR = REPO_ROOT / "tools" / "runner"
SCRIPT_PATH = RUNNER_DIR / "owner-dll-install"

MOD = runpy.run_path(str(SCRIPT_PATH))
HostContext = MOD["HostContext"]
acquire_host_locks = MOD["acquire_host_locks"]
cmd_install = MOD["cmd_install"]
cmd_status = MOD["cmd_status"]
cmd_uninstall = MOD["cmd_uninstall"]
cmd_verify = MOD["cmd_verify"]
main = MOD["main"]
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


def _write_stub_speccheck(path: Path, *, pass_verdict: bool = True, log_file: Path | None = None) -> Path:
    lines = ["#!/usr/bin/python3", "import sys"]
    if log_file is not None:
        lines.append(f"open({str(log_file)!r}, 'w', encoding='ascii').write('\\n'.join(sys.argv[1:]) + '\\n')")
    if pass_verdict:
        lines.append("print('VERDICT: PASS')")
        lines.append("raise SystemExit(0)")
    else:
        lines.append("print('VERDICT: FAIL')")
        lines.append("raise SystemExit(1)")
    path.write_text("\n".join(lines) + "\n", encoding="ascii")
    path.chmod(0o700)
    return path


def _build_synthetic_host(tmp_root: Path) -> tuple[Path, Path, Path, Path, Path]:
    tmp_root.mkdir(mode=0o700, parents=True, exist_ok=True)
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
        prefix = b"MZ_SYNTH_"
        if not rel.endswith(".dll"):
            spec = REPO_ROOT / "engine" / "specs" / Path(rel).name
            prefix = spec.read_bytes().splitlines(keepends=True)[0]
        raw = prefix + rel.encode("ascii") + b"\n"
        dst = bundle_dir / rel
        dst.write_bytes(raw)
        dst.chmod(0o600)
        manifest_lines.append(f"{_sha256(raw)}  {rel}")
    manifest = bundle_dir / "manifest.sha256"
    manifest.write_bytes(("\n".join(manifest_lines) + "\n").encode("ascii"))
    manifest.chmod(0o400)

    spec_stub = _write_stub_speccheck(host_root / "speccheck.py")
    return host_root, game_dir, stock_pin, bundle_dir, spec_stub


def _noop_procs() -> None:
    return None


def _ok_speccheck(_staged_mods: Path, _game: Path, _step: int) -> None:
    return None


def _make_ctx(tmp_root: Path, **overrides: object) -> tuple[object, Path, Path, Path]:
    host, game, stock_pin, bundle, spec_stub = _build_synthetic_host(tmp_root)
    kwargs: dict[str, object] = {
        "host_root": host,
        "game_dir": game,
        "stock_pin_path": stock_pin,
        "speccheck_script": spec_stub,
        "process_checker": _noop_procs,
        "speccheck_runner": _ok_speccheck,
    }
    kwargs.update(overrides)
    return HostContext(**kwargs), host, game, bundle


def _setup_fake_game_session_home(root: Path) -> tuple[Path, Path, Path, Path]:
    home = root / "home"
    host = home / "Tali/AI/GreatWar"
    host.mkdir(parents=True, mode=0o700)
    (home / "setup").mkdir(mode=0o700)
    for name in ("real-game-run", "game-session"):
        dst = host / name
        shutil.copy2(RUNNER_DIR / name, dst)
        dst.chmod(0o700)
    zip_path = host / "V2-TEST-attacker-1-deadbeef1234.zip"
    zip_path.write_bytes(b"fake")
    (host / ".game-zip-sha256").write_text(_sha256(b"fake") + "\n", encoding="ascii")
    run_dir = host / "play-evidence" / "P64b"
    run_dir.parent.mkdir(mode=0o700)
    run_dir.mkdir(mode=0o700)
    phase = run_dir / "phase.log"
    phase.touch(mode=0o600)
    log_path = run_dir / "runner.log"
    log_path.touch(mode=0o600)
    events = host / "events"
    events.touch()
    # Inert guard script records if game-session ever got past the stale-state refusal loop.
    guard = home / "setup" / "twwf-userdata-guard.sh"
    guard.write_text('#!/bin/bash\necho guard >>"$HOME/Tali/AI/GreatWar/events"\nexit 1\n', encoding="ascii")
    guard.chmod(0o700)
    return home, host, zip_path, log_path


class OwnerDllInstallTests(unittest.TestCase):
    """Exercise owner-dll-install and game-session exclusion strictly on synthetic trees."""

    def test_cli_main_default_speccheck_runs_on_staged_payload(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            host, game, stock_pin, bundle, spec_stub = _build_synthetic_host(root)
            seen_args = root / "speccheck_args.txt"
            _write_stub_speccheck(spec_stub, pass_verdict=True, log_file=seen_args)
            before = _snapshot(game)

            def _factory() -> object:
                return HostContext(
                    host_root=host,
                    game_dir=game,
                    stock_pin_path=stock_pin,
                    speccheck_script=spec_stub,
                    process_checker=_noop_procs,
                )

            self.assertEqual(main(["status"], context_factory=_factory), 0)
            self.assertEqual(main(["install", str(bundle), "--run-id", "P900"], context_factory=_factory), 0)
            # Speccheck must have verified the sealed staged directory, never the raw source bundle.
            argv_lines = seen_args.read_text("ascii").splitlines()
            self.assertEqual(
                argv_lines,
                [
                    "--server-bin",
                    str(game / "InstanceServerG64.exe"),
                    "--spec-dir",
                    str(host / ".owner-dll-stage" / "tgwv2_modules"),
                    "--expected-carryover-schema",
                    "7",
                    "--self-test",
                ],
            )
            schema = (game / "tgwv2_modules" / "carryover.spec").read_text("ascii").splitlines()[0]
            self.assertEqual(schema, f"schema={argv_lines[5]}")
            self.assertEqual(main(["verify"], context_factory=_factory), 0)
            self.assertEqual(main(["uninstall"], context_factory=_factory), 0)
            self.assertEqual(_snapshot(game), before)

            # Real CLI refuses hermetically when HOME lacks Tali/AI/GreatWar or script is outside host root.
            with (
                mock.patch.dict(os.environ, {"HOME": str(root / "empty_home")}),
                self.assertRaisesRegex(RuntimeError, "installed host root"),
            ):
                main(["status"])

    def test_cli_host_path_guard_hermetic_and_symlink_refusals(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            fake_home = root / "cli_home"
            fake_host = fake_home / "Tali" / "AI" / "GreatWar"
            fake_game = fake_home / "GameRoot" / "TheGreatWar"
            for d in (
                fake_home,
                fake_home / "Tali",
                fake_home / "Tali" / "AI",
                fake_host,
                fake_home / "GameRoot",
                fake_game,
                fake_game / "log",
            ):
                d.mkdir(mode=0o700)
                d.chmod(0o700)
            for fname in ("owner-dll-install", "guard_files.py", "game-logs"):
                shutil.copy2(RUNNER_DIR / fname, fake_host / fname)
                (fake_host / fname).chmod(0o700)
            pin_lines = []
            for name, data in sorted(STOCK_PAYLOADS.items()):
                (fake_game / name).write_bytes(data)
                pin_lines.append(f"{_sha256(data)}  {name}")
            (fake_host / ".stock.pin").write_bytes(("\n".join(pin_lines) + "\n").encode("ascii"))
            (fake_host / ".stock.pin").chmod(0o400)
            (fake_host / ".game-log-source").write_bytes(b"GameRoot/TheGreatWar/log\n")
            (fake_host / ".game-log-source").chmod(0o400)
            _write_stub_speccheck(fake_host / "speccheck.py")
            env = {"HOME": str(fake_home), "PATH": "/usr/bin:/bin"}

            proc = subprocess.run(
                [sys.executable, "-IB", str(fake_host / "owner-dll-install"), "status"],
                env=env,
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            self.assertIn("status: STOCK", proc.stdout)

            # Symlinked script invocation must be refused.
            cli_link = fake_host / "owner-dll-install-link"
            cli_link.symlink_to(fake_host / "owner-dll-install")
            proc_link = subprocess.run(
                [sys.executable, "-IB", str(cli_link), "status"],
                env=env,
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
            self.assertNotEqual(proc_link.returncode, 0)
            self.assertIn("installed host root", proc_link.stderr)
            cli_link.unlink()

            # Symlinked game-logs helper must be refused.
            real_logs = fake_host / "game-logs-real"
            os.rename(fake_host / "game-logs", real_logs)
            (fake_host / "game-logs").symlink_to(real_logs)
            proc_logs = subprocess.run(
                [sys.executable, "-IB", str(fake_host / "owner-dll-install"), "status"],
                env=env,
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
            self.assertNotEqual(proc_logs.returncode, 0)

    def test_three_lock_order_and_contention_refusal(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            host, _game, _stock_pin, _bundle, _spec = _build_synthetic_host(Path(tmp).resolve())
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

    def test_symlink_dangling_and_preexisting_slot_exclusions(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            ctx, host, game, bundle = _make_ctx(root)
            before = _snapshot(game)

            lock_link = host / "editor-slot-1.lock"
            lock_link.symlink_to(root / "nonexistent_target")
            with self.assertRaisesRegex(RuntimeError, "symlink lock"), acquire_host_locks(host):
                pass
            lock_link.unlink()

            for path, pattern in (
                (host / ".step4-active", "runner journal"),
                (host / ".owner-dll-state.json.tmp", "stale temporary state file"),
                (game / "version.dll", "symlink at reserved game slot"),
            ):
                path.symlink_to(root / "nowhere")
                with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, pattern):
                    cmd_install(ctx, bundle, 4, "P900")
                path.unlink()

            foreign = game / "version.dll"
            foreign.write_bytes(b"FOREIGN_MOD")
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "unexpected game slot inventory"):
                cmd_install(ctx, bundle, 4, "P900")
            self.assertEqual(foreign.read_bytes(), b"FOREIGN_MOD")
            foreign.unlink()
            self.assertEqual(_snapshot(game), before)

    def test_speccheck_and_first_state_write_failures_leave_zero_residue(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            host, game, stock_pin, bundle, spec_stub = _build_synthetic_host(root)
            before = _snapshot(game)
            _write_stub_speccheck(spec_stub, pass_verdict=False)
            ctx_bad_spec = HostContext(
                host_root=host,
                game_dir=game,
                stock_pin_path=stock_pin,
                speccheck_script=spec_stub,
                process_checker=_noop_procs,
            )
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "speccheck"):
                cmd_install(ctx_bad_spec, bundle, 4, "P900")
            self.assertFalse(ctx_bad_spec.state_file.exists())
            self.assertFalse(ctx_bad_spec.stage_dir.exists())
            self.assertEqual(_snapshot(game), before)

            def _fail_state_write() -> None:
                raise OSError("injected disk error before first state write")

            ctx_bad_state, host2, game2, bundle2 = _make_ctx(root / "case2", state_write_hook=_fail_state_write)
            before2 = _snapshot(game2)
            with acquire_host_locks(host2), self.assertRaisesRegex(OSError, "injected disk error"):
                cmd_install(ctx_bad_state, bundle2, 4, "P900")
            self.assertFalse(ctx_bad_state.state_file.exists())
            self.assertFalse(ctx_bad_state.stage_dir.exists())
            self.assertEqual(_snapshot(game2), before2)

    def test_fault_injection_mid_publish_and_interrupted_withdrawal_recovery(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            seen_slots: list[str] = []

            def _fail_on_entry(slot: str) -> None:
                seen_slots.append(slot)
                if slot == "version.dll":
                    raise OSError("injected publish fault on version.dll")

            ctx, host, game, bundle = _make_ctx(root / "pub", publish_hook=_fail_on_entry)
            before = _snapshot(game)
            with acquire_host_locks(host), self.assertRaisesRegex(RuntimeError, "rolled back cleanly"):
                cmd_install(ctx, bundle, 4, "P900")
            self.assertEqual(seen_slots, list(SLOTS))
            self.assertFalse(ctx.state_file.exists())
            self.assertFalse(ctx.stage_dir.exists())
            self.assertEqual(_snapshot(game), before)

            # Interrupted publish (mid-move) AND interrupted withdrawal (mid-unlink in 'withdrawn' phase)
            ctx2, host2, game2, bundle2 = _make_ctx(root / "rec")
            before2 = _snapshot(game2)
            with acquire_host_locks(host2):
                cmd_install(ctx2, bundle2, 4, "P900")
                rec = json.loads(ctx2.state_file.read_text("ascii"))
                rec["phase"] = "publishing"
                ctx2.state_file.write_text(json.dumps(rec, indent=2, sort_keys=True) + "\n", "ascii")
                ctx2.stage_dir.mkdir(mode=0o700)
                os.rename(game2 / "version.dll", ctx2.stage_dir / "version.dll")
                with self.assertRaisesRegex(RuntimeError, "interrupted install"):
                    cmd_verify(ctx2)
                self.assertEqual(cmd_uninstall(ctx2), 0)
                self.assertEqual(_snapshot(game2), before2)

    def test_withdrawn_cleanup_two_pass_refusal_and_resume(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ctx2, host2, game2, bundle2 = _make_ctx(Path(tmp).resolve() / "rec")
            before2 = _snapshot(game2)
            with acquire_host_locks(host2):
                # Simulate crash mid-unlink after transitioning to phase == 'withdrawn'
                cmd_install(ctx2, bundle2, 4, "P900")
                rec2 = json.loads(ctx2.state_file.read_text("ascii"))
                ctx2.stage_dir.mkdir(mode=0o700)
                for slot in reversed(SLOTS):
                    os.rename(game2 / slot, ctx2.stage_dir / slot)
                rec2["phase"] = "withdrawn"
                ctx2.state_file.write_text(json.dumps(rec2, indent=2, sort_keys=True) + "\n", "ascii")
                # Unlink two staged files to simulate partial cleanup before crash + stale tmp file
                (ctx2.stage_dir / "version.dll").unlink()
                (ctx2.stage_dir / "tgwv2_modules" / "carryover.spec").unlink()
                # Simulate tampered later staged file during withdrawn cleanup: read-only first pass refuses
                # without unlinking earlier staged files.
                host_dll = ctx2.stage_dir / "tgwv2_modules" / "TGWV2Host.dll"
                orig_host_dll = host_dll.read_bytes()
                host_dll.write_bytes(b"TAMPERED_STAGED")
                with self.assertRaisesRegex(RuntimeError, "staged file changed during cleanup"):
                    cmd_uninstall(ctx2)
                self.assertTrue(host_dll.is_file())
                self.assertTrue((ctx2.stage_dir / "tgwv2_modules" / "bridge.spec").is_file())
                host_dll.write_bytes(orig_host_dll)
                st = host_dll.lstat()
                rec2["files"]["tgwv2_modules/TGWV2Host.dll"][:2] = [st.st_dev, st.st_ino]
                ctx2.state_file.write_text(json.dumps(rec2, indent=2, sort_keys=True) + "\n", "ascii")
                ctx2.state_tmp_file.write_bytes(b"{}")
                ctx2.state_tmp_file.chmod(0o600)
                self.assertEqual(cmd_uninstall(ctx2), 0)
            self.assertFalse(ctx2.state_file.exists())
            self.assertFalse(ctx2.state_tmp_file.exists())
            self.assertFalse(ctx2.stage_dir.exists())
            self.assertEqual(_snapshot(game2), before2)

    def test_tampered_journal_extra_module_file_and_changed_inode_refusals(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            ctx, host, game, bundle = _make_ctx(Path(tmp).resolve())
            with acquire_host_locks(host):
                cmd_install(ctx, bundle, 4, "P900")

                # Extra unexpected file in tgwv2_modules fails verify AND refuses uninstall before moving any slot
                stray = game / "tgwv2_modules" / "unexpected.txt"
                stray.write_bytes(b"STRAY")
                with self.assertRaisesRegex(RuntimeError, "directory entries mismatch"):
                    cmd_verify(ctx)
                with self.assertRaisesRegex(RuntimeError, "directory entries mismatch"):
                    cmd_uninstall(ctx)
                self.assertFalse(ctx.stage_dir.exists())
                self.assertTrue((game / "version.dll").is_file())
                stray.unlink()
                self.assertEqual(cmd_verify(ctx), 0)

                # Untrusted arbitrary file key, bool schema, or extra top-level key rejected by closed schema check
                orig_state = ctx.state_file.read_bytes()
                tampered = json.loads(orig_state.decode("ascii"))
                tampered["files"]["../escape.txt"] = [1, 2, "0" * 64]
                ctx.state_file.write_bytes(json.dumps(tampered).encode("ascii"))
                with self.assertRaisesRegex(RuntimeError, "invalid files map"):
                    cmd_uninstall(ctx)
                tampered_bool = json.loads(orig_state.decode("ascii"))
                tampered_bool["schema"] = True
                ctx.state_file.write_bytes(json.dumps(tampered_bool).encode("ascii"))
                with self.assertRaisesRegex(RuntimeError, "invalid state journal"):
                    cmd_uninstall(ctx)
                tampered_extra = json.loads(orig_state.decode("ascii"))
                tampered_extra["extra"] = 1
                ctx.state_file.write_bytes(json.dumps(tampered_extra).encode("ascii"))
                with self.assertRaisesRegex(RuntimeError, "unexpected keys"):
                    cmd_uninstall(ctx)
                ctx.state_file.write_bytes(orig_state)

                # Non-0600 journal mode rejected
                ctx.state_file.chmod(0o644)
                with self.assertRaises(ValueError):
                    cmd_uninstall(ctx)
                ctx.state_file.chmod(0o600)

                # Changed inode on version.dll refuses uninstall without deleting external file
                # Allocate while the original still exists: unlink + create can reuse its inode.
                replacement = game / "external.tmp"
                replacement.write_bytes(b"REPLACED_EXTERNAL_INODE")
                replacement.replace(game / "version.dll")
                with self.assertRaisesRegex(RuntimeError, "inode changed externally"):
                    cmd_uninstall(ctx)
                self.assertTrue(ctx.state_file.exists())
                self.assertEqual((game / "version.dll").read_bytes(), b"REPLACED_EXTERNAL_INODE")

    def test_real_game_session_refuses_owner_state_tmp_and_stage(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            home, host, zip_path, log_path = _setup_fake_game_session_home(root)
            env = {"HOME": str(home), "PATH": "/usr/bin:/bin"}
            for name in (".owner-dll-state.json", ".owner-dll-state.json.tmp", ".owner-dll-stage"):
                for is_dangling in (False, True):
                    marker = host / name
                    if is_dangling:
                        marker.symlink_to(root / "nonexistent_target")
                    else:
                        marker.touch(mode=0o600)
                    try:
                        with log_path.open("wb") as out:
                            proc = subprocess.run(
                                [str(host / "real-game-run"), "--mod", str(zip_path)],
                                env=env,
                                stdout=out,
                                stderr=subprocess.PIPE,
                                timeout=20,
                                check=False,
                            )
                        self.assertEqual(proc.returncode, 75, f"{name} dangling={is_dangling}: {proc.stderr!r}")
                        self.assertEqual((host / "events").read_text("ascii"), "")
                    finally:
                        marker.unlink()


load_tests = registered(OwnerDllInstallTests)

if __name__ == "__main__":
    unittest.main()
