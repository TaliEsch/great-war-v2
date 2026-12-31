#ifndef TGWV2_CLIENT_GRAPHICS_SPEC_HPP
#define TGWV2_CLIENT_GRAPHICS_SPEC_HPP

#include <array>
#include <cstddef>
#include <cstdint>
#include <string_view>

#include "bridge_spec.hpp"
#include "spec.hpp"
#include "step.hpp"

namespace tgwv2::client_gfx_spec {

inline constexpr unsigned long kSchema = 1UL;
inline constexpr unsigned long kMaxOffset = 0x2000UL;
inline constexpr unsigned long kMaxVkCode = 0xFEUL;
inline constexpr unsigned long kMinTrialCycleMs = 1000UL;
inline constexpr unsigned long kMaxTrialCycleMs = 60000UL;
inline constexpr std::size_t kDxbcDigestBytes = 16U;

enum class HookId : std::uint8_t {
    kH01Init = 0,
    kH02ResizeBuffers = 1,
    kH03BeginFrame = 2,
    kH03bEndFrame = 3,
    kH04SetCamera = 4,
    kH05PerFrameCb = 5,
    kH07ApplyPso = 6,
    kH13RenderParticles = 7,
    kH15PageFlip = 8,
    kCount = 9,
};

enum class GlobalId : std::uint8_t {
    kDx12Context = 0,
    kPerFrameCb = 1,
    kPerDrawCb = 2,
    kSamplerHandles = 3,
    kSamplerTable = 4,
    kDevice = 5,
    kCmdQueue = 6,
    kFrameIndex = 7,
    kMainCmdLists = 8,
    kRtHdr = 9,
    kRtNormal = 10,
    kRtDepth = 11,
    kCount = 12,
};

enum class OffId : std::uint8_t {
    kRtResource = 0,
    kRtFormat = 1,
    kRtState = 2,
    kCtxPsoDirty = 3,
    kCtxPsoPs = 4,
    kCtxSamplerDev = 5,
    kCtxSamplerCpu = 6,
    kCtxSamplerGpu = 7,
    kCbAmbient = 8,
    kCbLight0Diff = 9,
    kCbSphAll = 10,
    kCbSphFill = 11,
    kCbDayNight = 12,
    kCbNearFar = 13,
    kCbWetParams = 14,
    kCbDirty = 15,
    kPerDrawView = 16,
    kPerDrawProj = 17,
    kPerDrawEye = 18,
    kCount = 19,
};

struct ClientGraphicsSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    unsigned long trial_toggle_vk = 0;
    unsigned long trial_cycle_ms = 0;
    unsigned long mv_proof = 0;
    std::array<bridge_spec::HookSpec, static_cast<std::size_t>(HookId::kCount)> hooks{};
    std::array<unsigned long, static_cast<std::size_t>(GlobalId::kCount)> globals{};
    std::array<unsigned long, static_cast<std::size_t>(OffId::kCount)> offs{};
    std::array<unsigned char, kDxbcDigestBytes> tonemap_ps_md5{};
    std::array<unsigned char, kDxbcDigestBytes> tempchromaluma_ps_md5{};
    std::array<unsigned char, kDxbcDigestBytes> ssao_ps_md5{};
    std::array<unsigned char, kDxbcDigestBytes> shadow_mask_ps_md5{};
    std::array<unsigned char, kDxbcDigestBytes> dir_light_shadow_ps_md5{};
};

constexpr const bridge_spec::HookSpec& hook(const ClientGraphicsSpec& s, HookId id) {
    return s.hooks[static_cast<std::size_t>(id)];
}

constexpr unsigned long global_rva(const ClientGraphicsSpec& s, GlobalId id) {
    return s.globals[static_cast<std::size_t>(id)];
}

constexpr unsigned long offset(const ClientGraphicsSpec& s, OffId id) {
    return s.offs[static_cast<std::size_t>(id)];
}

namespace detail {

inline bool fetch_gfx_key(const ClientHostApi& host, const char* key, std::array<char, 160>& storage,
                          std::string_view& out_sv) {
    DWORD got = 0UL;
    if (host.read_spec_key == nullptr ||
        !host.read_spec_key("client_graphics.spec", key, storage.data(), static_cast<DWORD>(storage.size()), &got)) {
        return false;
    }
    out_sv = {storage.data(), got};
    return true;
}

inline bool parse_scalar_key(const ClientHostApi& host, const char* key, bool as_hex, unsigned long& out) {
    std::array<char, 160> storage{};
    std::string_view sv{};
    if (!fetch_gfx_key(host, key, storage, sv)) {
        return false;
    }
    return as_hex ? spec::detail::parse_hex32(sv, out) : spec::detail::parse_dec(sv, out);
}

inline bool read_digest16(const ClientHostApi& host, const char* key,
                          std::array<unsigned char, kDxbcDigestBytes>& out) {
    std::array<char, 160> storage{};
    std::string_view sv{};
    std::array<unsigned char, spec::kMaxPrologueBytes> tmp{};
    unsigned long len = 0UL;
    if (!fetch_gfx_key(host, key, storage, sv) || !spec::detail::parse_hex_bytes(sv, tmp, len) ||
        len != kDxbcDigestBytes) {
        return false;
    }
    for (std::size_t i = 0; i < kDxbcDigestBytes; ++i) {
        out[i] = tmp[i];
    }
    return true;
}

struct HookKeyNames {
    const char* rva;
    const char* patch_len;
    const char* prologue;
};

inline bool read_hook_spec(const ClientHostApi& host, const HookKeyNames& keys, unsigned long image_size,
                           bridge_spec::HookSpec& out) {
    std::array<char, 160> pro_buf{};
    std::string_view pro_sv{};
    if (!parse_scalar_key(host, keys.rva, true, out.rva) ||
        !parse_scalar_key(host, keys.patch_len, false, out.patch_len) ||
        !fetch_gfx_key(host, keys.prologue, pro_buf, pro_sv) ||
        !spec::detail::parse_hex_bytes(pro_sv, out.prologue, out.prologue_len)) {
        return false;
    }
    const bool len_ok = out.patch_len >= 5UL && out.patch_len <= 8UL && out.patch_len <= out.prologue_len;
    return len_ok && out.rva < image_size && out.prologue_len <= image_size - out.rva;
}

inline bool load_optional_mv_proof(const ClientHostApi& host, unsigned long& out_mv_proof) {
    // mv_proof absent defaults strictly to 0 (inert); when present it must be 0 or 1.
    std::array<char, 160> mv_buf{};
    std::string_view mv_sv{};
    if (!fetch_gfx_key(host, "mv_proof", mv_buf, mv_sv)) {
        out_mv_proof = 0UL;
        return true;
    }
    return spec::detail::parse_dec(mv_sv, out_mv_proof) && out_mv_proof <= 1UL;
}

inline bool validate_header_mode(const ClientGraphicsSpec& out, bool is_dry_run) {
    const bool cycle_ok =
        out.trial_cycle_ms == 0UL || (out.trial_cycle_ms >= kMinTrialCycleMs && out.trial_cycle_ms <= kMaxTrialCycleMs);
    if (!cycle_ok || (out.trial_toggle_vk != 0UL && out.trial_cycle_ms != 0UL)) {
        return false;
    }
    if ((out.trial_cycle_ms != 0UL || out.mv_proof != 0UL) && out.log_only != 0UL) {
        return false;
    }
    const unsigned long want_log_only = is_dry_run ? 1UL : 0UL;
    return out.log_only == want_log_only;
}

inline bool load_header(const ClientHostApi& host, ClientGraphicsSpec& out) {
    if (!parse_scalar_key(host, "schema", false, out.schema) || out.schema != kSchema ||
        !parse_scalar_key(host, "build", false, out.build) || out.build != spec::kBuildId ||
        !parse_scalar_key(host, "image_size", true, out.image_size) || out.image_size != host.image_size ||
        !parse_scalar_key(host, "log_only", false, out.log_only) || out.log_only > 1UL ||
        !parse_scalar_key(host, "trial_toggle_vk", true, out.trial_toggle_vk) || out.trial_toggle_vk > kMaxVkCode ||
        !parse_scalar_key(host, "trial_cycle_ms", false, out.trial_cycle_ms)) {
        return false;
    }
    return load_optional_mv_proof(host, out.mv_proof) && validate_header_mode(out, host.is_dry_run);
}

inline bool load_hooks(const ClientHostApi& host, ClientGraphicsSpec& out) {
    constexpr std::array<HookKeyNames, static_cast<std::size_t>(HookId::kCount)> kHookKeys = {
        {
            {.rva = "h01_init_rva", .patch_len = "h01_init_patch_len", .prologue = "h01_init_prologue"},
            {.rva = "h02_resize_rva", .patch_len = "h02_resize_patch_len", .prologue = "h02_resize_prologue"},
            {
                .rva = "h03_begin_frame_rva",
                .patch_len = "h03_begin_frame_patch_len",
                .prologue = "h03_begin_frame_prologue",
            },
            {
                .rva = "h03b_end_frame_rva",
                .patch_len = "h03b_end_frame_patch_len",
                .prologue = "h03b_end_frame_prologue",
            },
            {
                .rva = "h04_set_camera_rva",
                .patch_len = "h04_set_camera_patch_len",
                .prologue = "h04_set_camera_prologue",
            },
            {
                .rva = "h05_perframe_cb_rva",
                .patch_len = "h05_perframe_cb_patch_len",
                .prologue = "h05_perframe_cb_prologue",
            },
            {
                .rva = "h07_apply_pso_rva",
                .patch_len = "h07_apply_pso_patch_len",
                .prologue = "h07_apply_pso_prologue",
            },
            {
                .rva = "h13_render_particles_rva",
                .patch_len = "h13_render_particles_patch_len",
                .prologue = "h13_render_particles_prologue",
            },
            {.rva = "h15_page_flip_rva", .patch_len = "h15_page_flip_patch_len", .prologue = "h15_page_flip_prologue"},
        },
    };
    for (std::size_t i = 0; i < kHookKeys.size(); ++i) {
        if (!read_hook_spec(host, kHookKeys[i], out.image_size, out.hooks[i])) {
            return false;
        }
    }
    return true;
}

inline bool load_globals_and_offs(const ClientHostApi& host, ClientGraphicsSpec& out) {
    constexpr std::array<const char*, static_cast<std::size_t>(GlobalId::kCount)> kGlobalKeys = {
        "g_dx12_context_rva",   "g_perframe_cb_rva", "g_perdraw_cb_rva", "g_sampler_handles_rva",
        "g_sampler_table_rva",  "g_device_rva",      "g_cmd_queue_rva",  "g_frame_index_rva",
        "g_main_cmd_lists_rva", "g_rt_hdr_rva",      "g_rt_normal_rva",  "g_rt_depth_rva",
    };
    constexpr std::array<const char*, static_cast<std::size_t>(OffId::kCount)> kOffKeys = {
        "off_rt_resource",     "off_rt_format",       "off_rt_state",        "off_ctx_pso_dirty", "off_ctx_pso_ps",
        "off_ctx_sampler_dev", "off_ctx_sampler_cpu", "off_ctx_sampler_gpu", "off_cb_ambient",    "off_cb_light0_diff",
        "off_cb_sph_all",      "off_cb_sph_fill",     "off_cb_day_night",    "off_cb_near_far",   "off_cb_wet_params",
        "off_cb_dirty",        "off_perdraw_view",    "off_perdraw_proj",    "off_perdraw_eye",
    };
    for (std::size_t i = 0; i < kGlobalKeys.size(); ++i) {
        if (!parse_scalar_key(host, kGlobalKeys[i], true, out.globals[i]) || out.globals[i] >= out.image_size) {
            return false;
        }
    }
    for (std::size_t i = 0; i < kOffKeys.size(); ++i) {
        if (!parse_scalar_key(host, kOffKeys[i], true, out.offs[i]) || out.offs[i] > kMaxOffset) {
            return false;
        }
    }
    return read_digest16(host, "tonemap_ps_md5", out.tonemap_ps_md5) &&
           read_digest16(host, "tempchromaluma_ps_md5", out.tempchromaluma_ps_md5) &&
           read_digest16(host, "ssao_ps_md5", out.ssao_ps_md5) &&
           read_digest16(host, "shadow_mask_ps_md5", out.shadow_mask_ps_md5) &&
           read_digest16(host, "dir_light_shadow_ps_md5", out.dir_light_shadow_ps_md5);
}

} // namespace detail

inline bool load_spec(const ClientHostApi& host, ClientGraphicsSpec& out) {
    out = {};
    return detail::load_header(host, out) && detail::load_hooks(host, out) && detail::load_globals_and_offs(host, out);
}

} // namespace tgwv2::client_gfx_spec

#endif
