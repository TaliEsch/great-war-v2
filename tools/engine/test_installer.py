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
from dataclasses import dataclass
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

# Synthetic dummy PE constants (never real build metadata outside *.spec).
TEST_PDB_GUID = "11223344-5566-7788-99AA-BBCCDDEEFF00"
TEST_PDB_AGE = 1
TEST_IMAGE_SIZE = 0x00010000
TEST_TIMESTAMP = 0x60000000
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
HEADLESS_WINE_DIR = Path("/usr/lib/x86_64-linux-gnu/wine")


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


def _find_isolated_wine_bins() -> tuple[str, str] | None:
    preferred_wine = HEADLESS_WINE_DIR / "wine"
    preferred_server = HEADLESS_WINE_DIR / "wineserver"
    if preferred_wine.is_file() and preferred_server.is_file():
        return str(preferred_wine), str(preferred_server)
    wine = shutil.which("wine64") or shutil.which("wine")
    server = shutil.which("wineserver")
    if wine and server:
        return wine, server
    return None


def _isolated_linux_env(tmp_home: Path, *, extra: dict[str, str] | None = None) -> dict[str, str]:
    tmp_home.mkdir(mode=0o700, parents=True, exist_ok=True)
    env = {
        "PATH": "/usr/bin:/bin",
        "HOME": str(tmp_home),
        "TMPDIR": str(tmp_home),
        "LC_ALL": "C",
    }
    if extra:
        env.update(extra)
    return env


def _snapshot_tree(root: Path) -> dict[str, tuple[str, str]]:
    snap: dict[str, tuple[str, str]] = {}
    for entry in sorted(root.rglob("*")):
        rel = entry.relative_to(root).as_posix()
        if entry.is_dir():
            snap[rel] = ("dir", "")
        elif entry.is_file():
            snap[rel] = ("file", hashlib.sha256(entry.read_bytes()).hexdigest())
    return snap


@dataclass(frozen=True)
class _SectionLayout:
    vaddr: int = 0x1000
    vsize: int = 0x200
    raw_size: int = 0x200
    dbg_rva: int = 0x1000
    dbg_raw_off: int = 0


def _make_synthetic_server_pe(
    dest: Path,
    *,
    pdb_guid_str: str = TEST_PDB_GUID,
    pdb_age: int = TEST_PDB_AGE,
    size_of_image: int = TEST_IMAGE_SIZE,
    layout: _SectionLayout | None = None,
) -> dict[str, object]:
    sec = layout or _SectionLayout()
    timestamp = TEST_TIMESTAMP
    pe_off = 0x80
    opt_size = 0xF0
    sec_off = pe_off + 24 + opt_size
    raw_ptr = 0x200
    cv_raw_ptr = raw_ptr + sec.dbg_raw_off + 0x40
    cv_record = b"RSDS" + uuid.UUID(pdb_guid_str).bytes_le + struct.pack("<I", pdb_age) + b"SyntheticServer.pdb\x00"
    file_end = max(raw_ptr + sec.raw_size, cv_raw_ptr + len(cv_record))

    buf = bytearray(file_end)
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
    struct.pack_into("<II", buf, opt_off + 112 + 6 * 8, sec.dbg_rva, 28)
    buf[sec_off : sec_off + 8] = b".rdata\x00\x00"
    struct.pack_into("<IIII", buf, sec_off + 8, sec.vsize, sec.vaddr, sec.raw_size, raw_ptr)
    struct.pack_into("<I", buf, sec_off + 36, 0x40000040)
    struct.pack_into(
        "<IIHHIIII",
        buf,
        raw_ptr + sec.dbg_raw_off,
        0,
        timestamp,
        0,
        0,
        2,
        len(cv_record),
        (sec.dbg_rva + 0x40) & 0xFFFFFFFF,
        cv_raw_ptr,
    )
    buf[cv_raw_ptr : cv_raw_ptr + len(cv_record)] = cv_record

    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(buf)
    return {
        "build_label": "00000001-synth",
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


def _create_fake_payload(
    payload_dir: Path,
    *,
    omit: str | None = None,
    tag: str = "v1",
    extra_files: dict[str, bytes] | None = None,
) -> Path:
    for rel in EXPECTED_PAYLOAD_FILES:
        if omit is not None and rel.lower() == omit.lower():
            continue
        dst = payload_dir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(f"FAKE_PAYLOAD:{tag}:{rel}\n".encode())
    if extra_files:
        for rel, data in extra_files.items():
            dst = payload_dir / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(data)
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
        tmp_root = Path(cls._tmpdir.name).resolve()
        tmp_root.chmod(0o700)
        cls.build_dir = tmp_root / "bin"
        cls.linux_bin = cls.build_dir / "tgwv2-setup-linux"
        cls.win_exe = cls.build_dir / "TGWV2-Setup.exe"
        if cls.check_env is None:
            return
        env = _isolated_linux_env(
            tmp_root / "build_home",
            extra={"TWWF_CHECK_ENV": str(cls.check_env.resolve())},
        )
        proc = subprocess.run(
            ["bash", str(BUILD_SCRIPT), "all", str(cls.build_dir)],
            capture_output=True,
            text=True,
            env=env,
            # Cold Zig builds share the machine with the map editors. Bound hangs, not build speed.
            timeout=900,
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
        with tempfile.TemporaryDirectory(prefix="tgwv2_home_") as tmp_home:
            env = _isolated_linux_env(Path(tmp_home))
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

    def test_built_binaries_are_stripped_and_host_path_free(self) -> None:
        self._require_built()
        self.assertTrue(self.linux_bin.is_file())
        self.assertTrue(self.win_exe.is_file())
        linux_raw = self.linux_bin.read_bytes()
        win_raw = self.win_exe.read_bytes()
        self.assertTrue(linux_raw.startswith(b"\x7fELF"))
        self.assertNotIn(b".symtab", linux_raw)
        # ELF64 header: verify no SHT_SYMTAB (type 2) section remains.
        e_shoff = struct.unpack_from("<Q", linux_raw, 40)[0]
        e_shentsize, e_shnum = struct.unpack_from("<HH", linux_raw, 58)
        for idx in range(e_shnum):
            sh_type = struct.unpack_from("<I", linux_raw, e_shoff + idx * e_shentsize + 4)[0]
            self.assertNotEqual(sh_type, 2, "ELF64 SHT_SYMTAB section must be stripped")

        # PE32+ header: verify COFF symbol table and DataDirectory[6] (Debug Directory) are zeroed.
        pe_off = struct.unpack_from("<I", win_raw, 0x3C)[0]
        ptr_sym, num_syms = struct.unpack_from("<II", win_raw, pe_off + 12)
        self.assertEqual((ptr_sym, num_syms), (0, 0))
        num_rva_sizes = struct.unpack_from("<I", win_raw, pe_off + 132)[0]
        self.assertGreater(num_rva_sizes, 6)
        debug_rva, debug_size = struct.unpack_from("<II", win_raw, pe_off + 184)
        self.assertEqual((debug_rva, debug_size), (0, 0))

        forbidden_tokens = [
            b".debug_info",
            b".debug_line",
            b".debug_str",
            b"/home/",
            str(REPO_ROOT).encode("utf-8"),
        ]
        home_bytes = str(Path.home()).encode("utf-8")
        if home_bytes not in forbidden_tokens:
            forbidden_tokens.append(home_bytes)
        for label, blob in (("linux", linux_raw), ("windows", win_raw)):
            for token in forbidden_tokens:
                self.assertNotIn(token, blob, f"Forbidden debug/host token {token!r} found in {label} binary")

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
            ws_spec = game_dir / "tgwv2_modules" / "workshop.spec"
            self.assertTrue(ws_spec.is_file(), "Missing generated tgwv2_modules/workshop.spec")
            ws_text = ws_spec.read_text(encoding="utf-8")
            self.assertIn("schema=1\n", ws_text)
            self.assertIn("store_dir=", ws_text)
            self.assertIn("workshop_root=", ws_text)
            self.assertEqual(len(journal["created_files"]), len(EXPECTED_PAYLOAD_FILES) + 1)
            self.assertEqual(journal["created_files"][-1]["rel_path"].lower(), "version.dll")

            st1 = self._run_linux(["status", *common])
            self.assertEqual(st1.returncode, EXIT_OK, st1.stdout + st1.stderr)
            self.assertIn("INSTALLED AND HEALTHY", st1.stdout)

            unins = self._run_linux(["uninstall", *common])
            self.assertEqual(unins.returncode, EXIT_OK, unins.stdout + unins.stderr)
            self.assertEqual(_snapshot_tree(game_dir), before)

    def test_zero_byte_payload_symlink_and_reserved_journal_guards(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)

            # 1) Valid 0-byte file in payload installs and uninstalls cleanly
            zero_payload = _create_fake_payload(base / "zero_payload", extra_files={"tgwv2_modules/empty.txt": b""})
            common = [
                "--game-dir",
                str(game_dir),
                "--payload-dir",
                str(zero_payload),
                "--build-spec",
                str(env["spec_path"]),
            ]
            ins = self._run_linux(["install", *common])
            self.assertEqual(ins.returncode, EXIT_OK, ins.stdout + ins.stderr)
            self.assertEqual((game_dir / "tgwv2_modules" / "empty.txt").read_bytes(), b"")
            self.assertEqual(self._run_linux(["uninstall", *common]).returncode, EXIT_OK)
            self.assertEqual(_snapshot_tree(game_dir), before)

            # 2) Symlink inside payload is refused
            sym_payload = _create_fake_payload(base / "sym_payload")
            (sym_payload / "tgwv2_modules" / "link.txt").symlink_to(env["spec_path"])
            sym_res = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(sym_payload),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(sym_res.returncode, EXIT_PAYLOAD_OR_JOURNAL)
            self.assertEqual(_snapshot_tree(game_dir), before)

            # 3) Payload colliding with TGWV2/tgwv2_install_journal.json is refused
            col_payload = _create_fake_payload(
                base / "col_payload",
                extra_files={"TGWV2/tgwv2_install_journal.json": b"{}"},
            )
            col_res = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(col_payload),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(col_res.returncode, EXIT_PAYLOAD_OR_JOURNAL)
            self.assertEqual(_snapshot_tree(game_dir), before)

    def test_upgrade_cleans_obsolete_files_respects_force_and_uninstalls_cleanly(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)

            p1 = _create_fake_payload(
                base / "payload_v1",
                tag="v1",
                extra_files={
                    "tgwv2_modules/obsolete.txt": b"OLD_DATA",
                    "tgwv2_modules/old_sub/nested.txt": b"OLD_SUB",
                },
            )
            p2 = _create_fake_payload(
                base / "payload_v2",
                tag="v2",
                extra_files={"tgwv2_modules/new_feature.txt": b"NEW_DATA"},
            )

            ins1 = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(p1),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(ins1.returncode, EXIT_OK, ins1.stdout + ins1.stderr)
            self.assertTrue((game_dir / "tgwv2_modules" / "old_sub" / "nested.txt").is_file())

            # Upgrade over clean v1 removes obsolete files + empty obsolete subdir and updates payload
            ins2 = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(p2),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(ins2.returncode, EXIT_OK, ins2.stdout + ins2.stderr)
            self.assertFalse((game_dir / "tgwv2_modules" / "obsolete.txt").exists())
            self.assertFalse((game_dir / "tgwv2_modules" / "old_sub").exists())
            self.assertFalse((game_dir / "TGWV2" / ".tgwv2_upgrade_backup").exists())
            self.assertEqual((game_dir / "tgwv2_modules" / "new_feature.txt").read_bytes(), b"NEW_DATA")
            self.assertIn(b"FAKE_PAYLOAD:v2:version.dll", (game_dir / "version.dll").read_bytes())

            # External modification blocks upgrade without --force, succeeds with --force
            (game_dir / "tgwv2_modules" / "new_feature.txt").write_bytes(b"TAMPERED")
            blocked = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(p1),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(blocked.returncode, EXIT_CONFLICT)

            forced = self._run_linux(
                [
                    "install",
                    "--force",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(p1),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(forced.returncode, EXIT_OK, forced.stdout + forced.stderr)
            self.assertFalse((game_dir / "tgwv2_modules" / "new_feature.txt").exists())
            self.assertEqual((game_dir / "tgwv2_modules" / "obsolete.txt").read_bytes(), b"OLD_DATA")

            # Backup-preparation failure (read-only TGWV2) leaves existing install & version.dll intact
            v1_snap = _snapshot_tree(game_dir)
            if os.geteuid() != 0:
                tgwv2_dir = game_dir / "TGWV2"
                os.chmod(tgwv2_dir, stat.S_IRUSR | stat.S_IXUSR)
                try:
                    ro_up = self._run_linux(
                        [
                            "install",
                            "--game-dir",
                            str(game_dir),
                            "--payload-dir",
                            str(p2),
                            "--build-spec",
                            str(env["spec_path"]),
                        ]
                    )
                    self.assertEqual(ro_up.returncode, EXIT_PERMISSION_DENIED)
                finally:
                    os.chmod(tgwv2_dir, 0o755)
                self.assertEqual(_snapshot_tree(game_dir), v1_snap)

            # Mid-upgrade failure rolls back overwritten files, obsolete files, and old version.dll
            blocker = game_dir / "tgwv2_modules" / "blocked_parent"
            blocker.write_bytes(b"PREEXISTING_FILE_BLOCKING_DIR")
            p_fail = _create_fake_payload(
                base / "payload_fail",
                tag="v_fail",
                extra_files={"tgwv2_modules/blocked_parent/child.txt": b"FAIL"},
            )
            failed_up = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(p_fail),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(failed_up.returncode, EXIT_PERMISSION_DENIED)
            blocker.unlink()
            self.assertEqual(_snapshot_tree(game_dir), v1_snap)

            # Final uninstall returns directory byte-identical to stock
            unins = self._run_linux(["uninstall", "--game-dir", str(game_dir), "--build-spec", str(env["spec_path"])])
            self.assertEqual(unins.returncode, EXIT_OK, unins.stdout + unins.stderr)
            self.assertEqual(_snapshot_tree(game_dir), before)

    def test_refuses_symlink_components_on_install_and_uninstall(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            outside_dir = base / "outside"
            outside_dir.mkdir(mode=0o700)
            outside_sentinel = outside_dir / "sentinel.bin"
            outside_sentinel.write_bytes(b"OUTSIDE_UNTOUCHED")
            dangling_target = outside_dir / "never_created.bin"
            common = [
                "--game-dir",
                str(game_dir),
                "--payload-dir",
                str(env["payload_dir"]),
                "--build-spec",
                str(env["spec_path"]),
            ]

            # 1) Dangling symlink at version.dll must be refused without creating target outside game_dir
            (game_dir / "version.dll").symlink_to(dangling_target)
            self.assertEqual(self._run_linux(["status", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertFalse(dangling_target.exists())
            (game_dir / "version.dll").unlink()

            # 2) Live symlink at version.dll must be refused without overwriting outside file
            (game_dir / "version.dll").symlink_to(outside_sentinel)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(outside_sentinel.read_bytes(), b"OUTSIDE_UNTOUCHED")
            (game_dir / "version.dll").unlink()

            # 3) Symlinked intermediate directory tgwv2_modules must be refused
            escape_dir = outside_dir / "escape_mods"
            escape_dir.mkdir(mode=0o700)
            (game_dir / "tgwv2_modules").symlink_to(escape_dir)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(list(escape_dir.iterdir()), [])
            (game_dir / "tgwv2_modules").unlink()

            # 4) Symlinked TGWV2 journal directory must be refused
            escape_jdir = outside_dir / "escape_journal"
            escape_jdir.mkdir(mode=0o700)
            (game_dir / "TGWV2").symlink_to(escape_jdir)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(list(escape_jdir.iterdir()), [])
            (game_dir / "TGWV2").unlink()

            # 5) Replacing a journaled file with a symlink blocks status and uninstall (even with --force)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_OK)
            host_dll = game_dir / "tgwv2_modules" / "TGWV2Host.dll"
            host_dll.unlink()
            host_dll.symlink_to(outside_sentinel)
            self.assertEqual(self._run_linux(["status", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["uninstall", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["uninstall", "--force", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(outside_sentinel.read_bytes(), b"OUTSIDE_UNTOUCHED")

    def test_refuses_journal_tmp_and_write_probe_without_truncating(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            outside_target = base / "outside_tmp_target.bin"
            outside_target.write_bytes(b"KEEP_OUTSIDE")
            common = [
                "--game-dir",
                str(game_dir),
                "--payload-dir",
                str(env["payload_dir"]),
                "--build-spec",
                str(env["spec_path"]),
            ]

            # 1) Pre-existing symlink at TGWV2/tgwv2_install_journal.json.tmp is refused without modifying target
            tgwv2_dir = game_dir / "TGWV2"
            tgwv2_dir.mkdir(mode=0o700)
            jtmp = tgwv2_dir / "tgwv2_install_journal.json.tmp"
            jtmp.symlink_to(outside_target)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(outside_target.read_bytes(), b"KEEP_OUTSIDE")
            jtmp.unlink()

            # 2) Pre-existing regular file at journal .tmp is refused and preserved intact
            jtmp.write_bytes(b"PREEXISTING_JOURNAL_TMP")
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(jtmp.read_bytes(), b"PREEXISTING_JOURNAL_TMP")
            jtmp.unlink()
            tgwv2_dir.rmdir()

            # 3) Pre-existing regular file or symlink at .tgwv2_write_probe.tmp is refused and preserved intact
            probe = game_dir / ".tgwv2_write_probe.tmp"
            probe.write_bytes(b"PREEXISTING_PROBE")
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(probe.read_bytes(), b"PREEXISTING_PROBE")
            probe.unlink()

            probe.symlink_to(outside_target)
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(outside_target.read_bytes(), b"KEEP_OUTSIDE")
            probe.unlink()

            # 4) Reserved journal .tmp path inside payload is refused
            bad_payload = _create_fake_payload(
                base / "payload_jtmp",
                extra_files={"TGWV2/tgwv2_install_journal.json.tmp": b"{}"},
            )
            bad_res = self._run_linux(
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
            self.assertEqual(bad_res.returncode, EXIT_PAYLOAD_OR_JOURNAL)

    def test_inaccessible_subdir_reports_permission_denied_not_symlink(self) -> None:
        self._require_built()
        if os.geteuid() == 0:
            self.skipTest("chmod 000 still traversable by root")
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            locked_dir = game_dir / "tgwv2_modules"
            locked_dir.mkdir(mode=0o700)
            os.chmod(locked_dir, 0)
            try:
                res = self._run_linux(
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
                self.assertEqual(res.returncode, EXIT_PERMISSION_DENIED, res.stdout + res.stderr)
                self.assertIn("permission denied", res.stdout.lower())
                self.assertNotIn("symbolic link", res.stdout.lower())
            finally:
                os.chmod(locked_dir, 0o700)

    def test_partial_install_upgrade_rollback_removes_previously_missing_files(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            p1 = _create_fake_payload(base / "payload_v1", tag="v1")
            self.assertEqual(
                self._run_linux(
                    [
                        "install",
                        "--game-dir",
                        str(game_dir),
                        "--payload-dir",
                        str(p1),
                        "--build-spec",
                        str(env["spec_path"]),
                    ]
                ).returncode,
                EXIT_OK,
            )

            # Simulate partial install by removing a previously journaled file before upgrading
            missing_file = game_dir / "tgwv2_modules" / "TGWV2Host.dll"
            missing_file.unlink()
            partial_snap = _snapshot_tree(game_dir)

            # Trigger mid-upgrade failure after TGWV2Host.dll has been re-copied
            blocker = game_dir / "tgwv2_modules" / "zzz_blocked"
            blocker.write_bytes(b"BLOCKER")
            p_fail = _create_fake_payload(
                base / "payload_fail",
                tag="v2_fail",
                extra_files={"tgwv2_modules/zzz_blocked/child.txt": b"FAIL"},
            )
            failed = self._run_linux(
                [
                    "install",
                    "--game-dir",
                    str(game_dir),
                    "--payload-dir",
                    str(p_fail),
                    "--build-spec",
                    str(env["spec_path"]),
                ]
            )
            self.assertEqual(failed.returncode, EXIT_PERMISSION_DENIED)
            blocker.unlink()
            self.assertFalse(missing_file.exists())
            self.assertEqual(_snapshot_tree(game_dir), partial_snap)

    def test_pe_fingerprint_rva_raw_bounds_and_u32_overflow(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            server_exe = game_dir / "InstanceServerG64.exe"

            # 1) RVA inside virtual_size (0x400) but past raw_size (0x20) must NOT map to unrelated file bytes
            past_raw = _make_synthetic_server_pe(
                server_exe,
                layout=_SectionLayout(vaddr=0x1000, vsize=0x400, raw_size=0x20, dbg_rva=0x1040, dbg_raw_off=0x40),
            )
            past_spec = _write_build_spec(base / "past_raw.spec", past_raw)
            res_past = self._run_linux(["status", "--game-dir", str(game_dir), "--build-spec", str(past_spec)])
            self.assertEqual(res_past.returncode, EXIT_BUILD_MISMATCH, res_past.stdout + res_past.stderr)
            self.assertIn("missing_pdb_codeview", res_past.stdout)

            # 2) High RVA where 32-bit virtual_address + raw_size wraps (0xFFFFF000 + 0x2000) handled in 64-bit
            high_rva = _make_synthetic_server_pe(
                server_exe,
                layout=_SectionLayout(vaddr=0xFFFFF000, vsize=0x2000, raw_size=0x2000, dbg_rva=0xFFFFF000),
            )
            high_spec = _write_build_spec(base / "high_rva.spec", high_rva)
            res_high = self._run_linux(["status", "--game-dir", str(game_dir), "--build-spec", str(high_spec)])
            self.assertEqual(res_high.returncode, EXIT_OK, res_high.stdout + res_high.stderr)
            self.assertIn("MATCH", res_high.stdout)

    def _install_with_payload(
        self,
        env: dict[str, Path],
        payload_dir: Path,
        *,
        use_steam_root: bool = False,
    ) -> subprocess.CompletedProcess[str]:
        target_flag = "--steam-root" if use_steam_root else "--game-dir"
        target_val = str(env["steam_root"] if use_steam_root else env["game_dir"])
        return self._run_linux(
            [
                "install",
                target_flag,
                target_val,
                "--payload-dir",
                str(payload_dir),
                "--build-spec",
                str(env["spec_path"]),
            ]
        )

    def test_refuses_missing_spec_file_in_payload(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            before = _snapshot_tree(env["game_dir"])
            bad_payload = _create_fake_payload(base / "incomplete_payload", omit="tgwv2_modules/carryover.spec")
            res = self._install_with_payload(env, bad_payload)
            self.assertEqual(res.returncode, EXIT_PAYLOAD_OR_JOURNAL, res.stdout + res.stderr)
            self.assertIn("carryover.spec", res.stdout.lower())
            self.assertEqual(_snapshot_tree(env["game_dir"]), before)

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
                if k not in {"version.dll", "TGWV2", "tgwv2_modules"} and not k.startswith(("TGWV2/", "tgwv2_modules/"))
            }
            self.assertEqual(self._run_linux(["status", *common]).returncode, EXIT_BUILD_MISMATCH)
            (game_dir / "version.dll").write_bytes(b"TAMPERED")
            self.assertEqual(self._run_linux(["uninstall", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["uninstall", "--force", *common]).returncode, EXIT_OK)
            self.assertEqual(_snapshot_tree(game_dir), updated_stock)

    def test_workshop_spec_reserved_and_tamper_checked(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base)
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)

            # 1) Hardcoded workshop.spec inside payload must be refused as reserved
            bad_payload = _create_fake_payload(
                base / "bad_ws_payload",
                extra_files={"tgwv2_modules/workshop.spec": b"schema=1\nstore_dir=/x\nworkshop_root=/y\n"},
            )
            bad = self._install_with_payload(env, bad_payload, use_steam_root=True)
            self.assertEqual(bad.returncode, EXIT_PAYLOAD_OR_JOURNAL)
            self.assertEqual(_snapshot_tree(game_dir), before)

            # 2) Generated workshop.spec is journaled and tamper-checked on status + uninstall
            common = [
                "--steam-root",
                str(env["steam_root"]),
                "--payload-dir",
                str(env["payload_dir"]),
                "--build-spec",
                str(env["spec_path"]),
            ]
            self.assertEqual(self._run_linux(["install", *common]).returncode, EXIT_OK)
            ws_spec = game_dir / "tgwv2_modules" / "workshop.spec"
            self.assertTrue(ws_spec.is_file())
            ws_text = ws_spec.read_text(encoding="utf-8")
            self.assertIn("store_dir=Z:\\", ws_text)
            self.assertIn("workshop_root=Z:\\", ws_text)
            ws_spec.write_text("schema=1\nstore_dir=Z:\\tampered\nworkshop_root=Z:\\tampered\n", encoding="utf-8")
            self.assertEqual(self._run_linux(["status", *common]).returncode, EXIT_PAYLOAD_OR_JOURNAL)
            self.assertEqual(self._run_linux(["uninstall", *common]).returncode, EXIT_CONFLICT)
            self.assertEqual(self._run_linux(["uninstall", "--force", *common]).returncode, EXIT_OK)
            self.assertEqual(_snapshot_tree(game_dir), before)

    def test_workshop_mismatch_interactive_and_linux_helper(self) -> None:
        self._require_built()
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            env = _create_fake_steam_layout(base, workshop_version=(0, 9))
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

            helper_env = _isolated_linux_env(
                base / "helper_home",
                extra={"TGWV2_INSTALLER_BIN": str(self.linux_bin)},
            )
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
        wine_bins = _find_isolated_wine_bins()
        if wine_bins is None:
            self.skipTest("headless Wine binaries not installed")
        wine_bin, wineserver_bin = wine_bins
        with tempfile.TemporaryDirectory(prefix="tgwv2_wine_") as tmp:
            base = Path(tmp).resolve()
            base.chmod(0o700)
            home = base / "home"
            runtime = base / "runtime"
            prefix = base / "prefix"
            home.mkdir(mode=0o700)
            runtime.mkdir(mode=0o700)
            prefix.mkdir(mode=0o700)

            def _to_wine(path: Path) -> str:
                return "Z:" + str(path.resolve()).replace("/", "\\")

            env = _create_fake_steam_layout(base, path_formatter=lambda p: _to_wine(p).replace("\\", "\\\\"))
            game_dir = env["game_dir"]
            before = _snapshot_tree(game_dir)
            wine_env = {
                "PATH": "/usr/bin:/bin",
                "HOME": str(home),
                "TMPDIR": str(base),
                "XDG_RUNTIME_DIR": str(runtime),
                "WINEPREFIX": str(prefix),
                "WINESERVER": wineserver_bin,
                "WINELOADER": wine_bin,
                "WINEDEBUG": "-all",
                "WINEDLLOVERRIDES": "mscoree,mshtml,winedbg=",
                "LC_ALL": "C",
            }
            common = [
                "--steam-root",
                _to_wine(env["steam_root"]),
                "--payload-dir",
                _to_wine(env["payload_dir"]),
                "--build-spec",
                _to_wine(env["spec_path"]),
            ]
            try:
                ins = subprocess.run(
                    [wine_bin, str(self.win_exe), "install", *common],
                    capture_output=True,
                    text=True,
                    env=wine_env,
                    timeout=60,
                    check=False,
                )
                self.assertEqual(ins.returncode, EXIT_OK, ins.stdout + ins.stderr)
                unins = subprocess.run(
                    [wine_bin, str(self.win_exe), "uninstall", *common],
                    capture_output=True,
                    text=True,
                    env=wine_env,
                    timeout=60,
                    check=False,
                )
                self.assertEqual(unins.returncode, EXIT_OK, unins.stdout + unins.stderr)
                self.assertEqual(_snapshot_tree(game_dir), before)
            finally:
                subprocess.run(
                    [wineserver_bin, "-k"],
                    capture_output=True,
                    env=wine_env,
                    timeout=20,
                    check=False,
                )
                subprocess.run(
                    [wineserver_bin, "-w"],
                    capture_output=True,
                    env=wine_env,
                    timeout=20,
                    check=False,
                )


if __name__ == "__main__":
    unittest.main()
