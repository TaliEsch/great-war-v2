#include "graphics/dx12_upscale_provider.hpp"

#include <cstring>

namespace tgwv2::gfx {
namespace {

constexpr std::uint32_t kMinProviderDim = 64U;
constexpr std::uint32_t kMaxProviderDim = 16384U;
constexpr std::uint32_t kCreateFlagHdr = 1U;
constexpr std::size_t kSha256HexLen = 64U;

DWORD default_get_file_attributes(void* /*user*/, const wchar_t* path) {
    return GetFileAttributesW(path);
}

// Fail closed by default: Drop 3B vendor-free ships zero live vendor DLL loading until
// verified SHA-256 + Authenticode + load_exact wiring is approved.
bool default_reject_sha256(void* /*user*/, const wchar_t* /*path*/, std::string_view /*expected_sha256*/) {
    return false;
}

bool default_reject_authenticode(void* /*user*/, const wchar_t* /*path*/) {
    return false;
}

HMODULE default_reject_load_library(void* /*user*/, const wchar_t* /*path*/) {
    return nullptr;
}

FARPROC default_reject_get_proc_address(void* /*user*/, HMODULE /*mod*/, const char* /*name*/) {
    return nullptr;
}

BOOL default_free_library(void* /*user*/, HMODULE mod) {
    return FreeLibrary(mod);
}

ProviderLoaderOps default_loader_ops() {
    return {
        .get_file_attributes = &default_get_file_attributes,
        .verify_sha256 = &default_reject_sha256,
        .verify_authenticode = &default_reject_authenticode,
        .load_library = &default_reject_load_library,
        .get_proc_address = &default_reject_get_proc_address,
        .free_library = &default_free_library,
        .user = nullptr,
    };
}

bool is_ascii_alpha(wchar_t ch) {
    return (ch >= L'A' && ch <= L'Z') || (ch >= L'a' && ch <= L'z');
}

bool valid_win32_segment(const wchar_t* seg, std::size_t seg_len) {
    if (seg_len == 0U) {
        return false;
    }
    if (seg_len == 1U && seg[0] == L'.') {
        return false;
    }
    return !(seg_len == 2U && seg[0] == L'.' && seg[1] == L'.');
}

bool is_strict_absolute_win32_path(const wchar_t* path) {
    if (path == nullptr || !is_ascii_alpha(path[0]) || path[1] != L':' || path[2] != L'\\') {
        return false;
    }
    std::size_t len = 0U;
    std::size_t seg_start = 3U;
    for (; path[len] != L'\0'; ++len) {
        if (len + 1U >= MAX_PATH || path[len] == L'/') {
            return false;
        }
        if (len >= 3U && path[len] == L'\\') {
            if (!valid_win32_segment(path + seg_start, len - seg_start)) {
                return false;
            }
            seg_start = len + 1U;
        }
    }
    return valid_win32_segment(path + seg_start, len - seg_start);
}

bool is_valid_sha256_hex(std::string_view hex) {
    if (hex.size() != kSha256HexLen) {
        return false;
    }
    for (const char ch : hex) {
        const bool ok = (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f');
        if (!ok) {
            return false;
        }
    }
    return true;
}

bool loader_ops_complete(const ProviderLoaderOps& ops) {
    return ops.get_file_attributes != nullptr && ops.verify_sha256 != nullptr && ops.verify_authenticode != nullptr &&
           ops.load_library != nullptr && ops.get_proc_address != nullptr && ops.free_library != nullptr;
}

template <typename Fn> bool resolve_export(const ProviderLoaderOps& ops, HMODULE mod, const char* name, Fn& out) {
    out = nullptr;
    FARPROC proc = ops.get_proc_address(ops.user, mod, name);
    if (proc == nullptr) {
        return false;
    }
    std::memcpy(static_cast<void*>(&out), static_cast<const void*>(&proc), sizeof(out));
    return out != nullptr;
}

bool valid_context_cfg(const ProviderContextConfig& cfg) {
    return cfg.device != nullptr && cfg.max_render_w >= kMinProviderDim && cfg.max_render_h >= kMinProviderDim &&
           cfg.display_w >= kMinProviderDim && cfg.display_h >= kMinProviderDim && cfg.display_w <= kMaxProviderDim &&
           cfg.display_h <= kMaxProviderDim && cfg.max_render_w <= cfg.display_w && cfg.max_render_h <= cfg.display_h;
}

bool valid_dispatch_args(const ProviderDispatchArgs& args) {
    return args.cmd_list != nullptr && args.frame_state != nullptr && args.frame_state->valid &&
           args.color_in != nullptr && args.depth_in != nullptr && args.mv_in != nullptr &&
           args.reactive_in != nullptr && args.color_out != nullptr && args.render_w >= kMinProviderDim &&
           args.render_h >= kMinProviderDim && args.render_w <= kMaxProviderDim && args.render_h <= kMaxProviderDim &&
           args.frame_time_ms > 0.0F;
}

} // namespace

const char* provider_status_name(ProviderStatus status) {
    switch (status) {
    case ProviderStatus::kUnloaded:
        return "unloaded";
    case ProviderStatus::kAbsent:
        return "absent";
    case ProviderStatus::kInvalidPath:
        return "invalid_path";
    case ProviderStatus::kVerificationFailed:
        return "verification_failed";
    case ProviderStatus::kLoadFailed:
        return "load_failed";
    case ProviderStatus::kMissingExports:
        return "missing_exports";
    case ProviderStatus::kLoaded:
        return "loaded";
    case ProviderStatus::kContextFailed:
        return "context_failed";
    case ProviderStatus::kFaulted:
        return "faulted";
    case ProviderStatus::kReady:
        return "ready";
    default:
        return "unknown";
    }
}

ProviderStatus UpscalerProviderHost::preflight_request(const ProviderLoadRequest& req) const {
    if (!loader_ops_complete(ops_) || !is_strict_absolute_win32_path(req.dll_path)) {
        return ProviderStatus::kInvalidPath;
    }
    if (!req.require_authenticode || !is_valid_sha256_hex(req.expected_sha256)) {
        return ProviderStatus::kVerificationFailed;
    }
    const DWORD attrs = ops_.get_file_attributes(ops_.user, req.dll_path);
    if (attrs == INVALID_FILE_ATTRIBUTES) {
        return ProviderStatus::kAbsent;
    }
    constexpr DWORD kDisallowedAttrs =
        static_cast<DWORD>(FILE_ATTRIBUTE_DIRECTORY) | static_cast<DWORD>(FILE_ATTRIBUTE_REPARSE_POINT);
    if ((attrs & kDisallowedAttrs) != 0UL) {
        return ProviderStatus::kInvalidPath;
    }
    if (!ops_.verify_sha256(ops_.user, req.dll_path, req.expected_sha256) ||
        !ops_.verify_authenticode(ops_.user, req.dll_path)) {
        return ProviderStatus::kVerificationFailed;
    }
    return ProviderStatus::kLoaded;
}

bool UpscalerProviderHost::resolve_all_exports(HMODULE mod) {
    return resolve_export(ops_, mod, "tgwv2_upscaler_create_v1", fn_create_) &&
           resolve_export(ops_, mod, "tgwv2_upscaler_destroy_v1", fn_destroy_) &&
           resolve_export(ops_, mod, "tgwv2_upscaler_configure_v1", fn_configure_) &&
           resolve_export(ops_, mod, "tgwv2_upscaler_query_v1", fn_query_) &&
           resolve_export(ops_, mod, "tgwv2_upscaler_dispatch_v1", fn_dispatch_);
}

ProviderStatus UpscalerProviderHost::load_library(const ProviderLoadRequest& req, const ProviderLoaderOps* custom_ops) {
    shutdown();
    ops_ = (custom_ops != nullptr) ? *custom_ops : default_loader_ops();
    const ProviderStatus pre = preflight_request(req);
    if (pre != ProviderStatus::kLoaded) {
        status_ = pre;
        return status_;
    }
    HMODULE mod = ops_.load_library(ops_.user, req.dll_path);
    if (mod == nullptr) {
        status_ = ProviderStatus::kLoadFailed;
        return status_;
    }
    if (!resolve_all_exports(mod)) {
        static_cast<void>(ops_.free_library(ops_.user, mod));
        fn_create_ = nullptr;
        fn_destroy_ = nullptr;
        fn_configure_ = nullptr;
        fn_query_ = nullptr;
        fn_dispatch_ = nullptr;
        status_ = ProviderStatus::kMissingExports;
        return status_;
    }
    module_ = mod;
    require_reset_ = true;
    status_ = ProviderStatus::kLoaded;
    return status_;
}

bool UpscalerProviderHost::context_matches(const ProviderContextConfig& cfg) const {
    return context_ != nullptr && active_cfg_.device == cfg.device && active_cfg_.max_render_w == cfg.max_render_w &&
           active_cfg_.max_render_h == cfg.max_render_h && active_cfg_.display_w == cfg.display_w &&
           active_cfg_.display_h == cfg.display_h && active_cfg_.enable_hdr == cfg.enable_hdr;
}

bool UpscalerProviderHost::ensure_context(const ProviderContextConfig& cfg) {
    if (!library_loaded() || status_ == ProviderStatus::kFaulted || !valid_context_cfg(cfg)) {
        return false;
    }
    if (status_ == ProviderStatus::kReady && context_matches(cfg)) {
        return true;
    }
    destroy_context_only();
    ProviderCreateContextDesc desc{
        .header = {.type = kInternalDescTypeCreateV1, .next = nullptr},
        .flags = cfg.enable_hdr ? kCreateFlagHdr : 0U,
        .max_render_w = cfg.max_render_w,
        .max_render_h = cfg.max_render_h,
        .max_display_w = cfg.display_w,
        .max_display_h = cfg.display_h,
        .reserved = 0U,
        .device = cfg.device,
    };
    ProviderContextHandle ctx = nullptr;
    const ProviderReturnCode rc = fn_create_(&ctx, &desc.header, nullptr);
    if (rc != kProviderReturnOk || ctx == nullptr) {
        status_ = ProviderStatus::kContextFailed;
        unload_module_only();
        return false;
    }
    context_ = ctx;
    active_cfg_ = cfg;
    require_reset_ = true;
    status_ = ProviderStatus::kReady;
    return true;
}

bool UpscalerProviderHost::dispatch(const ProviderDispatchArgs& args, bool& out_effective_reset) {
    out_effective_reset = true;
    if (!is_ready() || !valid_dispatch_args(args)) {
        return false;
    }
    const bool effective_reset = require_reset_ || args.frame_state->reset;
    out_effective_reset = effective_reset;
    const ProviderDispatchDesc desc{
        .header = {.type = kInternalDescTypeDispatchV1, .next = nullptr},
        .cmd_list = args.cmd_list,
        .color_in = args.color_in,
        .depth_in = args.depth_in,
        .mv_in = args.mv_in,
        .reactive_in = args.reactive_in,
        .color_out = args.color_out,
        .jitter_px = args.frame_state->jitter_px,
        .mv_scale_x = static_cast<float>(args.render_w),
        .mv_scale_y = static_cast<float>(args.render_h),
        .render_w = args.render_w,
        .render_h = args.render_h,
        .frame_time_ms = args.frame_time_ms,
        .near_z = args.frame_state->cb.near_far_params[0],
        .far_z = args.frame_state->cb.near_far_params[1],
        .reset = effective_reset ? 1U : 0U,
    };
    const ProviderReturnCode rc = fn_dispatch_(&context_, &desc.header);
    if (rc != kProviderReturnOk) {
        destroy_context_only();
        status_ = ProviderStatus::kFaulted;
        require_reset_ = true;
        return false;
    }
    if (require_reset_) {
        forced_reset_count_ += 1ULL;
    }
    require_reset_ = false;
    dispatch_count_ += 1ULL;
    return true;
}

void UpscalerProviderHost::on_resize() {
    destroy_context_only();
    require_reset_ = true;
    resize_reset_count_ += 1ULL;
    if (status_ == ProviderStatus::kReady) {
        status_ = ProviderStatus::kLoaded;
    }
}

void UpscalerProviderHost::deactivate_off() {
    destroy_context_only();
    require_reset_ = true;
    if (status_ == ProviderStatus::kReady) {
        status_ = ProviderStatus::kLoaded;
    }
}

void UpscalerProviderHost::destroy_context_only() {
    if (context_ != nullptr && fn_destroy_ != nullptr) {
        static_cast<void>(fn_destroy_(&context_, nullptr));
    }
    context_ = nullptr;
    active_cfg_ = {};
}

void UpscalerProviderHost::unload_module_only() {
    if (module_ != nullptr && ops_.free_library != nullptr) {
        static_cast<void>(ops_.free_library(ops_.user, module_));
    }
    module_ = nullptr;
    fn_create_ = nullptr;
    fn_destroy_ = nullptr;
    fn_configure_ = nullptr;
    fn_query_ = nullptr;
    fn_dispatch_ = nullptr;
}

void UpscalerProviderHost::shutdown() {
    destroy_context_only();
    unload_module_only();
    require_reset_ = true;
    status_ = ProviderStatus::kUnloaded;
}

} // namespace tgwv2::gfx
