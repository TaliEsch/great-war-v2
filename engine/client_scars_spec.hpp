#ifndef TGWV2_CLIENT_SCARS_SPEC_HPP
#define TGWV2_CLIENT_SCARS_SPEC_HPP

#include <array>
#include <cstddef>
#include <string_view>

#include "bridge_spec.hpp"
#include "spec.hpp"
#include "step.hpp"

namespace tgwv2::client_scars_spec {

inline constexpr unsigned long kSchema = 1UL;
inline constexpr unsigned long kMaxBlobStructSize = 128UL;
inline constexpr unsigned long kMinBlobStructSize = 0x30UL;
inline constexpr unsigned long kSsoThreshold = 0x10UL;

struct ClientScarsSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    bridge_spec::HookSpec blob_spawn{};
    bridge_spec::HookSpec register_dead_body{};
    bridge_spec::HookSpec start_dead_body_fade{};
    unsigned long off_blob_str_len = 0;
    unsigned long off_blob_str_cap = 0;
    unsigned long off_blob_fade_out = 0;
    unsigned long blob_struct_size = 0;
};

namespace detail {

inline bool read_key(const ClientHostApi& host, const char* key, std::array<char, 160>& buf, std::string_view& val) {
    DWORD len = 0UL;
    if (!host.read_spec_key("client_scars.spec", key, buf.data(), static_cast<DWORD>(buf.size()), &len) || len == 0UL ||
        len >= buf.size()) {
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
    return bridge_spec::detail::valid_hook(image_size, out);
}

inline bool valid_blob_offsets(const ClientScarsSpec& s) {
    const bool aligned =
        (s.off_blob_str_len % 8UL) == 0UL && (s.off_blob_str_cap % 8UL) == 0UL && (s.off_blob_fade_out % 4UL) == 0UL;
    const bool ordered = s.off_blob_str_len >= kSsoThreshold && s.off_blob_str_cap >= s.off_blob_str_len + 8UL &&
                         s.off_blob_fade_out >= s.off_blob_str_cap + 8UL;
    const bool sized = s.blob_struct_size >= kMinBlobStructSize && s.blob_struct_size <= kMaxBlobStructSize &&
                       s.off_blob_fade_out + 4UL <= s.blob_struct_size;
    return aligned && ordered && sized;
}

} // namespace detail

inline bool load_from_host(const ClientHostApi& host, ClientScarsSpec& out) {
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
    static constexpr detail::HookKeyNames kBlobKeys{
        .rva = "blob_spawn_rva",
        .len = "blob_spawn_patch_len",
        .pro = "blob_spawn_prologue",
    };
    static constexpr detail::HookKeyNames kRegBodyKeys{
        .rva = "register_dead_body_rva",
        .len = "register_dead_body_patch_len",
        .pro = "register_dead_body_prologue",
    };
    static constexpr detail::HookKeyNames kFadeBodyKeys{
        .rva = "start_dead_body_fade_rva",
        .len = "start_dead_body_fade_patch_len",
        .pro = "start_dead_body_fade_prologue",
    };
    const bool hooks_ok = detail::read_hook_spec(host, kBlobKeys, out.image_size, out.blob_spawn) &&
                          detail::read_hook_spec(host, kRegBodyKeys, out.image_size, out.register_dead_body) &&
                          detail::read_hook_spec(host, kFadeBodyKeys, out.image_size, out.start_dead_body_fade);
    const bool offs_ok = detail::read_hex_key(host, "off_blob_str_len", out.off_blob_str_len) &&
                         detail::read_hex_key(host, "off_blob_str_cap", out.off_blob_str_cap) &&
                         detail::read_hex_key(host, "off_blob_fade_out", out.off_blob_fade_out) &&
                         detail::read_hex_key(host, "blob_struct_size", out.blob_struct_size);
    return hooks_ok && offs_ok && detail::valid_blob_offsets(out);
}

} // namespace tgwv2::client_scars_spec

#endif
