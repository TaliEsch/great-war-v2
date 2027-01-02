"""Offline unit tests for tools/engine/speccheck.py using synthetic PE64 images."""

from __future__ import annotations

import contextlib
import hashlib
import io
import struct
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from tools.engine import speccheck

REPO_ROOT = Path(__file__).resolve().parents[2]
ENGINE_SPECS_DIR = REPO_ROOT / "engine" / "specs"

TEXT_RVA = 0x1000
DATA_RVA = 0x4000
IMAGE_SIZE = 0x8000
IMAGE_BASE = 0x140000000
TEXT_RAW = 0x200
TEXT_SIZE = 0x2000
DATA_RAW = 0x2200
DATA_SIZE = 0x1000


def _build_synthetic_pe(text_bytes: bytearray, data_bytes: bytearray) -> bytes:
    """Build a minimal PE64 image with .text (exec) and .data (rw) sections."""
    pe = bytearray(DATA_RAW + DATA_SIZE)
    pe[0:2] = b"MZ"
    pe_off = 0x80
    struct.pack_into("<I", pe, 0x3C, pe_off)
    pe[pe_off : pe_off + 4] = b"PE\0\0"
    struct.pack_into("<H", pe, pe_off + 4, 0x8664)  # AMD64
    struct.pack_into("<H", pe, pe_off + 6, 2)  # 2 sections
    opt_sz = 0xF0
    struct.pack_into("<H", pe, pe_off + 20, opt_sz)
    opt_off = pe_off + 24
    struct.pack_into("<H", pe, opt_off, 0x20B)  # PE32+
    struct.pack_into("<Q", pe, opt_off + 24, IMAGE_BASE)
    struct.pack_into("<I", pe, opt_off + 56, IMAGE_SIZE)

    sec_off = opt_off + opt_sz
    # .text
    pe[sec_off : sec_off + 5] = b".text"
    struct.pack_into("<IIII", pe, sec_off + 8, TEXT_SIZE, TEXT_RVA, TEXT_SIZE, TEXT_RAW)
    struct.pack_into("<I", pe, sec_off + 36, speccheck.IMAGE_SCN_MEM_EXECUTE | 0x40000020)
    # .data
    sec2 = sec_off + 40
    pe[sec2 : sec2 + 5] = b".data"
    struct.pack_into("<IIII", pe, sec2 + 8, DATA_SIZE, DATA_RVA, DATA_SIZE, DATA_RAW)
    struct.pack_into("<I", pe, sec2 + 36, 0xC0000040)

    pe[TEXT_RAW : TEXT_RAW + len(text_bytes)] = text_bytes
    pe[DATA_RAW : DATA_RAW + len(data_bytes)] = data_bytes
    return bytes(pe)


def _put_call(buf: bytearray, call_off: int, target_off: int) -> int:
    """Emit E8 rel32 at call_off targeting target_off; return return-site RVA."""
    ret_off = call_off + 5
    buf[call_off] = 0xE8
    struct.pack_into("<i", buf, call_off + 1, target_off - ret_off)
    return TEXT_RVA + ret_off


def _populate_validate_place(
    text: bytearray,
    val_off: int,
    gtc_off: int,
    rvas: tuple[int, int, int, int],
) -> None:
    rva_type_struct, rva_type_snap, rva_comp_struct, rva_comp_trench = rvas
    cur = val_off + 0x20
    text[cur : cur + 3] = b"\x0f\xb7\x15"
    struct.pack_into("<i", text, cur + 3, rva_type_struct - (TEXT_RVA + cur + 7))
    _put_call(text, cur + 7, gtc_off)
    cur += 0x20
    text[cur : cur + 3] = b"\x0f\xb7\x15"
    struct.pack_into("<i", text, cur + 3, rva_type_snap - (TEXT_RVA + cur + 7))
    _put_call(text, cur + 7, gtc_off)
    cur += 12
    text[cur : cur + 4] = b"\x80\x78\x50\x00"  # off_snap_required = 0x50
    cur += 6
    text[cur : cur + 3] = b"\x41\x80\xbe"
    struct.pack_into("<I", text, cur + 3, 0x5320)  # off_place_flags = 0x5320
    text[cur + 7] = 0x00
    cur += 12
    text[cur : cur + 3] = b"\x4d\x39\xae"
    struct.pack_into("<I", text, cur + 3, 0x14C8 + 0x10)  # slot1 obj ptr -> off_place_ent_size = 0x14c8
    cur += 12
    text[cur : cur + 3] = b"\x48\x8b\x05"
    struct.pack_into("<i", text, cur + 3, rva_comp_struct - (TEXT_RVA + cur + 7))
    cur += 10
    text[cur : cur + 3] = b"\x48\x8b\x05"
    struct.pack_into("<i", text, cur + 3, rva_comp_trench - (TEXT_RVA + cur + 7))


def _build_fixture_pe_and_specs() -> tuple[bytes, str, str, str]:
    text = bytearray(b"\x90" * TEXT_SIZE)
    data = bytearray(DATA_SIZE)

    # Place Petroglyph RTTI structs in .data
    data[0x100 : 0x100 + len(b"ObjectClass\0")] = b"ObjectClass\0"
    data[0x120 : 0x120 + len(b"PlayerBaseClass\0")] = b"PlayerBaseClass\0"
    struct.pack_into("<QQ", data, 0x140, IMAGE_BASE + DATA_RVA + 0x100, 0)
    ply_rtti_rva = DATA_RVA + 0x160
    struct.pack_into("<QQ", data, 0x160, IMAGE_BASE + DATA_RVA + 0x120, IMAGE_BASE + DATA_RVA + 0x140)

    rva_type_struct, rva_type_snap = DATA_RVA + 0x200, DATA_RVA + 0x204
    rva_comp_struct, rva_comp_trench = DATA_RVA + 0x210, DATA_RVA + 0x218

    def put_fn(off: int, pat: bytes) -> tuple[str, str]:
        text[off : off + len(pat)] = pat
        return hex(TEXT_RVA + off), pat.hex()

    hook_rva_s, hook_hex = put_fn(0x100, b"\x48\x89\x5c\x24\x08\x57\x48\x83\xec\x20\x33\xc0\x48\x8b\xd9\x90")
    find_rva_s, find_hex = put_fn(0x120, b"\x40\x53\x48\x83\xec\x20\x48\x8b\xd9\x85\xd2\x74\x05\x33\xc0\xc3")
    call_rets = [_put_call(text, 0x140 + i * 8, 0x100) for i in range(5)]

    ls_off, sell_off, upg_off, gtc_off, def_off, init_off, val_off = 0x200, 0x260, 0x290, 0x300, 0x320, 0x380, 0x400
    ls_rva_s, ls_hex = put_fn(ls_off, b"\x48\x89\x5c\x24\x10\x55\x56\x57\x48\x83\xec\x30\x48\x8b\xf1\x90")
    ret_tr_rva = _put_call(text, 0x240, ls_off)
    sell_rva_s, sell_hex = put_fn(sell_off, b"\x48\x89\x5c\x24\x10\x48\x89\x7c\x24\x20\x55\x41\x56\x41\x57\x90")
    ret_sell_occ_rva = _put_call(text, 0x280, sell_off)
    upg_rva_s, upg_hex = put_fn(upg_off, b"\x4c\x89\x44\x24\x18\x48\x89\x54\x24\x10\x48\x89\x4c\x24\x08\x55")
    gtc_rva_s, gtc_hex = put_fn(gtc_off, b"\x48\x8b\x41\x10\x0f\xb7\xd2\xc3")
    def_rva_s, def_hex = put_fn(def_off, b"\x53\x48\x83\xec\x20\x33\xc0\x48")
    text[def_off + 0x10 : def_off + 0x15] = b"\x48\x83\xc1\x40\xe8"
    init_rva_s, init_hex = put_fn(init_off, b"\x48\x89\x5c\x24\x08\x57\x48\x83")
    text[init_off + 0x10 : init_off + 0x14] = b"\x48\x8d\x4b\x40"
    val_rva_s, val_hex = put_fn(val_off, b"\x48\x89\x4c\x24\x08\x55\x53\x57\x41\x56\x48\x83\xec\x20\x33\xc0")
    ret_build_impl_rva = _put_call(text, 0x2B0, val_off)
    ret_build_ai_rva = _put_call(text, 0x2C0, val_off)
    ret_build_alt_rva = _put_call(text, 0x2D0, val_off)
    _populate_validate_place(text, val_off, gtc_off, (rva_type_struct, rva_type_snap, rva_comp_struct, rva_comp_trench))

    step2_off_map = {
        "off_reg_size": "0x200",
        "off_inst_size": "0x200",
        "off_front_stride": "0x20",
        "off_map_is_nil": "0x18",
        "off_map_key": "0x20",
        "off_map_val": "0x28",
    }
    step2_lines = [
        "schema=2",
        f"build={speccheck.EXPECTED_BUILD}",
        "patch_len=5",
        f"prologue={hook_hex}",
        f"find_inst_prologue={find_hex}",
        f"image_size={hex(IMAGE_SIZE)}",
        f"hook_rva={hook_rva_s}",
        f"call_preview_rva={hex(call_rets[0])}",
        f"call_bind_rva={hex(call_rets[1])}",
        f"call_reverse_rva={hex(call_rets[2])}",
        f"call_launch_rva={hex(call_rets[3])}",
        f"call_autoresolve_rva={hex(call_rets[4])}",
        f"obj_mgr_ptr_rva={hex(DATA_RVA + 0x10)}",
        "obj_mgr_find_slot=0x40",
        f"comp_id_ptr_rva={hex(DATA_RVA + 0x20)}",
        f"region_map_rva={hex(DATA_RVA + 0x30)}",
        f"region_vt_rva={hex(DATA_RVA + 0x40)}",
        f"region_vt2_rva={hex(DATA_RVA + 0x48)}",
        f"inst_vt_rva={hex(DATA_RVA + 0x50)}",
        f"inst_base_vt_rva={hex(DATA_RVA + 0x58)}",
        *[f"{k}={step2_off_map.get(k, '0x10')}" for k in speccheck.STEP2_REQUIRED_KEYS[20:41]],
        f"find_inst_rva={find_rva_s}",
        f"inst_mgr_rva={hex(DATA_RVA + 0x60)}",
        f"inst_mgr_vt_rva={hex(DATA_RVA + 0x68)}",
        "off_mgr_size=0x40",
        "off_mgr_head=0x10",
        "off_mgr_count=0x18",
    ]
    bridge_lines = [
        "schema=3",
        f"build={speccheck.EXPECTED_BUILD}",
        f"image_size={hex(IMAGE_SIZE)}",
        "log_only=1",
        "off_managed_script=0x10",
        "off_script_state=0x18",
        f"call_global_rva={hook_rva_s}",
        "call_global_patch_len=5",
        f"call_global_prologue={hook_hex}",
        f"lua_close_rva={find_rva_s}",
        "lua_close_patch_len=5",
        f"lua_close_prologue={find_hex}",
        *[f"{k}={gtc_rva_s}:{gtc_hex}" for k in speccheck.BRIDGE_API_KEYS],
    ]
    helper_map = {
        "fn_get_type_comp": f"{gtc_rva_s}:{gtc_hex}",
        "fn_place_ent_default": f"{def_rva_s}:{def_hex}",
        "fn_place_ent_init": f"{init_rva_s}:{init_hex}",
    }
    addr_map = {
        "rva_comp_id_structure": hex(rva_comp_struct),
        "rva_comp_id_trench": hex(rva_comp_trench),
        "rva_ret_tactical_return": hex(ret_tr_rva),
        "rva_rtti_player": hex(ply_rtti_rva),
        "rva_type_comp_id_struct": hex(rva_type_struct),
        "rva_type_comp_id_snap": hex(rva_type_snap),
        "rva_ret_sell_setup_occ": hex(ret_sell_occ_rva),
        "rva_ret_build_impl": hex(ret_build_impl_rva),
        "rva_ret_build_ai": hex(ret_build_ai_rva),
        "rva_ret_build_alt": hex(ret_build_alt_rva),
    }
    off_map = {
        "off_snap_required": "0x50",
        "off_place_ent_set": "0x40",
        "off_place_ent_size": "0x14c8",
        "off_place_flags": "0x5320",
        "off_comp_owner": "0x10",
        "off_pos_x": "0x160",
        "off_pos_y": "0x164",
        "off_place_x": "0x18",
        "off_place_y": "0x1c",
        "off_place_reason": "0x18",
    }
    carry_lines = [
        "schema=7",
        f"build={speccheck.EXPECTED_BUILD}",
        f"image_size={hex(IMAGE_SIZE)}",
        "log_only=1",
        f"recreate_rva={hook_rva_s}",
        "recreate_patch_len=5",
        f"recreate_prologue={hook_hex}",
        f"cache_data_rva={find_rva_s}",
        "cache_data_patch_len=5",
        f"cache_data_prologue={find_hex}",
        f"load_save_rva={ls_rva_s}",
        "load_save_patch_len=5",
        f"load_save_prologue={ls_hex}",
        f"sell_structure_rva={sell_rva_s}",
        "sell_structure_patch_len=5",
        f"sell_structure_prologue={sell_hex}",
        f"upgrade_structure_rva={upg_rva_s}",
        "upgrade_structure_patch_len=5",
        f"upgrade_structure_prologue={upg_hex}",
        f"validate_place_rva={val_rva_s}",
        "validate_place_patch_len=5",
        f"validate_place_prologue={val_hex}",
        *[f"{k}={helper_map.get(k, f'{gtc_rva_s}:{gtc_hex}')}" for k in speccheck.CARRYOVER_V7_HELPERS],
        *[
            f"{k}={addr_map.get(k, hex(DATA_RVA + 0x80))}"
            for k in (
                speccheck.CARRYOVER_V4_ADDRS + speccheck.CARRYOVER_V5_EXTRA_ADDRS + speccheck.CARRYOVER_V6_EXTRA_ADDRS
            )
        ],
        *[
            f"{k}={off_map.get(k, '0x18')}"
            for k in (
                speccheck.CARRYOVER_V4_OFFSETS
                + speccheck.CARRYOVER_V5_EXTRA_OFFSETS
                + speccheck.CARRYOVER_V6_EXTRA_OFFSETS
            )
        ],
    ]
    return (
        _build_synthetic_pe(text, data),
        "\n".join(step2_lines) + "\n",
        "\n".join(bridge_lines) + "\n",
        "\n".join(carry_lines) + "\n",
    )


class SpecCheckTests(unittest.TestCase):
    """Verify prologue, code-derived, and unproven separation on a synthetic PE64."""

    def test_valid_specs_and_mutations(self) -> None:
        pe_bytes, s2, br, co = _build_fixture_pe_and_specs()
        with tempfile.TemporaryDirectory() as tmp:
            pe_path = Path(tmp) / "server.bin"
            pe_path.write_bytes(pe_bytes)
            pe = speccheck.PEImage(pe_path, expected_sha256=hashlib.sha256(pe_bytes).hexdigest())

            r2 = speccheck.verify_step2_spec(pe, s2)
            rb = speccheck.verify_bridge_spec(pe, br, expected_log_only=1)
            rc = speccheck.verify_carryover_spec(pe, co, speccheck.SCHEMA_CARRYOVER_V7, expected_log_only=1)

            self.assertEqual(r2.errors, [])
            self.assertEqual(rb.errors, [])
            self.assertEqual(rc.errors, [])
            self.assertEqual(len(r2.code_derived), len(speccheck.STEP2_CALL_SITE_RVAS))
            self.assertIn("rva_rtti_player", rc.code_derived)
            self.assertIn("rva_ret_sell_setup_occ", rc.code_derived)
            self.assertIn("rva_ret_build_impl", rc.code_derived)
            self.assertIn("rva_ret_build_ai", rc.code_derived)
            self.assertIn("rva_ret_build_alt", rc.code_derived)
            self.assertIn("off_snap_required", rc.code_derived)
            self.assertIn("off_place_ent_set", rc.code_derived)
            self.assertIn("off_place_ent_size", rc.code_derived)
            self.assertIn("off_place_flags", rc.code_derived)
            self.assertTrue(rc.unproven_bounds_only)
            self.assertEqual(speccheck.run_self_test(pe, co, speccheck.SCHEMA_CARRYOVER_V7, 1), [])

            # Mutating a derived RTTI entry must fail with code_derivation_mismatch.
            bad_rtti = speccheck._mutate_line(co, "rva_rtti_player", "derived")
            rc_bad = speccheck.verify_carryover_spec(pe, bad_rtti, speccheck.SCHEMA_CARRYOVER_V7, 1)
            self.assertIn("carryover.rva_rtti_player:code_derivation_mismatch", rc_bad.errors)

            # C++ loader parity: reject uppercase hex, decimal offsets, bridge >= 0x1000, misalignment, and bad spans.
            s2_dec = s2.replace("obj_mgr_find_slot=0x40", "obj_mgr_find_slot=64")
            self.assertIn("step2.obj_mgr_find_slot:offset_out_of_range", speccheck.verify_step2_spec(pe, s2_dec).errors)

            s2_upper = s2.replace("off_reg_size=0x200", "off_reg_size=0x20A")
            self.assertIn("step2.off_reg_size:offset_out_of_range", speccheck.verify_step2_spec(pe, s2_upper).errors)

            br_high = br.replace("off_managed_script=0x10", "off_managed_script=0x1000")
            self.assertIn(
                "bridge.off_managed_script:offset_invalid",
                speccheck.verify_bridge_spec(pe, br_high, expected_log_only=1).errors,
            )

            co_unaligned = co.replace("off_inst_obj_mgr=0x18", "off_inst_obj_mgr=0x14")
            self.assertIn(
                "carryover.off_inst_obj_mgr:align8_invalid",
                speccheck.verify_carryover_spec(pe, co_unaligned, speccheck.SCHEMA_CARRYOVER_V7, 1).errors,
            )

            co_bad_flags = co.replace("off_place_flags=0x5320", "off_place_flags=0x5324")
            self.assertIn(
                "carryover:place_flags_bounds_invalid",
                speccheck.verify_carryover_spec(pe, co_bad_flags, speccheck.SCHEMA_CARRYOVER_V7, 1).errors,
            )

    def _make_bundle(self, root: Path, s2: str, br: str, co: str) -> tuple[Path, str]:
        bundle = root / "bundle"
        mods = bundle / "tgwv2_modules"
        mods.mkdir(parents=True)
        payloads = {
            "tgwv2_modules/TGWV2Host.dll": b"host-bytes",
            "tgwv2_modules/TGWV2_DeepFront.dll": b"df-bytes",
            "tgwv2_modules/TGWV2_LuaBridge.dll": b"lb-bytes",
            "tgwv2_modules/step2.spec": s2.encode("ascii"),
            "tgwv2_modules/step2.maps": b"32,2,ALLIED,TEST_MAP,-1\n",
            "tgwv2_modules/bridge.spec": br.encode("ascii"),
            "tgwv2_modules/carryover.spec": co.encode("ascii"),
            "version.dll": b"ver-bytes",
        }
        archive_sha = "a" * 64
        lines = [f"P109t {archive_sha}"]
        for rel in speccheck.STEP4_PIN_ORDER:
            fp = bundle / rel
            fp.write_bytes(payloads[rel])
            lines.append(f"{hashlib.sha256(payloads[rel]).hexdigest()}  {rel}")
        pin_path = bundle / "pin"
        pin_path.write_bytes(("\n".join(lines) + "\n").encode("ascii"))
        pin_path.chmod(speccheck.PIN_REQUIRED_MODE)
        return bundle, archive_sha

    def test_verify_pin_valid_and_failure_modes(self) -> None:
        _, s2, br, co = _build_fixture_pe_and_specs()
        with tempfile.TemporaryDirectory() as tmp:
            bundle, archive_sha = self._make_bundle(Path(tmp), s2, br, co)
            errs, pin_sha = speccheck.verify_pin(bundle, "P109t", archive_sha)
            self.assertEqual(errs, [])
            self.assertEqual(len(pin_sha), 64)

            # Wrong run id / archive sha
            errs_id, _ = speccheck.verify_pin(bundle, "P999z", "b" * 64)
            self.assertIn("pin:run_id_mismatch", errs_id)
            self.assertIn("pin:archive_sha256_mismatch", errs_id)

            # Wrong mode
            pin_path = bundle / "pin"
            pin_path.chmod(0o644)
            errs_mode, _ = speccheck.verify_pin(bundle, "P109t", archive_sha)
            self.assertIn("pin:mode_not_0400", errs_mode)
            pin_path.chmod(speccheck.PIN_REQUIRED_MODE)

            # Hash mismatch on one payload file
            orig_ver = (bundle / "version.dll").read_bytes()
            (bundle / "version.dll").write_bytes(b"tampered")
            errs_hash, _ = speccheck.verify_pin(bundle, "P109t", archive_sha)
            self.assertIn("pin:version.dll:sha256_mismatch", errs_hash)
            (bundle / "version.dll").write_bytes(orig_ver)

            # Bad entry order
            orig_pin = pin_path.read_bytes()
            lines = orig_pin.decode("ascii").splitlines()
            lines[1], lines[2] = lines[2], lines[1]
            pin_path.chmod(0o600)
            pin_path.write_bytes(("\n".join(lines) + "\n").encode("ascii"))
            pin_path.chmod(speccheck.PIN_REQUIRED_MODE)
            errs_ord, _ = speccheck.verify_pin(bundle, "P109t", archive_sha)
            self.assertTrue(any("entry_order_mismatch" in e for e in errs_ord))

            # CRLF rejected
            pin_path.chmod(0o600)
            pin_path.write_bytes(orig_pin.replace(b"\n", b"\r\n"))
            pin_path.chmod(speccheck.PIN_REQUIRED_MODE)
            errs_crlf, _ = speccheck.verify_pin(bundle, "P109t", archive_sha)
            self.assertIn("pin:crlf_forbidden", errs_crlf)

            # Missing trailing newline rejected
            pin_path.chmod(0o600)
            pin_path.write_bytes(orig_pin[:-1])
            pin_path.chmod(speccheck.PIN_REQUIRED_MODE)
            errs_nl, _ = speccheck.verify_pin(bundle, "P109t", archive_sha)
            self.assertIn("pin:missing_trailing_newline", errs_nl)

            # Non-ASCII rejected cleanly (no uncaught UnicodeDecodeError)
            pin_path.chmod(0o600)
            pin_path.write_bytes(b"\xff" + orig_pin)
            pin_path.chmod(speccheck.PIN_REQUIRED_MODE)
            errs_ascii, _ = speccheck.verify_pin(bundle, "P109t", archive_sha)
            self.assertIn("pin:non_ascii", errs_ascii)

    def test_main_cli_pass_and_failure_paths(self) -> None:
        pe_bytes, s2, br, co = _build_fixture_pe_and_specs()
        pe_sha = hashlib.sha256(pe_bytes).hexdigest()
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pe_path = root / "server.bin"
            pe_path.write_bytes(pe_bytes)
            bundle, archive_sha = self._make_bundle(root, s2, br, co)

            # Missing server binary returns 1 cleanly
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                rc = speccheck.main(["--server-bin", str(root / "missing.bin"), "--bundle-dir", str(bundle)])
            self.assertEqual(rc, 1)
            self.assertIn("VERDICT: FAIL (missing_server_bin)", out.getvalue())

            with mock.patch.object(speccheck, "EXPECTED_SERVER_SHA256", pe_sha):
                # Happy path with --check-pin and --self-test
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    rc = speccheck.main(
                        [
                            "--server-bin",
                            str(pe_path),
                            "--bundle-dir",
                            str(bundle),
                            "--check-pin",
                            "--expected-run-id",
                            "P109t",
                            "--expected-archive",
                            archive_sha,
                            "--self-test",
                        ]
                    )
                self.assertEqual(rc, 0, out.getvalue())
                self.assertIn("VERDICT: PASS", out.getvalue())

                # Bridge vs carryover log_only mismatch fails even when --expected-log-only is omitted
                mismatch_dir = root / "mismatch"
                mismatch_dir.mkdir()
                (mismatch_dir / "step2.spec").write_text(s2, "ascii")
                (mismatch_dir / "bridge.spec").write_text(br.replace("log_only=1", "log_only=0"), "ascii")
                (mismatch_dir / "carryover.spec").write_text(co, "ascii")
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    rc = speccheck.main(["--server-bin", str(pe_path), "--spec-dir", str(mismatch_dir)])
                self.assertEqual(rc, 1)
                self.assertIn("spec:bridge_carryover_log_only_mismatch", out.getvalue())

                # Non-ASCII spec file returns VERDICT: FAIL instead of raising UnicodeDecodeError
                bad_dir = root / "non_ascii"
                bad_dir.mkdir()
                (bad_dir / "step2.spec").write_bytes(b"schema=2\xff\n")
                (bad_dir / "bridge.spec").write_text(br, "ascii")
                (bad_dir / "carryover.spec").write_text(co, "ascii")
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    rc = speccheck.main(["--server-bin", str(pe_path), "--spec-dir", str(bad_dir)])
                self.assertEqual(rc, 1)
                self.assertIn("step2.spec:non_ascii", out.getvalue())

                # CRLF spec file is preserved via raw byte read and rejected
                crlf_dir = root / "crlf_spec"
                crlf_dir.mkdir()
                (crlf_dir / "step2.spec").write_bytes(s2.encode("ascii").replace(b"\n", b"\r\n"))
                (crlf_dir / "bridge.spec").write_bytes(br.encode("ascii"))
                (crlf_dir / "carryover.spec").write_bytes(co.encode("ascii"))
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    rc = speccheck.main(["--server-bin", str(pe_path), "--spec-dir", str(crlf_dir)])
                self.assertEqual(rc, 1)
                self.assertIn("non_lf_or_missing_trailing_newline", out.getvalue())

    def test_client_bridge_cli(self) -> None:
        pe_bytes, s2, br, co = _build_fixture_pe_and_specs()
        pe_sha = hashlib.sha256(pe_bytes).hexdigest()
        _, br_kv, _ = speccheck.parse_spec_lines(br)
        ch_spec = (
            f"schema=1\nbuild={speccheck.EXPECTED_BUILD}\nfile_size={len(pe_bytes)}\n"
            f"file_sha256={pe_sha}\nimage_size={br_kv['image_size']}\nlog_only=1\n"
            "enable_bridge=1\nenable_held_ground=0\nenable_scars=0\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            srv = root / "server.bin"
            cli = root / "client.bin"
            srv.write_bytes(pe_bytes)
            cli.write_bytes(pe_bytes)
            specs = root / "specs"
            specs.mkdir()
            (specs / "step2.spec").write_text(s2, "ascii")
            (specs / "bridge.spec").write_text(br, "ascii")
            (specs / "carryover.spec").write_text(co, "ascii")
            (specs / "client_host.spec").write_text(ch_spec, "ascii")
            (specs / "client_bridge.spec").write_text(br, "ascii")

            with mock.patch.object(speccheck, "EXPECTED_SERVER_SHA256", pe_sha):
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    rc = speccheck.main(["--server-bin", str(srv), "--client-bin", str(cli), "--spec-dir", str(specs)])
                self.assertEqual(rc, 0, out.getvalue())
                self.assertIn("client_host.spec", out.getvalue())
                self.assertIn("client_bridge.spec", out.getvalue())
                self.assertIn("VERDICT: PASS", out.getvalue())

                # Tampered client binary fails SHA-256 check cleanly against client_host.spec
                bad_cli = root / "bad_client.bin"
                bad_cli.write_bytes(pe_bytes + b"\x00")
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    rc = speccheck.main(
                        ["--server-bin", str(srv), "--client-bin", str(bad_cli), "--spec-dir", str(specs)]
                    )
                self.assertEqual(rc, 1)
                self.assertIn("client_host:client_binary_invalid_or_sha256_mismatch", out.getvalue())

    def test_client_baseline_10_entry_pin_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bundle = Path(tmp) / "bundle"
            mods = bundle / "tgwv2_modules"
            mods.mkdir(parents=True)
            for rel in speccheck.CLIENT_BASELINE_PIN_ORDER:
                fp = bundle / rel
                fp.parent.mkdir(parents=True, exist_ok=True)
                fp.write_bytes(f"synthetic:{rel}\n".encode("ascii"))

            def _write_pin(entries: tuple[str, ...]) -> None:
                pin_path = bundle / "pin"
                if pin_path.exists():
                    pin_path.chmod(0o600)
                lines = ["P237a " + ("a" * 64)]
                for rel in entries:
                    dig = hashlib.sha256((bundle / rel).read_bytes()).hexdigest()
                    lines.append(f"{dig}  {rel}")
                pin_path.write_bytes(("\n".join(lines) + "\n").encode("ascii"))
                pin_path.chmod(0o400)

            # 8-entry server pin passes include_client=False, fails include_client=True.
            _write_pin(speccheck.STEP4_PIN_ORDER)
            errs8_srv, _ = speccheck.verify_pin(bundle, "P237a", "a" * 64, include_client=False)
            self.assertEqual(errs8_srv, [])
            errs8_cli, _ = speccheck.verify_pin(bundle, "P237a", "a" * 64, include_client=True)
            self.assertIn("pin:line_count_mismatch", errs8_cli)

            # 10-entry client baseline pin passes include_client=True, fails include_client=False.
            _write_pin(speccheck.CLIENT_BASELINE_PIN_ORDER)
            errs10_cli, _ = speccheck.verify_pin(bundle, "P237a", "a" * 64, include_client=True)
            self.assertEqual(errs10_cli, [])
            errs10_srv, _ = speccheck.verify_pin(bundle, "P237a", "a" * 64, include_client=False)
            self.assertIn("pin:line_count_mismatch", errs10_srv)

            # Tampering client_host.spec breaks the 10-entry pin cleanly.
            (bundle / "tgwv2_modules/client_host.spec").write_bytes(b"tampered\n")
            errs10_bad, _ = speccheck.verify_pin(bundle, "P237a", "a" * 64, include_client=True)
            self.assertIn("pin:tgwv2_modules/client_host.spec:sha256_mismatch", errs10_bad)

    def test_client_held_ground_12_entry_pin_and_committed_spec(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bundle = Path(tmp) / "bundle"
            mods = bundle / "tgwv2_modules"
            mods.mkdir(parents=True)
            for rel in speccheck.CLIENT_HELD_GROUND_PIN_ORDER:
                fp = bundle / rel
                fp.parent.mkdir(parents=True, exist_ok=True)
                fp.write_bytes(f"synthetic-hg:{rel}\n".encode("ascii"))
            lines = ["P238a " + ("b" * 64)]
            for rel in speccheck.CLIENT_HELD_GROUND_PIN_ORDER:
                dig = hashlib.sha256((bundle / rel).read_bytes()).hexdigest()
                lines.append(f"{dig}  {rel}")
            pin_path = bundle / "pin"
            pin_path.write_bytes(("\n".join(lines) + "\n").encode("ascii"))
            pin_path.chmod(0o400)

            errs12, _ = speccheck.verify_pin(bundle, "P238a", "b" * 64, include_client=True, include_held_ground=True)
            self.assertEqual(errs12, [])
            errs10_mismatch, _ = speccheck.verify_pin(
                bundle, "P238a", "b" * 64, include_client=True, include_held_ground=False
            )
            self.assertIn("pin:line_count_mismatch", errs10_mismatch)

            (bundle / "tgwv2_modules/TGWV2_ClientHeldGround.dll").write_bytes(b"tampered\n")
            errs12_bad, _ = speccheck.verify_pin(
                bundle, "P238a", "b" * 64, include_client=True, include_held_ground=True
            )
            self.assertIn("pin:tgwv2_modules/TGWV2_ClientHeldGround.dll:sha256_mismatch", errs12_bad)

        hg_order, hg_kv, hg_errs = speccheck.parse_spec_lines(
            (ENGINE_SPECS_DIR / "client_held_ground.spec").read_text("ascii")
        )
        self.assertEqual(hg_errs, [])
        hook_keys = tuple(
            k for name in speccheck.CLIENT_HG_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue")
        )
        expected_hg_keys = (
            "schema",
            "build",
            "image_size",
            "log_only",
            *hook_keys,
            *speccheck.CLIENT_HG_HELPERS,
            *speccheck.CLIENT_HG_ADDRS,
            *speccheck.CLIENT_HG_OFFSETS,
        )
        self.assertEqual(tuple(hg_order), expected_hg_keys)
        self.assertEqual(hg_kv["schema"], "1")
        self.assertEqual(hg_kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(hg_kv["log_only"], "1")

    @staticmethod
    def _build_client_hg_pe_and_spec() -> tuple[bytes, str]:
        text = bytearray(TEXT_SIZE)
        gf_rva, il_rva = 0x1000, 0x1400
        ci_rva, pos_rva, tr_rva, st_rva, sv_rva, gp_rva, ih_rva = 0x1500, 0x1540, 0x1580, 0x15C0, 0x1600, 0x1640, 0x1700
        gf_code = bytearray(
            b"\x40\x53\x56\x41\x55\x48\x81\xec\xa0\x00\x00\x00\x48\x8b\xd9\x48\x85\xc9"
            + b"\xff\x90\x28\x01\x00\x00"  # call [rax + 0x128]
            + b"\xff\x92\xb8\x00\x00\x00"  # call [rdx + 0xb8]
            + b"\x48\x8b\x86\xb0\x00\x00\x00"  # mov rax, [rsi + 0xb0]
            + b"\x48\x8b\x7b\x20"  # mov rdi, [rbx + 0x20]
            + b"\x48\x8b\x47\x48\x48\xc1\xe8\x3b"  # mov rax, [rdi + 0x48]; shr rax, 0x3b
            + b"\x48\x8b\x43\x10\x80\x78\x19\x00"  # mov rax, [rbx + 0x10]; cmp byte [rax + 0x19], 0
            + b"\x48\x8b\x43\x08\x80\x78\x19\x00\x75\x00\x48\x3b\x58\x10"  # parent +0x8
            + b"\x48\x8b\x10\x48\x8b\x0a"  # left +0x0
        )
        text[gf_rva - TEXT_RVA : gf_rva - TEXT_RVA + len(gf_code)] = gf_code
        il_code = b"\x48\x89\x5c\x24\x08\x48\x89\x74\x24\x10\x57\x48\x83\xec\x20\x48\x8b\xda"
        text[il_rva - TEXT_RVA : il_rva - TEXT_RVA + len(il_code)] = il_code

        for hrva in (ci_rva, pos_rva, tr_rva, sv_rva):
            stub = bytes([0x90] * 15 + [0xC3])
            text[hrva - TEXT_RVA : hrva - TEXT_RVA + len(stub)] = stub
        st_stub = b"\x4c\x8b\xdc" + b"\x90" * 15
        text[st_rva - TEXT_RVA : st_rva - TEXT_RVA + len(st_stub)] = st_stub

        gp_code = (
            b"\x48\x85\xc9\x90\x90\x90\x90\x90\x90\x90\x90\x90\x90\x90\x90\x90"
            + b"\xff\x92\x98\x00\x00\x00"
            + b"\x48\x8b\x58\x08"
            + b"\x48\x8b\x78\x10"
        )
        text[gp_rva - TEXT_RVA : gp_rva - TEXT_RVA + len(gp_code)] = gp_code
        ih_code = b"\x40\x53\x48\x83\xec\x20\x90\x90\x90\x90\x90\x90\x90\x90\x90\x90" + b"\x0f\xb6\x83\x2c\x01\x00\x00"
        text[ih_rva - TEXT_RVA : ih_rva - TEXT_RVA + len(ih_code)] = ih_code

        def _put_call(ret_rva: int, target_rva: int) -> None:
            call_off = (ret_rva - 5) - TEXT_RVA
            text[call_off] = 0xE8
            text[call_off + 1 : call_off + 5] = struct.pack("<i", target_rva - ret_rva)

        ret_grid, ret_val, ret_chain, ret_place = 0x2010, 0x2030, 0x2050, 0x2070
        for ret_rva, target_rva in ((ret_grid, gf_rva), (ret_val, gf_rva), (ret_chain, gf_rva), (ret_place, il_rva)):
            _put_call(ret_rva, target_rva)

        # Include bridge hook/API prologues so the same synthetic client PE exercises speccheck.main() end to end.
        text[0x100:0x110] = b"\x48\x89\x5c\x24\x08\x57\x48\x83\xec\x20\x33\xc0\x48\x8b\xd9\x90"
        text[0x120:0x130] = b"\x40\x53\x48\x83\xec\x20\x48\x8b\xd9\x85\xd2\x74\x05\x33\xc0\xc3"
        text[0x300:0x308] = b"\x48\x8b\x41\x10\x0f\xb7\xd2\xc3"
        pe_bytes = _build_synthetic_pe(text, bytearray(DATA_SIZE))

        def _hx(rva: int, n: int = 16) -> str:
            return text[rva - TEXT_RVA : rva - TEXT_RVA + n].hex()

        hg_spec = (
            "\n".join(
                [
                    "schema=1",
                    f"build={speccheck.EXPECTED_BUILD}",
                    f"image_size={hex(IMAGE_SIZE)}",
                    "log_only=1",
                    f"get_friendly_bits_rva={hex(gf_rva)}",
                    "get_friendly_bits_patch_len=5",
                    f"get_friendly_bits_prologue={gf_code[:18].hex()}",
                    f"is_loc_in_mask_rva={hex(il_rva)}",
                    "is_loc_in_mask_patch_len=5",
                    f"is_loc_in_mask_prologue={il_code.hex()}",
                    f"fn_get_current_instance={hex(ci_rva)}:{_hx(ci_rva)}",
                    f"fn_get_object_pos={hex(pos_rva)}:{_hx(pos_rva)}",
                    f"fn_get_terrain_region_bits={hex(tr_rva)}:{_hx(tr_rva)}",
                    f"fn_lua_is_object_in_state={hex(st_rva)}:{_hx(st_rva, 18)}",
                    f"fn_lua_is_state_valid={hex(sv_rva)}:{_hx(sv_rva)}",
                    f"fn_lua_get_players={hex(gp_rva)}:{gp_code[:16].hex()}",
                    f"fn_lua_is_player_human={hex(ih_rva)}:{ih_code[:16].hex()}",
                    f"rva_ret_grid_mask={hex(ret_grid)}",
                    f"rva_ret_validate_place={hex(ret_val)}",
                    f"rva_ret_validate_chain={hex(ret_chain)}",
                    f"rva_ret_place_region_check={hex(ret_place)}",
                    "off_player_cp_owner_vslot=0x128",
                    "off_cp_owner_tree_head=0xb0",
                    "off_inst_terrain_vslot=0xb8",
                    "off_inst_player_mgr_vslot=0x98",
                    "off_pmgr_begin=0x8",
                    "off_pmgr_end=0x10",
                    "off_player_is_human=0x12c",
                    "off_obj_flags=0x48",
                    "off_tree_left=0x0",
                    "off_tree_parent=0x8",
                    "off_tree_right=0x10",
                    "off_tree_is_nil=0x19",
                    "off_tree_obj=0x20",
                ]
            )
            + "\n"
        )
        return pe_bytes, hg_spec

    def test_client_held_ground_spec_synthetic_pe_and_self_test(self) -> None:
        pe_bytes, hg_spec = self._build_client_hg_pe_and_spec()
        pe_sha = hashlib.sha256(pe_bytes).hexdigest()
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "client.bin"
            p.write_bytes(pe_bytes)
            pe = speccheck.PEImage(p, expected_sha256=pe_sha)
            rep = speccheck.verify_client_held_ground_spec(pe, hg_spec, 1)
            self.assertEqual(rep.errors, [])
            self.assertEqual(rep.unproven_bounds_only, [])
            self.assertEqual(speccheck.run_client_hg_self_test(pe, hg_spec, 1), [])

    def test_client_held_ground_cli_end_to_end(self) -> None:
        pe_bytes, hg_spec = self._build_client_hg_pe_and_spec()
        pe_sha = hashlib.sha256(pe_bytes).hexdigest()
        srv_bytes, s2, br, co = _build_fixture_pe_and_specs()
        srv_sha = hashlib.sha256(srv_bytes).hexdigest()
        ch_spec = (
            f"schema=1\nbuild={speccheck.EXPECTED_BUILD}\nfile_size={len(pe_bytes)}\n"
            f"file_sha256={pe_sha}\nimage_size={hex(IMAGE_SIZE)}\nlog_only=1\n"
            "enable_bridge=1\nenable_held_ground=1\nenable_scars=0\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            p, srv_p = root / "client.bin", root / "server.bin"
            p.write_bytes(pe_bytes)
            srv_p.write_bytes(srv_bytes)
            bundle = root / "hg_bundle"
            mods = bundle / "tgwv2_modules"
            mods.mkdir(parents=True)
            for rel in speccheck.CLIENT_HELD_GROUND_PIN_ORDER:
                (bundle / rel).write_bytes(b"synthetic-dll\n")
            spec_payloads = {
                "step2.spec": s2,
                "step2.maps": "schema=1\n",
                "bridge.spec": br,
                "carryover.spec": co,
                "client_host.spec": ch_spec,
                "client_bridge.spec": br,
                "client_held_ground.spec": hg_spec,
            }
            for name, text in spec_payloads.items():
                (mods / name).write_text(text, "ascii")
            archive_sha = "c" * 64
            pin_lines = [
                f"P238a {archive_sha}",
                *[
                    f"{hashlib.sha256((bundle / rel).read_bytes()).hexdigest()}  {rel}"
                    for rel in speccheck.CLIENT_HELD_GROUND_PIN_ORDER
                ],
            ]
            pin_path = bundle / "pin"
            pin_path.write_bytes(("\n".join(pin_lines) + "\n").encode("ascii"))
            pin_path.chmod(speccheck.PIN_REQUIRED_MODE)

            with mock.patch.object(speccheck, "EXPECTED_SERVER_SHA256", srv_sha):
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    rc = speccheck.main(
                        [
                            "--server-bin",
                            str(srv_p),
                            "--client-bin",
                            str(p),
                            "--bundle-dir",
                            str(bundle),
                            "--check-pin",
                            "--expected-run-id",
                            "P238a",
                            "--expected-archive",
                            archive_sha,
                            "--self-test",
                        ]
                    )
                self.assertEqual(rc, 0, out.getvalue())
                self.assertIn("client_held_ground.spec", out.getvalue())
                self.assertIn("VERDICT: PASS", out.getvalue())

                (mods / "client_held_ground.spec").write_text(hg_spec.replace("log_only=1", "log_only=0"), "ascii")
                out_bad = io.StringIO()
                with contextlib.redirect_stdout(out_bad):
                    rc_bad = speccheck.main(
                        ["--server-bin", str(srv_p), "--client-bin", str(p), "--bundle-dir", str(bundle)]
                    )
                self.assertEqual(rc_bad, 1, out_bad.getvalue())
                self.assertIn("client_host:held_ground_log_only_mismatch", out_bad.getvalue())

    def test_committed_engine_specs_offline_syntax_and_bounds(self) -> None:
        s2_order, s2_kv, s2_errs = speccheck.parse_spec_lines((ENGINE_SPECS_DIR / "step2.spec").read_text("ascii"))
        br_order, br_kv, br_errs = speccheck.parse_spec_lines((ENGINE_SPECS_DIR / "bridge.spec").read_text("ascii"))
        ch_order, ch_kv, ch_errs = speccheck.parse_spec_lines(
            (ENGINE_SPECS_DIR / "client_host.spec").read_text("ascii")
        )
        cb_order, cb_kv, cb_errs = speccheck.parse_spec_lines(
            (ENGINE_SPECS_DIR / "client_bridge.spec").read_text("ascii")
        )
        co_order, co_kv, co_errs = speccheck.parse_spec_lines((ENGINE_SPECS_DIR / "carryover.spec").read_text("ascii"))

        self.assertEqual(s2_errs, [])
        self.assertEqual(br_errs, [])
        self.assertEqual(ch_errs, [])
        self.assertEqual(cb_errs, [])
        self.assertEqual(co_errs, [])
        self.assertEqual(tuple(s2_order), speccheck.STEP2_REQUIRED_KEYS)
        self.assertEqual(tuple(br_order), speccheck.BRIDGE_KEYS)
        self.assertEqual(tuple(ch_order), speccheck.CLIENT_HOST_KEYS)
        self.assertEqual(ch_kv["schema"], "1")
        self.assertEqual(ch_kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(ch_kv["log_only"], "1")
        self.assertEqual(ch_kv["enable_bridge"], "1")
        self.assertEqual(ch_kv["enable_held_ground"], "0")
        self.assertEqual(ch_kv["enable_scars"], "0")
        self.assertEqual(ch_kv["image_size"], cb_kv["image_size"])
        self.assertEqual(tuple(cb_order), speccheck.BRIDGE_KEYS)
        self.assertEqual(cb_kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(cb_kv["log_only"], "1")
        expected_co_keys = (
            "schema",
            "build",
            "image_size",
            "log_only",
            *speccheck.CARRYOVER_HOOK_KEYS,
            *speccheck.CARRYOVER_V6_EXTRA_HOOK_KEYS,
            *speccheck.CARRYOVER_V7_HELPERS,
            *speccheck.CARRYOVER_V4_ADDRS,
            *speccheck.CARRYOVER_V5_EXTRA_ADDRS,
            *speccheck.CARRYOVER_V6_EXTRA_ADDRS,
            *speccheck.CARRYOVER_V4_OFFSETS,
            *speccheck.CARRYOVER_V5_EXTRA_OFFSETS,
            *speccheck.CARRYOVER_V6_EXTRA_OFFSETS,
            *speccheck.CARRYOVER_REMAINS_OPT_HOOK_KEYS,
        )
        self.assertEqual(tuple(co_order), expected_co_keys)
        self.assertEqual(s2_kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(br_kv["log_only"], "1")
        self.assertEqual(co_kv["log_only"], "1")

        off_keys = (
            speccheck.CARRYOVER_V4_OFFSETS + speccheck.CARRYOVER_V5_EXTRA_OFFSETS + speccheck.CARRYOVER_V6_EXTRA_OFFSETS
        )
        off_vals: dict[str, int] = {}
        for k in off_keys:
            val = speccheck.parse_hex(co_kv[k])
            self.assertIsNotNone(val, f"bad hex for {k}")
            if val is not None:
                off_vals[k] = val
        bound_errs: list[str] = []
        speccheck.check_carryover_offset_bounds(off_vals, speccheck.SCHEMA_CARRYOVER_V7, bound_errs)
        self.assertEqual(bound_errs, [])

    @staticmethod
    def _fixture_client_pe() -> tuple[speccheck.PEImage, bytes, str, dict[str, str]]:
        pe_bytes, _, br, _ = _build_fixture_pe_and_specs()
        pe_sha = hashlib.sha256(pe_bytes).hexdigest()
        _, br_kv, _ = speccheck.parse_spec_lines(br)
        with tempfile.TemporaryDirectory() as tmp:
            pe_path = Path(tmp) / "client.bin"
            pe_path.write_bytes(pe_bytes)
            pe = speccheck.PEImage(pe_path, expected_sha256=pe_sha)
        return pe, pe_bytes, pe_sha, br_kv

    def test_client_host_spec_optional_enable_graphics(self) -> None:
        pe, pe_bytes, pe_sha, br_kv = self._fixture_client_pe()
        base = (
            f"schema=1\nbuild={speccheck.EXPECTED_BUILD}\nfile_size={len(pe_bytes)}\n"
            f"file_sha256={pe_sha}\nimage_size={br_kv['image_size']}\nlog_only=1\n"
            "enable_bridge=1\nenable_held_ground=0\nenable_scars=0\n"
        )
        self.assertEqual(speccheck.verify_client_host_spec(pe, base, 1).errors, [])
        self.assertEqual(speccheck.verify_client_host_spec(pe, base + "enable_graphics=0\n", 1).errors, [])
        self.assertEqual(speccheck.verify_client_host_spec(pe, base + "enable_graphics=1\n", 1).errors, [])
        self.assertIn(
            "client_host.enable_graphics:flag_invalid",
            speccheck.verify_client_host_spec(pe, base + "enable_graphics=2\n", 1).errors,
        )
        self.assertIn(
            "client_host:key_order_or_set_mismatch",
            speccheck.verify_client_host_spec(pe, base + "unknown_flag=1\n", 1).errors,
        )
        self.assertEqual(speccheck.run_client_host_self_test(pe, base, 1), [])
        self.assertEqual(speccheck.run_client_host_self_test(pe, base + "enable_graphics=1\n", 1), [])

    def test_client_graphics_spec_verifier_and_self_test(self) -> None:
        pe, _, _, br_kv = self._fixture_client_pe()
        # All 9 hook RVAs point into the fixture's executable .text section (0x1000..).
        lines = [
            "schema=1",
            f"build={speccheck.EXPECTED_BUILD}",
            f"image_size={br_kv['image_size']}",
            "log_only=0",
            "trial_toggle_vk=0x0",
            "trial_cycle_ms=15000",
            "mv_proof=0",
        ]
        for i, name in enumerate(speccheck.CLIENT_GFX_HOOKS):
            rva = 0x1000 + i * 0x20
            pro = pe.read_rva(rva, 16, require_exec=True)
            assert pro is not None
            lines.extend([f"{name}_rva={hex(rva)}", f"{name}_patch_len=5", f"{name}_prologue={pro.hex()}"])
        for i, key in enumerate(speccheck.CLIENT_GFX_GLOBALS):
            lines.append(f"{key}={hex(0x2000 + i * 8)}")
        valid_offs = {
            "off_rt_resource": "0xa0",
            "off_rt_format": "0x144",
            "off_rt_state": "0x15c",
            "off_ctx_pso_dirty": "0x1",
            "off_ctx_pso_ps": "0x20",
            "off_ctx_sampler_dev": "0x12d8",
            "off_ctx_sampler_cpu": "0x1300",
            "off_ctx_sampler_gpu": "0x1308",
            "off_cb_ambient": "0x20",
            "off_cb_light0_diff": "0x40",
            "off_cb_sph_all": "0x60",
            "off_cb_sph_fill": "0x120",
            "off_cb_day_night": "0x200",
            "off_cb_near_far": "0x340",
            "off_cb_wet_params": "0x370",
            "off_cb_dirty": "0x398",
            "off_perdraw_view": "0x40",
            "off_perdraw_proj": "0x80",
            "off_perdraw_eye": "0x240",
        }
        for key in speccheck.CLIENT_GFX_OFFSETS:
            lines.append(f"{key}={valid_offs[key]}")
        lines.append("tonemap_ps_md5=" + "a0" * 16)
        lines.append("tempchromaluma_ps_md5=" + "31" * 16)
        lines.append("ssao_ps_md5=" + "be" * 16)
        lines.append("shadow_mask_ps_md5=" + "74" * 16)
        lines.append("dir_light_shadow_ps_md5=" + "80" * 16)
        gfx_text = "\n".join(lines) + "\n"

        rep = speccheck.verify_client_graphics_spec(pe, gfx_text, 0)
        self.assertEqual(rep.errors, [])
        self.assertEqual(len(rep.prologue_verified), len(speccheck.CLIENT_GFX_HOOKS))
        self.assertEqual(speccheck.run_client_gfx_self_test(pe, gfx_text, 0), [])
        bad_digest = gfx_text.replace("a0" * 16, "zz" * 16)
        self.assertIn(
            "client_gfx.tonemap_ps_md5:digest_invalid",
            speccheck.verify_client_graphics_spec(pe, bad_digest, 0).errors,
        )
        bad_ssao = gfx_text.replace("be" * 16, "zz" * 16)
        self.assertIn(
            "client_gfx.ssao_ps_md5:digest_invalid",
            speccheck.verify_client_graphics_spec(pe, bad_ssao, 0).errors,
        )
        bad_shadow = gfx_text.replace("74" * 16, "zz" * 16)
        self.assertIn(
            "client_gfx.shadow_mask_ps_md5:digest_invalid",
            speccheck.verify_client_graphics_spec(pe, bad_shadow, 0).errors,
        )
        bad_dir_light = gfx_text.replace("80" * 16, "zz" * 16)
        self.assertIn(
            "client_gfx.dir_light_shadow_ps_md5:digest_invalid",
            speccheck.verify_client_graphics_spec(pe, bad_dir_light, 0).errors,
        )
        bad_slice = gfx_text.replace("off_cb_sph_fill=0x120", "off_cb_sph_fill=0x130")
        self.assertIn(
            "client_gfx.off_cb_sph_fill:outside_backup_light_slice",
            speccheck.verify_client_graphics_spec(pe, bad_slice, 0).errors,
        )
        bad_dry_cycle = gfx_text.replace("log_only=0", "log_only=1")
        self.assertIn(
            "client_gfx:trial_cycle_requires_live",
            speccheck.verify_client_graphics_spec(pe, bad_dry_cycle, 1).errors,
        )
        bad_both = gfx_text.replace("trial_toggle_vk=0x0", "trial_toggle_vk=0x91")
        self.assertIn(
            "client_gfx:simultaneous_trial_switches",
            speccheck.verify_client_graphics_spec(pe, bad_both, 0).errors,
        )
        bad_mv_val = gfx_text.replace("mv_proof=0", "mv_proof=2")
        self.assertIn(
            "client_gfx.mv_proof:invalid",
            speccheck.verify_client_graphics_spec(pe, bad_mv_val, 0).errors,
        )
        bad_dry_mv = gfx_text.replace("log_only=0", "log_only=1").replace("trial_cycle_ms=15000", "trial_cycle_ms=0")
        bad_dry_mv = bad_dry_mv.replace("mv_proof=0", "mv_proof=1")
        self.assertIn(
            "client_gfx:mv_proof_requires_live",
            speccheck.verify_client_graphics_spec(pe, bad_dry_mv, 1).errors,
        )

    def test_client_graphics_pin_order_and_unsupported_combinations(self) -> None:
        # Valid canonical combinations select exact pin orders; unsupported combinations fail closed.
        self.assertEqual(
            speccheck.select_pin_order(speccheck.ClientPinFlags()),
            (speccheck.STEP4_PIN_ORDER, None),
        )
        self.assertEqual(
            speccheck.select_pin_order(speccheck.ClientPinFlags(include_client=True, bridge_enabled=True)),
            (speccheck.CLIENT_BASELINE_PIN_ORDER, None),
        )
        self.assertEqual(
            speccheck.select_pin_order(
                speccheck.ClientPinFlags(include_client=True, bridge_enabled=True, hg_enabled=True)
            ),
            (speccheck.CLIENT_HELD_GROUND_PIN_ORDER, None),
        )
        self.assertEqual(
            speccheck.select_pin_order(speccheck.ClientPinFlags(include_client=True, gfx_enabled=True)),
            (speccheck.CLIENT_GRAPHICS_PAIR_PIN_ORDER, None),
        )
        for bad_flags in (
            speccheck.ClientPinFlags(include_client=True, bridge_enabled=True, gfx_enabled=True),
            speccheck.ClientPinFlags(include_client=True, hg_enabled=True, gfx_enabled=True),
            speccheck.ClientPinFlags(include_client=True, bridge_enabled=True, hg_enabled=True, gfx_enabled=True),
            speccheck.ClientPinFlags(include_client=True, hg_enabled=True),
            speccheck.ClientPinFlags(include_client=True, scars_enabled=True),
            speccheck.ClientPinFlags(include_client=True),
        ):
            order, err = speccheck.select_pin_order(bad_flags)
            self.assertIsNone(order)
            self.assertEqual(err, "pin:unsupported_client_slot_combination")

        with tempfile.TemporaryDirectory() as tmp:
            bundle = Path(tmp) / "bundle"
            (bundle / "tgwv2_modules").mkdir(parents=True)
            for rel in speccheck.CLIENT_GRAPHICS_PAIR_PIN_ORDER:
                fp = bundle / rel
                fp.parent.mkdir(parents=True, exist_ok=True)
                fp.write_bytes(f"synthetic-gfx:{rel}\n".encode("ascii"))
            pin_lines = ["P243a " + ("0" * 64)]
            for rel in speccheck.CLIENT_GRAPHICS_PAIR_PIN_ORDER:
                dig = hashlib.sha256((bundle / rel).read_bytes()).hexdigest()
                pin_lines.append(f"{dig}  {rel}")
            pin_path = bundle / "pin"
            pin_path.write_bytes(("\n".join(pin_lines) + "\n").encode("ascii"))
            pin_path.chmod(0o400)

            gfx_flags = speccheck.ClientPinFlags(include_client=True, gfx_enabled=True)
            errs11, _ = speccheck.verify_pin_with_flags(bundle, "P243a", "0" * 64, gfx_flags)
            self.assertEqual(errs11, [])
            combo_flags = speccheck.ClientPinFlags(include_client=True, hg_enabled=True, gfx_enabled=True)
            errs_combo, _ = speccheck.verify_pin_with_flags(bundle, "P243a", "0" * 64, combo_flags)
            self.assertEqual(errs_combo, ["pin:unsupported_client_slot_combination"])
            (bundle / "tgwv2_modules/TGWV2_ClientGraphics.dll").write_bytes(b"tampered\n")
            errs_bad, _ = speccheck.verify_pin_with_flags(bundle, "P243a", "0" * 64, gfx_flags)
            self.assertIn("pin:tgwv2_modules/TGWV2_ClientGraphics.dll:sha256_mismatch", errs_bad)

    def test_committed_client_graphics_spec_keys(self) -> None:
        spec_path = speccheck.DEFAULT_SPEC_DIR / "client_graphics.spec"
        text = spec_path.read_text(encoding="ascii")
        order, kv, errs = speccheck.parse_spec_lines(text)
        self.assertEqual(errs, [])
        hook_keys = tuple(
            k for name in speccheck.CLIENT_GFX_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue")
        )
        expected = (
            "schema",
            "build",
            "image_size",
            "log_only",
            "trial_toggle_vk",
            "trial_cycle_ms",
            "mv_proof",
            *hook_keys,
            *speccheck.CLIENT_GFX_GLOBALS,
            *speccheck.CLIENT_GFX_OFFSETS,
            *speccheck.CLIENT_GFX_DIGESTS,
        )
        self.assertEqual(tuple(order), expected)
        self.assertEqual(kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(kv["log_only"], "1")
        self.assertEqual(kv["trial_toggle_vk"], "0x0")
        self.assertEqual(kv["trial_cycle_ms"], "0")
        self.assertEqual(kv["mv_proof"], "0")
        self.assertEqual(len(speccheck.CLIENT_GRAPHICS_PAIR_PIN_ORDER), 11)

    def test_client_scars_spec_pin_orders_and_self_test(self) -> None:
        pe, pe_bytes, _, br_kv = self._fixture_client_pe()
        # Embed `mov eax, [r13+0x2c]` in blob_spawn and `comiss xmm6, [rbx+0x548]` in rigid_body_init_timers.
        raw = bytearray(pe_bytes)
        text_vaddr = 0x1000
        text_rptr = next(rptr for vaddr, _span, rptr, _rsize, _chars in pe._sections if vaddr == text_vaddr)
        raw[text_rptr + 0x10 : text_rptr + 0x14] = b"\x41\x8b\x45\x2c"
        raw[text_rptr + 0x70 : text_rptr + 0x77] = b"\x0f\x2f\xb3\x48\x05\x00\x00"
        patched_bytes = bytes(raw)
        patched_sha = hashlib.sha256(patched_bytes).hexdigest()
        with tempfile.TemporaryDirectory() as tmp:
            pe_path = Path(tmp) / "client_scars.bin"
            pe_path.write_bytes(patched_bytes)
            pe = speccheck.PEImage(pe_path, expected_sha256=patched_sha)
        lines = [
            "schema=2",
            f"build={speccheck.EXPECTED_BUILD}",
            f"image_size={br_kv['image_size']}",
            "log_only=1",
        ]
        for i, name in enumerate(speccheck.CLIENT_SCARS_HOOKS):
            rva = 0x1000 + i * 0x20
            pro = pe.read_rva(rva, 16, require_exec=True)
            assert pro is not None
            lines.extend([f"{name}_rva={hex(rva)}", f"{name}_patch_len=5", f"{name}_prologue={pro.hex()}"])
        lines.extend(
            [
                "off_blob_str_len=0x10",
                "off_blob_str_cap=0x18",
                "off_blob_fade_out=0x2c",
                "blob_struct_size=0x38",
                "off_rb_lifetime=0x548",
            ]
        )
        scars_text = "\n".join(lines) + "\n"
        rep = speccheck.verify_client_scars_spec(pe, scars_text, 1)
        self.assertEqual(rep.errors, [])
        self.assertIn("off_blob_fade_out", rep.code_derived)
        self.assertIn("off_rb_lifetime", rep.code_derived)
        self.assertEqual(len(rep.prologue_verified), len(speccheck.CLIENT_SCARS_HOOKS))
        self.assertEqual(speccheck.run_client_scars_self_test(pe, scars_text, 1), [])
        bad_off = scars_text.replace("off_blob_fade_out=0x2c", "off_blob_fade_out=0x2d")
        self.assertIn(
            "client_scars:blob_offsets_invalid",
            speccheck.verify_client_scars_spec(pe, bad_off, 1).errors,
        )
        bad_derived = scars_text.replace("off_blob_fade_out=0x2c", "off_blob_fade_out=0x30")
        self.assertIn(
            "client_scars.off_blob_fade_out:code_derivation_mismatch",
            speccheck.verify_client_scars_spec(pe, bad_derived, 1).errors,
        )
        bad_rb = scars_text.replace("off_rb_lifetime=0x548", "off_rb_lifetime=0x54c")
        self.assertIn(
            "client_scars.off_rb_lifetime:code_derivation_mismatch",
            speccheck.verify_client_scars_spec(pe, bad_rb, 1).errors,
        )

        self.assertEqual(
            speccheck.select_pin_order(
                speccheck.ClientPinFlags(include_client=True, bridge_enabled=True, scars_enabled=True)
            ),
            (speccheck.CLIENT_SCARS_PIN_ORDER, None),
        )
        self.assertEqual(
            speccheck.select_pin_order(
                speccheck.ClientPinFlags(include_client=True, bridge_enabled=True, hg_enabled=True, scars_enabled=True)
            ),
            (speccheck.CLIENT_HG_SCARS_PIN_ORDER, None),
        )

    def test_committed_client_scars_spec_keys(self) -> None:
        spec_path = speccheck.DEFAULT_SPEC_DIR / "client_scars.spec"
        text = spec_path.read_text(encoding="ascii")
        order, kv, errs = speccheck.parse_spec_lines(text)
        self.assertEqual(errs, [])
        hook_keys = tuple(
            k for name in speccheck.CLIENT_SCARS_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue")
        )
        expected = ("schema", "build", "image_size", "log_only", *hook_keys, *speccheck.CLIENT_SCARS_OFFSETS)
        self.assertEqual(tuple(order), expected)
        self.assertEqual(kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(kv["log_only"], "1")
        self.assertEqual(len(speccheck.CLIENT_SCARS_PIN_ORDER), 12)
        self.assertEqual(len(speccheck.CLIENT_HG_SCARS_PIN_ORDER), 14)

    def test_carryover_optional_remains_lifetime_hook(self) -> None:
        pe_bytes, _, _, co = _build_fixture_pe_and_specs()
        with tempfile.TemporaryDirectory() as tmp:
            pe_path = Path(tmp) / "server.bin"
            pe_path.write_bytes(pe_bytes)
            pe = speccheck.PEImage(pe_path, expected_sha256=hashlib.sha256(pe_bytes).hexdigest())

            pro = pe.read_rva(0x1100, 16, require_exec=True)
            assert pro is not None
            co_with = (
                co
                + f"remains_lifetime_rva=0x1100\nremains_lifetime_patch_len=6\nremains_lifetime_prologue={pro.hex()}\n"
            )
            rep = speccheck.verify_carryover_spec(pe, co_with, speccheck.SCHEMA_CARRYOVER_V7, expected_log_only=1)
            self.assertEqual(rep.errors, [])
            self.assertEqual(rep.total_keys, 85)
            self.assertIn("remains_lifetime_rva", rep.prologue_verified)

            bad_partial = co + "remains_lifetime_rva=0x1100\nremains_lifetime_patch_len=6\n"
            self.assertIn(
                "carryover:key_order_or_set_mismatch",
                speccheck.verify_carryover_spec(pe, bad_partial, speccheck.SCHEMA_CARRYOVER_V7, 1).errors,
            )

            flipped = f"{(pro[0] ^ 0xFF):02x}{pro[1:].hex()}"
            bad_pro = co_with.replace(f"remains_lifetime_prologue={pro.hex()}", f"remains_lifetime_prologue={flipped}")
            self.assertIn(
                "carryover.remains_lifetime:prologue_mismatch",
                speccheck.verify_carryover_spec(pe, bad_pro, speccheck.SCHEMA_CARRYOVER_V7, 1).errors,
            )

        committed = (speccheck.DEFAULT_SPEC_DIR / "carryover.spec").read_text(encoding="ascii")
        order, kv, errs = speccheck.parse_spec_lines(committed)
        self.assertEqual(errs, [])
        self.assertEqual(len(order), 85)
        self.assertEqual(tuple(order[-3:]), speccheck.CARRYOVER_REMAINS_OPT_HOOK_KEYS)
        self.assertEqual(kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(kv["log_only"], "1")

    def test_ai_hooks_spec_verification_and_self_test(self) -> None:
        pe_bytes, _, _, _ = _build_fixture_pe_and_specs()
        raw = bytearray(pe_bytes)
        pe_tmp_sha = hashlib.sha256(pe_bytes).hexdigest()
        with tempfile.TemporaryDirectory() as tmp:
            p0 = Path(tmp) / "s0.bin"
            p0.write_bytes(pe_bytes)
            pe0 = speccheck.PEImage(p0, expected_sha256=pe_tmp_sha)
            text_rptr = next(rptr for vaddr, _span, rptr, _rsize, _chars in pe0._sections if vaddr == TEXT_RVA)
            # Plant a 9-byte `test rcx, rcx; je +0x10` prologue for relocated order_target_obj check.
            rel_hook_idx = 3
            rel_hook_off = rel_hook_idx * 0x20
            raw[text_rptr + rel_hook_off : text_rptr + rel_hook_off + 9] = b"\x48\x85\xc9\x0f\x84" + struct.pack(
                "<i", 0x10
            )
            patched = bytes(raw)
            patched_sha = hashlib.sha256(patched).hexdigest()
            p1 = Path(tmp) / "s1.bin"
            p1.write_bytes(patched)
            pe = speccheck.PEImage(p1, expected_sha256=patched_sha)

        lines = [
            "schema=1",
            f"build={speccheck.EXPECTED_BUILD}",
            f"image_size={hex(pe.image_size)}",
            "log_only=1",
        ]
        for i, name in enumerate(speccheck.AI_HOOKS_HOOKS):
            rva = TEXT_RVA + i * 0x20
            pro = pe.read_rva(rva, 16, require_exec=True)
            assert pro is not None
            plen = 9 if i == rel_hook_idx else 5
            lines.extend([f"{name}_rva={hex(rva)}", f"{name}_patch_len={plen}", f"{name}_prologue={pro.hex()}"])
        for i, key in enumerate(speccheck.AI_HOOKS_HELPERS):
            rva = 0x1400 + i * 0x20
            pro = pe.read_rva(rva, 12, require_exec=True)
            assert pro is not None
            lines.append(f"{key}={hex(rva)}:{pro.hex()}")
        for i, key in enumerate(speccheck.AI_HOOKS_ADDRS):
            lines.append(f"{key}={hex(0x2000 + i * 8)}")
        for key, val in (
            ("off_inst_obj_mgr", "0x98"),
            ("off_obj_mgr_find_vslot", "0x48"),
            ("off_inst_can_see_pos_vslot", "0x190"),
            ("off_go_id", "0x18"),
            ("off_go_flags", "0x48"),
            ("off_go_get_owner_vslot", "0xa8"),
            ("off_go_get_type_vslot", "0x10"),
            ("off_player_is_human", "0x12c"),
            ("off_comp_owner", "0x10"),
            ("off_pos_x", "0x160"),
            ("off_pos_y", "0x164"),
            ("off_dmg_cur_hp", "0x20"),
        ):
            lines.append(f"{key}={val}")
        ai_text = "\n".join(lines) + "\n"
        rep = speccheck.verify_ai_hooks_spec(pe, ai_text, 1)
        self.assertEqual(rep.errors, [])
        self.assertEqual(len(rep.prologue_verified), len(speccheck.AI_HOOKS_HOOKS) + len(speccheck.AI_HOOKS_HELPERS))
        self.assertEqual(speccheck.run_ai_hooks_self_test(pe, ai_text, 1), [])

        bad_align = ai_text.replace("off_inst_obj_mgr=0x98", "off_inst_obj_mgr=0x94")
        self.assertIn(
            "ai_hooks.off_inst_obj_mgr:align8_invalid",
            speccheck.verify_ai_hooks_spec(pe, bad_align, 1).errors,
        )
        bad_plen = ai_text.replace("order_object_patch_len=5", "order_object_patch_len=10")
        self.assertIn(
            "ai_hooks.order_object:patch_len_invalid",
            speccheck.verify_ai_hooks_spec(pe, bad_plen, 1).errors,
        )
        with tempfile.TemporaryDirectory() as tmp_dir:
            mods_dir = Path(tmp_dir)
            (mods_dir / "ai_hooks.spec").write_text(ai_text.replace("log_only=1", "log_only=0"), encoding="ascii")
            summaries: list[str] = []
            ai_errs, ai_lo = speccheck._verify_optional_ai_hooks(pe, mods_dir, None, summaries)
            self.assertEqual(ai_errs, [])
            self.assertEqual(ai_lo, 0)
            self.assertIn(
                "ai_hooks:log_only_mismatch",
                speccheck.verify_ai_hooks_spec(pe, ai_text.replace("log_only=1", "log_only=0"), 1).errors,
            )

    def test_committed_ai_hooks_spec_keys(self) -> None:
        spec_path = speccheck.DEFAULT_SPEC_DIR / "ai_hooks.spec"
        text = spec_path.read_text(encoding="ascii")
        order, kv, errs = speccheck.parse_spec_lines(text)
        self.assertEqual(errs, [])
        hook_keys = tuple(
            k for name in speccheck.AI_HOOKS_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue")
        )
        expected = (
            "schema",
            "build",
            "image_size",
            "log_only",
            *hook_keys,
            *speccheck.AI_HOOKS_HELPERS,
            *speccheck.AI_HOOKS_ADDRS,
            *speccheck.AI_HOOKS_OFFSETS,
        )
        self.assertEqual(tuple(order), expected)
        self.assertEqual(kv["build"], speccheck.EXPECTED_BUILD)
        self.assertEqual(kv["log_only"], "1")


if __name__ == "__main__":
    unittest.main()
