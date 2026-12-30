#include "graphics/dx12_upscale_provider.hpp"

#include <cstring>

namespace tgwv2::gfx {
namespace {

constexpr std::uint32_t kMinProviderDim = 64U;
constexpr std::uint32_t kMaxProviderDim = 16384U;
constexpr std::uint64_t kDescTypeCreateUpscale = 0x00010000ULL;
constexpr std::uint64_t kDescTypeDispatchUpscale = 0x00010001ULL;
constexpr std::uint32_t kCreateFlagHdr = 1U;

DWORD default_get_file_attributes(void* /*user*/, const wchar_t* path) {
    return GetFileAttributesW(path);
}

HMODULE default_load_library(void* /*user*/, const wchar_t* path) {
    return LoadLibraryExW(path, nullptr, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
}

FARPROC default_get_proc_address(void* /*user*/, HMODULE mod, const char* name) {
    return GetProcAddress(mod, name);
}

BOOL default_free_library(void* /*user*/, HMODULE mod) {
    return FreeLibrary(mod);
}

ProviderLoaderOps default_loader_ops() {
    return {
        .get_file_attributes = &default_get_file_attributes,
        .load_library = &default_load_library,
        .get_proc_address = &default_get_proc_address,
        .free_library = &default_free_library,
        .user = nullptr,
    };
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
           args.render_h >= kMinProviderDim && args.frame_time_ms > 0.0F;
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
    case ProviderStatus::kLoadFailed:
        return "load_failed";
    case ProviderStatus::kMissingExports:
        return "missing_exports";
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

ProviderStatus UpscalerProviderHost::load_library(const wchar_t* dll_path, const ProviderLoaderOps* custom_ops) {
    shutdown();
    ops_ = (custom_ops != nullptr) ? *custom_ops : default_loader_ops();
    if (dll_path == nullptr || dll_path[0] == L'\0' || ops_.get_file_attributes == nullptr ||
        ops_.load_library == nullptr || ops_.get_proc_address == nullptr || ops_.free_library == nullptr) {
        status_ = ProviderStatus::kInvalidPath;
        return status_;
    }
    const DWORD attrs = ops_.get_file_attributes(ops_.user, dll_path);
    if (attrs == INVALID_FILE_ATTRIBUTES) {
        status_ = ProviderStatus::kAbsent;
        return status_;
    }
    constexpr DWORD kDisallowedAttrs =
        static_cast<DWORD>(FILE_ATTRIBUTE_DIRECTORY) | static_cast<DWORD>(FILE_ATTRIBUTE_REPARSE_POINT);
    if ((attrs & kDisallowedAttrs) != 0UL) {
        status_ = ProviderStatus::kInvalidPath;
        return status_;
    }
    HMODULE mod = ops_.load_library(ops_.user, dll_path);
    if (mod == nullptr) {
        status_ = ProviderStatus::kLoadFailed;
        return status_;
    }
    const bool exports_ok = resolve_export(ops_, mod, "ffxCreateContext", fn_create_) &&
                            resolve_export(ops_, mod, "ffxDestroyContext", fn_destroy_) &&
                            resolve_export(ops_, mod, "ffxConfigure", fn_configure_) &&
                            resolve_export(ops_, mod, "ffxQuery", fn_query_) &&
                            resolve_export(ops_, mod, "ffxDispatch", fn_dispatch_);
    if (!exports_ok) {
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
    status_ = ProviderStatus::kUnloaded;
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
        .header = {.type = kDescTypeCreateUpscale, .next = nullptr},
        .flags = cfg.enable_hdr ? kCreateFlagHdr : 0U,
        .max_render_w = cfg.max_render_w,
        .max_render_h = cfg.max_render_h,
        .max_display_w = cfg.display_w,
        .max_display_h = cfg.display_h,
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
        .header = {.type = kDescTypeDispatchUpscale, .next = nullptr},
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
        .reset = effective_reset,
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
        status_ = ProviderStatus::kUnloaded;
    }
}

void UpscalerProviderHost::deactivate_off() {
    destroy_context_only();
    require_reset_ = true;
    if (status_ == ProviderStatus::kReady) {
        status_ = ProviderStatus::kUnloaded;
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
