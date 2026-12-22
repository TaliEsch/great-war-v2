"""Offline unit tests for tools/engine/speccheck.py using synthetic PE64 images."""

from __future__ import annotations

import hashlib
import struct
import tempfile
import unittest
from pathlib import Path

from tools.engine import speccheck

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

    ls_off, gtc_off, def_off, init_off, val_off = 0x200, 0x300, 0x320, 0x380, 0x400
    ls_rva_s, ls_hex = put_fn(ls_off, b"\x48\x89\x5c\x24\x10\x55\x56\x57\x48\x83\xec\x30\x48\x8b\xf1\x90")
    ret_tr_rva = _put_call(text, 0x240, ls_off)
    gtc_rva_s, gtc_hex = put_fn(gtc_off, b"\x48\x8b\x41\x10\x0f\xb7\xd2\xc3")
    def_rva_s, def_hex = put_fn(def_off, b"\x53\x48\x83\xec\x20\x33\xc0\x48")
    text[def_off + 0x10 : def_off + 0x15] = b"\x48\x83\xc1\x40\xe8"
    init_rva_s, init_hex = put_fn(init_off, b"\x48\x89\x5c\x24\x08\x57\x48\x83")
    text[init_off + 0x10 : init_off + 0x14] = b"\x48\x8d\x4b\x40"
    val_rva_s, val_hex = put_fn(val_off, b"\x48\x89\x5c\x24\x08\x55\x56\x57")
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
        "fn_validate_place": f"{val_rva_s}:{val_hex}",
    }
    addr_map = {
        "rva_comp_id_structure": hex(rva_comp_struct),
        "rva_comp_id_trench": hex(rva_comp_trench),
        "rva_ret_tactical_return": hex(ret_tr_rva),
        "rva_rtti_player": hex(ply_rtti_rva),
        "rva_type_comp_id_struct": hex(rva_type_struct),
        "rva_type_comp_id_snap": hex(rva_type_snap),
    }
    off_map = {
        "off_snap_required": "0x50",
        "off_place_ent_set": "0x40",
        "off_place_ent_size": "0x14c8",
        "off_place_flags": "0x5320",
    }
    carry_lines = [
        "schema=5",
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
        *[
            f"{k}={helper_map.get(k, f'{gtc_rva_s}:{gtc_hex}')}"
            for k in (speccheck.CARRYOVER_V4_HELPERS + speccheck.CARRYOVER_V5_EXTRA_HELPERS)
        ],
        *[
            f"{k}={addr_map.get(k, hex(DATA_RVA + 0x80))}"
            for k in (speccheck.CARRYOVER_V4_ADDRS + speccheck.CARRYOVER_V5_EXTRA_ADDRS)
        ],
        *[
            f"{k}={off_map.get(k, '0x18')}"
            for k in (speccheck.CARRYOVER_V4_OFFSETS + speccheck.CARRYOVER_V5_EXTRA_OFFSETS)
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
            rc = speccheck.verify_carryover_spec(pe, co, speccheck.SCHEMA_CARRYOVER_V5, expected_log_only=1)

            self.assertEqual(r2.errors, [])
            self.assertEqual(rb.errors, [])
            self.assertEqual(rc.errors, [])
            self.assertEqual(len(r2.code_derived), len(speccheck.STEP2_CALL_SITE_RVAS))
            self.assertIn("rva_rtti_player", rc.code_derived)
            self.assertIn("off_snap_required", rc.code_derived)
            self.assertIn("off_place_ent_set", rc.code_derived)
            self.assertIn("off_place_ent_size", rc.code_derived)
            self.assertIn("off_place_flags", rc.code_derived)
            self.assertTrue(rc.unproven_bounds_only)
            self.assertEqual(speccheck.run_self_test(pe, co, speccheck.SCHEMA_CARRYOVER_V5, 1), [])

            # Mutating a derived RTTI entry must fail with code_derivation_mismatch.
            bad_rtti = speccheck._mutate_line(co, "rva_rtti_player", "derived")
            rc_bad = speccheck.verify_carryover_spec(pe, bad_rtti, speccheck.SCHEMA_CARRYOVER_V5, 1)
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
                speccheck.verify_carryover_spec(pe, co_unaligned, speccheck.SCHEMA_CARRYOVER_V5, 1).errors,
            )

            co_bad_flags = co.replace("off_place_flags=0x5320", "off_place_flags=0x5324")
            self.assertIn(
                "carryover:place_flags_bounds_invalid",
                speccheck.verify_carryover_spec(pe, co_bad_flags, speccheck.SCHEMA_CARRYOVER_V5, 1).errors,
            )


if __name__ == "__main__":
    unittest.main()
