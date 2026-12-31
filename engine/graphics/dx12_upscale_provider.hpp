#ifndef TGWV2_DX12_UPSCALE_PROVIDER_HPP
#define TGWV2_DX12_UPSCALE_PROVIDER_HPP

#include <windows.h>

#include <cstddef>
#include <cstdint>
#include <string_view>

#include "graphics/d3d12_abi.hpp"
#include "graphics/dx12_upscale_base.hpp"

namespace tgwv2::gfx {

enum class ProviderStatus : std::uint8_t {
    kUnloaded = 0U,
    kAbsent = 1U,
    kInvalidPath = 2U,
    kVerificationFailed = 3U,
    kLoadFailed = 4U,
    kMissingExports = 5U,
    kLoaded = 6U,
    kContextFailed = 7U,
    kFaulted = 8U,
    kReady = 9U,
};

const char* provider_status_name(ProviderStatus status);

// Strictly internal, vendor-free host C ABI v1 (non-ffx* exports and internal descriptor IDs).
// Intentionally incompatible with raw vendor DLL exports so an unverified vendor binary can never
// be loaded into these structs; a verified Win64 FidelityFX API v2 adapter belongs in a separate
// follow-up once vendor ABI layout and owner vendor decisions are approved.
using ProviderContextHandle = void*;
using ProviderReturnCode = std::uint32_t;

inline constexpr ProviderReturnCode kProviderReturnOk = 0U;
inline constexpr std::uint64_t kInternalDescTypeCreateV1 = 0x5447575600000001ULL;
inline constexpr std::uint64_t kInternalDescTypeDispatchV1 = 0x5447575600000002ULL;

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
    std::uint32_t reserved = 0U;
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
    std::uint32_t reset = 1U;
};

static_assert(sizeof(ProviderDescHeader) == 16U);
static_assert(offsetof(ProviderDescHeader, type) == 0U);
static_assert(offsetof(ProviderDescHeader, next) == 8U);
static_assert(sizeof(ProviderCreateContextDesc) == 48U);
static_assert(offsetof(ProviderCreateContextDesc, header) == 0U);
static_assert(offsetof(ProviderCreateContextDesc, flags) == 16U);
static_assert(offsetof(ProviderCreateContextDesc, max_render_w) == 20U);
static_assert(offsetof(ProviderCreateContextDesc, max_render_h) == 24U);
static_assert(offsetof(ProviderCreateContextDesc, max_display_w) == 28U);
static_assert(offsetof(ProviderCreateContextDesc, max_display_h) == 32U);
static_assert(offsetof(ProviderCreateContextDesc, device) == 40U);
static_assert(sizeof(ProviderDispatchDesc) == 104U);
static_assert(offsetof(ProviderDispatchDesc, header) == 0U);
static_assert(offsetof(ProviderDispatchDesc, cmd_list) == 16U);
static_assert(offsetof(ProviderDispatchDesc, color_out) == 56U);
static_assert(offsetof(ProviderDispatchDesc, jitter_px) == 64U);
static_assert(offsetof(ProviderDispatchDesc, render_w) == 80U);
static_assert(offsetof(ProviderDispatchDesc, reset) == 100U);

using ProviderCreateContextFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, const ProviderDescHeader* desc,
                                                       const void* alloc_cb);
using ProviderDestroyContextFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, const void* alloc_cb);
using ProviderConfigureFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, const ProviderDescHeader* desc);
using ProviderQueryFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, ProviderDescHeader* desc);
using ProviderDispatchFn = ProviderReturnCode (*)(ProviderContextHandle* ctx, const ProviderDescHeader* desc);

struct ProviderLoadRequest {
    const wchar_t* dll_path = nullptr;
    std::string_view expected_sha256;
    bool require_authenticode = true;
};

struct ProviderLoaderOps {
    DWORD (*get_file_attributes)(void* user, const wchar_t* path) = nullptr;
    bool (*verify_sha256)(void* user, const wchar_t* path, std::string_view expected_sha256) = nullptr;
    bool (*verify_authenticode)(void* user, const wchar_t* path) = nullptr;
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

// Dynamic vendor-free upscaler provider host. Enforces strict absolute Win32 paths, SHA-256 pin
// and Authenticode verification before loading, defaults to fail-closed (no live vendor load),
// distinguishes kLoaded standby from kUnloaded, and enforces reset=true before first temporal use,
// after resize, and after OFF->ON re-enable.
class UpscalerProviderHost {
  public:
    ProviderStatus load_library(const ProviderLoadRequest& req, const ProviderLoaderOps* custom_ops = nullptr);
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
    [[nodiscard]] ProviderStatus preflight_request(const ProviderLoadRequest& req) const;
    bool resolve_all_exports(HMODULE mod);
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
