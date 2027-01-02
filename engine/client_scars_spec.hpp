#ifndef TGWV2_CLIENT_SCARS_SPEC_HPP
#define TGWV2_CLIENT_SCARS_SPEC_HPP

#include "bridge_spec.hpp"
#include "client_plugin_spec.hpp"
#include "step.hpp"

namespace tgwv2::client_scars_spec {

inline constexpr unsigned long kSchema = 2UL;
inline constexpr unsigned long kMaxBlobStructSize = 128UL;
inline constexpr unsigned long kMinBlobStructSize = 0x30UL;
inline constexpr unsigned long kSsoThreshold = 0x10UL;
inline constexpr unsigned long kMinRbLifetimeOffset = 0x100UL;
inline constexpr unsigned long kMaxRbLifetimeOffset = 0x2000UL;

struct ClientScarsSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    bridge_spec::HookSpec blob_spawn{};
    bridge_spec::HookSpec register_dead_body{};
    bridge_spec::HookSpec start_dead_body_fade{};
    bridge_spec::HookSpec rigid_body_init_timers{};
    unsigned long off_blob_str_len = 0;
    unsigned long off_blob_str_cap = 0;
    unsigned long off_blob_fade_out = 0;
    unsigned long blob_struct_size = 0;
    unsigned long off_rb_lifetime = 0;
};

namespace detail {

inline constexpr const char* kSpecName = "client_scars.spec";

inline bool valid_offsets(const ClientScarsSpec& s) {
    const bool aligned = (s.off_blob_str_len % 8UL) == 0UL && (s.off_blob_str_cap % 8UL) == 0UL &&
                         (s.off_blob_fade_out % 4UL) == 0UL && (s.off_rb_lifetime % 4UL) == 0UL;
    const bool ordered = s.off_blob_str_len >= kSsoThreshold && s.off_blob_str_cap >= s.off_blob_str_len + 8UL &&
                         s.off_blob_fade_out >= s.off_blob_str_cap + 8UL;
    const bool sized = s.blob_struct_size >= kMinBlobStructSize && s.blob_struct_size <= kMaxBlobStructSize &&
                       s.off_blob_fade_out + 4UL <= s.blob_struct_size && s.off_rb_lifetime >= kMinRbLifetimeOffset &&
                       s.off_rb_lifetime <= kMaxRbLifetimeOffset;
    return aligned && ordered && sized;
}

} // namespace detail

inline bool load_from_host(const ClientHostApi& host, ClientScarsSpec& out) {
    out = {};
    if (!client_plugin::load_header_into(host, detail::kSpecName, kSchema, out)) {
        return false;
    }
    static constexpr client_plugin::HookKeyNames kBlobKeys{
        .rva = "blob_spawn_rva",
        .len = "blob_spawn_patch_len",
        .pro = "blob_spawn_prologue",
    };
    static constexpr client_plugin::HookKeyNames kRegBodyKeys{
        .rva = "register_dead_body_rva",
        .len = "register_dead_body_patch_len",
        .pro = "register_dead_body_prologue",
    };
    static constexpr client_plugin::HookKeyNames kFadeBodyKeys{
        .rva = "start_dead_body_fade_rva",
        .len = "start_dead_body_fade_patch_len",
        .pro = "start_dead_body_fade_prologue",
    };
    static constexpr client_plugin::HookKeyNames kRbInitKeys{
        .rva = "rigid_body_init_timers_rva",
        .len = "rigid_body_init_timers_patch_len",
        .pro = "rigid_body_init_timers_prologue",
    };
    const bool hooks_ok =
        client_plugin::read_hook_spec(host, detail::kSpecName, kBlobKeys, out.image_size, out.blob_spawn) &&
        client_plugin::read_hook_spec(host, detail::kSpecName, kRegBodyKeys, out.image_size, out.register_dead_body) &&
        client_plugin::read_hook_spec(host, detail::kSpecName, kFadeBodyKeys, out.image_size,
                                      out.start_dead_body_fade) &&
        client_plugin::read_hook_spec(host, detail::kSpecName, kRbInitKeys, out.image_size, out.rigid_body_init_timers);
    const bool offs_ok = client_plugin::read_hex_key(host, {.spec_name = detail::kSpecName, .key = "off_blob_str_len"},
                                                     out.off_blob_str_len) &&
                         client_plugin::read_hex_key(host, {.spec_name = detail::kSpecName, .key = "off_blob_str_cap"},
                                                     out.off_blob_str_cap) &&
                         client_plugin::read_hex_key(host, {.spec_name = detail::kSpecName, .key = "off_blob_fade_out"},
                                                     out.off_blob_fade_out) &&
                         client_plugin::read_hex_key(host, {.spec_name = detail::kSpecName, .key = "blob_struct_size"},
                                                     out.blob_struct_size) &&
                         client_plugin::read_hex_key(host, {.spec_name = detail::kSpecName, .key = "off_rb_lifetime"},
                                                     out.off_rb_lifetime);
    return hooks_ok && offs_ok && detail::valid_offsets(out);
}

} // namespace tgwv2::client_scars_spec

#endif
