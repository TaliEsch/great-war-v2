#ifndef TGWV2_DX12_UPSCALE_PROVIDER_HPP
#define TGWV2_DX12_UPSCALE_PROVIDER_HPP

#include <windows.h>

#include <cstdint>

#include "graphics/d3d12_abi.hpp"
#include "graphics/dx12_upscale_base.hpp"

namespace tgwv2::gfx {

enum class ProviderStatus : std::uint8_t {
    kUnloaded = 0U,
    kAbsent = 1U,
    kInvalidPath = 2U,
    kLoadFailed = 3U,
    kMissingExports = 4U,
    kContextFailed = 5U,
    kFaulted = 6U,
    kReady = 7U,
};

const char* provider_status_name(ProviderStatus status);

// Clean-room C ABI header for dynamic 5-export temporal upscaler loader (zero vendor headers/binaries).
using ProviderContextHandle = void*;
using ProviderReturnCode = std::uint32_t;

inline constexpr ProviderReturnCode kProviderReturnOk = 0U;

struct ProviderDescHeader {
    std::uint64_t type = 0ULL;
    ProviderDescHeader* next = nullptr;
};

struct ProviderCreateContextDesc {
    ProviderDescHeader header{};
    std::uint32_t flags = 0U;
    std::uint32_t max_render_w = 0U;
    std::uint32_t max_render_h = 0U;
    std::uint32_t max_display_w = 0U;
    std::uint32_t max_display_h = 0U;
    d3d12::ComObject* device = nullptr;
};

struct ProviderDispatchDesc {
    ProviderDescHeader header{};
    const d3d12::ComObject* cmd_list = nullptr;
    d3d12::ComObject* color_in = nullptr;
    d3d12::ComObject* depth_in = nullptr;
    d3d12::ComObject* mv_in = nullptr;
    d3d12::ComObject* reactive_in = nullptr;
    d3d12::ComObject* color_out = nullptr;
    JitterOffset jitter_px{};
    float mv_scale_x = 0.0F;
    float mv_scale_y = 0.0F;
    std::uint32_t render_w = 0U;
    std::uint32_t render_h = 0U;
    float frame_time_ms = 0.0F;
    float near_z = 1.0F;
    float far_z = 12000.0F;
    bool reset = true;
};

using ProviderCreateContextFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, ProviderDescHeader* desc,
                                                       const void* alloc_cb);
using ProviderDestroyContextFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, const void* alloc_cb);
using ProviderConfigureFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, const ProviderDescHeader* desc);
using ProviderQueryFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, ProviderDescHeader* desc);
using ProviderDispatchFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, const ProviderDescHeader* desc);

struct ProviderLoaderOps {
    DWORD (*get_file_attributes)(void* user, const wchar_t* path) = nullptr;
    HMODULE (*load_library)(void* user, const wchar_t* path) = nullptr;
    FARPROC (*get_proc_address)(void* user, HMODULE mod, const char* name) = nullptr;
    BOOL (*free_library)(void* user, HMODULE mod) = nullptr;
    void* user = nullptr;
};

struct ProviderContextConfig {
    d3d12::ComObject* device = nullptr;
    std::uint32_t max_render_w = 0U;
    std::uint32_t max_render_h = 0U;
    std::uint32_t display_w = 0U;
    std::uint32_t display_h = 0U;
    bool enable_hdr = true;
};

struct ProviderDispatchArgs {
    const d3d12::ComObject* cmd_list = nullptr;
    const UpscaleFrameState* frame_state = nullptr;
    d3d12::ComObject* color_in = nullptr;
    d3d12::ComObject* depth_in = nullptr;
    d3d12::ComObject* mv_in = nullptr;
    d3d12::ComObject* reactive_in = nullptr;
    d3d12::ComObject* color_out = nullptr;
    std::uint32_t render_w = 0U;
    std::uint32_t render_h = 0U;
    float frame_time_ms = 16.67F;
};

// Dynamic vendor-free upscaler provider host. Fails closed to stock whenever the provider DLL
// is absent, invalid, missing required exports, or faults, and enforces reset=true before first
// temporal use, after resize, and after OFF->ON re-enable.
class UpscalerProviderHost {
  public:
    ProviderStatus load_library(const wchar_t* dll_path, const ProviderLoaderOps* custom_ops = nullptr);
    bool ensure_context(const ProviderContextConfig& cfg);
    bool dispatch(const ProviderDispatchArgs& args, bool& out_effective_reset);
    void on_resize();
    void deactivate_off();
    void shutdown();

    [[nodiscard]] ProviderStatus status() const {
        return status_;
    }
    [[nodiscard]] bool library_loaded() const {
        return module_ != nullptr && fn_create_ != nullptr && fn_destroy_ != nullptr && fn_dispatch_ != nullptr;
    }
    [[nodiscard]] bool is_ready() const {
        return status_ == ProviderStatus::kReady && context_ != nullptr;
    }
    [[nodiscard]] bool require_reset() const {
        return require_reset_;
    }
    [[nodiscard]] std::uint64_t dispatch_count() const {
        return dispatch_count_;
    }
    [[nodiscard]] std::uint64_t forced_reset_count() const {
        return forced_reset_count_;
    }
    [[nodiscard]] std::uint64_t resize_reset_count() const {
        return resize_reset_count_;
    }

  private:
    void destroy_context_only();
    void unload_module_only();
    [[nodiscard]] bool context_matches(const ProviderContextConfig& cfg) const;

    ProviderLoaderOps ops_{};
    HMODULE module_ = nullptr;
    ProviderContextHandle context_ = nullptr;
    ProviderCreateContextFn fn_create_ = nullptr;
    ProviderDestroyContextFn fn_destroy_ = nullptr;
    ProviderConfigureFn fn_configure_ = nullptr;
    ProviderQueryFn fn_query_ = nullptr;
    ProviderDispatchFn fn_dispatch_ = nullptr;
    ProviderStatus status_ = ProviderStatus::kUnloaded;
    ProviderContextConfig active_cfg_{};
    bool require_reset_ = true;
    std::uint64_t dispatch_count_ = 0ULL;
    std::uint64_t forced_reset_count_ = 0ULL;
    std::uint64_t resize_reset_count_ = 0ULL;
};

} // namespace tgwv2::gfx

#endif
