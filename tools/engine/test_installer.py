"""Offline tests for the Great War V2 C++ installer (native Linux + Windows PE64)."""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import stat
import struct
import subprocess
import tempfile
import unittest
import uuid
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
INSTALLER_DIR = REPO_ROOT / "engine" / "installer"
BUILD_SCRIPT = INSTALLER_DIR / "build.sh"
LINUX_SCRIPT = INSTALLER_DIR / "install-linux.sh"
TARGET_BUILD_SPEC = INSTALLER_DIR / "target_build.spec"

EXIT_OK = 0
EXIT_USAGE_OR_ERROR = 1
EXIT_NOT_FOUND_OR_AMBIGUOUS = 2
EXIT_BUILD_MISMATCH = 3
EXIT_CONFLICT = 4
EXIT_PERMISSION_DENIED = 5
EXIT_PAYLOAD_OR_JOURNAL = 6

TEST_PDB_GUID = "F093D27D-8288-49AF-97E5-412D49CC4C6E"
TEST_PDB_AGE = 1
TEST_IMAGE_SIZE = 0x01BDB000
TEST_TIMESTAMP = 0x64F8FE42
PE_MACHINE_AMD64 = 0x8664
PE_OPT_MAGIC_PE32PLUS = 0x020B
EXPECTED_PAYLOAD_FILES = (
    "version.dll",
    "tgwv2_modules/TGWV2Host.dll",
    "tgwv2_modules/TGWV2_DeepFront.dll",
    "tgwv2_modules/TGWV2_LuaBridge.dll",
    "tgwv2_modules/step2.spec",
    "tgwv2_modules/step2.maps",
    "tgwv2_modules/bridge.spec",
    "tgwv2_modules/carryover.spec",
)


def _find_check_env() -> Path | None:
    env_dir = os.environ.get("TWWF_CHECK_ENV")
    if env_dir:
        candidate = Path(env_dir)
        if (candidate / "bin" / "python3").is_file():
            return candidate
    local_candidate = REPO_ROOT / "work" / "checks"
    if (local_candidate / "bin" / "python3").is_file():
        return local_candidate
    return None


def _snapshot_tree(root: Path) -> dict[str, tuple[str, str]]:
    snap: dict[str, tuple[str, str]] = {}
    for entry in sorted(root.rglob("*")):
        rel = entry.relative_to(root).as_posix()
        if entry.is_dir():
            snap[rel] = ("dir", "")
        elif entry.is_file():
            snap[rel] = ("file", hashlib.sha256(entry.read_bytes()).hexdigest())
    return snap


def _make_synthetic_server_pe(
    dest: Path,
    *,
    pdb_guid_str: str = TEST_PDB_GUID,
    pdb_age: int = TEST_PDB_AGE,
    size_of_image: int = TEST_IMAGE_SIZE,
    timestamp: int = TEST_TIMESTAMP,
) -> dict[str, object]:
    pe_off = 0x80
    opt_size = 0xF0
    sec_off = pe_off + 24 + opt_size
    raw_ptr = 0x200
    dbg_rva = 0x1000
    cv_raw_ptr = raw_ptr + 0x40
    cv_record = (
        b"RSDS"
        + uuid.UUID(pdb_guid_str).bytes_le
        + struct.pack("<I", pdb_age)
        + b"InstanceServerG64.pdb\x00"
    )
    sec_raw_size = 0x200

    buf = bytearray(raw_ptr + sec_raw_size)
    buf[0:2] = b"MZ"
    struct.pack_into("<I", buf, 0x3C, pe_off)
    buf[pe_off : pe_off + 4] = b"PE\x00\x00"
    struct.pack_into("<HHIIIHH", buf, pe_off + 4, PE_MACHINE_AMD64, 1, timestamp, 0, 0, opt_size, 0x0022)
    opt_off = pe_off + 24
    struct.pack_into("<H", buf, opt_off, PE_OPT_MAGIC_PE32PLUS)
    struct.pack_into("<Q", buf, opt_off + 24, 0x0000000140000000)
    struct.pack_into("<I", buf, opt_off + 32, 0x1000)
    struct.pack_into("<I", buf, opt_off + 36, 0x200)
    struct.pack_into("<I", buf, opt_off + 56, size_of_image)
    struct.pack_into("<I", buf, opt_off + 60, raw_ptr)
    struct.pack_into("<I", buf, opt_off + 108, 16)
    struct.pack_into("<II", buf, opt_off + 112 + 6 * 8, dbg_rva, 28)
    buf[sec_off : sec_off + 8] = b".rdata\x00\x00"
    struct.pack_into("<IIII", buf, sec_off + 8, sec_raw_size, dbg_rva, sec_raw_size, raw_ptr)
    struct.pack_into("<I", buf, sec_off + 36, 0x40000040)
    struct.pack_into("<IIHHIIII", buf, raw_ptr, 0, timestamp, 0, 0, 2, len(cv_record), dbg_rva + 0x40, cv_raw_ptr)
    buf[cv_raw_ptr : cv_raw_ptr + len(cv_record)] = cv_record

    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(buf)
    return {
        "build_label": "17044257-test",
        "process_name": dest.name,
        "pdb_guid": "{" + pdb_guid_str.upper() + "}",
        "pdb_age": pdb_age,
        "size_of_image": size_of_image,
        "time_date_stamp": timestamp,
        "file_size": len(buf),
        "sha256": hashlib.sha256(buf).hexdigest(),
    }


def _write_build_spec(dest: Path, spec: dict[str, object]) -> Path:
    lines = [
        f"build_label={spec['build_label']}",
        f"process_name={spec['process_name']}",
        f"pdb_guid={spec['pdb_guid']}",
        f"pdb_age={spec['pdb_age']}",
        f"size_of_image=0x{spec['size_of_image']:X}",
        f"time_date_stamp=0x{spec['time_date_stamp']:X}",
        f"file_size={spec['file_size']}",
        f"sha256={spec['sha256']}",
    ]
    dest.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return dest


def _create_fake_payload(payload_dir: Path, *, omit: str | None = None) -> Path:
    for rel in EXPECTED_PAYLOAD_FILES:
        if omit is not None and rel.lower() == omit.lower():
            continue
        dst = payload_dir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(f"FAKE_PAYLOAD:{rel}\n".encode())
    return payload_dir


def _create_fake_steam_layout(
    base: Path,
    *,
    legacy_vdf: bool = False,
    workshop_version: tuple[int, int] | None = (0, 3),
    path_formatter=None,
) -> dict[str, Path]:
    steam_root = base / "Steam"
    lib2 = base / "SteamLibrary2"
    game_dir = lib2 / "steamapps" / "common" / "TheGreatWar"
    (steam_root / "steamapps").mkdir(parents=True, exist_ok=True)
    (game_dir / "Data").mkdir(parents=True, exist_ok=True)
    (game_dir / "Data" / "CONFIG.MEG").write_bytes(b"STOCK_MEG_BYTES")
    (game_dir / "ClientG64.exe").write_bytes(b"STOCK_CLIENT_EXE")

    spec = _make_synthetic_server_pe(game_dir / "InstanceServerG64.exe")
    spec_path = _write_build_spec(base / "target_build.spec", spec)

    fmt = path_formatter or (lambda p: str(p.resolve()))
    s_root = fmt(steam_root)
    s_lib2 = fmt(lib2)
    if legacy_vdf:
        vdf_text = f'"LibraryFolders"\n{{\n\t"1"\t\t"{s_lib2}"\n}}\n'
    else:
        vdf_text = (
            '"libraryfolders"\n{\n'
            f'\t"0"\n\t{{\n\t\t"path"\t\t"{s_root}"\n\t\t"apps"\n\t\t{{\n\t\t}}\n\t}}\n'
            f'\t"1"\n\t{{\n\t\t"path"\t\t"{s_lib2}"\n\t\t"apps"\n\t\t{{\n\t\t\t"2109370"\t\t"12345"\n\t\t}}\n\t}}\n'
            "}\n"
        )
    (steam_root / "steamapps" / "libraryfolders.vdf").write_text(vdf_text, encoding="utf-8")
    (lib2 / "steamapps" / "appmanifest_2109370.acf").write_text(
        '"AppState"\n{\n\t"appid"\t\t"2109370"\n\t"installdir"\t\t"TheGreatWar"\n}\n',
        encoding="utf-8",
    )

    if workshop_version is not None:
        ws_dir = lib2 / "steamapps" / "workshop" / "content" / "2109370" / "9999999999"
        ws_dir.mkdir(parents=True, exist_ok=True)
        hi, lo = workshop_version
        (ws_dir / "TheGreatWar_Mod.xml").write_text(
            f'<?xml version="1.0" encoding="utf-8"?>\n<GreatWarMods><ModInfo>'
            f"<Name>The Great War V2</Name><VersionHigh>{hi}</VersionHigh>"
            f"<VersionLow>{lo}</VersionLow></ModInfo></GreatWarMods>\n",
            encoding="utf-8",
        )

    payload_dir = _create_fake_payload(base / "payload")
    return {
        "steam_root": steam_root,
        "game_dir": game_dir,
        "payload_dir": payload_dir,
        "spec_path": spec_path,
    }


def _inspect_pe_binary(pe_path: Path) -> tuple[int, int, list[str], bytes]:
    raw = pe_path.read_bytes()
    pe_off = struct.unpack_from("<I", raw, 0x3C)[0]
    machine, num_sections = struct.unpack_from("<HH", raw, pe_off + 4)
    opt_size = struct.unpack_from("<H", raw, pe_off + 20)[0]
    opt_magic = struct.unpack_from("<H", raw, pe_off + 24)[0]
    sec_off = pe_off + 24 + opt_size
    sections: list[str] = []
    for idx in range(num_sections):
        name = raw[sec_off + idx * 40 : sec_off + idx * 40 + 8].rstrip(b"\x00").decode("ascii", errors="replace")
        sections.append(name)
    return machine, opt_magic, sections, raw


class InstallerTests(unittest.TestCase):
    """End-to-end offline tests for the native C++ installer."""

    build_dir: Path
    linux_bin: Path
    win_exe: Path
    check_env: Path | None
    _tmpdir: tempfile.TemporaryDirectory[str]

    @classmethod
    def setUpClass(cls) -> None:
        cls.check_env = _find_check_env()
        cls._tmpdir = tempfile.TemporaryDirectory(prefix="tgwv2_inst_test_")
        cls.build_dir = Path(cls._tmpdir.name) / "bin"
        cls.linux_bin = cls.build_dir / "tgwv2-setup-linux"
        cls.win_exe = cls.build_dir / "TGWV2-Setup.exe"
        if cls.check_env is None:
            return
        env = os.environ.copy()
        env["TWWF_CHECK_ENV"] = str(cls.check_env)
        env["ZIG_GLOBAL_CACHE_DIR"] = str(Path(cls._tmpdir.name) / "zig-cache")
        env["ZIG_LOCAL_CACHE_DIR"] = str(Path(cls._tmpdir.name) / "zig-cache")
        proc = subprocess.run(
            ["bash", str(BUILD_SCRIPT), "all", str(cls.build_dir)],
            capture_output=True,
            text=True,
            env=env,
            timeout=180,
            check=False,
        )
        if proc.returncode != 0:
            raise AssertionError(f"build.sh all failed:\n{proc.stdout}\n{proc.stderr}")

    @classmethod
    def tearDownClass(cls) -> None:
        cls._tmpdir.cleanup()

    def _require_built(self) -> None:
        if self.check_env is None:
            self.skipTest("TWWF_CHECK_ENV / work/checks not present")

    def _run_linux(self, args: list[str], *, stdin_text: str | None = None) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        env.pop("TGWV2_STEAM_ROOT", None)
        return subprocess.run(
            [str(self.linux_bin), *args],
            input=stdin_text,
            capture_output=True,
            text=True,
            env=env,
            timeout=20,
            check=False,
        )

    def test_target_build_spec_contains_pinned_values(self) -> None:
        self.assertTrue(TARGET_BUILD_SPEC.is_file())
        kv: dict[str, str] = {}
        for line in TARGET_BUILD_SPEC.read_text(encoding="utf-8").splitlines():
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                continue
            key, val = stripped.split("=", 1)
            kv[key.strip()] = val.strip()
        for key in ("build_label", "process_name", "pdb_guid", "pdb_age", "size_of_image", "file_size", "sha256"):
            self.assertIn(key, kv)
        self.assertEqual(kv["build_label"], "17044257")
        self.assertEqual(len(kv["sha256"]), 64)
        version_hdr = (INSTALLER_DIR / "src" / "version.h").read_text(encoding="utf-8")
        self.assertNotIn("17044257", version_hdr)
        self.assertNotIn(kv["sha256"], version_hdr)

    def test_windows_exe_pe64_structure_and_static_runtime(self) -> None:
        self._require_built()
        self.assertTrue(self.win_exe.is_file())
        machine, opt_magic, sections, raw = _inspect_pe_binary(self.win_exe)
        self.assertEqual(machine, PE_MACHINE_AMD64)
        self.assertEqual(opt_magic, PE_OPT_MAGIC_PE32PLUS)
        self.assertIn(".rsrc", sections)
        self.assertFalse(any("upx" in name.lower() for name in sections))
        lower_raw = raw.lower()
        for forbidden in (b"libstdc++-6.dll", b"libgcc_s_seh-1.dll", b"libwinpthread-1.dll"):
            self.assertNotIn(forbidden, lower_raw)

    def test_steam_vdf_install_status_and_byte_identical_uninstall(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            env = _create_fake_steam_layout(Path(tmp))
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)
            common = [
                "--steam-root",
                str(env["steam_root"]),
                "--payload-dir",
                str(env["payload_dir"]),
                "--build-spec",
                str(env["spec_path"]),
            ]

            st0 = self._run_linux(["status", *common])
            self.assertEqual(st0.returncode, EXIT_OK, st0.stdout + st0.stderr)
            self.assertIn("NOT INSTALLED", st0.stdout)
            self.assertIn("Found 'The Great War V2' v0.3", st0.stdout)

            ins = self._run_linux(["install", *common])
            self.assertEqual(ins.returncode, EXIT_OK, ins.stdout + ins.stderr)
            for rel in EXPECTED_PAYLOAD_FILES:
                self.assertTrue((game_dir / rel).is_file(), f"Missing installed file: {rel}")

            journal = json.loads((game_dir / "TGWV2" / "tgwv2_install_journal.json").read_text(encoding="utf-8"))
            self.assertEqual(journal["schema_version"], 1)
            self.assertEqual(len(journal["created_files"]), len(EXPECTED_PAYLOAD_FILES))
            self.assertEqual(journal["created_files"][-1]["rel_path"].lower(), "version.dll")

            st1 = self._run_linux(["status", *common])
            self.assertEqual(st1.returncode, EXIT_OK, st1.stdout + st1.stderr)
            self.assertIn("INSTALLED AND HEALTHY", st1.stdout)

            unins = self._run_linux(["uninstall", *common])
            self.assertEqual(unins.returncode, EXIT_OK, unins.stdout + unins.stderr)
            self.assertEqual(_snapshot_tree(game_dir), before)

    def test_refuses_missing_spec_file_in_payload(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)
            bad_payload = _create_fake_payload(base / "incomplete_payload", omit="tgwv2_modules/carryover.spec")
            res = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(bad_payload),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(res.returncode, EXIT_PAYLOAD_OR_JOURNAL, res.stdout + res.stderr)
            self.assertIn("carryover.spec", res.stdout.lower())
            self.assertEqual(_snapshot_tree(game_dir), before)

    def test_refuses_missing_build_spec(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            env = _create_fake_steam_layout(Path(tmp))
            res = self._run_linux(
                [
                    "status",
                    "--game-dir",
                    str(env["game_dir"]),
                    "--build-spec",
                    str(Path(tmp) / "does_not_exist.spec"),
                ]
            )
            self.assertEqual(res.returncode, EXIT_USAGE_OR_ERROR)

    def test_legacy_vdf_and_ambiguous_libraries(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base, legacy_vdf=True)
            res = self._run_linux(
                ["status", "--steam-root", str(env["steam_root"]), "--build-spec", str(env["spec_path"])]
            )
            self.assertEqual(res.returncode, EXIT_OK, res.stdout + res.stderr)
            self.assertIn("auto-detected via Steam library", res.stdout)

            second = env["steam_root"] / "steamapps" / "common" / "TheGreatWar"
            _make_synthetic_server_pe(second / "InstanceServerG64.exe")
            ambig = self._run_linux(
                [
                    "install",
                    "--steam-root",
                    str(env["steam_root"]),
                    "--payload-dir",
                    str(env["payload_dir"]),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(ambig.returncode, EXIT_NOT_FOUND_OR_AMBIGUOUS)

    def test_build_mismatch_readonly_and_foreign_proxy_refusals(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            env = _create_fake_steam_layout(Path(tmp))
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)

            # 1) Real 17044257 target_build.spec refuses synthetic PE
            mismatch = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(env["payload_dir"]),
                    "--build-spec",
                    str(TARGET_BUILD_SPEC),
                ]
            )
            self.assertEqual(mismatch.returncode, EXIT_BUILD_MISMATCH)
            self.assertEqual(_snapshot_tree(game_dir), before)

            # 2) Read-only directory refused cleanly
            os.chmod(game_dir, stat.S_IRUSR | stat.S_IXUSR)
            try:
                ro = self._run_linux(
                    [
                        "install",
                        "--game-dir",
                        str(game_dir),
                        "--payload-dir",
                        str(env["payload_dir"]),
                        "--build-spec",
                        str(env["spec_path"]),
                    ]
                )
                self.assertEqual(ro.returncode, EXIT_PERMISSION_DENIED)
            finally:
                os.chmod(game_dir, 0o755)
            self.assertEqual(_snapshot_tree(game_dir), before)

            # 3) Foreign version.dll refused on status, install, and uninstall
            foreign = b"FOREIGN_MOD_VERSION_DLL"
            (game_dir / "version.dll").write_bytes(foreign)
            common = [
                "--game-dir",
                str(game_dir),
                "--payload-dir",
                str(env["payload_dir"]),
                "--build-spec",
                str(env["spec_path"]),
            ]
            self.assertEqual(self._run_linux(["status", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["uninstall", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual((game_dir / "version.dll").read_bytes(), foreign)

    def test_uninstall_after_game_update_and_tamper_guard(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            env = _create_fake_steam_layout(Path(tmp))
            game_dir = env["game_dir"]
            common = [
                "--game-dir",
                str(game_dir),
                "--payload-dir",
                str(env["payload_dir"]),
                "--build-spec",
                str(env["spec_path"]),
            ]
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_OK)
            _make_synthetic_server_pe(
                game_dir / "InstanceServerG64.exe",
                pdb_guid_str="AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
            )
            updated_stock = {
                k: v
                for k, v in _snapshot_tree(game_dir).items()
                if k not in {"version.dll", "TGWV2", "tgwv2_modules"}
                and not k.startswith(("TGWV2/", "tgwv2_modules/"))
            }
            self.assertEqual(self._run_linux(["status", *common]).returncode, EXIT_BUILD_MISMATCH)
            (game_dir / "version.dll").write_bytes(b"TAMPERED")
            self.assertEqual(self._run_linux(["uninstall", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["uninstall", "--force", *common]).returncode, EXIT_OK)
            self.assertEqual(_snapshot_tree(game_dir), updated_stock)

    def test_workshop_mismatch_interactive_and_linux_helper(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            env = _create_fake_steam_layout(Path(tmp), workshop_version=(0, 9))
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)

            ws = self._run_linux(
                ["status", "--steam-root", str(env["steam_root"]), "--build-spec", str(env["spec_path"])]
            )
            self.assertEqual(ws.returncode, EXIT_OK)
            self.assertIn("WARNING", ws.stdout)

            flags = [
                "--game-dir",
                str(game_dir),
                "--payload-dir",
                str(env["payload_dir"]),
                "--build-spec",
                str(env["spec_path"]),
            ]
            self.assertEqual(self._run_linux(flags, stdin_text="1\n\n").returncode, EXIT_OK)
            self.assertEqual(self._run_linux(flags, stdin_text="2\n\n").returncode, EXIT_OK)
            self.assertEqual(_snapshot_tree(game_dir), before)

            helper_env = os.environ.copy()
            helper_env["TGWV2_INSTALLER_BIN"] = str(self.linux_bin)
            ins = subprocess.run(
                ["bash", str(LINUX_SCRIPT), "install", *flags],
                capture_output=True,
                text=True,
                env=helper_env,
                timeout=20,
                check=False,
            )
            self.assertEqual(ins.returncode, EXIT_OK, ins.stdout + ins.stderr)
            self.assertIn('WINEDLLOVERRIDES="version=n,b" %command%', ins.stdout)
            unins = subprocess.run(
                ["bash", str(LINUX_SCRIPT), "uninstall", *flags],
                capture_output=True,
                text=True,
                env=helper_env,
                timeout=20,
                check=False,
            )
            self.assertEqual(unins.returncode, EXIT_OK, unins.stdout + unins.stderr)
            self.assertEqual(_snapshot_tree(game_dir), before)

    def test_wine64_smoke_install_and_uninstall_when_available(self) -> None:
        self._require_built()
        if shutil.which("wine64") is None:
            self.skipTest("wine64 not installed")
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            prefix = base / "wineprefix"
            prefix.mkdir()
            def _to_wine(path: Path) -> str:
                return "Z:" + str(path.resolve()).replace("/", "\\")

            env = _create_fake_steam_layout(base, path_formatter=lambda p: _to_wine(p).replace("\\", "\\\\"))
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)
            wine_env = os.environ.copy()
            wine_env["WINEPREFIX"] = str(prefix)
            wine_env["WINEDEBUG"] = "-all"
            wine_env.pop("TGWV2_STEAM_ROOT", None)
            common = [
                "--steam-root",
                _to_wine(env["steam_root"]),
                "--payload-dir",
                _to_wine(env["payload_dir"]),
                "--build-spec",
                _to_wine(env["spec_path"]),
            ]
            ins = subprocess.run(
                ["wine64", str(self.win_exe), "install", *common],
                capture_output=True,
                text=True,
                env=wine_env,
                timeout=45,
                check=False,
            )
            self.assertEqual(ins.returncode, EXIT_OK, ins.stdout + ins.stderr)
            unins = subprocess.run(
                ["wine64", str(self.win_exe), "uninstall", *common],
                capture_output=True,
                text=True,
                env=wine_env,
                timeout=45,
                check=False,
            )
            self.assertEqual(unins.returncode, EXIT_OK, unins.stdout + unins.stderr)
            self.assertEqual(_snapshot_tree(game_dir), before)


if __name__ == "__main__":
    unittest.main()
