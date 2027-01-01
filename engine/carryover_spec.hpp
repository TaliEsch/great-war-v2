#ifndef TGWV2_CARRYOVER_SPEC_HPP
#define TGWV2_CARRYOVER_SPEC_HPP

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <string_view>
#include <utility>

#include "bridge_spec.hpp"
#include "spec.hpp"

namespace tgwv2::carryover_spec {

inline constexpr std::size_t kMaxSpecBytes = 8192U;
inline constexpr std::size_t kHelperCount = 18U;
inline constexpr std::size_t kAddrCount = 17U;
inline constexpr std::size_t kOffsetCount = 25U;

enum class HelperId : std::uint8_t {
    kGetCurrentInstance = 0,
    kGetCompByTypeId = 1,
    kApplyDamage = 2,
    kDamageCtxCtor = 3,
    kDamageCtxDtor = 4,
    kGetConnectorPoints = 5,
    kGetAdjacentEdges = 6,
    kGetObjectOnEdge = 7,
    kEngineFree = 8,
    kGetObjectType = 9,
    kGetTypeComp = 10,
    kPlaceEntDefault = 11,
    kPlaceEntInit = 12,
    kPlaceEntDtor = 13,
    kFindSnap = 14,
    kEngineAlloc = 15,
    kSetClear = 16,
    kGetTerrainRegionBits = 17,
};

enum class AddrId : std::uint8_t {
    kGlobalTacticalRegionId = 0,
    kCompIdDamageable = 1,
    kCompIdTrench = 2,
    kCompIdStructure = 3,
    kVtDamageablePrimary = 4,
    kVtDamageableSecondary = 5,
    kVtTrenchPrimary = 6,
    kVtTrenchSecondary = 7,
    kRetTacticalReturn = 8,
    kRttiPlayer = 9,
    kTypeCompIdStructure = 10,
    kTypeCompIdSnap = 11,
    kCompIdPosition = 12,
    kRetSellSetupOcc = 13,
    kRetBuildImpl = 14,
    kRetBuildAi = 15,
    kRetBuildAlt = 16,
};

enum class OffId : std::uint8_t {
    kInstObjMgr = 0,
    kObjMgrFindVslot = 1,
    kDmgCurHp = 2,
    kDmgMaxHp = 3,
    kDmgSecondaryVt = 4,
    kDmgCtxFlags = 5,
    kTrenchOccVec = 6,
    kTrenchSecondaryVt = 7,
    kInstSettings = 8,
    kSettingsStrategic = 9,
    kGoId = 10,
    kGoFlags = 11,
    kGoGetOwnerVslot = 12,
    kPlayerGetGridVslot = 13,
    kGoGetTypeVslot = 14,
    kSnapRequired = 15,
    kPlaceEntSet = 16,
    kPlaceEntSize = 17,
    kPlaceFlags = 18,
    kCompOwner = 19,
    kPosX = 20,
    kPosY = 21,
    kPlaceX = 22,
    kPlaceY = 23,
    kPlaceReason = 24,
};

// Runtime-loaded Deep Front carry-over specification (schema=7; engine/specs/carryover.spec per 22 Dec
// OWNER-DECISIONS.md). C++ source carries no build-specific RVAs, vtable RVAs, struct offsets, or prologues.
struct CarryoverSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    bridge_spec::HookSpec recreate_state{};
    bridge_spec::HookSpec cache_data{};
    bridge_spec::HookSpec load_save{};
    bridge_spec::HookSpec sell_structure{};
    bridge_spec::HookSpec upgrade_structure{};
    bridge_spec::HookSpec validate_place{};
    bool has_remains_lifetime = false;
    bridge_spec::HookSpec remains_lifetime{};
    std::array<bridge_spec::ApiSpec, kHelperCount> helpers{};
    std::array<unsigned long, kAddrCount> addrs{};
    std::array<unsigned long, kOffsetCount> offsets{};
};

inline constexpr std::array<std::string_view, kHelperCount> kHelperKeys = {
    "fn_get_current_instance", "fn_get_comp_by_type_id", "fn_apply_damage",
    "fn_damage_ctx_ctor",      "fn_damage_ctx_dtor",     "fn_get_connector_points",
    "fn_get_adjacent_edges",   "fn_get_object_on_edge",  "fn_engine_free",
    "fn_get_object_type",      "fn_get_type_comp",       "fn_place_ent_default",
    "fn_place_ent_init",       "fn_place_ent_dtor",      "fn_find_snap",
    "fn_engine_alloc",         "fn_set_clear",           "fn_get_terrain_region_bits",
};

inline constexpr std::array<std::string_view, kAddrCount> kAddrKeys = {
    "rva_tactical_region_id",  "rva_comp_id_damageable", "rva_comp_id_trench",      "rva_comp_id_structure",
    "rva_vt_dmg_primary",      "rva_vt_dmg_secondary",   "rva_vt_trench_primary",   "rva_vt_trench_secondary",
    "rva_ret_tactical_return", "rva_rtti_player",        "rva_type_comp_id_struct", "rva_type_comp_id_snap",
    "rva_comp_id_position",    "rva_ret_sell_setup_occ", "rva_ret_build_impl",      "rva_ret_build_ai",
    "rva_ret_build_alt",
};

inline constexpr std::array<std::string_view, kOffsetCount> kOffsetKeys = {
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
    "off_go_get_type_vslot",
    "off_snap_required",
    "off_place_ent_set",
    "off_place_ent_size",
    "off_place_flags",
    "off_comp_owner",
    "off_pos_x",
    "off_pos_y",
    "off_place_x",
    "off_place_y",
    "off_place_reason",
};

namespace detail {

constexpr bool parse_header(std::string_view& text, CarryoverSpec& out) {
    bridge_spec::detail::CommonHeader hdr{};
    if (!bridge_spec::detail::parse_common_header(text, 7UL, hdr)) {
        return false;
    }
    out.schema = hdr.schema;
    out.build = hdr.build;
    out.image_size = hdr.image_size;
    out.log_only = hdr.log_only;
    return true;
}

constexpr bool parse_hooks(std::string_view& text, CarryoverSpec& out) {
    constexpr bridge_spec::detail::HookKeys kRecreateKeys = {
        .rva = "recreate_rva",
        .patch = "recreate_patch_len",
        .prologue = "recreate_prologue",
    };
    constexpr bridge_spec::detail::HookKeys kCacheKeys = {
        .rva = "cache_data_rva",
        .patch = "cache_data_patch_len",
        .prologue = "cache_data_prologue",
    };
    constexpr bridge_spec::detail::HookKeys kLoadKeys = {
        .rva = "load_save_rva",
        .patch = "load_save_patch_len",
        .prologue = "load_save_prologue",
    };
    constexpr bridge_spec::detail::HookKeys kSellKeys = {
        .rva = "sell_structure_rva",
        .patch = "sell_structure_patch_len",
        .prologue = "sell_structure_prologue",
    };
    constexpr bridge_spec::detail::HookKeys kUpgradeKeys = {
        .rva = "upgrade_structure_rva",
        .patch = "upgrade_structure_patch_len",
        .prologue = "upgrade_structure_prologue",
    };
    constexpr bridge_spec::detail::HookKeys kValidateKeys = {
        .rva = "validate_place_rva",
        .patch = "validate_place_patch_len",
        .prologue = "validate_place_prologue",
    };
    return bridge_spec::detail::parse_hook(text, kRecreateKeys, out.recreate_state) &&
           bridge_spec::detail::parse_hook(text, kCacheKeys, out.cache_data) &&
           bridge_spec::detail::parse_hook(text, kLoadKeys, out.load_save) &&
           bridge_spec::detail::parse_hook(text, kSellKeys, out.sell_structure) &&
           bridge_spec::detail::parse_hook(text, kUpgradeKeys, out.upgrade_structure) &&
           bridge_spec::detail::parse_hook(text, kValidateKeys, out.validate_place);
}

constexpr bool aligned_offsets(const CarryoverSpec& out) {
    constexpr std::array<OffId, 14> kAlign8 = {
        OffId::kInstObjMgr,        OffId::kObjMgrFindVslot,    OffId::kDmgSecondaryVt,    OffId::kTrenchOccVec,
        OffId::kTrenchSecondaryVt, OffId::kInstSettings,       OffId::kSettingsStrategic, OffId::kGoFlags,
        OffId::kGoGetOwnerVslot,   OffId::kPlayerGetGridVslot, OffId::kGoGetTypeVslot,    OffId::kPlaceEntSet,
        OffId::kPlaceEntSize,      OffId::kCompOwner,
    };
    constexpr std::array<OffId, 10> kAlign4 = {
        OffId::kDmgCurHp, OffId::kDmgMaxHp, OffId::kDmgCtxFlags, OffId::kGoId,   OffId::kPlaceFlags,
        OffId::kPosX,     OffId::kPosY,     OffId::kPlaceX,      OffId::kPlaceY, OffId::kPlaceReason,
    };
    const auto off = [&out](OffId id) { return out.offsets[static_cast<std::size_t>(id)]; };
    return std::ranges::all_of(kAlign8, [&](OffId id) { return (off(id) % 8UL) == 0UL; }) &&
           std::ranges::all_of(kAlign4, [&](OffId id) { return (off(id) % 4UL) == 0UL; });
}

constexpr bool bounded_offsets(const CarryoverSpec& out) {
    constexpr std::array<std::pair<OffId, unsigned long>, 25> kLimits = {
        {
            {OffId::kInstObjMgr, 0x1000UL},
            {OffId::kObjMgrFindVslot, 0x400UL},
            {OffId::kDmgCurHp, 0x400UL},
            {OffId::kDmgMaxHp, 0x400UL},
            {OffId::kDmgSecondaryVt, 0x400UL},
            {OffId::kDmgCtxFlags, 0x60UL},
            {OffId::kTrenchOccVec, 0x400UL},
            {OffId::kTrenchSecondaryVt, 0x2000UL},
            {OffId::kInstSettings, 0x1000UL},
            {OffId::kSettingsStrategic, 0x2000UL},
            {OffId::kGoId, 0x200UL},
            {OffId::kGoFlags, 0x200UL},
            {OffId::kGoGetOwnerVslot, 0x400UL},
            {OffId::kPlayerGetGridVslot, 0x400UL},
            {OffId::kGoGetTypeVslot, 0x400UL},
            {OffId::kSnapRequired, 0x400UL},
            {OffId::kPlaceEntSet, 0x400UL},
            {OffId::kPlaceEntSize, 0x4001UL},
            {OffId::kPlaceFlags, 0x10001UL},
            {OffId::kCompOwner, 0x100UL},
            {OffId::kPosX, 0x400UL},
            {OffId::kPosY, 0x400UL},
            {OffId::kPlaceX, 0x40UL},
            {OffId::kPlaceY, 0x40UL},
            {OffId::kPlaceReason, 0x100UL},
        },
    };
    const auto off = [&out](OffId id) { return out.offsets[static_cast<std::size_t>(id)]; };
    const bool upper_ok = std::ranges::all_of(kLimits, [&](auto pair) { return off(pair.first) < pair.second; });
    // Entity header fields occupy [0, 0x38) and the trailing ignore-set header occupies at least 0x60 bytes.
    return upper_ok && off(OffId::kDmgSecondaryVt) > 0UL && off(OffId::kDmgCtxFlags) >= 4UL &&
           off(OffId::kTrenchSecondaryVt) > 0UL && off(OffId::kGoId) >= 8UL && off(OffId::kGoFlags) >= 8UL &&
           off(OffId::kCompOwner) >= 8UL && off(OffId::kPosX) >= 8UL && off(OffId::kPosY) == off(OffId::kPosX) + 4UL &&
           off(OffId::kPlaceX) >= 8UL && off(OffId::kPlaceY) == off(OffId::kPlaceX) + 4UL &&
           off(OffId::kPlaceReason) >= 0x18UL && off(OffId::kPlaceEntSet) >= 0x38UL &&
           off(OffId::kPlaceEntSize) >= off(OffId::kPlaceEntSet) + 0x60UL &&
           off(OffId::kPlaceFlags) == (4UL * off(OffId::kPlaceEntSize));
}

constexpr bool valid_offsets(const CarryoverSpec& out) {
    return aligned_offsets(out) && bounded_offsets(out);
}

template <std::size_t N>
constexpr bool parse_hex_table(std::string_view& text, const std::array<std::string_view, N>& keys,
                               std::array<unsigned long, N>& out) {
    std::string_view val;
    for (std::size_t i = 0; i < N; ++i) {
        if (!spec::detail::take_line(text, keys[i], val) || !spec::detail::parse_hex32(val, out[i])) {
            return false;
        }
    }
    return true;
}

constexpr bool parse_helpers(std::string_view& text, CarryoverSpec& out) {
    for (std::size_t i = 0; i < kHelperCount; ++i) {
        if (!bridge_spec::detail::parse_api_entry(text, kHelperKeys[i], out.helpers[i])) {
            return false;
        }
    }
    return true;
}

constexpr bool valid_spec_bounds(const CarryoverSpec& out) {
    if (!bridge_spec::detail::valid_hook(out.image_size, out.recreate_state) ||
        !bridge_spec::detail::valid_hook(out.image_size, out.cache_data) ||
        !bridge_spec::detail::valid_hook(out.image_size, out.load_save) ||
        !bridge_spec::detail::valid_hook(out.image_size, out.sell_structure) ||
        !bridge_spec::detail::valid_hook(out.image_size, out.upgrade_structure) ||
        !bridge_spec::detail::valid_hook(out.image_size, out.validate_place) ||
        (out.has_remains_lifetime && !bridge_spec::detail::valid_hook(out.image_size, out.remains_lifetime)) ||
        !valid_offsets(out)) {
        return false;
    }
    const auto limit = out.image_size;
    const bool helpers_ok = std::ranges::all_of(
        out.helpers, [limit](const bridge_spec::ApiSpec& h) { return bridge_spec::detail::valid_api(limit, h); });
    const bool addrs_ok =
        std::ranges::all_of(out.addrs, [limit](unsigned long rva) { return rva != 0UL && rva < limit; });
    return helpers_ok && addrs_ok;
}

} // namespace detail

constexpr bool parse(std::string_view text, CarryoverSpec& out) {
    out = {};
    if (text.empty() || text.size() >= kMaxSpecBytes || !detail::parse_header(text, out) ||
        !detail::parse_hooks(text, out)) {
        return false;
    }
    if (!detail::parse_helpers(text, out) || !detail::parse_hex_table(text, kAddrKeys, out.addrs) ||
        !detail::parse_hex_table(text, kOffsetKeys, out.offsets)) {
        return false;
    }
    if (!text.empty()) {
        constexpr bridge_spec::detail::HookKeys kRemainsKeys = {
            .rva = "remains_lifetime_rva",
            .patch = "remains_lifetime_patch_len",
            .prologue = "remains_lifetime_prologue",
        };
        if (!bridge_spec::detail::parse_hook(text, kRemainsKeys, out.remains_lifetime)) {
            return false;
        }
        out.has_remains_lifetime = true;
    }
    return text.empty() && detail::valid_spec_bounds(out);
}

} // namespace tgwv2::carryover_spec

#endif
