#ifndef TGWV2_CLIENT_PLUGIN_SPEC_HPP
#define TGWV2_CLIENT_PLUGIN_SPEC_HPP

#include <array>
#include <cstddef>
#include <string_view>

#include "bridge_spec.hpp"
#include "spec.hpp"
#include "step.hpp"

namespace tgwv2::client_plugin {

struct HookKeyNames {
    const char* rva;
    const char* len;
    const char* pro;
};

struct SpecKeyQuery {
    const char* spec_name;
    const char* key;
};

struct PluginHeader {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
};

inline bool read_key(const ClientHostApi& host, SpecKeyQuery query, std::array<char, 160>& buf, std::string_view& val) {
    DWORD len = 0UL;
    if (!host.read_spec_key(query.spec_name, query.key, buf.data(), static_cast<DWORD>(buf.size()), &len) ||
        len == 0UL || len >= buf.size()) {
        return false;
    }
    val = {buf.data(), len};
    return true;
}

inline bool read_dec_key(const ClientHostApi& host, SpecKeyQuery query, unsigned long& out) {
    std::array<char, 160> buf{};
    std::string_view val;
    return read_key(host, query, buf, val) && spec::detail::parse_dec(val, out);
}

inline bool read_hex_key(const ClientHostApi& host, SpecKeyQuery query, unsigned long& out) {
    std::array<char, 160> buf{};
    std::string_view val;
    return read_key(host, query, buf, val) && spec::detail::parse_hex32(val, out);
}

inline bool load_header(const ClientHostApi& host, const char* spec_name, unsigned long expected_schema,
                        PluginHeader& out) {
    out = {};
    if (!read_dec_key(host, {.spec_name = spec_name, .key = "schema"}, out.schema) || out.schema != expected_schema ||
        !read_dec_key(host, {.spec_name = spec_name, .key = "build"}, out.build) || out.build != spec::kBuildId ||
        !read_hex_key(host, {.spec_name = spec_name, .key = "image_size"}, out.image_size) ||
        out.image_size != host.image_size ||
        !read_dec_key(host, {.spec_name = spec_name, .key = "log_only"}, out.log_only) || out.log_only > 1UL) {
        return false;
    }
    return (out.log_only != 0UL) == host.is_dry_run;
}

inline bool read_hook_spec(const ClientHostApi& host, const char* spec_name, HookKeyNames keys,
                           unsigned long image_size, bridge_spec::HookSpec& out) {
    std::array<char, 160> buf{};
    std::string_view pro;
    if (!read_hex_key(host, {.spec_name = spec_name, .key = keys.rva}, out.rva) ||
        !read_dec_key(host, {.spec_name = spec_name, .key = keys.len}, out.patch_len) ||
        !read_key(host, {.spec_name = spec_name, .key = keys.pro}, buf, pro)) {
        return false;
    }
    if (!spec::detail::parse_hex_bytes(pro, out.prologue, out.prologue_len)) {
        return false;
    }
    return bridge_spec::detail::valid_hook(image_size, out);
}

inline void emit_utc_log(const ClientHostApi& host, std::string_view body) {
    if (host.write_log == nullptr || body.empty()) {
        return;
    }
    std::array<char, 768> line{};
    const std::size_t len = format_utc_log_line(line, body);
    if (len != 0U) {
        static_cast<void>(host.write_log(line.data(), static_cast<DWORD>(len)));
    }
}

inline void set_hook_err(HookErr* hook_err, HookErr err) {
    if (hook_err != nullptr) {
        *hook_err = err;
    }
}

inline HookErr install_hook(const ClientHostApi& host, const bridge_spec::HookSpec& hs, void* detour,
                            void*& trampoline_out) {
    const HookRequest req{
        .rva = hs.rva,
        .patch_len = hs.patch_len,
        .prologue_len = hs.prologue_len,
        .prologue = hs.prologue.data(),
        .detour = detour,
        .trampoline_out = &trampoline_out,
    };
    const HookInstallResult res = host.install_hook(&req);
    if (res.ok == 0UL || res.trampoline == nullptr) {
        return res.error;
    }
    return HookErr::kNone;
}

template <typename Spec>
inline bool load_header_into(const ClientHostApi& host, const char* spec_name, unsigned long expected_schema,
                             Spec& out) {
    PluginHeader hdr{};
    if (!load_header(host, spec_name, expected_schema, hdr)) {
        return false;
    }
    out.schema = hdr.schema;
    out.build = hdr.build;
    out.image_size = hdr.image_size;
    out.log_only = hdr.log_only;
    return true;
}

template <typename Spec> struct PluginArmOps {
    bool (*valid_host)(const ClientHostApi*) = nullptr;
    bool (*load_spec)(const ClientHostApi&, Spec&) = nullptr;
    bool (*preflight)(const ClientHostApi&, const Spec&, HookErr&) = nullptr;
    DWORD (*do_arm)(const ClientHostApi&, const Spec&, HookErr&) = nullptr;
};

template <typename Spec>
inline DWORD run_plugin_arm(const ClientHostApi* host, HookErr* hook_err, const PluginArmOps<Spec>& ops) {
    set_hook_err(hook_err, HookErr::kBounds);
    Spec spec{};
    if (!ops.valid_host(host) || !ops.load_spec(*host, spec)) {
        return 0UL;
    }
    HookErr err = HookErr::kNone;
    if (!ops.preflight(*host, spec, err)) {
        set_hook_err(hook_err, err);
        return 0UL;
    }
    const DWORD hooks = ops.do_arm(*host, spec, err);
    set_hook_err(hook_err, err);
    return hooks;
}

inline DWORD check_abi(DWORD host_abi, const char* revision) {
    const bool ok = host_abi == kClientHostAbi && revision != nullptr && kRevision == revision;
    return ok ? kClientHostAbi : 0UL;
}

} // namespace tgwv2::client_plugin

#endif
