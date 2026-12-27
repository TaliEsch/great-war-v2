#ifndef TGWV2_CLIENT_HELD_GROUND_SPEC_HPP
#define TGWV2_CLIENT_HELD_GROUND_SPEC_HPP

#include <array>
#include <cstddef>
#include <string_view>

#include "bridge_spec.hpp"
#include "spec.hpp"
#include "step.hpp"

namespace tgwv2::client_hg_spec {

inline constexpr unsigned long kSchema = 1UL;
inline constexpr std::size_t kHelperCount = 7U;
inline constexpr std::size_t kAddrCount = 4U;
inline constexpr std::size_t kOffCount = 13U;
inline constexpr unsigned long kMaxOffset = 0x1000UL;

inline constexpr unsigned long kMinPatchLen = 5UL;
inline constexpr unsigned long kMaxPatchLen = 16UL;

enum class HelperId : std::uint8_t {
    kGetCurrentInstance = 0,
    kGetObjectPos = 1,
    kGetTerrainRegionBits = 2,
    kLuaIsObjectInState = 3,
    kLuaIsStateValid = 4,
    kLuaGetPlayers = 5,
    kLuaIsPlayerHuman = 6,
};

enum class AddrId : std::uint8_t {
    kRetGridMask = 0,
    kRetValidatePlace = 1,
    kRetValidateChain = 2,
    kRetPlaceRegionCheck = 3,
};

enum class OffId : std::uint8_t {
    kPlayerCpOwnerVslot = 0,
    kCpOwnerTreeHead = 1,
    kInstTerrainVslot = 2,
    kInstPlayerMgrVslot = 3,
    kPmgrBegin = 4,
    kPmgrEnd = 5,
    kPlayerIsHuman = 6,
    kObjFlags = 7,
    kTreeLeft = 8,
    kTreeParent = 9,
    kTreeRight = 10,
    kTreeIsNil = 11,
    kTreeObj = 12,
};

struct ClientHeldGroundSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    bridge_spec::HookSpec get_friendly_bits{};
    bridge_spec::HookSpec is_loc_in_mask{};
    std::array<bridge_spec::ApiSpec, kHelperCount> helpers{};
    std::array<unsigned long, kAddrCount> addrs{};
    std::array<unsigned long, kOffCount> offs{};
};

constexpr const bridge_spec::ApiSpec& helper(const ClientHeldGroundSpec& s, HelperId id) {
    return s.helpers[static_cast<std::size_t>(id)];
}

constexpr unsigned long addr(const ClientHeldGroundSpec& s, AddrId id) {
    return s.addrs[static_cast<std::size_t>(id)];
}

constexpr unsigned long off(const ClientHeldGroundSpec& s, OffId id) {
    return s.offs[static_cast<std::size_t>(id)];
}

namespace detail {

inline bool read_key(const ClientHostApi& host, const char* key, std::array<char, 160>& buf, std::string_view& val) {
    DWORD len = 0UL;
    if (!host.read_spec_key("client_held_ground.spec", key, buf.data(), static_cast<DWORD>(buf.size()), &len) ||
        len == 0UL || len >= buf.size()) {
        return false;
    }
    val = {buf.data(), len};
    return true;
}

inline bool read_dec_key(const ClientHostApi& host, const char* key, unsigned long& out) {
    std::array<char, 160> buf{};
    std::string_view val;
    return read_key(host, key, buf, val) && spec::detail::parse_dec(val, out);
}

inline bool read_hex_key(const ClientHostApi& host, const char* key, unsigned long& out) {
    std::array<char, 160> buf{};
    std::string_view val;
    return read_key(host, key, buf, val) && spec::detail::parse_hex32(val, out);
}

struct HookKeyNames {
    const char* rva;
    const char* len;
    const char* pro;
};

inline bool read_hook_spec(const ClientHostApi& host, HookKeyNames keys, unsigned long image_size,
                           bridge_spec::HookSpec& out) {
    std::array<char, 160> buf{};
    std::string_view pro;
    if (!read_hex_key(host, keys.rva, out.rva) || !read_dec_key(host, keys.len, out.patch_len) ||
        !read_key(host, keys.pro, buf, pro)) {
        return false;
    }
    if (!spec::detail::parse_hex_bytes(pro, out.prologue, out.prologue_len)) {
        return false;
    }
    return out.patch_len >= kMinPatchLen && out.patch_len <= kMaxPatchLen && out.patch_len <= out.prologue_len &&
           out.rva < image_size && out.prologue_len <= image_size - out.rva;
}

inline bool read_api_spec(const ClientHostApi& host, const char* key, unsigned long image_size,
                          bridge_spec::ApiSpec& out) {
    std::array<char, 160> buf{};
    std::string_view val;
    if (!read_key(host, key, buf, val)) {
        return false;
    }
    const auto sep = val.find(':');
    if (sep == std::string_view::npos || sep == 0U || sep + 1U >= val.size()) {
        return false;
    }
    const std::string_view rva_sv = val.substr(0U, sep);
    const std::string_view pro_sv = val.substr(sep + 1U);
    return spec::detail::parse_hex32(rva_sv, out.rva) &&
           spec::detail::parse_hex_bytes_min(pro_sv, out.prologue, out.prologue_len, spec::kMinApiPrologueBytes) &&
           out.rva < image_size && out.prologue_len <= image_size - out.rva;
}

inline bool load_helpers(const ClientHostApi& host, ClientHeldGroundSpec& out) {
    static constexpr std::array<const char*, kHelperCount> kNames = {
        "fn_get_current_instance", "fn_get_object_pos",  "fn_get_terrain_region_bits", "fn_lua_is_object_in_state",
        "fn_lua_is_state_valid",   "fn_lua_get_players", "fn_lua_is_player_human",
    };
    for (std::size_t i = 0; i < kHelperCount; ++i) {
        if (!read_api_spec(host, kNames[i], out.image_size, out.helpers[i])) {
            return false;
        }
    }
    return true;
}

inline bool load_addrs(const ClientHostApi& host, ClientHeldGroundSpec& out) {
    static constexpr std::array<const char*, kAddrCount> kNames = {
        "rva_ret_grid_mask",
        "rva_ret_validate_place",
        "rva_ret_validate_chain",
        "rva_ret_place_region_check",
    };
    for (std::size_t i = 0; i < kAddrCount; ++i) {
        if (!read_hex_key(host, kNames[i], out.addrs[i]) || out.addrs[i] >= out.image_size) {
            return false;
        }
    }
    return true;
}

inline bool load_offs(const ClientHostApi& host, ClientHeldGroundSpec& out) {
    static constexpr std::array<const char*, kOffCount> kNames = {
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
    };
    for (std::size_t i = 0; i < kOffCount; ++i) {
        if (!read_hex_key(host, kNames[i], out.offs[i]) || out.offs[i] > kMaxOffset) {
            return false;
        }
    }
    return (off(out, OffId::kPlayerCpOwnerVslot) % 8UL) == 0UL && (off(out, OffId::kInstTerrainVslot) % 8UL) == 0UL &&
           (off(out, OffId::kInstPlayerMgrVslot) % 8UL) == 0UL &&
           off(out, OffId::kPmgrEnd) >= off(out, OffId::kPmgrBegin);
}

} // namespace detail

inline bool load_from_host(const ClientHostApi& host, ClientHeldGroundSpec& out) {
    out = {};
    if (!detail::read_dec_key(host, "schema", out.schema) || out.schema != kSchema ||
        !detail::read_dec_key(host, "build", out.build) || out.build != spec::kBuildId ||
        !detail::read_hex_key(host, "image_size", out.image_size) || out.image_size != host.image_size ||
        !detail::read_dec_key(host, "log_only", out.log_only) || out.log_only > 1UL) {
        return false;
    }
    if ((out.log_only != 0UL) != host.is_dry_run) {
        return false;
    }
    static constexpr detail::HookKeyNames kFriendlyKeys{
        .rva = "get_friendly_bits_rva",
        .len = "get_friendly_bits_patch_len",
        .pro = "get_friendly_bits_prologue",
    };
    static constexpr detail::HookKeyNames kLocMaskKeys{
        .rva = "is_loc_in_mask_rva",
        .len = "is_loc_in_mask_patch_len",
        .pro = "is_loc_in_mask_prologue",
    };
    return detail::read_hook_spec(host, kFriendlyKeys, out.image_size, out.get_friendly_bits) &&
           detail::read_hook_spec(host, kLocMaskKeys, out.image_size, out.is_loc_in_mask) &&
           detail::load_helpers(host, out) && detail::load_addrs(host, out) && detail::load_offs(host, out);
}

} // namespace tgwv2::client_hg_spec

#endif
