#ifndef TGWV2_BRIDGE_SPEC_HPP
#define TGWV2_BRIDGE_SPEC_HPP

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <string_view>

#include "spec.hpp"

namespace tgwv2::bridge_spec {

inline constexpr std::size_t kMaxSpecBytes = 4096U;
inline constexpr std::size_t kApiCount = 28U;

enum class ApiId : std::uint8_t {
    kGettop = 0,
    kSettop = 1,
    kPushvalue = 2,
    kRemove = 3,
    kCheckstack = 4,
    kType = 5,
    kToboolean = 6,
    kTointeger = 7,
    kTonumber = 8,
    kTolstring = 9,
    kPushnil = 10,
    kPushboolean = 11,
    kPushinteger = 12,
    kPushnumber = 13,
    kPushlstring = 14,
    kPushstring = 15,
    kPushcclosure = 16,
    kPushlightuserdata = 17,
    kCreatetable = 18,
    kGetfield = 19,
    kSetfield = 20,
    kRawgeti = 21,
    kRawseti = 22,
    kGetmetatable = 23,
    kSetmetatable = 24,
    kPcall = 25,
    kNext = 26,
    kObjlen = 27,
};

struct HookSpec {
    unsigned long rva = 0;
    unsigned long patch_len = 0;
    unsigned long prologue_len = 0;
    std::array<unsigned char, spec::kMaxPrologueBytes> prologue{};
};

struct ApiSpec {
    unsigned long rva = 0;
    unsigned long prologue_len = 0;
    std::array<unsigned char, spec::kMaxPrologueBytes> prologue{};
};

// Runtime-loaded Lua bridge specification (engine/specs/bridge.spec per 22 Dec OWNER-DECISIONS.md).
// C++ source carries no build-specific RVAs, struct offsets, or LuaJIT C API byte patterns.
struct BridgeSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    unsigned long off_managed_script = 0;
    unsigned long off_script_state = 0;
    HookSpec call_global{};
    HookSpec lua_close{};
    std::array<ApiSpec, kApiCount> apis{};
};

inline constexpr std::array<std::string_view, kApiCount> kApiKeys = {
    "api_gettop",       "api_settop",       "api_pushvalue",
    "api_remove",       "api_checkstack",   "api_type",
    "api_toboolean",    "api_tointeger",    "api_tonumber",
    "api_tolstring",    "api_pushnil",      "api_pushboolean",
    "api_pushinteger",  "api_pushnumber",   "api_pushlstring",
    "api_pushstring",   "api_pushcclosure", "api_pushlightuserdata",
    "api_createtable",  "api_getfield",     "api_setfield",
    "api_rawgeti",      "api_rawseti",      "api_getmetatable",
    "api_setmetatable", "api_pcall",        "api_next",
    "api_objlen",
};

namespace detail {

struct HookKeys {
    std::string_view rva;
    std::string_view patch;
    std::string_view prologue;
};

constexpr bool parse_hook(std::string_view& text, HookKeys keys, HookSpec& out) {
    std::string_view val;
    const bool rva_ok = spec::detail::take_line(text, keys.rva, val) && spec::detail::parse_hex32(val, out.rva);
    const bool patch_ok =
        rva_ok && spec::detail::take_line(text, keys.patch, val) && spec::detail::parse_dec(val, out.patch_len);
    const bool pro_ok = patch_ok && spec::detail::take_line(text, keys.prologue, val) &&
                        spec::detail::parse_hex_bytes(val, out.prologue, out.prologue_len);
    return pro_ok;
}

constexpr bool parse_api_entry(std::string_view& text, std::string_view key, ApiSpec& out) {
    std::string_view val;
    if (!spec::detail::take_line(text, key, val)) {
        return false;
    }
    const auto colon = val.find(':');
    if (colon == std::string_view::npos || colon == 0U || colon + 1U >= val.size()) {
        return false;
    }
    const auto rva_text = val.substr(0, colon);
    const auto pro_text = val.substr(colon + 1U);
    return spec::detail::parse_hex32(rva_text, out.rva) &&
           spec::detail::parse_hex_bytes_min(pro_text, out.prologue, out.prologue_len, spec::kMinApiPrologueBytes);
}

constexpr bool valid_hook(unsigned long image_size, const HookSpec& h) {
    return h.rva != 0UL && h.rva < image_size && h.patch_len >= 5UL && h.patch_len <= 8UL &&
           h.patch_len <= h.prologue_len && h.prologue_len <= image_size - h.rva;
}

constexpr bool valid_api(unsigned long image_size, const ApiSpec& a) {
    return a.rva != 0UL && a.rva < image_size && a.prologue_len <= image_size - a.rva;
}

template <std::size_t N>
constexpr bool parse_api_table(std::string_view& text, const std::array<std::string_view, N>& keys,
                               std::array<ApiSpec, N>& out) {
    for (std::size_t i = 0; i < N; ++i) {
        if (!parse_api_entry(text, keys[i], out[i])) {
            return false;
        }
    }
    return true;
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

template <std::size_t NH, std::size_t NA, std::size_t NO> struct SpecTableKeys {
    const std::array<std::string_view, NH>* helpers = nullptr;
    const std::array<std::string_view, NA>* addrs = nullptr;
    const std::array<std::string_view, NO>* offsets = nullptr;
};

template <std::size_t NH, std::size_t NA, std::size_t NO, typename Spec>
constexpr bool parse_spec_tables(std::string_view& text, const SpecTableKeys<NH, NA, NO>& keys, Spec& out) {
    return keys.helpers != nullptr && keys.addrs != nullptr && keys.offsets != nullptr &&
           parse_api_table(text, *keys.helpers, out.helpers) && parse_hex_table(text, *keys.addrs, out.addrs) &&
           parse_hex_table(text, *keys.offsets, out.offsets);
}

template <std::size_t N> constexpr bool valid_api_table(unsigned long image_size, const std::array<ApiSpec, N>& apis) {
    return std::ranges::all_of(apis, [image_size](const ApiSpec& a) { return valid_api(image_size, a); });
}

template <std::size_t N>
constexpr bool valid_addr_table(unsigned long image_size, const std::array<unsigned long, N>& addrs) {
    return std::ranges::all_of(addrs, [image_size](unsigned long rva) { return rva != 0UL && rva < image_size; });
}

struct CommonHeader {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
};

constexpr bool parse_common_header(std::string_view& text, unsigned long expected_schema, CommonHeader& out) {
    std::string_view val;
    const bool ok_s = spec::detail::take_line(text, "schema", val) && spec::detail::parse_dec(val, out.schema) &&
                      out.schema == expected_schema;
    const bool ok_b = ok_s && spec::detail::take_line(text, "build", val) && spec::detail::parse_dec(val, out.build) &&
                      out.build == spec::kBuildId;
    const bool ok_i = ok_b && spec::detail::take_line(text, "image_size", val) &&
                      spec::detail::parse_hex32(val, out.image_size) && out.image_size >= 0x1000UL;
    return ok_i && spec::detail::take_line(text, "log_only", val) && spec::detail::parse_dec(val, out.log_only) &&
           out.log_only <= 1UL;
}

constexpr bool parse_header(std::string_view& text, BridgeSpec& out) {
    CommonHeader hdr{};
    if (!parse_common_header(text, 3UL, hdr)) {
        return false;
    }
    out.schema = hdr.schema;
    out.build = hdr.build;
    out.image_size = hdr.image_size;
    out.log_only = hdr.log_only;
    std::string_view val;
    const bool ok_m = spec::detail::take_line(text, "off_managed_script", val) &&
                      spec::detail::parse_hex32(val, out.off_managed_script);
    const bool ok_st = ok_m && spec::detail::take_line(text, "off_script_state", val) &&
                       spec::detail::parse_hex32(val, out.off_script_state);
    return ok_st && out.off_managed_script < 0x1000UL && (out.off_managed_script % 8UL) == 0UL &&
           out.off_script_state < 0x1000UL && (out.off_script_state % 8UL) == 0UL;
}

} // namespace detail

constexpr bool parse(std::string_view text, BridgeSpec& out) {
    out = {};
    if (text.empty() || text.size() >= kMaxSpecBytes || !detail::parse_header(text, out)) {
        return false;
    }
    constexpr detail::HookKeys kCallKeys = {
        .rva = "call_global_rva",
        .patch = "call_global_patch_len",
        .prologue = "call_global_prologue",
    };
    constexpr detail::HookKeys kCloseKeys = {
        .rva = "lua_close_rva",
        .patch = "lua_close_patch_len",
        .prologue = "lua_close_prologue",
    };
    if (!detail::parse_hook(text, kCallKeys, out.call_global) || !detail::parse_hook(text, kCloseKeys, out.lua_close)) {
        return false;
    }
    for (std::size_t i = 0; i < kApiCount; ++i) {
        if (!detail::parse_api_entry(text, kApiKeys[i], out.apis[i])) {
            return false;
        }
    }
    if (!text.empty() || !detail::valid_hook(out.image_size, out.call_global) ||
        !detail::valid_hook(out.image_size, out.lua_close)) {
        return false;
    }
    return std::ranges::all_of(
        out.apis, [limit = out.image_size](const ApiSpec& entry) { return detail::valid_api(limit, entry); });
}

} // namespace tgwv2::bridge_spec

#endif
