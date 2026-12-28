#ifndef TGWV2_CLIENT_HOST_SPEC_HPP
#define TGWV2_CLIENT_HOST_SPEC_HPP

#include <algorithm>
#include <array>
#include <cstddef>
#include <string_view>

#include "spec.hpp"

namespace tgwv2::client_host_spec {

inline constexpr std::size_t kMaxSpecBytes = 1024U;
inline constexpr std::size_t kSha256HexLen = 64U;

// Runtime-loaded shared client-host specification (engine/specs/client_host.spec).
// All client executable size, hash, and PE image-size checks live strictly in .spec files.
struct ClientHostSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long file_size = 0;
    std::array<char, kSha256HexLen> file_sha256{};
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    unsigned long enable_bridge = 0;
    unsigned long enable_held_ground = 0;
    unsigned long enable_scars = 0;
    unsigned long enable_graphics = 0;
};

constexpr std::string_view sha256_view(const ClientHostSpec& spec) {
    return {spec.file_sha256.data(), spec.file_sha256.size()};
}

namespace detail {

constexpr bool parse_sha256(std::string_view text, std::array<char, kSha256HexLen>& out) {
    if (text.size() != kSha256HexLen) {
        return false;
    }
    for (std::size_t i = 0; i < kSha256HexLen; ++i) {
        if (spec::detail::hex_nibble(text[i]) < 0) {
            return false;
        }
        out[i] = text[i];
    }
    return true;
}

constexpr bool parse_flag(std::string_view& text, std::string_view key, unsigned long& out) {
    std::string_view val;
    return spec::detail::take_line(text, key, val) && spec::detail::parse_dec(val, out) && out <= 1UL;
}

} // namespace detail

constexpr bool parse(std::string_view text, ClientHostSpec& out) {
    out = {};
    if (text.empty() || text.size() >= kMaxSpecBytes) {
        return false;
    }
    std::string_view val;
    const bool ok_header = spec::detail::take_line(text, "schema", val) && spec::detail::parse_dec(val, out.schema) &&
                           out.schema == 1UL && spec::detail::take_line(text, "build", val) &&
                           spec::detail::parse_dec(val, out.build) && out.build == spec::kBuildId;
    const bool ok_pin = ok_header && spec::detail::take_line(text, "file_size", val) &&
                        spec::detail::parse_dec(val, out.file_size) && out.file_size >= 0x1000UL &&
                        spec::detail::take_line(text, "file_sha256", val) && detail::parse_sha256(val, out.file_sha256);
    const bool ok_img = ok_pin && spec::detail::take_line(text, "image_size", val) &&
                        spec::detail::parse_hex32(val, out.image_size) && out.image_size >= 0x1000UL;
    const bool ok_flags = ok_img && detail::parse_flag(text, "log_only", out.log_only) &&
                          detail::parse_flag(text, "enable_bridge", out.enable_bridge) &&
                          detail::parse_flag(text, "enable_held_ground", out.enable_held_ground) &&
                          detail::parse_flag(text, "enable_scars", out.enable_scars);
    if (!ok_flags) {
        return false;
    }
    if (text.empty()) {
        out.enable_graphics = 0UL;
        return true;
    }
    return detail::parse_flag(text, "enable_graphics", out.enable_graphics) && text.empty();
}

} // namespace tgwv2::client_host_spec

#endif
