#!/usr/bin/python3 -I
"""Read-only spec verifier for Deep Front Step 2-4 DLL staging.

Verifies hook/helper/API prologues, code/RTTI/call-target derived data RVAs and
struct offsets, headers, and optional staging pins across step2.spec,
bridge.spec, and carryover.spec against the SHA-256 pinned build 17044257
server binary.

Any data RVA or struct offset that is only bounds-checked rather than derived
from code or RTTI is explicitly reported under unproven_bounds_only instead of
being rolled into a code-verified count. Output emits only PASS/FAIL, key
names, counts, and SHA-256 digests (zero raw bytes, RVAs, or offsets).
"""

from __future__ import annotations

import argparse
import hashlib
import os
import re
import stat
import struct
from dataclasses import dataclass, field
from pathlib import Path

EXPECTED_BUILD = "17044257"
EXPECTED_SERVER_SHA256 = "7e3d2db716af0686eed5e4257ec98870e282d5ca3940692d3fc6eb8cb0903c60"
DEFAULT_SPEC_DIR = Path(__file__).resolve().parents[2] / "engine" / "specs"
MAX_CLIENT_HOST_BYTES = 1024
CLIENT_HOST_KEYS = (
    "schema",
    "build",
    "file_size",
    "file_sha256",
    "image_size",
    "log_only",
    "enable_bridge",
    "enable_held_ground",
    "enable_scars",
)

CLIENT_HOST_KEYS_WITH_GRAPHICS = (
    *CLIENT_HOST_KEYS,
    "enable_graphics",
)

IMAGE_SCN_MEM_EXECUTE = 0x20000000
PE_MAGIC_PE32PLUS = 0x20B
PE_HEADER_MIN_BYTES = 0x100
PE_LFANEW_OFFSET = 0x3C
PE_SIGNATURE_SIZE = 24
PE_SECTION_HEADER_SIZE = 40
PE_IMAGE_SIZE_OFFSET = 56
PE_IMAGE_BASE_OFFSET = 24

MIN_HOOK_PROLOGUE_BYTES = 16
MIN_API_PROLOGUE_BYTES = 8
MAX_PROLOGUE_BYTES = 32
MIN_PATCH_LEN = 5
MAX_PATCH_LEN = 8
MAX_STEP2_BYTES = 2048
MAX_BRIDGE_BYTES = 4096
MAX_CARRYOVER_BYTES = 8192
MAX_OFFSET_BOUND = 0x10000
MAX_BRIDGE_OFFSET = 0x1000
MAX_VSLOT_OFFSET = 0x400
PTR_ALIGN = 8
WORD_ALIGN = 4
MIN_PLACE_ENT_SET = 0x38
MIN_PLACE_ENT_SET_SPAN = 0x60
PLACE_SLOT_COUNT = 4
PLACE_SLOT_OBJ_OFF = 0x10
STEP2_REG_MIN = 0x40
STEP2_REG_MAX = 0x1000
STEP2_INST_MIN = 0x40
STEP2_INST_MAX = 0x4000
STEP2_MGR_MIN = 0x20
STEP2_MGR_MAX = 0x1000
STEP2_STRIDE_MIN = 4
STEP2_STRIDE_MAX = 0x400
STEP2_MAP_IS_NIL_LIMIT = 0x40
STEP2_MAP_KV_MAX = 0x3C
CARRYOVER_ALIGN8_OFFSETS = (
    "off_inst_obj_mgr",
    "off_obj_mgr_find_vslot",
    "off_dmg_sec_vt",
    "off_trench_occ_vec",
    "off_trench_sec_vt",
    "off_inst_settings",
    "off_settings_strategic",
    "off_go_flags",
    "off_go_get_owner_vslot",
    "off_player_get_grid_vslot",
    "off_go_get_type_vslot",
    "off_place_ent_set",
    "off_place_ent_size",
    "off_comp_owner",
)
CARRYOVER_ALIGN4_OFFSETS = (
    "off_dmg_cur_hp",
    "off_dmg_max_hp",
    "off_dmg_ctx_flags",
    "off_go_id",
    "off_place_flags",
    "off_pos_x",
    "off_pos_y",
    "off_place_x",
    "off_place_y",
    "off_place_reason",
)
CARRYOVER_UPPER_LIMITS: dict[str, int] = {
    "off_inst_obj_mgr": 0x1000,
    "off_obj_mgr_find_vslot": 0x400,
    "off_dmg_cur_hp": 0x400,
    "off_dmg_max_hp": 0x400,
    "off_dmg_sec_vt": 0x400,
    "off_dmg_ctx_flags": 0x60,
    "off_trench_occ_vec": 0x400,
    "off_trench_sec_vt": 0x2000,
    "off_inst_settings": 0x1000,
    "off_settings_strategic": 0x2000,
    "off_go_id": 0x200,
    "off_go_flags": 0x200,
    "off_go_get_owner_vslot": 0x400,
    "off_player_get_grid_vslot": 0x400,
    "off_go_get_type_vslot": 0x400,
    "off_snap_required": 0x400,
    "off_place_ent_set": 0x400,
    "off_place_ent_size": 0x4001,
    "off_place_flags": 0x10001,
    "off_comp_owner": 0x100,
    "off_pos_x": 0x400,
    "off_pos_y": 0x400,
    "off_place_x": 0x40,
    "off_place_y": 0x40,
    "off_place_reason": 0x100,
}
CALL_REL32_OPCODE = 0xE8
CALL_REL32_SIZE = 5
MOV_REG_MEM_OPCODE = 0x8B
MODRM_RIP_DISP32 = 0x05
PAIR_LEN = 2
MIN_VALIDATE_COMP_CALLS = 2
RTTI_PLAYER_NAME = b"PlayerBaseClass"
RTTI_OBJECT_NAME = b"ObjectClass"
VALIDATE_SCAN_BYTES = 0xC00
ENT_DEFAULT_SCAN_BYTES = 0x80
ENT_INIT_SCAN_BYTES = 0x80
PIN_REQUIRED_MODE = 0o400
SCHEMA_CARRYOVER_V4 = 4
SCHEMA_CARRYOVER_V5 = 5
SCHEMA_CARRYOVER_V6 = 6
SCHEMA_CARRYOVER_V7 = 7
MIN_PLACE_REASON_OFF = 0x18

STEP2_REQUIRED_KEYS = (
    "schema",
    "build",
    "patch_len",
    "prologue",
    "find_inst_prologue",
    "image_size",
    "hook_rva",
    "call_preview_rva",
    "call_bind_rva",
    "call_reverse_rva",
    "call_launch_rva",
    "call_autoresolve_rva",
    "obj_mgr_ptr_rva",
    "obj_mgr_find_slot",
    "comp_id_ptr_rva",
    "region_map_rva",
    "region_vt_rva",
    "region_vt2_rva",
    "inst_vt_rva",
    "inst_base_vt_rva",
    "off_go_type",
    "off_go_comps",
    "off_type_slots",
    "off_reg_size",
    "off_reg_type",
    "off_reg_owner",
    "off_reg_stars",
    "off_reg_max_stars",
    "off_reg_front_ages",
    "off_reg_battle_counts",
    "off_reg_vt2",
    "off_rtype_id",
    "off_rtype_fronts",
    "off_front_stride",
    "off_map_is_nil",
    "off_map_key",
    "off_map_val",
    "off_inst_size",
    "off_inst_name",
    "off_inst_crc",
    "off_inst_strategic",
    "find_inst_rva",
    "inst_mgr_rva",
    "inst_mgr_vt_rva",
    "off_mgr_size",
    "off_mgr_head",
    "off_mgr_count",
)
STEP2_CALL_SITE_RVAS = (
    "call_preview_rva",
    "call_bind_rva",
    "call_reverse_rva",
    "call_launch_rva",
    "call_autoresolve_rva",
)
STEP2_DATA_RVAS = (
    "obj_mgr_ptr_rva",
    "comp_id_ptr_rva",
    "region_map_rva",
    "region_vt_rva",
    "region_vt2_rva",
    "inst_vt_rva",
    "inst_base_vt_rva",
    "inst_mgr_rva",
    "inst_mgr_vt_rva",
)

BRIDGE_API_NAMES = (
    "gettop",
    "settop",
    "pushvalue",
    "remove",
    "checkstack",
    "type",
    "toboolean",
    "tointeger",
    "tonumber",
    "tolstring",
    "pushnil",
    "pushboolean",
    "pushinteger",
    "pushnumber",
    "pushlstring",
    "pushstring",
    "pushcclosure",
    "pushlightuserdata",
    "createtable",
    "getfield",
    "setfield",
    "rawgeti",
    "rawseti",
    "getmetatable",
    "setmetatable",
    "pcall",
    "next",
    "objlen",
)
BRIDGE_API_KEYS = tuple(f"api_{name}" for name in BRIDGE_API_NAMES)
BRIDGE_KEYS = (
    "schema",
    "build",
    "image_size",
    "log_only",
    "off_managed_script",
    "off_script_state",
    "call_global_rva",
    "call_global_patch_len",
    "call_global_prologue",
    "lua_close_rva",
    "lua_close_patch_len",
    "lua_close_prologue",
    *BRIDGE_API_KEYS,
)

CARRYOVER_HOOK_KEYS = (
    "recreate_rva",
    "recreate_patch_len",
    "recreate_prologue",
    "cache_data_rva",
    "cache_data_patch_len",
    "cache_data_prologue",
    "load_save_rva",
    "load_save_patch_len",
    "load_save_prologue",
)
CARRYOVER_V6_EXTRA_HOOK_KEYS = (
    "sell_structure_rva",
    "sell_structure_patch_len",
    "sell_structure_prologue",
    "upgrade_structure_rva",
    "upgrade_structure_patch_len",
    "upgrade_structure_prologue",
    "validate_place_rva",
    "validate_place_patch_len",
    "validate_place_prologue",
)
CARRYOVER_REMAINS_OPT_HOOK_KEYS = (
    "remains_lifetime_rva",
    "remains_lifetime_patch_len",
    "remains_lifetime_prologue",
)
CARRYOVER_V4_HELPERS = (
    "fn_get_current_instance",
    "fn_get_comp_by_type_id",
    "fn_apply_damage",
    "fn_damage_ctx_ctor",
    "fn_damage_ctx_dtor",
    "fn_sell_structure",
    "fn_get_connector_points",
    "fn_get_adjacent_edges",
    "fn_get_object_on_edge",
    "fn_engine_free",
)
CARRYOVER_V5_EXTRA_HELPERS = (
    "fn_get_object_type",
    "fn_get_type_comp",
    "fn_place_ent_default",
    "fn_place_ent_init",
    "fn_place_ent_dtor",
    "fn_find_snap",
    "fn_validate_place",
    "fn_engine_alloc",
    "fn_set_clear",
)
CARRYOVER_V6_HELPERS = tuple(
    k
    for k in (CARRYOVER_V4_HELPERS + CARRYOVER_V5_EXTRA_HELPERS)
    if k not in {"fn_sell_structure", "fn_validate_place"}
)
CARRYOVER_V7_EXTRA_HELPERS = ("fn_get_terrain_region_bits",)
CARRYOVER_V7_HELPERS = CARRYOVER_V6_HELPERS + CARRYOVER_V7_EXTRA_HELPERS
CARRYOVER_V4_ADDRS = (
    "rva_tactical_region_id",
    "rva_comp_id_damageable",
    "rva_comp_id_trench",
    "rva_comp_id_structure",
    "rva_vt_dmg_primary",
    "rva_vt_dmg_secondary",
    "rva_vt_trench_primary",
    "rva_vt_trench_secondary",
    "rva_ret_tactical_return",
)
CARRYOVER_V5_EXTRA_ADDRS = (
    "rva_rtti_player",
    "rva_type_comp_id_struct",
    "rva_type_comp_id_snap",
)
CARRYOVER_V6_EXTRA_ADDRS = (
    "rva_comp_id_position",
    "rva_ret_sell_setup_occ",
    "rva_ret_build_impl",
    "rva_ret_build_ai",
    "rva_ret_build_alt",
)
CARRYOVER_RET_EXEC_ADDRS = frozenset(
    {
        "rva_ret_tactical_return",
        "rva_ret_sell_setup_occ",
        "rva_ret_build_impl",
        "rva_ret_build_ai",
        "rva_ret_build_alt",
    }
)
CARRYOVER_V4_OFFSETS = (
    "off_inst_obj_mgr",
    "off_obj_mgr_find_vslot",
    "off_dmg_cur_hp",
    "off_dmg_max_hp",
    "off_dmg_sec_vt",
    "off_dmg_ctx_flags",
    "off_trench_occ_vec",
    "off_trench_sec_vt",
    "off_inst_settings",
    "off_settings_strategic",
    "off_go_id",
    "off_go_flags",
    "off_go_get_owner_vslot",
    "off_player_get_grid_vslot",
)
CARRYOVER_V5_EXTRA_OFFSETS = (
    "off_go_get_type_vslot",
    "off_snap_required",
    "off_place_ent_set",
    "off_place_ent_size",
    "off_place_flags",
)
CARRYOVER_V6_EXTRA_OFFSETS = (
    "off_comp_owner",
    "off_pos_x",
    "off_pos_y",
    "off_place_x",
    "off_place_y",
    "off_place_reason",
)

STEP4_PIN_ORDER = (
    "tgwv2_modules/TGWV2Host.dll",
    "tgwv2_modules/TGWV2_DeepFront.dll",
    "tgwv2_modules/TGWV2_LuaBridge.dll",
    "tgwv2_modules/step2.spec",
    "tgwv2_modules/step2.maps",
    "tgwv2_modules/bridge.spec",
    "tgwv2_modules/carryover.spec",
    "version.dll",
)

CLIENT_BASELINE_PIN_ORDER = (
    *STEP4_PIN_ORDER,
    "tgwv2_modules/client_host.spec",
    "tgwv2_modules/client_bridge.spec",
)

CLIENT_HELD_GROUND_PIN_ORDER = (
    *CLIENT_BASELINE_PIN_ORDER,
    "tgwv2_modules/TGWV2_ClientHeldGround.dll",
    "tgwv2_modules/client_held_ground.spec",
)

CLIENT_SCARS_PIN_ORDER = (
    *CLIENT_BASELINE_PIN_ORDER,
    "tgwv2_modules/TGWV2_ClientScars.dll",
    "tgwv2_modules/client_scars.spec",
)

CLIENT_HG_SCARS_PIN_ORDER = (
    *CLIENT_HELD_GROUND_PIN_ORDER,
    "tgwv2_modules/TGWV2_ClientScars.dll",
    "tgwv2_modules/client_scars.spec",
)

CLIENT_GRAPHICS_PAIR_PIN_ORDER = (
    *STEP4_PIN_ORDER,
    "tgwv2_modules/client_host.spec",
    "tgwv2_modules/TGWV2_ClientGraphics.dll",
    "tgwv2_modules/client_graphics.spec",
)

MAX_CLIENT_SCARS_BYTES = 2048
CLIENT_SCARS_MIN_STRUCT_SIZE = 0x30
CLIENT_SCARS_MAX_STRUCT_SIZE = 0x80
CLIENT_SCARS_SSO_THRESHOLD = 0x10
CLIENT_SCARS_MIN_RB_LIFETIME_OFF = 0x100
CLIENT_SCARS_MAX_RB_LIFETIME_OFF = 0x2000
CLIENT_SCARS_HOOKS = (
    "blob_spawn",
    "register_dead_body",
    "start_dead_body_fade",
    "rigid_body_init_timers",
)
CLIENT_SCARS_OFFSETS = (
    "off_blob_str_len",
    "off_blob_str_cap",
    "off_blob_fade_out",
    "blob_struct_size",
    "off_rb_lifetime",
)

MAX_AI_HOOKS_BYTES = 8192
AI_HOOKS_MAX_PATCH_LEN = 9
AI_HOOKS_HOOKS = (
    "order_object",
    "order_garrison",
    "order_ungarrison",
    "order_target_obj",
    "order_target_pos",
    "order_no_target",
    "set_formation",
    "retreat_company",
    "ability_target_obj",
    "ability_target_pos",
    "ability_no_target",
    "ability_lead_target",
    "create_structure",
    "call_reinforcement",
    "prebattle_arty",
    "strategic_event",
    "auto_acquire",
)
AI_HOOKS_HELPERS = (
    "fn_get_current_instance",
    "fn_get_comp_by_type_id",
    "fn_is_object_in_state",
    "fn_add_object_state",
    "fn_remove_object_state",
    "fn_set_ai_player_enabled",
)
AI_HOOKS_ADDRS = (
    "rva_rtti_player",
    "rva_rtti_ai_player",
    "rva_comp_id_position",
    "rva_comp_id_damageable",
)
AI_HOOKS_OFFSETS = (
    "off_inst_obj_mgr",
    "off_obj_mgr_find_vslot",
    "off_inst_can_see_pos_vslot",
    "off_go_id",
    "off_go_flags",
    "off_go_get_owner_vslot",
    "off_go_get_type_vslot",
    "off_player_is_human",
    "off_comp_owner",
    "off_pos_x",
    "off_pos_y",
    "off_dmg_cur_hp",
)
AI_HOOKS_ALIGN8 = {
    "off_inst_obj_mgr",
    "off_obj_mgr_find_vslot",
    "off_inst_can_see_pos_vslot",
    "off_go_flags",
    "off_go_get_owner_vslot",
    "off_go_get_type_vslot",
    "off_comp_owner",
}
AI_HOOKS_ALIGN4 = {"off_go_id", "off_pos_x", "off_pos_y", "off_dmg_cur_hp"}
AI_HOOKS_OFFSET_LIMITS = {
    "off_inst_obj_mgr": 0x1000,
    "off_obj_mgr_find_vslot": 0x400,
    "off_inst_can_see_pos_vslot": 0x400,
    "off_go_id": 0x200,
    "off_go_flags": 0x200,
    "off_go_get_owner_vslot": 0x400,
    "off_go_get_type_vslot": 0x400,
    "off_player_is_human": 0x400,
    "off_comp_owner": 0x100,
    "off_pos_x": 0x400,
    "off_pos_y": 0x400,
    "off_dmg_cur_hp": 0x400,
}

MAX_CLIENT_GFX_BYTES = 4096
CLIENT_GFX_MAX_OFFSET = 0x2000
CLIENT_GFX_MAX_VK = 0xFE
CLIENT_GFX_MIN_CYCLE_MS = 1000
CLIENT_GFX_MAX_CYCLE_MS = 60000
CLIENT_GFX_CB_SIZE = 0x390
CLIENT_GFX_LIGHT_SLICE_BYTES = 0x1C0
CLIENT_GFX_SPH_BYTES = 12 * 16
CLIENT_GFX_HOOKS = (
    "h01_init",
    "h02_resize",
    "h03_begin_frame",
    "h03b_end_frame",
    "h04_set_camera",
    "h05_perframe_cb",
    "h07_apply_pso",
    "h13_render_particles",
    "h15_page_flip",
)
CLIENT_GFX_GLOBALS = (
    "g_dx12_context_rva",
    "g_perframe_cb_rva",
    "g_perdraw_cb_rva",
    "g_sampler_handles_rva",
    "g_sampler_table_rva",
    "g_device_rva",
    "g_cmd_queue_rva",
    "g_frame_index_rva",
    "g_main_cmd_lists_rva",
    "g_rt_hdr_rva",
    "g_rt_normal_rva",
    "g_rt_depth_rva",
)
CLIENT_GFX_OFFSETS = (
    "off_rt_resource",
    "off_rt_format",
    "off_rt_state",
    "off_ctx_pso_dirty",
    "off_ctx_pso_ps",
    "off_ctx_sampler_dev",
    "off_ctx_sampler_cpu",
    "off_ctx_sampler_gpu",
    "off_cb_ambient",
    "off_cb_light0_diff",
    "off_cb_sph_all",
    "off_cb_sph_fill",
    "off_cb_day_night",
    "off_cb_near_far",
    "off_cb_wet_params",
    "off_cb_dirty",
    "off_perdraw_view",
    "off_perdraw_proj",
    "off_perdraw_eye",
)
CLIENT_GFX_DIGESTS = (
    "tonemap_ps_md5",
    "tempchromaluma_ps_md5",
    "ssao_ps_md5",
    "shadow_mask_ps_md5",
    "dir_light_shadow_ps_md5",
)

MAX_CLIENT_HG_BYTES = 4096
CLIENT_HG_MAX_OFFSET = 0x1000
CLIENT_HG_HOOKS = ("get_friendly_bits", "is_loc_in_mask")
CLIENT_HG_HELPERS = (
    "fn_get_current_instance",
    "fn_get_object_pos",
    "fn_get_terrain_region_bits",
    "fn_lua_is_object_in_state",
    "fn_lua_is_state_valid",
    "fn_lua_get_players",
    "fn_lua_is_player_human",
)
CLIENT_HG_ADDRS = (
    "rva_ret_grid_mask",
    "rva_ret_validate_place",
    "rva_ret_validate_chain",
    "rva_ret_place_region_check",
)
CLIENT_HG_OFFSETS = (
    "off_player_cp_owner_vslot",
    "off_cp_owner_tree_head",
    "off_inst_terrain_vslot",
    "off_inst_player_mgr_vslot",
    "off_pmgr_begin",
    "off_pmgr_end",
    "off_player_is_human",
    "off_obj_flags",
    "off_tree_left",
    "off_tree_parent",
    "off_tree_right",
    "off_tree_is_nil",
    "off_tree_obj",
)
CLIENT_HG_VSLOTS = ("off_player_cp_owner_vslot", "off_inst_terrain_vslot", "off_inst_player_mgr_vslot")

HEX_RE = re.compile(r"^0x[0-9a-f]{1,8}$")
PROLOGUE_RE = re.compile(r"^[0-9a-f]{16,64}$")


@dataclass
class SpecReport:
    """Structured per-spec verification report separating proven vs unproven entries."""

    errors: list[str] = field(default_factory=list)
    prologue_verified: list[str] = field(default_factory=list)
    code_derived: list[str] = field(default_factory=list)
    unproven_bounds_only: list[str] = field(default_factory=list)
    total_keys: int = 0
    log_only: int | None = None


class PEImage:
    """Minimal read-only PE64 parser for SHA-256 verification and RVA lookup."""

    def __init__(self, path: Path, *, expected_sha256: str | None = EXPECTED_SERVER_SHA256) -> None:
        raw = path.read_bytes()
        self.file_size = len(raw)
        self.sha256 = hashlib.sha256(raw).hexdigest()
        if expected_sha256 is not None and self.sha256 != expected_sha256:
            raise ValueError("server_binary_sha256_mismatch")
        if len(raw) < PE_HEADER_MIN_BYTES or raw[:2] != b"MZ":
            raise ValueError("invalid_pe_dos_header")
        pe_off = struct.unpack_from("<I", raw, PE_LFANEW_OFFSET)[0]
        if pe_off + PE_SIGNATURE_SIZE > len(raw) or raw[pe_off : pe_off + 4] != b"PE\0\0":
            raise ValueError("invalid_pe_signature")
        num_sec = struct.unpack_from("<H", raw, pe_off + 6)[0]
        opt_sz = struct.unpack_from("<H", raw, pe_off + 20)[0]
        opt_off = pe_off + PE_SIGNATURE_SIZE
        if opt_off + opt_sz > len(raw) or struct.unpack_from("<H", raw, opt_off)[0] != PE_MAGIC_PE32PLUS:
            raise ValueError("invalid_pe64_optional_header")
        self.image_base = struct.unpack_from("<Q", raw, opt_off + PE_IMAGE_BASE_OFFSET)[0]
        self.image_size = struct.unpack_from("<I", raw, opt_off + PE_IMAGE_SIZE_OFFSET)[0]
        self._raw = raw
        self._sections: list[tuple[int, int, int, int, int]] = []
        sec_off = opt_off + opt_sz
        for i in range(num_sec):
            off = sec_off + i * PE_SECTION_HEADER_SIZE
            vsize, vaddr, rsize, rptr = struct.unpack_from("<IIII", raw, off + 8)
            chars = struct.unpack_from("<I", raw, off + 36)[0]
            self._sections.append((vaddr, max(vsize, rsize), rptr, rsize, chars))

    def read_rva(self, rva: int, length: int, *, require_exec: bool = False) -> bytes | None:
        """Read bytes at RVA if fully backed by file data (and executable if requested)."""
        if rva <= 0 or length <= 0 or rva + length > self.image_size:
            return None
        for vaddr, _span, rptr, rsize, chars in self._sections:
            if vaddr <= rva and rva + length <= vaddr + rsize:
                if require_exec and not (chars & IMAGE_SCN_MEM_EXECUTE):
                    return None
                foff = rptr + (rva - vaddr)
                if foff + length <= len(self._raw):
                    return self._raw[foff : foff + length]
        return None

    def rva_in_image(self, rva: int, *, require_exec: bool = False) -> bool:
        """Return True if RVA lies inside any mapped section (or executable section)."""
        if rva <= 0 or rva >= self.image_size:
            return False
        for vaddr, span, _rptr, _rsize, chars in self._sections:
            if vaddr <= rva < vaddr + span:
                return (not require_exec) or bool(chars & IMAGE_SCN_MEM_EXECUTE)
        return False

    def read_cstr_va(self, va: int, max_len: int = 64) -> bytes | None:
        """Read a NUL-terminated ASCII string at virtual address va."""
        if va <= self.image_base:
            return None
        raw = self.read_rva(va - self.image_base, max_len, require_exec=False)
        if raw is None or b"\x00" not in raw:
            return None
        return raw.split(b"\x00", 1)[0]


def parse_spec_lines(text: str) -> tuple[list[str], dict[str, str], list[str]]:
    """Parse LF-only key=value spec text without duplicate keys."""
    errors: list[str] = []
    order: list[str] = []
    kv: dict[str, str] = {}
    if "\r" in text or not text.endswith("\n"):
        errors.append("non_lf_or_missing_trailing_newline")
    for idx, line in enumerate(text.splitlines(), 1):
        if "=" not in line:
            errors.append(f"line_{idx}_missing_equals")
            continue
        k, v = line.split("=", 1)
        if not k or k in kv:
            errors.append(f"line_{idx}_bad_or_duplicate_key")
            continue
        order.append(k)
        kv[k] = v
    return order, kv, errors


def parse_hex(val: str) -> int | None:
    """Parse a 0x-prefixed hexadecimal integer."""
    return int(val, 16) if HEX_RE.fullmatch(val) else None


def parse_dec(val: str) -> int | None:
    """Parse an unsigned decimal integer."""
    return int(val, 10) if val.isdigit() else None


@dataclass(frozen=True)
class CarryoverParsed:
    """Validated hook, helper, address, and offset values parsed from carryover.spec."""

    hooks: dict[str, int]
    helpers: dict[str, int]
    addrs: dict[str, int]
    offsets: dict[str, int]


def check_prologue(
    pe: PEImage,
    key: str,
    rva_hex: tuple[str, str],
    errors: list[str],
    min_bytes: int = MIN_HOOK_PROLOGUE_BYTES,
) -> int | None:
    """Verify exact machine-code prologue bytes at an executable RVA; return RVA on match."""
    rva_s, hex_s = rva_hex
    rva = parse_hex(rva_s)
    if rva is None:
        errors.append(f"{key}:bad_rva_format")
        return None
    if not PROLOGUE_RE.fullmatch(hex_s) or len(hex_s) % 2 != 0:
        errors.append(f"{key}:bad_prologue_format")
        return None
    want = bytes.fromhex(hex_s)
    if len(want) < min_bytes or len(want) > MAX_PROLOGUE_BYTES:
        errors.append(f"{key}:prologue_length_out_of_range")
        return None
    got = pe.read_rva(rva, len(want), require_exec=True)
    if got is None:
        errors.append(f"{key}:rva_not_in_exec_section")
        return None
    if got != want:
        errors.append(f"{key}:prologue_mismatch")
        return None
    return rva


def check_api_entry(pe: PEImage, key: str, val: str, errors: list[str]) -> int | None:
    """Verify an <rva>:<hex_prologue> helper/API entry."""
    if ":" not in val:
        errors.append(f"{key}:missing_colon")
        return None
    rva_s, hex_s = val.split(":", 1)
    return check_prologue(pe, key, (rva_s, hex_s), errors, MIN_API_PROLOGUE_BYTES)


def check_call_return_site(pe: PEImage, ret_rva: int, target_rva: int) -> bool:
    """Verify bytes immediately preceding ret_rva are an E8 rel32 CALL targeting target_rva."""
    insn = pe.read_rva(ret_rva - CALL_REL32_SIZE, CALL_REL32_SIZE, require_exec=True)
    if insn is None or insn[0] != CALL_REL32_OPCODE:
        return False
    disp = struct.unpack_from("<i", insn, 1)[0]
    return ret_rva + disp == target_rva


def check_petro_rtti_player(pe: PEImage, rtti_rva: int) -> bool:
    """Verify Petroglyph RuntimeTypeInfoClass at rtti_rva names PlayerBaseClass -> ObjectClass."""
    raw = pe.read_rva(rtti_rva, 16, require_exec=False)
    if raw is None:
        return False
    name_va, parent_va = struct.unpack_from("<QQ", raw, 0)
    if pe.read_cstr_va(name_va) != RTTI_PLAYER_NAME:
        return False
    if parent_va <= pe.image_base:
        return False
    parent_raw = pe.read_rva(parent_va - pe.image_base, 8, require_exec=False)
    if parent_raw is None:
        return False
    parent_name_va = struct.unpack_from("<Q", parent_raw, 0)[0]
    return pe.read_cstr_va(parent_name_va) == RTTI_OBJECT_NAME


def find_movzx_type_comp_calls(pe: PEImage, fn_rva: int, get_type_comp_rva: int) -> list[tuple[int, int]]:
    """Find (insn_end_off, target_rva) for `movzx edx, word [rip+disp]; call fn_get_type_comp`."""
    code = pe.read_rva(fn_rva, VALIDATE_SCAN_BYTES, require_exec=True)
    if code is None:
        return []
    matches: list[tuple[int, int]] = []
    # Pattern: 0F B7 15 <disp32> E8 <rel32> (12 bytes total).
    pat_len = 12
    for off in range(len(code) - pat_len + 1):
        if code[off : off + 3] != b"\x0f\xb7\x15" or code[off + 7] != CALL_REL32_OPCODE:
            continue
        data_disp = struct.unpack_from("<i", code, off + 3)[0]
        call_disp = struct.unpack_from("<i", code, off + 8)[0]
        call_target = fn_rva + off + pat_len + call_disp
        if call_target == get_type_comp_rva:
            matches.append((off + pat_len, fn_rva + off + 7 + data_disp))
    return matches


def find_rip_qword_loads(pe: PEImage, fn_rva: int) -> set[int]:
    """Collect RIP-relative targets loaded via `mov reg, [rip+disp32]` (48 8B modrm=05/0D/15/1D/25/2D/35/3D)."""
    code = pe.read_rva(fn_rva, VALIDATE_SCAN_BYTES, require_exec=True)
    if code is None:
        return set()
    targets: set[int] = set()
    for off in range(len(code) - 7 + 1):
        is_rip_mov = (
            code[off] in (0x48, 0x4C)
            and code[off + 1] == MOV_REG_MEM_OPCODE
            and (code[off + 2] & 0xC7) == MODRM_RIP_DISP32
        )
        if is_rip_mov:
            disp = struct.unpack_from("<i", code, off + 3)[0]
            targets.add(fn_rva + off + 7 + disp)
    return targets


def derive_place_ent_set_offset(pe: PEImage, default_rva: int, init_rva: int) -> int | None:
    """Derive off_place_ent_set from `add rcx, imm8` in fn_place_ent_default & `lea rcx, [rbx+imm8]` in init."""
    code_def = pe.read_rva(default_rva, ENT_DEFAULT_SCAN_BYTES, require_exec=True)
    code_init = pe.read_rva(init_rva, ENT_INIT_SCAN_BYTES, require_exec=True)
    if code_def is None or code_init is None:
        return None
    def_offs: set[int] = set()
    for i in range(len(code_def) - 5):
        if code_def[i : i + 3] == b"\x48\x83\xc1" and code_def[i + 4] == CALL_REL32_OPCODE:
            def_offs.add(code_def[i + 3])
    init_offs: set[int] = set()
    for i in range(len(code_init) - 4):
        if code_init[i : i + 3] == b"\x48\x8d\x4b":
            init_offs.add(code_init[i + 3])
    common = def_offs & init_offs
    return next(iter(common)) if len(common) == 1 else None


def derive_validate_place_offsets(
    pe: PEImage,
    validate_rva: int,
    get_type_comp_rva: int,
) -> dict[str, int]:
    """Derive schema=5 placement RVAs & offsets directly from fn_validate_place machine code."""
    derived: dict[str, int] = {}
    calls = find_movzx_type_comp_calls(pe, validate_rva, get_type_comp_rva)
    if len(calls) < MIN_VALIDATE_COMP_CALLS:
        return derived
    derived["rva_type_comp_id_struct"] = calls[0][1]
    derived["rva_type_comp_id_snap"] = calls[1][1]
    code = pe.read_rva(validate_rva, VALIDATE_SCAN_BYTES, require_exec=True)
    if code is None:
        return derived
    # Immediately after the second call (snap type component lookup):
    #   test rax, rax; je ...; cmp byte ptr [rax + off_snap_required], 0; je ...;
    #   cmp byte ptr [r14 + off_place_flags], 0
    window = code[calls[1][0] : calls[1][0] + 32]
    snap_idx = window.find(b"\x80\x78")
    if snap_idx >= 0 and snap_idx + 4 <= len(window) and window[snap_idx + 3] == 0:
        derived["off_snap_required"] = window[snap_idx + 2]
        flags_idx = window.find(b"\x41\x80\xbe", snap_idx + 4)
        if flags_idx >= 0 and flags_idx + 8 <= len(window) and window[flags_idx + 7] == 0:
            flags_off = struct.unpack_from("<I", window, flags_idx + 3)[0]
            derived["off_place_flags"] = flags_off
            if flags_off % PLACE_SLOT_COUNT == 0:
                slot_sz = flags_off // PLACE_SLOT_COUNT
                # Cross-check slot 1 object pointer: `cmp qword ptr [r14 + slot_sz + 0x10], r13`.
                slot1_pat = b"\x4d\x39\xae" + struct.pack("<I", slot_sz + PLACE_SLOT_OBJ_OFF)
                if slot1_pat in code:
                    derived["off_place_ent_size"] = slot_sz
    return derived


def check_header_common(
    pe: PEImage,
    prefix: str,
    kv: dict[str, str],
    expected_schema: str,
    expected_log_only: int | None = None,
) -> list[str]:
    """Validate schema, build, image_size, and optional log_only header fields."""
    errors: list[str] = []
    if kv["schema"] != expected_schema:
        errors.append(f"{prefix}:schema_mismatch")
    if kv["build"] != EXPECTED_BUILD:
        errors.append(f"{prefix}:build_mismatch")
    if parse_hex(kv["image_size"]) != pe.image_size:
        errors.append(f"{prefix}:image_size_mismatch")
    if "log_only" in kv:
        lo = parse_dec(kv["log_only"])
        if lo not in (0, 1):
            errors.append(f"{prefix}:log_only_invalid")
        elif expected_log_only is not None and lo != expected_log_only:
            errors.append(f"{prefix}:log_only_mismatch")
    return errors


def _within_struct(offset: int, field_size: int, struct_size: int) -> bool:
    return 0 <= offset < struct_size and field_size <= struct_size - offset


def _check_step2_struct_bounds(
    pe: PEImage,
    kv: dict[str, str],
    vals: dict[str, int],
    errors: list[str],
) -> None:
    """Mirror engine/spec.hpp valid_offsets and valid_step2_fields verbatim."""
    reg_sz = vals["off_reg_size"]
    reg_fields = (
        ("off_reg_type", 8),
        ("off_reg_owner", 4),
        ("off_reg_stars", 4),
        ("off_reg_max_stars", 4),
        ("off_reg_front_ages", 24),
        ("off_reg_battle_counts", 24),
        ("off_reg_vt2", 8),
    )
    if not (STEP2_REG_MIN <= reg_sz <= STEP2_REG_MAX) or not all(
        _within_struct(vals[k], sz, reg_sz) for k, sz in reg_fields
    ):
        errors.append("step2:reg_struct_bounds_invalid")

    inst_sz = vals["off_inst_size"]
    inst_fields = (("off_inst_name", 32), ("off_inst_crc", 4), ("off_inst_strategic", 8))
    if not (STEP2_INST_MIN <= inst_sz <= STEP2_INST_MAX) or not all(
        _within_struct(vals[k], sz, inst_sz) for k, sz in inst_fields
    ):
        errors.append("step2:inst_struct_bounds_invalid")

    mgr_sz = vals["off_mgr_size"]
    inst_mgr_rva = parse_hex(kv["inst_mgr_rva"])
    mgr_in_img = inst_mgr_rva is not None and mgr_sz <= pe.image_size - inst_mgr_rva
    if (
        not (STEP2_MGR_MIN <= mgr_sz <= STEP2_MGR_MAX)
        or not mgr_in_img
        or not _within_struct(vals["off_mgr_head"], 8, mgr_sz)
        or not _within_struct(vals["off_mgr_count"], 8, mgr_sz)
    ):
        errors.append("step2:mgr_struct_bounds_invalid")

    map_ok = (
        STEP2_STRIDE_MIN <= vals["off_front_stride"] <= STEP2_STRIDE_MAX
        and vals["off_map_is_nil"] < STEP2_MAP_IS_NIL_LIMIT
        and vals["off_map_key"] <= STEP2_MAP_KV_MAX
        and vals["off_map_val"] <= STEP2_MAP_KV_MAX
        and vals["obj_mgr_find_slot"] <= MAX_VSLOT_OFFSET
        and (vals["obj_mgr_find_slot"] % PTR_ALIGN) == 0
    )
    if not map_ok:
        errors.append("step2:map_or_vslot_bounds_invalid")


def _verify_step2_rvas_and_offsets(
    pe: PEImage,
    order: list[str],
    kv: dict[str, str],
    hook_rva: int | None,
    rep: SpecReport,
) -> None:
    for k in STEP2_CALL_SITE_RVAS:
        rva = parse_hex(kv[k])
        if rva is None or not pe.rva_in_image(rva, require_exec=True):
            rep.errors.append(f"step2.{k}:exec_rva_invalid")
        elif hook_rva is not None and check_call_return_site(pe, rva, hook_rva):
            rep.code_derived.append(k)
        else:
            rep.errors.append(f"step2.{k}:code_derivation_mismatch")
    for k in STEP2_DATA_RVAS:
        rva = parse_hex(kv[k])
        if rva is None or not pe.rva_in_image(rva, require_exec=False):
            rep.errors.append(f"step2.{k}:data_rva_invalid")
        else:
            rep.unproven_bounds_only.append(k)
    off_keys = [k for k in order if k.startswith("off_") or k == "obj_mgr_find_slot"]
    off_vals: dict[str, int] = {}
    for k in off_keys:
        v = parse_hex(kv[k])
        if v is None or v > MAX_OFFSET_BOUND:
            rep.errors.append(f"step2.{k}:offset_out_of_range")
        else:
            off_vals[k] = v
            rep.unproven_bounds_only.append(k)
    if len(off_vals) == len(off_keys):
        _check_step2_struct_bounds(pe, kv, off_vals, rep.errors)


def verify_step2_spec(pe: PEImage, text: str) -> SpecReport:
    """Verify step2.spec prologues, call-return sites, and data/offset bounds."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_STEP2_BYTES:
        rep.errors.append("step2:file_too_large")
    if tuple(order) != STEP2_REQUIRED_KEYS:
        rep.errors.append("step2:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, "step2", kv, "2"))
    patch_len = parse_dec(kv["patch_len"])
    pro_bytes = len(kv["prologue"]) // 2 if len(kv["prologue"]) % 2 == 0 else 0
    if patch_len is None or not (MIN_PATCH_LEN <= patch_len <= MAX_PATCH_LEN) or patch_len > pro_bytes:
        rep.errors.append("step2:patch_len_out_of_range")

    hook_rva = check_prologue(pe, "step2.hook_rva", (kv["hook_rva"], kv["prologue"]), rep.errors)
    if hook_rva is not None:
        rep.prologue_verified.append("hook_rva")
    if check_prologue(pe, "step2.find_inst_rva", (kv["find_inst_rva"], kv["find_inst_prologue"]), rep.errors):
        rep.prologue_verified.append("find_inst_rva")
    _verify_step2_rvas_and_offsets(pe, order, kv, hook_rva, rep)
    return rep


def _check_hook_entry(pe: PEImage, prefix: str, kv: dict[str, str], name: str, rep: SpecReport) -> int | None:
    plen = parse_dec(kv[f"{name}_patch_len"])
    pro_hex = kv[f"{name}_prologue"]
    pro_len = len(pro_hex) // 2 if len(pro_hex) % 2 == 0 else 0
    if plen is None or not (MIN_PATCH_LEN <= plen <= MAX_PATCH_LEN) or plen > pro_len:
        rep.errors.append(f"{prefix}.{name}:patch_len_out_of_range")
    rva = check_prologue(pe, f"{prefix}.{name}", (kv[f"{name}_rva"], pro_hex), rep.errors)
    if rva is not None:
        rep.prologue_verified.append(f"{name}_rva")
    return rva


def verify_bridge_spec(
    pe: PEImage,
    text: str,
    expected_log_only: int | None,
    *,
    prefix: str = "bridge",
) -> SpecReport:
    """Verify bridge.spec or client_bridge.spec hooks, 28 LuaJIT API prologues, and offset bounds."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_BRIDGE_BYTES:
        rep.errors.append(f"{prefix}:file_too_large")
    if tuple(order) != BRIDGE_KEYS:
        rep.errors.append(f"{prefix}:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, prefix, kv, "3", expected_log_only))
    lo = parse_dec(kv["log_only"])
    if lo in (0, 1):
        rep.log_only = lo

    for h in ("call_global", "lua_close"):
        _check_hook_entry(pe, prefix, kv, h, rep)

    for k in BRIDGE_API_KEYS:
        if check_api_entry(pe, f"{prefix}.{k}", kv[k], rep.errors) is not None:
            rep.prologue_verified.append(k)

    for k in ("off_managed_script", "off_script_state"):
        v = parse_hex(kv[k])
        if v is None or v >= MAX_BRIDGE_OFFSET or (v % PTR_ALIGN != 0):
            rep.errors.append(f"{prefix}.{k}:offset_invalid")
        else:
            rep.unproven_bounds_only.append(k)
    return rep


def _check_carryover_schema_bounds(
    off_vals: dict[str, int],
    expected_schema: int,
    errors: list[str],
) -> None:
    if expected_schema >= SCHEMA_CARRYOVER_V5:
        ent_set = off_vals["off_place_ent_set"]
        ent_sz = off_vals["off_place_ent_size"]
        pflags = off_vals["off_place_flags"]
        if ent_set < MIN_PLACE_ENT_SET or ent_sz < ent_set + MIN_PLACE_ENT_SET_SPAN:
            errors.append("carryover:place_ent_bounds_invalid")
        if pflags != ent_sz * PLACE_SLOT_COUNT:
            errors.append("carryover:place_flags_bounds_invalid")

    if expected_schema >= SCHEMA_CARRYOVER_V6 and (
        off_vals["off_comp_owner"] < PTR_ALIGN
        or off_vals["off_pos_x"] < PTR_ALIGN
        or off_vals["off_pos_y"] != off_vals["off_pos_x"] + WORD_ALIGN
        or off_vals["off_place_x"] < PTR_ALIGN
        or off_vals["off_place_y"] != off_vals["off_place_x"] + WORD_ALIGN
        or off_vals["off_place_reason"] < MIN_PLACE_REASON_OFF
    ):
        errors.append("carryover:veto_offset_bounds_invalid")


def check_carryover_offset_bounds(
    off_vals: dict[str, int],
    expected_schema: int,
    errors: list[str],
) -> None:
    """Mirror carryover_spec.hpp aligned_offsets and bounded_offsets verbatim."""
    for key in CARRYOVER_ALIGN8_OFFSETS:
        if key in off_vals and (off_vals[key] % PTR_ALIGN) != 0:
            errors.append(f"carryover.{key}:align8_invalid")
    for key in CARRYOVER_ALIGN4_OFFSETS:
        if key in off_vals and (off_vals[key] % WORD_ALIGN) != 0:
            errors.append(f"carryover.{key}:align4_invalid")
    for key, upper in CARRYOVER_UPPER_LIMITS.items():
        if key in off_vals and off_vals[key] >= upper:
            errors.append(f"carryover.{key}:upper_bound_invalid")

    if off_vals["off_dmg_sec_vt"] == 0 or off_vals["off_trench_sec_vt"] == 0:
        errors.append("carryover:secondary_vt_offset_zero")
    if (
        off_vals["off_dmg_ctx_flags"] < WORD_ALIGN
        or off_vals["off_go_id"] < PTR_ALIGN
        or off_vals["off_go_flags"] < PTR_ALIGN
    ):
        errors.append("carryover:min_offset_invalid")

    _check_carryover_schema_bounds(off_vals, expected_schema, errors)


def _check_derived_match(
    key: str,
    actual: dict[str, int],
    expected: int | None,
    derived_ok: set[str],
    errors: list[str],
) -> None:
    if key not in actual:
        return
    if expected == actual[key]:
        derived_ok.add(key)
    else:
        errors.append(f"carryover.{key}:code_derivation_mismatch")


def _verify_v5_validate_derived(pe: PEImage, parsed: CarryoverParsed, derived_ok: set[str], errors: list[str]) -> None:
    val_rva = parsed.hooks.get("validate_place") or parsed.helpers.get("fn_validate_place")
    gtc_rva = parsed.helpers.get("fn_get_type_comp")
    if val_rva is None or gtc_rva is None:
        return
    vp = derive_validate_place_offsets(pe, val_rva, gtc_rva)
    for k in ("rva_type_comp_id_struct", "rva_type_comp_id_snap"):
        _check_derived_match(k, parsed.addrs, vp.get(k), derived_ok, errors)
    for k in ("off_snap_required", "off_place_flags", "off_place_ent_size"):
        _check_derived_match(k, parsed.offsets, vp.get(k), derived_ok, errors)
    rip_loads = find_rip_qword_loads(pe, val_rva)
    for k in ("rva_comp_id_structure", "rva_comp_id_trench"):
        if k in parsed.addrs:
            if parsed.addrs[k] in rip_loads:
                derived_ok.add(k)
            else:
                errors.append(f"carryover.{k}:code_derivation_mismatch")


def _verify_v6_veto_derived(pe: PEImage, parsed: CarryoverParsed, derived_ok: set[str], errors: list[str]) -> None:
    sell_rva = parsed.hooks.get("sell_structure")
    sell_ret = parsed.addrs.get("rva_ret_sell_setup_occ")
    if sell_rva is not None and sell_ret is not None:
        if check_call_return_site(pe, sell_ret, sell_rva):
            derived_ok.add("rva_ret_sell_setup_occ")
        else:
            errors.append("carryover.rva_ret_sell_setup_occ:code_derivation_mismatch")
    val_rva = parsed.hooks.get("validate_place")
    if val_rva is not None:
        for key in ("rva_ret_build_impl", "rva_ret_build_ai", "rva_ret_build_alt"):
            ret_rva = parsed.addrs.get(key)
            if ret_rva is not None:
                if check_call_return_site(pe, ret_rva, val_rva):
                    derived_ok.add(key)
                else:
                    errors.append(f"carryover.{key}:code_derivation_mismatch")


def verify_carryover_derived(
    pe: PEImage,
    expected_schema: int,
    parsed: CarryoverParsed,
    errors: list[str],
) -> set[str]:
    """Verify code/RTTI/call-target derivable carryover entries; return names of derived keys."""
    derived_ok: set[str] = set()
    ls_rva = parsed.hooks.get("load_save")
    ret_rva = parsed.addrs.get("rva_ret_tactical_return")
    if ls_rva is not None and ret_rva is not None:
        if check_call_return_site(pe, ret_rva, ls_rva):
            derived_ok.add("rva_ret_tactical_return")
        else:
            errors.append("carryover.rva_ret_tactical_return:code_derivation_mismatch")

    if expected_schema < SCHEMA_CARRYOVER_V5:
        return derived_ok

    if "rva_rtti_player" in parsed.addrs:
        if check_petro_rtti_player(pe, parsed.addrs["rva_rtti_player"]):
            derived_ok.add("rva_rtti_player")
        else:
            errors.append("carryover.rva_rtti_player:code_derivation_mismatch")

    _verify_v5_validate_derived(pe, parsed, derived_ok, errors)
    def_rva = parsed.helpers.get("fn_place_ent_default")
    init_rva = parsed.helpers.get("fn_place_ent_init")
    if def_rva is not None and init_rva is not None:
        ent_set = derive_place_ent_set_offset(pe, def_rva, init_rva)
        _check_derived_match("off_place_ent_set", parsed.offsets, ent_set, derived_ok, errors)
    if expected_schema >= SCHEMA_CARRYOVER_V6:
        _verify_v6_veto_derived(pe, parsed, derived_ok, errors)
    return derived_ok


def _carryover_schema_sets(
    expected_schema: int,
) -> tuple[tuple[str, ...], tuple[str, ...], tuple[str, ...], tuple[str, ...], tuple[str, ...]] | None:
    base_hooks = ("recreate", "cache_data", "load_save")
    if expected_schema == SCHEMA_CARRYOVER_V7:
        return (
            (*base_hooks, "sell_structure", "upgrade_structure", "validate_place"),
            CARRYOVER_HOOK_KEYS + CARRYOVER_V6_EXTRA_HOOK_KEYS,
            CARRYOVER_V7_HELPERS,
            CARRYOVER_V4_ADDRS + CARRYOVER_V5_EXTRA_ADDRS + CARRYOVER_V6_EXTRA_ADDRS,
            CARRYOVER_V4_OFFSETS + CARRYOVER_V5_EXTRA_OFFSETS + CARRYOVER_V6_EXTRA_OFFSETS,
        )
    if expected_schema == SCHEMA_CARRYOVER_V6:
        return (
            (*base_hooks, "sell_structure", "upgrade_structure", "validate_place"),
            CARRYOVER_HOOK_KEYS + CARRYOVER_V6_EXTRA_HOOK_KEYS,
            CARRYOVER_V6_HELPERS,
            CARRYOVER_V4_ADDRS + CARRYOVER_V5_EXTRA_ADDRS + CARRYOVER_V6_EXTRA_ADDRS,
            CARRYOVER_V4_OFFSETS + CARRYOVER_V5_EXTRA_OFFSETS + CARRYOVER_V6_EXTRA_OFFSETS,
        )
    if expected_schema == SCHEMA_CARRYOVER_V5:
        return (
            base_hooks,
            CARRYOVER_HOOK_KEYS,
            CARRYOVER_V4_HELPERS + CARRYOVER_V5_EXTRA_HELPERS,
            CARRYOVER_V4_ADDRS + CARRYOVER_V5_EXTRA_ADDRS,
            CARRYOVER_V4_OFFSETS + CARRYOVER_V5_EXTRA_OFFSETS,
        )
    if expected_schema == SCHEMA_CARRYOVER_V4:
        return base_hooks, CARRYOVER_HOOK_KEYS, CARRYOVER_V4_HELPERS, CARRYOVER_V4_ADDRS, CARRYOVER_V4_OFFSETS
    return None


def _parse_carryover_entries(
    pe: PEImage,
    kv: dict[str, str],
    sets: tuple[tuple[str, ...], tuple[str, ...], tuple[str, ...], tuple[str, ...], tuple[str, ...]],
    rep: SpecReport,
) -> CarryoverParsed:
    hook_names, _, helpers, addrs, offsets = sets
    hook_rvas: dict[str, int] = {}
    for h in hook_names:
        rva = _check_hook_entry(pe, "carryover", kv, h, rep)
        if rva is not None:
            hook_rvas[h] = rva

    helper_rvas: dict[str, int] = {}
    for k in helpers:
        rva = check_api_entry(pe, f"carryover.{k}", kv[k], rep.errors)
        if rva is not None:
            helper_rvas[k] = rva
            rep.prologue_verified.append(k)

    addr_vals: dict[str, int] = {}
    for k in addrs:
        rva = parse_hex(kv[k])
        if rva is None or not pe.rva_in_image(rva, require_exec=(k in CARRYOVER_RET_EXEC_ADDRS)):
            rep.errors.append(f"carryover.{k}:rva_invalid")
        else:
            addr_vals[k] = rva

    off_vals: dict[str, int] = {}
    for k in offsets:
        v = parse_hex(kv[k])
        if v is None or v > MAX_OFFSET_BOUND:
            rep.errors.append(f"carryover.{k}:offset_invalid")
        else:
            off_vals[k] = v
    return CarryoverParsed(hooks=hook_rvas, helpers=helper_rvas, addrs=addr_vals, offsets=off_vals)


def verify_carryover_spec(
    pe: PEImage,
    text: str,
    expected_schema: int,
    expected_log_only: int | None,
) -> SpecReport:
    """Verify carryover.spec prologues, code/RTTI derivations, and explicit unproven entries."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_CARRYOVER_BYTES:
        rep.errors.append("carryover:file_too_large")
    sets = _carryover_schema_sets(expected_schema)
    if sets is None:
        rep.errors.append("carryover:unsupported_expected_schema")
        return rep
    _, hook_keys, helpers, addrs, offsets = sets
    expected_keys = ("schema", "build", "image_size", "log_only", *hook_keys, *helpers, *addrs, *offsets)
    expected_with_remains = (*expected_keys, *CARRYOVER_REMAINS_OPT_HOOK_KEYS)
    has_remains = expected_schema == SCHEMA_CARRYOVER_V7 and tuple(order) == expected_with_remains
    if tuple(order) != expected_keys and not has_remains:
        rep.errors.append("carryover:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, "carryover", kv, str(expected_schema), expected_log_only))
    lo = parse_dec(kv["log_only"])
    if lo in (0, 1):
        rep.log_only = lo

    parsed = _parse_carryover_entries(pe, kv, sets, rep)
    if has_remains:
        rva = _check_hook_entry(pe, "carryover", kv, "remains_lifetime", rep)
        if rva is not None:
            parsed.hooks["remains_lifetime"] = rva
    if len(parsed.offsets) == len(offsets):
        check_carryover_offset_bounds(parsed.offsets, expected_schema, rep.errors)

    derived_ok = verify_carryover_derived(pe, expected_schema, parsed, rep.errors)
    for k in (*addrs, *offsets):
        if k in derived_ok:
            rep.code_derived.append(k)
        elif k in parsed.addrs or k in parsed.offsets:
            rep.unproven_bounds_only.append(k)
    return rep


def _read_pin_lines(pin_path: Path) -> tuple[list[str] | None, list[str], str]:
    errors: list[str] = []
    if not pin_path.is_file() or pin_path.is_symlink():
        return None, ["pin:missing_or_symlink"], ""
    if stat.S_IMODE(pin_path.lstat().st_mode) != PIN_REQUIRED_MODE:
        errors.append("pin:mode_not_0400")
    try:
        raw = pin_path.read_bytes()
    except OSError:
        return None, [*errors, "pin:read_error"], ""
    pin_sha = hashlib.sha256(raw).hexdigest()
    if b"\r" in raw:
        return None, [*errors, "pin:crlf_forbidden"], pin_sha
    if not raw.endswith(b"\n"):
        return None, [*errors, "pin:missing_trailing_newline"], pin_sha
    try:
        text = raw.decode("ascii")
    except UnicodeDecodeError:
        return None, [*errors, "pin:non_ascii"], pin_sha
    return text[:-1].split("\n"), errors, pin_sha


def _verify_pin_entries(
    bundle_dir: Path,
    entry_lines: list[str],
    pin_order: tuple[str, ...] = STEP4_PIN_ORDER,
) -> list[str]:
    errors: list[str] = []
    for line, rel in zip(entry_lines, pin_order, strict=True):
        parts = line.split("  ", 1)
        if len(parts) != PAIR_LEN or parts[1] != rel:
            errors.append(f"pin:{rel}:entry_order_mismatch")
            continue
        fp = bundle_dir / rel
        if not fp.is_file() or fp.is_symlink():
            errors.append(f"pin:{rel}:missing_file")
            continue
        try:
            digest = hashlib.sha256(fp.read_bytes()).hexdigest()
        except OSError:
            errors.append(f"pin:{rel}:read_error")
            continue
        if digest != parts[0]:
            errors.append(f"pin:{rel}:sha256_mismatch")
    return errors


def verify_pin_with_order(
    bundle_dir: Path,
    expected_run_id: str | None,
    expected_archive: str | None,
    pin_order: tuple[str, ...],
) -> tuple[list[str], str]:
    """Verify bundle-dir/pin mode 0400, LF-only format, header, exact file order, and SHA-256 digests."""
    lines, errors, pin_sha = _read_pin_lines(bundle_dir / "pin")
    if lines is None:
        return errors, pin_sha
    if len(lines) != 1 + len(pin_order):
        errors.append("pin:line_count_mismatch")
        return errors, pin_sha
    header = lines[0].split(" ")
    if len(header) != PAIR_LEN:
        errors.append("pin:bad_header")
        return errors, pin_sha
    run_id, archive_sha = header
    if expected_run_id is not None and run_id != expected_run_id:
        errors.append("pin:run_id_mismatch")
    if expected_archive is not None and archive_sha != expected_archive:
        errors.append("pin:archive_sha256_mismatch")
    errors.extend(_verify_pin_entries(bundle_dir, lines[1:], pin_order))
    return errors, pin_sha


@dataclass(frozen=True)
class ClientPinFlags:
    include_client: bool = False
    bridge_enabled: bool = False
    hg_enabled: bool = False
    gfx_enabled: bool = False
    scars_enabled: bool = False


def select_pin_order(flags: ClientPinFlags) -> tuple[tuple[str, ...] | None, str | None]:
    if not flags.include_client:
        return STEP4_PIN_ORDER, None
    supported: dict[tuple[bool, bool, bool, bool], tuple[str, ...]] = {
        (True, False, False, False): CLIENT_BASELINE_PIN_ORDER,
        (True, True, False, False): CLIENT_HELD_GROUND_PIN_ORDER,
        (True, False, False, True): CLIENT_SCARS_PIN_ORDER,
        (True, True, False, True): CLIENT_HG_SCARS_PIN_ORDER,
        (False, False, True, False): CLIENT_GRAPHICS_PAIR_PIN_ORDER,
    }
    order = supported.get((flags.bridge_enabled, flags.hg_enabled, flags.gfx_enabled, flags.scars_enabled))
    if order is None:
        return None, "pin:unsupported_client_slot_combination"
    return order, None


def verify_pin_with_flags(
    bundle_dir: Path,
    expected_run_id: str | None,
    expected_archive: str | None,
    flags: ClientPinFlags,
) -> tuple[list[str], str]:
    """Verify bundle-dir/pin selecting the canonical pin order from ClientPinFlags (failing closed otherwise)."""
    pin_order, err = select_pin_order(flags)
    if pin_order is None:
        return [err or "pin:unsupported_client_slot_combination"], ""
    return verify_pin_with_order(bundle_dir, expected_run_id, expected_archive, pin_order)


def verify_pin(
    bundle_dir: Path,
    expected_run_id: str | None,
    expected_archive: str | None,
    *,
    include_client: bool = False,
    include_held_ground: bool = False,
) -> tuple[list[str], str]:
    """Verify bundle-dir/pin using the standard server, client-baseline, or held-ground order."""
    flags = ClientPinFlags(
        include_client=include_client,
        bridge_enabled=include_client,
        hg_enabled=include_held_ground,
    )
    return verify_pin_with_flags(bundle_dir, expected_run_id, expected_archive, flags)


def _mutate_line(text: str, key: str, mode: str) -> str:
    out: list[str] = []
    for raw_line in text.splitlines():
        if raw_line.startswith(f"{key}="):
            k, val = raw_line.split("=", 1)
            if mode == "prologue":
                rva_s, hx = val.split(":", 1)
                bad_ch = "0" if hx[-1].lower() != "0" else "1"
                out.append(f"{k}={rva_s}:{hx[:-1]}{bad_ch}")
            else:
                out.append(f"{k}={hex(int(val, 16) + 1)}")
        else:
            out.append(raw_line)
    return "\n".join(out) + "\n"


def run_self_test(pe: PEImage, co_text: str, schema: int, expected_log_only: int | None) -> list[str]:
    """Verify 1-byte mutations fail cleanly on both a prologue entry and a code-derived entry."""
    errors: list[str] = []
    pro_key = (
        "fn_get_terrain_region_bits"
        if schema >= SCHEMA_CARRYOVER_V7
        else ("fn_place_ent_dtor" if schema >= SCHEMA_CARRYOVER_V5 else "fn_engine_free")
    )
    rep_pro = verify_carryover_spec(pe, _mutate_line(co_text, pro_key, "prologue"), schema, expected_log_only)
    if not any("prologue_mismatch" in e for e in rep_pro.errors):
        errors.append("self_test:failed_to_catch_1byte_prologue_mutation")

    der_key = (
        "rva_ret_build_impl"
        if schema >= SCHEMA_CARRYOVER_V6
        else ("off_snap_required" if schema == SCHEMA_CARRYOVER_V5 else "rva_ret_tactical_return")
    )
    rep_der = verify_carryover_spec(pe, _mutate_line(co_text, der_key, "derived"), schema, expected_log_only)
    if not any("code_derivation_mismatch" in e for e in rep_der.errors):
        errors.append(f"self_test:failed_to_catch_derived_mutation({der_key})")
    return errors


def _format_summary(label: str, text: str, rep: SpecReport) -> str:
    sha = hashlib.sha256(text.encode("ascii")).hexdigest()
    status = "PASS" if not rep.errors else "FAIL"
    unproven = ",".join(rep.unproven_bounds_only) if rep.unproven_bounds_only else "none"
    return (
        f"{label} sha256={sha} status={status} "
        f"keys={rep.total_keys} prologue_verified={len(rep.prologue_verified)} "
        f"code_derived={len(rep.code_derived)} "
        f"unproven_bounds_only={len(rep.unproven_bounds_only)}[{unproven}]"
    )


def resolve_spec_dir(bundle_dir: Path | None, spec_dir: Path | None) -> Path:
    """Resolve the directory holding step2.spec, bridge.spec, and carryover.spec."""
    if spec_dir is not None:
        return spec_dir
    if bundle_dir is not None:
        nested = bundle_dir / "tgwv2_modules"
        return nested if nested.is_dir() else bundle_dir
    return DEFAULT_SPEC_DIR


def _build_arg_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(description="Read-only Step 4 spec verifier (zero raw bytes emitted).")
    ap.add_argument("--bundle-dir", type=Path, default=None, help="Staging bundle dir (tgwv2_modules/ and pin)")
    ap.add_argument("--spec-dir", type=Path, default=None, help="Directory holding step2/bridge/carryover .spec files")
    ap.add_argument(
        "--server-bin",
        type=Path,
        default=Path(os.environ["TGWV2_SERVER_BIN"]) if "TGWV2_SERVER_BIN" in os.environ else None,
        help="Pinned build 17044257 server binary (or set TGWV2_SERVER_BIN)",
    )
    ap.add_argument(
        "--client-bin",
        type=Path,
        default=Path(os.environ["TGWV2_CLIENT_BIN"]) if "TGWV2_CLIENT_BIN" in os.environ else None,
        help="Optional pinned build 17044257 client binary to verify client_bridge.spec (or set TGWV2_CLIENT_BIN)",
    )
    ap.add_argument("--carryover-spec", type=Path, default=None, help="Optional override path for carryover.spec")
    ap.add_argument(
        "--expected-carryover-schema",
        type=int,
        choices=(SCHEMA_CARRYOVER_V4, SCHEMA_CARRYOVER_V5, SCHEMA_CARRYOVER_V6, SCHEMA_CARRYOVER_V7),
        default=SCHEMA_CARRYOVER_V7,
    )
    ap.add_argument("--expected-log-only", type=int, choices=(0, 1), default=None)
    ap.add_argument("--check-pin", action="store_true", help="Also verify bundle-dir/pin hashes and mode 0400")
    ap.add_argument("--expected-run-id", default=None)
    ap.add_argument("--expected-archive", default=None)
    ap.add_argument("--self-test", action="store_true", help="Run negative 1-byte prologue and derived-entry tests")
    return ap


def _read_spec_ascii(label: str, path: Path) -> tuple[str | None, str | None]:
    if not path.is_file() or path.is_symlink():
        return None, f"{label}:missing_or_symlink"
    try:
        return path.read_bytes().decode("ascii"), None
    except UnicodeDecodeError:
        return None, f"{label}:non_ascii"
    except OSError:
        return None, f"{label}:read_error"


def verify_client_host_spec(pe: PEImage, text: str, expected_log_only: int | None) -> SpecReport:
    """Verify client_host.spec schema, binary size/SHA-256 pin, PE SizeOfImage, and module flags."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_CLIENT_HOST_BYTES:
        rep.errors.append("client_host:file_too_large")
    if tuple(order) not in (CLIENT_HOST_KEYS, CLIENT_HOST_KEYS_WITH_GRAPHICS):
        rep.errors.append("client_host:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, "client_host", kv, "1", expected_log_only))
    lo = parse_dec(kv["log_only"])
    if lo in (0, 1):
        rep.log_only = lo
    fsize = parse_dec(kv["file_size"])
    if fsize is None or fsize != pe.file_size:
        rep.errors.append("client_host:file_size_mismatch")
    if not re.fullmatch(r"[0-9a-f]{64}", kv["file_sha256"]) or kv["file_sha256"] != pe.sha256:
        rep.errors.append("client_host:file_sha256_mismatch")
    flags = ("enable_bridge", "enable_held_ground", "enable_scars")
    if "enable_graphics" in kv:
        flags = (*flags, "enable_graphics")
    for flag in flags:
        if parse_dec(kv[flag]) not in (0, 1):
            rep.errors.append(f"client_host.{flag}:flag_invalid")
    return rep


def _derive_client_hg_from_friendly(pe: PEImage, fn_rva: int) -> dict[str, int]:
    out: dict[str, int] = {}
    code = pe.read_rva(fn_rva, 0x300, require_exec=True)
    if code is None:
        return out
    patterns: tuple[tuple[str, bytes, int, str], ...] = (
        ("off_player_cp_owner_vslot", b"\xff\x90", 2, "<I"),
        ("off_inst_terrain_vslot", b"\xff\x92", 2, "<I"),
        ("off_cp_owner_tree_head", b"\x48\x8b\x86", 3, "<I"),
        ("off_tree_obj", b"\x48\x8b\x7b", 3, "<B"),
    )
    for key, sig, disp_off, fmt in patterns:
        idx = code.find(sig)
        sz = struct.calcsize(fmt)
        if idx >= 0 and idx + disp_off + sz <= len(code):
            out[key] = struct.unpack_from(fmt, code, idx + disp_off)[0]
    m_flags = re.search(b"\x48\x8b\x47(.)\x48\xc1\xe8\x3b", code, re.DOTALL)
    if m_flags is not None:
        out["off_obj_flags"] = m_flags.group(1)[0]
    m_nil = re.search(b"\x48\x8b\x43(.)\x80\x78(.)\x00", code, re.DOTALL)
    if m_nil is not None:
        out["off_tree_right"] = m_nil.group(1)[0]
        out["off_tree_is_nil"] = m_nil.group(2)[0]
    m_par = re.search(b"\x48\x8b\x43(.)\x80\x78.\x00\x75.\x48\x3b\x58", code, re.DOTALL)
    if m_par is not None:
        out["off_tree_parent"] = m_par.group(1)[0]
    if b"\x48\x8b\x10" in code and b"\x48\x8b\x0a" in code:
        out["off_tree_left"] = 0
    return out


def _derive_client_hg_from_players(pe: PEImage, get_players_rva: int, is_human_rva: int) -> dict[str, int]:
    out: dict[str, int] = {}
    gp = pe.read_rva(get_players_rva, 0x80, require_exec=True)
    if gp is not None:
        idx_v = gp.find(b"\xff\x92")
        if idx_v >= 0 and idx_v + 6 <= len(gp):
            out["off_inst_player_mgr_vslot"] = struct.unpack_from("<I", gp, idx_v + 2)[0]
        idx_b = gp.find(b"\x48\x8b\x58")
        if idx_b >= 0 and idx_b + 4 <= len(gp):
            out["off_pmgr_begin"] = gp[idx_b + 3]
        idx_e = gp.find(b"\x48\x8b\x78")
        if idx_e >= 0 and idx_e + 4 <= len(gp):
            out["off_pmgr_end"] = gp[idx_e + 3]
    ih = pe.read_rva(is_human_rva, 0x60, require_exec=True)
    if ih is not None:
        idx_h = ih.find(b"\x0f\xb6\x83")
        if idx_h >= 0 and idx_h + 7 <= len(ih):
            out["off_player_is_human"] = struct.unpack_from("<I", ih, idx_h + 3)[0]
    return out


def _parse_client_hg_scalars(pe: PEImage, kv: dict[str, str], rep: SpecReport) -> tuple[dict[str, int], dict[str, int]]:
    addrs: dict[str, int] = {}
    for key in CLIENT_HG_ADDRS:
        val = parse_hex(kv[key])
        if val is None or not pe.rva_in_image(val, require_exec=True):
            rep.errors.append(f"client_hg.{key}:rva_invalid")
        else:
            addrs[key] = val
    offs: dict[str, int] = {}
    for key in CLIENT_HG_OFFSETS:
        val = parse_hex(kv[key])
        if val is None or val > CLIENT_HG_MAX_OFFSET:
            rep.errors.append(f"client_hg.{key}:offset_invalid")
        else:
            offs[key] = val
    for vkey in CLIENT_HG_VSLOTS:
        if vkey in offs and (offs[vkey] % PTR_ALIGN) != 0:
            rep.errors.append(f"client_hg.{vkey}:align8_invalid")
    return addrs, offs


@dataclass
class _ClientHgParsed:
    hooks: dict[str, int]
    helpers: dict[str, int]
    addrs: dict[str, int]
    offs: dict[str, int]


def _verify_client_hg_return_sites(pe: PEImage, parsed: _ClientHgParsed, derived_ok: set[str], rep: SpecReport) -> None:
    ret_targets = {
        "rva_ret_grid_mask": parsed.hooks.get("get_friendly_bits"),
        "rva_ret_validate_place": parsed.hooks.get("get_friendly_bits"),
        "rva_ret_validate_chain": parsed.hooks.get("get_friendly_bits"),
        "rva_ret_place_region_check": parsed.hooks.get("is_loc_in_mask"),
    }
    for key, tgt in ret_targets.items():
        if key not in parsed.addrs or tgt is None:
            continue
        if check_call_return_site(pe, parsed.addrs[key], tgt):
            derived_ok.add(key)
        else:
            rep.errors.append(f"client_hg.{key}:code_derivation_mismatch")


def _verify_client_hg_derived(pe: PEImage, parsed: _ClientHgParsed, rep: SpecReport) -> None:
    derived_ok: set[str] = set()
    _verify_client_hg_return_sites(pe, parsed, derived_ok, rep)

    derived_offs: dict[str, int] = {}
    if "get_friendly_bits" in parsed.hooks:
        derived_offs.update(_derive_client_hg_from_friendly(pe, parsed.hooks["get_friendly_bits"]))
    if "fn_lua_get_players" in parsed.helpers and "fn_lua_is_player_human" in parsed.helpers:
        derived_offs.update(
            _derive_client_hg_from_players(
                pe, parsed.helpers["fn_lua_get_players"], parsed.helpers["fn_lua_is_player_human"]
            )
        )
    for key in CLIENT_HG_OFFSETS:
        if key not in parsed.offs:
            continue
        if derived_offs.get(key) == parsed.offs[key]:
            derived_ok.add(key)
        else:
            rep.errors.append(f"client_hg.{key}:code_derivation_mismatch")
    for key in (*CLIENT_HG_ADDRS, *CLIENT_HG_OFFSETS):
        if key in derived_ok:
            rep.code_derived.append(key)
        elif key in parsed.addrs or key in parsed.offs:
            rep.unproven_bounds_only.append(key)


def verify_client_held_ground_spec(pe: PEImage, text: str, expected_log_only: int | None) -> SpecReport:
    """Verify client_held_ground.spec prologues, call return sites, and code-derived offsets."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_CLIENT_HG_BYTES:
        rep.errors.append("client_hg:file_too_large")
    hook_keys = tuple(k for name in CLIENT_HG_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue"))
    expected_keys = (
        "schema",
        "build",
        "image_size",
        "log_only",
        *hook_keys,
        *CLIENT_HG_HELPERS,
        *CLIENT_HG_ADDRS,
        *CLIENT_HG_OFFSETS,
    )
    if tuple(order) != expected_keys:
        rep.errors.append("client_hg:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, "client_hg", kv, "1", expected_log_only))
    lo = parse_dec(kv["log_only"])
    if lo in (0, 1):
        rep.log_only = lo

    hooks = {
        name: rva for name in CLIENT_HG_HOOKS if (rva := _check_hook_entry(pe, "client_hg", kv, name, rep)) is not None
    }
    helpers: dict[str, int] = {}
    for key in CLIENT_HG_HELPERS:
        rva = check_api_entry(pe, f"client_hg.{key}", kv[key], rep.errors)
        if rva is not None:
            helpers[key] = rva
            rep.prologue_verified.append(key)

    addrs, offs = _parse_client_hg_scalars(pe, kv, rep)
    _verify_client_hg_derived(pe, _ClientHgParsed(hooks, helpers, addrs, offs), rep)
    return rep


def run_client_hg_self_test(client_pe: PEImage, hg_text: str, expected_log_only: int | None) -> list[str]:
    """Verify 1-byte mutations fail cleanly on client_held_ground.spec prologue and derived entries."""
    errors: list[str] = []
    rep_pro = verify_client_held_ground_spec(
        client_pe, _mutate_line(hg_text, "fn_lua_is_object_in_state", "prologue"), expected_log_only
    )
    if not any("prologue_mismatch" in e for e in rep_pro.errors):
        errors.append("self_test:client_hg_failed_to_catch_prologue_mutation")
    rep_der = verify_client_held_ground_spec(
        client_pe, _mutate_line(hg_text, "rva_ret_grid_mask", "derived"), expected_log_only
    )
    if not any("code_derivation_mismatch" in e for e in rep_der.errors):
        errors.append("self_test:client_hg_failed_to_catch_derived_mutation")
    return errors


@dataclass
class _ClientSubCtx:
    client_pe: PEImage
    mods: Path
    ch_log_only: int | None
    expected_log_only: int | None
    summaries: list[str]
    self_test: bool


def _check_client_gfx_light_slice(off_vals: dict[str, int], rep: SpecReport) -> None:
    amb = off_vals.get("off_cb_ambient")
    wet = off_vals.get("off_cb_wet_params")
    if amb is None or amb + CLIENT_GFX_LIGHT_SLICE_BYTES > CLIENT_GFX_CB_SIZE:
        rep.errors.append("client_gfx.off_cb_ambient:light_slice_out_of_bounds")
        return
    if wet is None or wet + 16 > CLIENT_GFX_CB_SIZE:
        rep.errors.append("client_gfx.off_cb_wet_params:cb_out_of_bounds")
    slice_end = amb + CLIENT_GFX_LIGHT_SLICE_BYTES
    for key, width in (
        ("off_cb_light0_diff", 16),
        ("off_cb_sph_all", CLIENT_GFX_SPH_BYTES),
        ("off_cb_sph_fill", CLIENT_GFX_SPH_BYTES),
    ):
        val = off_vals.get(key)
        if val is None or val < amb or val + width > slice_end:
            rep.errors.append(f"client_gfx.{key}:outside_backup_light_slice")


def _check_client_gfx_scalars(pe: PEImage, kv: dict[str, str], rep: SpecReport) -> None:
    for key in CLIENT_GFX_GLOBALS:
        val = parse_hex(kv[key])
        if val is None or val >= pe.image_size:
            rep.errors.append(f"client_gfx.{key}:rva_out_of_bounds")
        else:
            rep.unproven_bounds_only.append(key)
    off_vals: dict[str, int] = {}
    for key in CLIENT_GFX_OFFSETS:
        val = parse_hex(kv[key])
        if val is None or val > CLIENT_GFX_MAX_OFFSET:
            rep.errors.append(f"client_gfx.{key}:offset_out_of_bounds")
        else:
            off_vals[key] = val
            rep.unproven_bounds_only.append(key)
    _check_client_gfx_light_slice(off_vals, rep)
    for key in CLIENT_GFX_DIGESTS:
        if not re.fullmatch(r"[0-9a-f]{32}", kv[key]):
            rep.errors.append(f"client_gfx.{key}:digest_invalid")


def _check_client_gfx_trial_switches(kv: dict[str, str], lo: int | None, rep: SpecReport) -> None:
    vk = parse_hex(kv["trial_toggle_vk"])
    if vk is None or vk > CLIENT_GFX_MAX_VK:
        rep.errors.append("client_gfx.trial_toggle_vk:invalid")
    cycle_ms = parse_dec(kv["trial_cycle_ms"])
    valid_cycle = cycle_ms is not None and (
        cycle_ms == 0 or CLIENT_GFX_MIN_CYCLE_MS <= cycle_ms <= CLIENT_GFX_MAX_CYCLE_MS
    )
    if not valid_cycle:
        rep.errors.append("client_gfx.trial_cycle_ms:invalid")
    mv_proof = parse_dec(kv["mv_proof"])
    if mv_proof not in (0, 1):
        rep.errors.append("client_gfx.mv_proof:invalid")
    if vk is not None and cycle_ms is not None and vk != 0 and cycle_ms != 0:
        rep.errors.append("client_gfx:simultaneous_trial_switches")
    if cycle_ms is not None and cycle_ms != 0 and lo != 0:
        rep.errors.append("client_gfx:trial_cycle_requires_live")
    if mv_proof == 1 and lo != 0:
        rep.errors.append("client_gfx:mv_proof_requires_live")


def verify_client_graphics_spec(pe: PEImage, text: str, expected_log_only: int | None) -> SpecReport:
    """Verify client_graphics.spec header, 9 hook prologues, bounded globals/offsets, and PS digests."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_CLIENT_GFX_BYTES:
        rep.errors.append("client_gfx:file_too_large")
    hook_keys = tuple(k for name in CLIENT_GFX_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue"))
    expected_keys = (
        "schema",
        "build",
        "image_size",
        "log_only",
        "trial_toggle_vk",
        "trial_cycle_ms",
        "mv_proof",
        *hook_keys,
        *CLIENT_GFX_GLOBALS,
        *CLIENT_GFX_OFFSETS,
        *CLIENT_GFX_DIGESTS,
    )
    if tuple(order) != expected_keys:
        rep.errors.append("client_gfx:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, "client_gfx", kv, "1", expected_log_only))
    lo = parse_dec(kv["log_only"])
    if lo in (0, 1):
        rep.log_only = lo
    _check_client_gfx_trial_switches(kv, lo, rep)
    for name in CLIENT_GFX_HOOKS:
        _check_hook_entry(pe, "client_gfx", kv, name, rep)
    _check_client_gfx_scalars(pe, kv, rep)
    return rep


def run_client_gfx_self_test(client_pe: PEImage, gfx_text: str, expected_log_only: int | None) -> list[str]:
    """Verify prologue mutation, invalid vk/cycle_ms, and simultaneous trial switches fail closed."""
    errors: list[str] = []
    mutated_lines: list[str] = []
    for line in gfx_text.splitlines():
        if line.startswith("h07_apply_pso_prologue="):
            bad_ch = "0" if line[-1].lower() != "0" else "1"
            mutated_lines.append(line[:-1] + bad_ch)
        else:
            mutated_lines.append(line)
    rep_pro = verify_client_graphics_spec(client_pe, "\n".join(mutated_lines) + "\n", expected_log_only)
    if not any("prologue_mismatch" in e for e in rep_pro.errors):
        errors.append("self_test:client_gfx_failed_to_catch_prologue_mutation")
    bad_vk = re.sub(r"^trial_toggle_vk=.*$", "trial_toggle_vk=0x1ff", gfx_text, count=1, flags=re.MULTILINE)
    if (
        "client_gfx.trial_toggle_vk:invalid"
        not in verify_client_graphics_spec(client_pe, bad_vk, expected_log_only).errors
    ):
        errors.append("self_test:client_gfx_failed_to_catch_invalid_vk")
    bad_cycle = re.sub(r"^trial_cycle_ms=.*$", "trial_cycle_ms=500", gfx_text, count=1, flags=re.MULTILINE)
    if (
        "client_gfx.trial_cycle_ms:invalid"
        not in verify_client_graphics_spec(client_pe, bad_cycle, expected_log_only).errors
    ):
        errors.append("self_test:client_gfx_failed_to_catch_invalid_cycle_ms")
    both = re.sub(r"^trial_toggle_vk=.*$", "trial_toggle_vk=0x91", gfx_text, count=1, flags=re.MULTILINE)
    both = re.sub(r"^trial_cycle_ms=.*$", "trial_cycle_ms=15000", both, count=1, flags=re.MULTILINE)
    if (
        "client_gfx:simultaneous_trial_switches"
        not in verify_client_graphics_spec(client_pe, both, expected_log_only).errors
    ):
        errors.append("self_test:client_gfx_failed_to_catch_simultaneous_switches")
    return errors


def _derive_client_scars_fade_offset(pe: PEImage, blob_spawn_rva: int) -> int | None:
    code = pe.read_rva(blob_spawn_rva, 0x400, require_exec=True)
    if code is None:
        return None
    disp8_sign_bit = 0x80
    matches = [
        code[i + 3] for i in range(len(code) - 3) if code[i : i + 3] == b"\x41\x8b\x45" and code[i + 3] < disp8_sign_bit
    ]
    return matches[0] if len(matches) == 1 else None


def _derive_client_scars_rb_lifetime_offset(pe: PEImage, rb_init_rva: int) -> int | None:
    code = pe.read_rva(rb_init_rva, 0x120, require_exec=True)
    if code is None:
        return None
    matches: list[int] = []
    for i in range(len(code) - 6):
        if code[i : i + 3] == b"\x0f\x2f\xb3":
            disp = struct.unpack_from("<I", code, i + 3)[0]
            if CLIENT_SCARS_MIN_RB_LIFETIME_OFF <= disp <= CLIENT_SCARS_MAX_RB_LIFETIME_OFF:
                matches.append(disp)
    return matches[0] if len(matches) == 1 else None


def _record_derived_offset(derived: int | None, actual: int, key: str, rep: SpecReport) -> None:
    if derived is None:
        rep.unproven_bounds_only.append(key)
    elif derived == actual:
        rep.code_derived.append(key)
    else:
        rep.errors.append(f"client_scars.{key}:code_derivation_mismatch")


def _check_client_scars_offsets(
    pe: PEImage,
    kv: dict[str, str],
    blob_rva: int | None,
    rb_init_rva: int | None,
    rep: SpecReport,
) -> None:
    vals: dict[str, int] = {}
    for key in CLIENT_SCARS_OFFSETS:
        val = parse_hex(kv[key])
        upper = CLIENT_SCARS_MAX_RB_LIFETIME_OFF if key == "off_rb_lifetime" else CLIENT_SCARS_MAX_STRUCT_SIZE
        if val is None or val > upper:
            rep.errors.append(f"client_scars.{key}:offset_invalid")
        else:
            vals[key] = val
    if len(vals) != len(CLIENT_SCARS_OFFSETS):
        return
    str_len = vals["off_blob_str_len"]
    str_cap = vals["off_blob_str_cap"]
    fade_out = vals["off_blob_fade_out"]
    struct_sz = vals["blob_struct_size"]
    rb_life = vals["off_rb_lifetime"]
    aligned = (
        (str_len % PTR_ALIGN) == 0
        and (str_cap % PTR_ALIGN) == 0
        and (fade_out % WORD_ALIGN) == 0
        and (rb_life % WORD_ALIGN) == 0
    )
    ordered = (
        str_len >= CLIENT_SCARS_SSO_THRESHOLD and str_cap >= str_len + PTR_ALIGN and fade_out >= str_cap + PTR_ALIGN
    )
    sized = (
        CLIENT_SCARS_MIN_STRUCT_SIZE <= struct_sz <= CLIENT_SCARS_MAX_STRUCT_SIZE
        and fade_out + WORD_ALIGN <= struct_sz
        and CLIENT_SCARS_MIN_RB_LIFETIME_OFF <= rb_life <= CLIENT_SCARS_MAX_RB_LIFETIME_OFF
    )
    if not (aligned and ordered and sized):
        rep.errors.append("client_scars:blob_offsets_invalid")
    derived_fade = _derive_client_scars_fade_offset(pe, blob_rva) if blob_rva is not None else None
    _record_derived_offset(derived_fade, fade_out, "off_blob_fade_out", rep)
    derived_rb = _derive_client_scars_rb_lifetime_offset(pe, rb_init_rva) if rb_init_rva is not None else None
    _record_derived_offset(derived_rb, rb_life, "off_rb_lifetime", rep)
    rep.unproven_bounds_only.extend(["off_blob_str_len", "off_blob_str_cap", "blob_struct_size"])


def _check_ai_hook_entry(pe: PEImage, kv: dict[str, str], name: str, rep: SpecReport) -> int | None:
    rva = check_prologue(pe, f"ai_hooks.{name}", (kv[f"{name}_rva"], kv[f"{name}_prologue"]), rep.errors)
    plen = parse_dec(kv[f"{name}_patch_len"])
    pro_hex = kv[f"{name}_prologue"]
    pro_bytes = bytes.fromhex(pro_hex) if PROLOGUE_RE.fullmatch(pro_hex) and len(pro_hex) % 2 == 0 else b""
    if plen is None or plen < MIN_PATCH_LEN or plen > AI_HOOKS_MAX_PATCH_LEN or plen > len(pro_bytes):
        rep.errors.append(f"ai_hooks.{name}:patch_len_invalid")
    elif plen == AI_HOOKS_MAX_PATCH_LEN and pro_bytes[:5] == b"\x48\x85\xc9\x0f\x84" and rva is not None:
        rel32 = struct.unpack_from("<i", pro_bytes, 5)[0]
        if not pe.rva_in_image(rva + AI_HOOKS_MAX_PATCH_LEN + rel32, require_exec=True):
            rep.errors.append(f"ai_hooks.{name}:rel32_branch_target_invalid")
    if rva is not None:
        rep.prologue_verified.append(f"{name}_rva")
    return rva


def _check_ai_hooks_offsets(kv: dict[str, str], rep: SpecReport) -> None:
    for key in AI_HOOKS_OFFSETS:
        val = parse_hex(kv[key])
        limit = AI_HOOKS_OFFSET_LIMITS[key]
        if val is None or val >= limit:
            rep.errors.append(f"ai_hooks.{key}:offset_invalid")
        elif key in AI_HOOKS_ALIGN8 and (val % PTR_ALIGN) != 0:
            rep.errors.append(f"ai_hooks.{key}:align8_invalid")
        elif key in AI_HOOKS_ALIGN4 and (val % WORD_ALIGN) != 0:
            rep.errors.append(f"ai_hooks.{key}:align4_invalid")
        else:
            rep.unproven_bounds_only.append(key)


def verify_ai_hooks_spec(pe: PEImage, text: str, expected_log_only: int | None) -> SpecReport:
    """Verify ai_hooks.spec header, 17 hook prologues, 6 helper prologues, 4 addrs, and 11 offsets."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_AI_HOOKS_BYTES:
        rep.errors.append("ai_hooks:file_too_large")
    hook_keys = tuple(k for name in AI_HOOKS_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue"))
    expected_keys = (
        "schema",
        "build",
        "image_size",
        "log_only",
        *hook_keys,
        *AI_HOOKS_HELPERS,
        *AI_HOOKS_ADDRS,
        *AI_HOOKS_OFFSETS,
    )
    if tuple(order) != expected_keys:
        rep.errors.append("ai_hooks:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, "ai_hooks", kv, "1", expected_log_only))
    lo = parse_dec(kv["log_only"])
    if lo in (0, 1):
        rep.log_only = lo
    seen_hooks: set[int] = set()
    for name in AI_HOOKS_HOOKS:
        rva = _check_ai_hook_entry(pe, kv, name, rep)
        if rva is not None:
            if rva in seen_hooks:
                rep.errors.append(f"ai_hooks.{name}:duplicate_hook_rva")
            seen_hooks.add(rva)
    for key in AI_HOOKS_HELPERS:
        if check_api_entry(pe, f"ai_hooks.{key}", kv[key], rep.errors) is not None:
            rep.prologue_verified.append(key)
    for key in AI_HOOKS_ADDRS:
        val = parse_hex(kv[key])
        if val is None or not pe.rva_in_image(val):
            rep.errors.append(f"ai_hooks.{key}:addr_not_in_image")
        else:
            rep.unproven_bounds_only.append(key)
    _check_ai_hooks_offsets(kv, rep)
    return rep


def run_ai_hooks_self_test(pe: PEImage, ai_text: str, expected_log_only: int | None) -> list[str]:
    """Verify 1-byte prologue mutation fails cleanly on ai_hooks.spec."""
    mutated: list[str] = []
    for line in ai_text.splitlines():
        if line.startswith("auto_acquire_prologue="):
            bad_ch = "0" if line[-1].lower() != "0" else "1"
            mutated.append(line[:-1] + bad_ch)
        else:
            mutated.append(line)
    rep = verify_ai_hooks_spec(pe, "\n".join(mutated) + "\n", expected_log_only)
    if not any("prologue_mismatch" in e for e in rep.errors):
        return ["self_test:ai_hooks_failed_to_catch_prologue_mutation"]
    return []


def _verify_optional_ai_hooks(
    pe: PEImage,
    mods: Path,
    expected_log_only: int | None,
    summaries: list[str],
    *,
    self_test: bool = False,
) -> tuple[list[str], int | None]:
    ai_path = mods / "ai_hooks.spec"
    if not ai_path.is_file():
        return [], None
    ai_text, ai_err = _read_spec_ascii("ai_hooks.spec", ai_path)
    if ai_err is not None or ai_text is None:
        return [ai_err or "ai_hooks.spec:read_error"], None
    rai = verify_ai_hooks_spec(pe, ai_text, expected_log_only)
    summaries.append(_format_summary("ai_hooks.spec", ai_text, rai))
    errs = list(rai.errors)
    if self_test:
        errs.extend(run_ai_hooks_self_test(pe, ai_text, expected_log_only))
    return errs, rai.log_only


def verify_client_scars_spec(pe: PEImage, text: str, expected_log_only: int | None) -> SpecReport:
    """Verify client_scars.spec header, 4 hook prologues, derived offsets, and struct bounds."""
    rep = SpecReport()
    order, kv, errs = parse_spec_lines(text)
    rep.errors.extend(errs)
    if len(text) >= MAX_CLIENT_SCARS_BYTES:
        rep.errors.append("client_scars:file_too_large")
    hook_keys = tuple(
        k for name in CLIENT_SCARS_HOOKS for k in (f"{name}_rva", f"{name}_patch_len", f"{name}_prologue")
    )
    expected_keys = ("schema", "build", "image_size", "log_only", *hook_keys, *CLIENT_SCARS_OFFSETS)
    if tuple(order) != expected_keys:
        rep.errors.append("client_scars:key_order_or_set_mismatch")
        return rep
    rep.total_keys = len(order)
    rep.errors.extend(check_header_common(pe, "client_scars", kv, "2", expected_log_only))
    lo = parse_dec(kv["log_only"])
    if lo in (0, 1):
        rep.log_only = lo
    blob_rva: int | None = None
    rb_init_rva: int | None = None
    for name in CLIENT_SCARS_HOOKS:
        rva = _check_hook_entry(pe, "client_scars", kv, name, rep)
        if name == "blob_spawn":
            blob_rva = rva
        elif name == "rigid_body_init_timers":
            rb_init_rva = rva
    _check_client_scars_offsets(pe, kv, blob_rva, rb_init_rva, rep)
    return rep


def run_client_scars_self_test(client_pe: PEImage, scars_text: str, expected_log_only: int | None) -> list[str]:
    """Verify 1-byte prologue and offset mutations fail cleanly on client_scars.spec."""
    errors: list[str] = []
    mutated_lines: list[str] = []
    for line in scars_text.splitlines():
        if line.startswith("register_dead_body_prologue="):
            bad_ch = "0" if line[-1].lower() != "0" else "1"
            mutated_lines.append(line[:-1] + bad_ch)
        else:
            mutated_lines.append(line)
    rep_pro = verify_client_scars_spec(client_pe, "\n".join(mutated_lines) + "\n", expected_log_only)
    if not any("prologue_mismatch" in e for e in rep_pro.errors):
        errors.append("self_test:client_scars_failed_to_catch_prologue_mutation")
    mutated_off: list[str] = []
    for line in scars_text.splitlines():
        if line.startswith("off_blob_fade_out="):
            cur = parse_hex(line.split("=", 1)[1])
            mutated_off.append(f"off_blob_fade_out={hex((cur if cur is not None else 0) + 4)}")
        else:
            mutated_off.append(line)
    rep_off = verify_client_scars_spec(client_pe, "\n".join(mutated_off) + "\n", expected_log_only)
    if "client_scars.off_blob_fade_out:code_derivation_mismatch" not in rep_off.errors:
        errors.append("self_test:client_scars_failed_to_catch_fade_offset_mutation")
    mutated_rb: list[str] = []
    for line in scars_text.splitlines():
        if line.startswith("off_rb_lifetime="):
            cur = parse_hex(line.split("=", 1)[1])
            mutated_rb.append(f"off_rb_lifetime={hex((cur if cur is not None else 0) + 4)}")
        else:
            mutated_rb.append(line)
    rep_rb = verify_client_scars_spec(client_pe, "\n".join(mutated_rb) + "\n", expected_log_only)
    if "client_scars.off_rb_lifetime:code_derivation_mismatch" not in rep_rb.errors:
        errors.append("self_test:client_scars_failed_to_catch_rb_lifetime_mutation")
    return errors


def _verify_client_scars_sub(ctx: _ClientSubCtx) -> list[str]:
    sc_text, sc_err = _read_spec_ascii("client_scars.spec", ctx.mods / "client_scars.spec")
    if sc_err is not None or sc_text is None:
        return [sc_err or "client_scars.spec:read_error"]
    rsc = verify_client_scars_spec(ctx.client_pe, sc_text, ctx.expected_log_only)
    ctx.summaries.append(_format_summary("client_scars.spec", sc_text, rsc))
    errors = list(rsc.errors)
    if ctx.ch_log_only is not None and rsc.log_only is not None and ctx.ch_log_only != rsc.log_only:
        errors.append("client_host:scars_log_only_mismatch")
    if ctx.self_test:
        errors.extend(run_client_scars_self_test(ctx.client_pe, sc_text, ctx.expected_log_only))
    return errors


def _verify_client_graphics_sub(ctx: _ClientSubCtx) -> list[str]:
    gx_text, gx_err = _read_spec_ascii("client_graphics.spec", ctx.mods / "client_graphics.spec")
    if gx_err is not None or gx_text is None:
        return [gx_err or "client_graphics.spec:read_error"]
    rgx = verify_client_graphics_spec(ctx.client_pe, gx_text, ctx.expected_log_only)
    ctx.summaries.append(_format_summary("client_graphics.spec", gx_text, rgx))
    errors = list(rgx.errors)
    if ctx.ch_log_only is not None and rgx.log_only is not None and ctx.ch_log_only != rgx.log_only:
        errors.append("client_host:graphics_log_only_mismatch")
    if ctx.self_test:
        errors.extend(run_client_gfx_self_test(ctx.client_pe, gx_text, ctx.expected_log_only))
    return errors


def _verify_client_sub_specs(ctx: _ClientSubCtx, ch_kv: dict[str, str]) -> list[str]:
    errors: list[str] = []
    if ch_kv["enable_bridge"] == "1":
        cb_text, cb_err = _read_spec_ascii("client_bridge.spec", ctx.mods / "client_bridge.spec")
        if cb_err is not None or cb_text is None:
            errors.append(cb_err or "client_bridge.spec:read_error")
        else:
            rcb = verify_bridge_spec(ctx.client_pe, cb_text, ctx.expected_log_only, prefix="client_bridge")
            ctx.summaries.append(_format_summary("client_bridge.spec", cb_text, rcb))
            errors.extend(rcb.errors)
            if ctx.ch_log_only is not None and rcb.log_only is not None and ctx.ch_log_only != rcb.log_only:
                errors.append("client_host:bridge_log_only_mismatch")
    if ch_kv["enable_held_ground"] == "1":
        hg_text, hg_err = _read_spec_ascii("client_held_ground.spec", ctx.mods / "client_held_ground.spec")
        if hg_err is not None or hg_text is None:
            errors.append(hg_err or "client_held_ground.spec:read_error")
        else:
            rhg = verify_client_held_ground_spec(ctx.client_pe, hg_text, ctx.expected_log_only)
            ctx.summaries.append(_format_summary("client_held_ground.spec", hg_text, rhg))
            errors.extend(rhg.errors)
            if ctx.ch_log_only is not None and rhg.log_only is not None and ctx.ch_log_only != rhg.log_only:
                errors.append("client_host:held_ground_log_only_mismatch")
            if ctx.self_test:
                errors.extend(run_client_hg_self_test(ctx.client_pe, hg_text, ctx.expected_log_only))
    if ch_kv["enable_scars"] == "1":
        errors.extend(_verify_client_scars_sub(ctx))
    if ch_kv.get("enable_graphics") == "1":
        errors.extend(_verify_client_graphics_sub(ctx))
    return errors


def run_client_host_self_test(pe: PEImage, ch_text: str, expected_log_only: int | None) -> list[str]:
    """Negative self-test mutations ensuring out-of-order/invalid enable_graphics keys fail closed."""
    errs: list[str] = []
    base_lines = [ln for ln in ch_text.splitlines() if not ln.startswith("enable_graphics=")]
    base = "\n".join(base_lines) + "\n"
    rep_flag = verify_client_host_spec(pe, base + "enable_graphics=2\n", expected_log_only)
    if "client_host.enable_graphics:flag_invalid" not in rep_flag.errors:
        errs.append("self_test:client_host_bad_enable_graphics_accepted")
    rep_unknown = verify_client_host_spec(pe, base + "unexpected_key=0\n", expected_log_only)
    if "client_host:key_order_or_set_mismatch" not in rep_unknown.errors:
        errs.append("self_test:client_host_unknown_trailing_key_accepted")
    reordered = "\n".join([*base_lines[:-1], "enable_graphics=0", base_lines[-1]]) + "\n"
    rep_order = verify_client_host_spec(pe, reordered, expected_log_only)
    if "client_host:key_order_or_set_mismatch" not in rep_order.errors:
        errs.append("self_test:client_host_out_of_order_enable_graphics_accepted")
    return errs


def _verify_optional_client_bridge(
    client_bin: Path | None,
    mods: Path,
    expected_log_only: int | None,
    summaries: list[str],
    *,
    self_test: bool = False,
) -> tuple[list[str], ClientPinFlags]:
    if client_bin is None:
        return [], ClientPinFlags()
    if not client_bin.is_file():
        return ["client_host:missing_client_bin"], ClientPinFlags(include_client=True)
    ch_text, ch_err = _read_spec_ascii("client_host.spec", mods / "client_host.spec")
    if ch_err is not None or ch_text is None:
        return [ch_err or "client_host.spec:read_error"], ClientPinFlags(include_client=True)
    ch_order, ch_kv, ch_parse_errs = parse_spec_lines(ch_text)
    if (
        ch_parse_errs
        or tuple(ch_order) not in (CLIENT_HOST_KEYS, CLIENT_HOST_KEYS_WITH_GRAPHICS)
        or not re.fullmatch(r"[0-9a-f]{64}", ch_kv["file_sha256"])
    ):
        return ["client_host:spec_invalid"], ClientPinFlags(include_client=True)
    try:
        client_pe = PEImage(client_bin, expected_sha256=ch_kv["file_sha256"])
    except (OSError, ValueError):
        return ["client_host:client_binary_invalid_or_sha256_mismatch"], ClientPinFlags(include_client=True)
    rch = verify_client_host_spec(client_pe, ch_text, expected_log_only)
    summaries.append(_format_summary("client_host.spec", ch_text, rch))
    extra_errs = run_client_host_self_test(client_pe, ch_text, expected_log_only) if self_test else []
    sub_ctx = _ClientSubCtx(client_pe, mods, rch.log_only, expected_log_only, summaries, self_test)
    sub_errs = _verify_client_sub_specs(sub_ctx, ch_kv)
    pin_flags = ClientPinFlags(
        include_client=True,
        bridge_enabled=ch_kv["enable_bridge"] == "1",
        hg_enabled=ch_kv["enable_held_ground"] == "1",
        gfx_enabled=ch_kv.get("enable_graphics") == "1",
        scars_enabled=ch_kv["enable_scars"] == "1",
    )
    return [*rch.errors, *extra_errs, *sub_errs], pin_flags


def _run_pin_check(args: argparse.Namespace, pin_flags: ClientPinFlags, summaries: list[str]) -> list[str]:
    if not args.check_pin:
        return []
    if args.bundle_dir is None:
        return ["pin:bundle_dir_required"]
    ep, pin_sha = verify_pin_with_flags(args.bundle_dir, args.expected_run_id, args.expected_archive, pin_flags)
    if pin_sha:
        summaries.append(f"pin sha256={pin_sha} status={'PASS' if not ep else 'FAIL'}")
    return ep


def main(argv: list[str] | None = None) -> int:
    """CLI entry point for read-only spec verification."""
    args = _build_arg_parser().parse_args(argv)

    if args.server_bin is None or not args.server_bin.is_file():
        print("VERDICT: FAIL (missing_server_bin)")
        return 1
    try:
        pe = PEImage(args.server_bin, expected_sha256=EXPECTED_SERVER_SHA256)
    except (OSError, ValueError) as exc:
        print(f"VERDICT: FAIL ({exc})")
        return 1

    mods = resolve_spec_dir(args.bundle_dir, args.spec_dir)
    s2_text, s2_err = _read_spec_ascii("step2.spec", mods / "step2.spec")
    br_text, br_err = _read_spec_ascii("bridge.spec", mods / "bridge.spec")
    co_path = args.carryover_spec if args.carryover_spec is not None else (mods / "carryover.spec")
    co_text, co_err = _read_spec_ascii("carryover.spec", co_path)

    read_errors = [err for err in (s2_err, br_err, co_err) if err is not None]
    if read_errors or s2_text is None or br_text is None or co_text is None:
        print(f"VERDICT: FAIL ({'; '.join(read_errors)})")
        return 1

    r2 = verify_step2_spec(pe, s2_text)
    rb = verify_bridge_spec(pe, br_text, args.expected_log_only)
    rc = verify_carryover_spec(pe, co_text, args.expected_carryover_schema, args.expected_log_only)

    all_errors = [*r2.errors, *rb.errors, *rc.errors]
    if rb.log_only is not None and rc.log_only is not None and rb.log_only != rc.log_only:
        all_errors.append("spec:bridge_carryover_log_only_mismatch")
    summaries = [
        _format_summary("step2.spec", s2_text, r2),
        _format_summary("bridge.spec", br_text, rb),
        _format_summary("carryover.spec", co_text, rc),
    ]
    ai_errs, ai_lo = _verify_optional_ai_hooks(pe, mods, args.expected_log_only, summaries, self_test=args.self_test)
    all_errors.extend(ai_errs)
    peer_lo = rc.log_only if rc.log_only is not None else rb.log_only
    if ai_lo is not None and peer_lo is not None and ai_lo != peer_lo:
        all_errors.append("spec:ai_hooks_log_only_mismatch")
    client_errs, pin_flags = _verify_optional_client_bridge(
        args.client_bin, mods, args.expected_log_only, summaries, self_test=args.self_test
    )
    all_errors.extend(client_errs)
    all_errors.extend(_run_pin_check(args, pin_flags, summaries))

    if args.self_test:
        est = run_self_test(pe, co_text, args.expected_carryover_schema, args.expected_log_only)
        all_errors.extend(est)
        summaries.append(f"self_test_mutations status={'PASS' if not est else 'FAIL'}")

    print(f"VERDICT: {'PASS' if not all_errors else 'FAIL'}")
    print(f"build={EXPECTED_BUILD} server_sha256={pe.sha256} (exact_match=1)")
    for line in summaries:
        print(f"  {line}")
    if all_errors:
        print("FAILURES:")
        for err in all_errors:
            print(f"  - {err}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
