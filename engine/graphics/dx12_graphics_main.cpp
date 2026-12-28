#include <windows.h>

#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "graphics/client_graphics_spec.hpp"
#include "graphics/d3d12_abi.hpp"
#include "graphics/dx12_gpu_timer.hpp"
#include "graphics/dx12_light_wb.hpp"
#include "graphics/dx12_sampler_af.hpp"
#include "graphics/dx12_shader_override.hpp"
#include "graphics/embedded_shaders.hpp"
#include "step.hpp"

namespace tgwv2::gfx {
namespace {

using client_gfx_spec::ClientGraphicsSpec;
using client_gfx_spec::GlobalId;
using client_gfx_spec::HookId;
using client_gfx_spec::OffId;

constexpr std::uint32_t kCleanBattleFramesToClear = 3U;
constexpr std::uint64_t kGpuLogIntervalFrames = 120ULL;
constexpr std::uint32_t kToggleDebounceFrames = 10U;

using BeginFrameFn = void(__fastcall*)(void* self);
using EndFrameFn = void(__fastcall*)(void* self);
using PerFrameCbFn = void(__fastcall*)();
using ApplyPsoFn = void(__fastcall*)(void* ctx);
using PageFlipFn = void(__fastcall*)(void* self, std::uint8_t do_present);
using GetKeyStateFn = SHORT(WINAPI*)(int vkey);
using GetAsyncKeyStateFn = SHORT(WINAPI*)(int vkey);

constexpr unsigned long kVkCapital = 0x14UL;
constexpr unsigned long kVkNumLock = 0x90UL;
constexpr unsigned long kVkScroll = 0x91UL;

bool is_lock_key(unsigned long vk) {
    return vk == kVkScroll || vk == kVkNumLock || vk == kVkCapital;
}

struct GraphicsState {
    std::atomic<bool> armed{false};
    std::atomic<bool> dx12_init_seen{false};
    std::atomic<bool> faulted{false};
    std::atomic<bool> latch_cleared{false};
    SRWLOCK log_lock = SRWLOCK_INIT;
    ClientHostApi host{};
    ClientGraphicsSpec spec{};
    GpuFrameTimer timer{};
    SamplerAfController sampler_af{};
    PsoOverrideTable pso_override{};
    std::array<void*, static_cast<std::size_t>(HookId::kCount)> trampolines{};
    GetKeyStateFn get_key_state = nullptr;
    GetAsyncKeyStateFn get_async_key_state = nullptr;
    bool key_fn_resolved = false;
    bool toggle_baseline_ready = false;
    bool prev_toggle_bit = false;
    std::uint32_t toggle_cooldown = 0U;
    bool trial_enabled = false;
    bool active_enabled = false;
    bool wb_force_dirty = false;
    bool initial_receipt_logged = false;
    bool pending_present_receipt = false;
    bool frame_wb_applied = false;
    std::uint32_t frame_pso_swaps = 0U;
    std::uint32_t last_gpu_us = 0U;
    std::uint32_t width = 0U;
    std::uint32_t height = 0U;
    std::uint32_t last_normal_fmt = 0U;
    std::uint32_t last_hdr_fmt = 0U;
    std::uint32_t clean_battle_frames = 0U;
    std::uint64_t frame_count = 0ULL;
};

GraphicsState& gfx_state() {
    static GraphicsState state{};
    return state;
}

template <typename Fn> Fn load_trampoline(const GraphicsState& st, HookId id) {
    void* raw = st.trampolines[static_cast<std::size_t>(id)];
    Fn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&raw), sizeof(fn));
    return fn;
}

template <typename T> bool read_global(const GraphicsState& st, GlobalId id, T& out) {
    const unsigned long rva = client_gfx_spec::global_rva(st.spec, id);
    if (st.host.image_base == nullptr || rva >= st.host.image_size || sizeof(T) > st.host.image_size - rva) {
        return false;
    }
    const unsigned char* ptr = st.host.image_base + rva;
    if (!readable_range(ptr, sizeof(T))) {
        return false;
    }
    std::memcpy(&out, ptr, sizeof(T));
    return true;
}

template <typename T> bool read_offset(const void* base, unsigned long off, T& out) {
    if (base == nullptr) {
        return false;
    }
    const unsigned char* ptr = static_cast<const unsigned char*>(base) + off;
    if (!readable_range(ptr, sizeof(T))) {
        return false;
    }
    std::memcpy(&out, ptr, sizeof(T));
    return true;
}

void log_gfx_line(GraphicsState& st, std::string_view body) {
    if (st.host.write_log == nullptr) {
        return;
    }
    std::array<char, 768> line{};
    const std::size_t len = format_utc_log_line(line, body);
    if (len == 0U) {
        return;
    }
    AcquireSRWLockExclusive(&st.log_lock);
    static_cast<void>(st.host.write_log(line.data(), static_cast<DWORD>(len)));
    ReleaseSRWLockExclusive(&st.log_lock);
}

void trigger_fail_closed(GraphicsState& st, const char* reason, HRESULT hr) {
    if (st.faulted.exchange(true, std::memory_order_acq_rel)) {
        return;
    }
    st.active_enabled = false;
    st.trial_enabled = false;
    if (has_client_graphics_api(&st.host)) {
        st.host.graphics_bridge->faulted.store(1U, std::memory_order_release);
        st.host.graphics_bridge->master_enabled.store(0U, std::memory_order_release);
    }
    st.timer.release();
    std::array<char, 192> body{};
    const int n = _snprintf(body.data(), body.size(), "event=gfx_fault reason=%s hr=0x%08lx fail_closed=1", reason,
                            static_cast<unsigned long>(hr));
    if (n > 0 && std::cmp_less(n, body.size())) {
        log_gfx_line(st, {body.data(), static_cast<std::size_t>(n)});
    }
}

bool probe_dxr_tier11(const d3d12::ComObject* device) {
    d3d12::ComObject* dev5 = nullptr;
    if (d3d12::hr_failed(d3d12::com_query_interface(device, d3d12::kIidId3d12Device5, dev5)) || dev5 == nullptr) {
        return false;
    }
    using CheckFn = HRESULT(WINAPI*)(d3d12::ComObject*, std::uint32_t, void*, std::uint32_t);
    d3d12::FeatureDataOptions5 opts{};
    const HRESULT hr = d3d12::vtbl_fn<CheckFn>(dev5, d3d12::kSlotDeviceCheckFeatureSupport)(
        dev5, d3d12::kFeatureD3d12Options5, &opts, static_cast<std::uint32_t>(sizeof(opts)));
    static_cast<void>(d3d12::com_release(dev5));
    return d3d12::hr_ok(hr) && opts.raytracing_tier >= d3d12::kRaytracingTier11;
}

d3d12::ComObject* active_cmd_list(const GraphicsState& st, std::uint32_t& out_frame_idx) {
    std::uint32_t idx = 0U;
    if (!read_global(st, GlobalId::kFrameIndex, idx) || idx >= kTimerFrames) {
        return nullptr;
    }
    out_frame_idx = idx;
    const unsigned long list_rva = client_gfx_spec::global_rva(st.spec, GlobalId::kMainCmdLists);
    const unsigned long slot_off =
        list_rva + static_cast<unsigned long>(idx) * static_cast<unsigned long>(sizeof(void*));
    if (st.host.image_base == nullptr || slot_off >= st.host.image_size ||
        sizeof(void*) > st.host.image_size - slot_off) {
        return nullptr;
    }
    d3d12::ComObject* cmd = nullptr;
    const unsigned char* ptr = st.host.image_base + slot_off;
    if (!readable_range(ptr, sizeof(cmd))) {
        return nullptr;
    }
    std::memcpy(&cmd, ptr, sizeof(cmd));
    return cmd;
}

bool read_rt_format(const GraphicsState& st, GlobalId rt_global, std::uint32_t& out_fmt) {
    out_fmt = 0U;
    void* rt_ptr = nullptr;
    if (!read_global(st, rt_global, rt_ptr) || rt_ptr == nullptr) {
        return false;
    }
    d3d12::ComObject* res = nullptr;
    if (!read_offset(rt_ptr, client_gfx_spec::offset(st.spec, OffId::kRtResource), res) || res == nullptr) {
        return false;
    }
    std::uint32_t cached_fmt = 0U;
    static_cast<void>(read_offset(rt_ptr, client_gfx_spec::offset(st.spec, OffId::kRtFormat), cached_fmt));
    const d3d12::ResourceDesc desc = d3d12::resource_get_desc(res);
    out_fmt = desc.format != 0U ? desc.format : cached_fmt;
    return out_fmt != 0U;
}

void log_present_state(GraphicsState& st) {
    std::array<char, 224> body{};
    const int n =
        _snprintf(body.data(), body.size(),
                  "event=gfx_present_state state=%u frame=%llu pso_swaps=%u wb_applied=%u af_16x=%u gpu_us=%u",
                  st.active_enabled ? 1U : 0U, static_cast<unsigned long long>(st.frame_count), st.frame_pso_swaps,
                  st.frame_wb_applied ? 1U : 0U, st.sampler_af.active_16x() ? 1U : 0U, st.last_gpu_us);
    if (n > 0 && std::cmp_less(n, body.size())) {
        log_gfx_line(st, {body.data(), static_cast<std::size_t>(n)});
    }
}

void inspect_rt_formats_and_latch(GraphicsState& st) {
    std::uint32_t normal_fmt = 0U;
    std::uint32_t hdr_fmt = 0U;
    const bool has_normal = read_rt_format(st, GlobalId::kRtNormal, normal_fmt);
    const bool has_hdr = read_rt_format(st, GlobalId::kRtHdr, hdr_fmt);
    if (!has_normal) {
        return;
    }
    if (normal_fmt != st.last_normal_fmt || (has_hdr && hdr_fmt != st.last_hdr_fmt)) {
        st.last_normal_fmt = normal_fmt;
        st.last_hdr_fmt = hdr_fmt;
        if (has_client_graphics_api(&st.host)) {
            st.host.graphics_bridge->normal_rt_format.store(normal_fmt, std::memory_order_release);
            st.host.graphics_bridge->hdr_rt_format.store(hdr_fmt, std::memory_order_release);
        }
        std::array<char, 192> body{};
        const int n = _snprintf(body.data(), body.size(),
                                "event=gfx_rt_formats normal_rt_fmt=%u hdr_rt_fmt=%u width=%u height=%u", normal_fmt,
                                hdr_fmt, st.width, st.height);
        if (n > 0 && std::cmp_less(n, body.size())) {
            log_gfx_line(st, {body.data(), static_cast<std::size_t>(n)});
        }
    }
    st.clean_battle_frames += 1U;
    if (has_client_graphics_api(&st.host)) {
        st.host.graphics_bridge->battle_frames_ok.store(st.clean_battle_frames, std::memory_order_release);
    }
    if (!st.latch_cleared.load(std::memory_order_acquire) && st.clean_battle_frames >= kCleanBattleFramesToClear) {
        if (has_client_graphics_api(&st.host)) {
            st.host.clear_graphics_latch();
        }
        st.latch_cleared.store(true, std::memory_order_release);
        log_gfx_line(st, "event=gfx_latch_cleared frames=3");
    }
    if (!st.initial_receipt_logged) {
        st.initial_receipt_logged = true;
        log_present_state(st);
    }
}

void resolve_key_fn(GraphicsState& st) {
    if (st.key_fn_resolved) {
        return;
    }
    st.key_fn_resolved = true;
    const HMODULE user32 = GetModuleHandleW(L"user32.dll");
    if (user32 == nullptr) {
        return;
    }
    const FARPROC ks = GetProcAddress(user32, "GetKeyState");
    if (ks != nullptr) {
        std::memcpy(static_cast<void*>(&st.get_key_state), static_cast<const void*>(&ks), sizeof(st.get_key_state));
    }
    const FARPROC aks = GetProcAddress(user32, "GetAsyncKeyState");
    if (aks != nullptr) {
        std::memcpy(static_cast<void*>(&st.get_async_key_state), static_cast<const void*>(&aks),
                    sizeof(st.get_async_key_state));
    }
}

bool poll_trial_toggle_edge(GraphicsState& st) {
    if (st.spec.trial_toggle_vk == 0UL) {
        return false;
    }
    resolve_key_fn(st);
    const int vk = static_cast<int>(st.spec.trial_toggle_vk);
    bool lock_flipped = false;
    bool async_pressed = false;
    if (is_lock_key(st.spec.trial_toggle_vk) && st.get_key_state != nullptr) {
        const bool toggled = (static_cast<unsigned short>(st.get_key_state(vk)) & 0x0001U) != 0U;
        if (st.toggle_baseline_ready && toggled != st.prev_toggle_bit) {
            lock_flipped = true;
        }
        st.prev_toggle_bit = toggled;
    }
    if (st.get_async_key_state != nullptr) {
        const unsigned short bits = static_cast<unsigned short>(st.get_async_key_state(vk));
        async_pressed = st.toggle_baseline_ready && ((bits & 0x0001U) != 0U);
    }
    if (!st.toggle_baseline_ready) {
        st.toggle_baseline_ready = true;
        return false;
    }
    if (st.toggle_cooldown > 0U) {
        st.toggle_cooldown -= 1U;
        return false;
    }
    if (lock_flipped || async_pressed) {
        st.toggle_cooldown = kToggleDebounceFrames;
        return true;
    }
    return false;
}

bool build_sampler_live_ctx(const GraphicsState& st, SamplerLiveContext& out) {
    out = {};
    void* dx12_ctx = nullptr;
    d3d12::ComObject* queue = nullptr;
    if (!read_global(st, GlobalId::kDx12Context, dx12_ctx) || dx12_ctx == nullptr ||
        !read_global(st, GlobalId::kCmdQueue, queue) || queue == nullptr) {
        return false;
    }
    d3d12::ComObject* dev = nullptr;
    std::uint64_t cpu_start = 0ULL;
    std::uint64_t gpu_start = 0ULL;
    if (!read_offset(dx12_ctx, client_gfx_spec::offset(st.spec, OffId::kCtxSamplerDev), dev) || dev == nullptr ||
        !read_offset(dx12_ctx, client_gfx_spec::offset(st.spec, OffId::kCtxSamplerCpu), cpu_start) ||
        !read_offset(dx12_ctx, client_gfx_spec::offset(st.spec, OffId::kCtxSamplerGpu), gpu_start)) {
        return false;
    }
    const unsigned long handles_rva = client_gfx_spec::global_rva(st.spec, GlobalId::kSamplerHandles);
    const std::size_t handles_bytes = kEngineSamplerCount * sizeof(std::uint64_t);
    if (st.host.image_base == nullptr || handles_rva >= st.host.image_size ||
        handles_bytes > st.host.image_size - handles_rva) {
        return false;
    }
    const unsigned char* handles_ptr = st.host.image_base + handles_rva;
    if (!readable_range(handles_ptr, handles_bytes)) {
        return false;
    }
    out = {
        .device = dev,
        .cmd_queue = queue,
        .heap_cpu_start = cpu_start,
        .heap_gpu_start = gpu_start,
        .slot_gpu_handles = reinterpret_cast<const std::uint64_t*>(handles_ptr),
    };
    return true;
}

void poll_toggle_and_sync_state(GraphicsState& st) {
    if (st.host.is_dry_run) {
        return;
    }
    const bool vk_triggered = poll_trial_toggle_edge(st);
    if (vk_triggered) {
        if (has_client_graphics_api(&st.host)) {
            const std::uint32_t cur = st.host.graphics_bridge->master_enabled.load(std::memory_order_acquire);
            st.host.graphics_bridge->master_enabled.store(cur == 0U ? 1U : 0U, std::memory_order_release);
        } else {
            st.trial_enabled = !st.trial_enabled;
        }
    }
    const bool want = has_client_graphics_api(&st.host)
                          ? (st.host.graphics_bridge->master_enabled.load(std::memory_order_acquire) != 0U)
                          : st.trial_enabled;
    if (want == st.active_enabled && !vk_triggered) {
        return;
    }
    const bool prev = st.active_enabled;
    if (want != st.active_enabled) {
        SamplerLiveContext sctx{};
        if (build_sampler_live_ctx(st, sctx)) {
            static_cast<void>(st.sampler_af.set_anisotropic_16x(sctx, want));
        }
        st.active_enabled = want;
        st.wb_force_dirty = true;
    }
    // Always emit toggle + next-present receipt on every keypress, even if state/effect was unchanged.
    st.pending_present_receipt = true;
    std::array<char, 192> body{};
    const int n = _snprintf(body.data(), body.size(), "event=gfx_toggle from=%u to=%u frame=%llu vk=0x%lx af_16x=%u",
                            prev ? 1U : 0U, want ? 1U : 0U, static_cast<unsigned long long>(st.frame_count),
                            vk_triggered ? st.spec.trial_toggle_vk : 0UL, st.sampler_af.active_16x() ? 1U : 0U);
    if (n > 0 && std::cmp_less(n, body.size())) {
        log_gfx_line(st, {body.data(), static_cast<std::size_t>(n)});
    }
}

void capture_stock_samplers(GraphicsState& st) {
    const unsigned long table_rva = client_gfx_spec::global_rva(st.spec, GlobalId::kSamplerTable);
    const std::size_t table_bytes = kEngineSamplerCount * sizeof(d3d12::SamplerDesc);
    if (st.host.image_base == nullptr || table_rva >= st.host.image_size ||
        table_bytes > st.host.image_size - table_rva) {
        return;
    }
    const unsigned char* table_ptr = st.host.image_base + table_rva;
    if (readable_range(table_ptr, table_bytes)) {
        static_cast<void>(st.sampler_af.capture_stock_table(reinterpret_cast<const d3d12::SamplerDesc*>(table_ptr),
                                                            kEngineSamplerCount));
    }
}

void on_dx12_init_complete(GraphicsState& st, std::uint32_t width, std::uint32_t height) {
    st.width = width;
    st.height = height;
    d3d12::ComObject* device = nullptr;
    d3d12::ComObject* queue = nullptr;
    const bool has_dev = read_global(st, GlobalId::kDevice, device) && device != nullptr;
    const bool has_queue = read_global(st, GlobalId::kCmdQueue, queue) && queue != nullptr;
    const bool dxr11 = has_dev && probe_dxr_tier11(device);
    if (has_dev && has_queue) {
        static_cast<void>(st.timer.init(device, queue));
    }
    capture_stock_samplers(st);
    static_cast<void>(poll_trial_toggle_edge(st));
    st.dx12_init_seen.store(true, std::memory_order_release);
    if (has_client_graphics_api(&st.host)) {
        st.host.graphics_bridge->dx12_active.store(1U, std::memory_order_release);
        st.host.graphics_bridge->dxr11_supported.store(dxr11 ? 1U : 0U, std::memory_order_release);
    }
    const std::uint32_t embedded_cnt =
        (kEmbeddedToneMapPs.size >= 32U ? 1U : 0U) + (kEmbeddedTempChromaLumaPs.size >= 32U ? 1U : 0U);
    std::array<char, 224> body{};
    const int n =
        _snprintf(body.data(), body.size(),
                  "event=gfx_dx12_init dxr11=%u width=%u height=%u timer=%u shaders=%u af_stock=%u log_only=%lu",
                  dxr11 ? 1U : 0U, width, height, st.timer.ready() ? 1U : 0U, embedded_cnt,
                  st.sampler_af.stock_captured() ? 1U : 0U, st.spec.log_only);
    if (n > 0 && std::cmp_less(n, body.size())) {
        log_gfx_line(st, {body.data(), static_cast<std::size_t>(n)});
    }
}

template <typename... Args>
std::uint8_t __fastcall detour_h01_init(void* self, std::uint32_t width, std::uint32_t height, Args... rest) {
    using OrigFn = std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, Args...);
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<OrigFn>(st, HookId::kH01Init);
    const std::uint8_t ok = orig != nullptr ? orig(self, width, height, rest...) : 0U;
    if (ok != 0U && st.armed.load(std::memory_order_acquire) && !st.faulted.load(std::memory_order_acquire)) {
        on_dx12_init_complete(st, width, height);
    }
    return ok;
}

template <typename... Args>
std::uint8_t __fastcall detour_h02_resize(void* self, std::uint32_t width, std::uint32_t height, Args... rest) {
    using OrigFn = std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, Args...);
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<OrigFn>(st, HookId::kH02ResizeBuffers);
    if (!st.armed.load(std::memory_order_acquire) || !st.dx12_init_seen.load(std::memory_order_acquire) ||
        st.faulted.load(std::memory_order_acquire)) {
        return orig != nullptr ? orig(self, width, height, rest...) : 0U;
    }
    st.timer.release();
    const std::uint8_t ok = orig != nullptr ? orig(self, width, height, rest...) : 0U;
    if (width == 0U || height == 0U) {
        return ok;
    }
    st.width = width;
    st.height = height;
    d3d12::ComObject* device = nullptr;
    if (read_global(st, GlobalId::kDevice, device) && device != nullptr) {
        const HRESULT reason = d3d12::device_get_removed_reason(device);
        if (d3d12::is_device_lost(reason)) {
            trigger_fail_closed(st, "resize_device_lost", reason);
            return ok;
        }
        d3d12::ComObject* queue = nullptr;
        if (ok != 0U && read_global(st, GlobalId::kCmdQueue, queue) && queue != nullptr) {
            static_cast<void>(st.timer.init(device, queue));
        }
    }
    return ok;
}

void __fastcall detour_h03_begin_frame(void* self) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<BeginFrameFn>(st, HookId::kH03BeginFrame);
    if (orig != nullptr) {
        orig(self);
    }
    if (!st.armed.load(std::memory_order_acquire) || !st.dx12_init_seen.load(std::memory_order_acquire) ||
        st.faulted.load(std::memory_order_acquire)) {
        return;
    }
    st.frame_pso_swaps = 0U;
    st.frame_wb_applied = false;
    poll_toggle_and_sync_state(st);
    std::uint32_t idx = 0U;
    d3d12::ComObject* cmd = active_cmd_list(st, idx);
    if (cmd == nullptr) {
        return;
    }
    std::uint32_t gpu_us = 0U;
    if (st.timer.read_completed_us(idx, gpu_us)) {
        st.last_gpu_us = gpu_us;
        if (has_client_graphics_api(&st.host)) {
            st.host.graphics_bridge->last_gpu_us.store(gpu_us, std::memory_order_release);
        }
    }
    st.timer.begin_frame(cmd, idx);
}

void __fastcall detour_h05_perframe_cb() {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<PerFrameCbFn>(st, HookId::kH05PerFrameCb);
    if (!st.armed.load(std::memory_order_acquire) || !st.dx12_init_seen.load(std::memory_order_acquire) ||
        st.faulted.load(std::memory_order_acquire) || st.host.is_dry_run) {
        if (orig != nullptr) {
            orig();
        }
        return;
    }
    unsigned char* cb_ptr = nullptr;
    const bool has_cb = read_global(st, GlobalId::kPerFrameCb, cb_ptr) && cb_ptr != nullptr &&
                        readable_range(cb_ptr, kPerFrameCbGuardSize);
    LightWbOffsets offs{};
    LightWbBackup backup{};
    bool prepared = false;
    if (has_cb) {
        offs = {
            .cb_ambient = client_gfx_spec::offset(st.spec, OffId::kCbAmbient),
            .cb_light0_diff = client_gfx_spec::offset(st.spec, OffId::kCbLight0Diff),
            .cb_sph_all = client_gfx_spec::offset(st.spec, OffId::kCbSphAll),
            .cb_sph_fill = client_gfx_spec::offset(st.spec, OffId::kCbSphFill),
            .cb_day_night = client_gfx_spec::offset(st.spec, OffId::kCbDayNight),
            .cb_wet_params = client_gfx_spec::offset(st.spec, OffId::kCbWetParams),
            .cb_dirty = client_gfx_spec::offset(st.spec, OffId::kCbDirty),
        };
        const std::uint32_t wet_override = has_client_graphics_api(&st.host)
                                               ? st.host.graphics_bridge->wet_override.load(std::memory_order_acquire)
                                               : 0U;
        const LightWbConfig cfg{
            .enabled = st.active_enabled,
            .force_dirty = st.wb_force_dirty,
            .wet_override = st.active_enabled ? wet_override : 0U,
        };
        st.wb_force_dirty = false;
        prepared = prepare_perframe_light_wb(cb_ptr, offs, cfg, backup);
    }
    if (orig != nullptr) {
        orig();
    }
    if (has_cb && prepared) {
        restore_perframe_light_wb(cb_ptr, offs, backup);
        st.frame_wb_applied = st.active_enabled && backup.mutated;
    }
}

void __fastcall detour_h07_apply_pso(void* ctx) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<ApplyPsoFn>(st, HookId::kH07ApplyPso);
    if (!st.armed.load(std::memory_order_acquire) || !st.dx12_init_seen.load(std::memory_order_acquire) ||
        st.faulted.load(std::memory_order_acquire) || st.host.is_dry_run || ctx == nullptr) {
        if (orig != nullptr) {
            orig(ctx);
        }
        return;
    }
    const unsigned long off_dirty = client_gfx_spec::offset(st.spec, OffId::kCtxPsoDirty);
    const unsigned long off_ps = client_gfx_spec::offset(st.spec, OffId::kCtxPsoPs);
    auto* ctx_bytes = static_cast<unsigned char*>(ctx);
    PsoSwapGuard guard{};
    if (readable_range(ctx_bytes, off_ps + sizeof(d3d12::ShaderBytecode))) {
        guard = st.pso_override.begin_apply_pso(ctx_bytes, off_dirty, off_ps, st.active_enabled);
    }
    if (orig != nullptr) {
        orig(ctx);
    }
    if (guard.swapped) {
        st.pso_override.end_apply_pso(ctx_bytes, off_ps, guard);
        st.frame_pso_swaps += 1U;
    }
}

void __fastcall detour_h03b_end_frame(void* self) {
    GraphicsState& st = gfx_state();
    if (st.armed.load(std::memory_order_acquire) && st.dx12_init_seen.load(std::memory_order_acquire) &&
        !st.faulted.load(std::memory_order_acquire)) {
        std::uint32_t idx = 0U;
        d3d12::ComObject* cmd = active_cmd_list(st, idx);
        if (cmd != nullptr) {
            st.timer.end_frame(cmd, idx);
        }
    }
    auto orig = load_trampoline<EndFrameFn>(st, HookId::kH03bEndFrame);
    if (orig != nullptr) {
        orig(self);
    }
}

void __fastcall detour_h15_page_flip(void* self, std::uint8_t do_present) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<PageFlipFn>(st, HookId::kH15PageFlip);
    if (orig != nullptr) {
        orig(self, do_present);
    }
    if (!st.armed.load(std::memory_order_acquire) || !st.dx12_init_seen.load(std::memory_order_acquire) ||
        st.faulted.load(std::memory_order_acquire)) {
        return;
    }
    d3d12::ComObject* device = nullptr;
    if (read_global(st, GlobalId::kDevice, device) && device != nullptr) {
        const HRESULT reason = d3d12::device_get_removed_reason(device);
        if (d3d12::is_device_lost(reason)) {
            trigger_fail_closed(st, "page_flip_device_lost", reason);
            return;
        }
    }
    st.frame_count += 1ULL;
    inspect_rt_formats_and_latch(st);
    if (st.pending_present_receipt) {
        st.pending_present_receipt = false;
        log_present_state(st);
    }
    if ((st.frame_count % kGpuLogIntervalFrames) == 0ULL) {
        std::array<char, 224> body{};
        const int n =
            _snprintf(body.data(), body.size(),
                      "event=gfx_perf frame=%llu state=%u pso_swaps=%u wb_applied=%u af_16x=%u gpu_us=%u",
                      static_cast<unsigned long long>(st.frame_count), st.active_enabled ? 1U : 0U, st.frame_pso_swaps,
                      st.frame_wb_applied ? 1U : 0U, st.sampler_af.active_16x() ? 1U : 0U, st.last_gpu_us);
        if (n > 0 && std::cmp_less(n, body.size())) {
            log_gfx_line(st, {body.data(), static_cast<std::size_t>(n)});
        }
    }
}

bool preflight_all_hooks(const ClientHostApi& host, const ClientGraphicsSpec& spec, HookErr& out_err) {
    out_err = HookErr::kNone;
    for (std::size_t i = 0; i < static_cast<std::size_t>(HookId::kCount); ++i) {
        const auto& hs = spec.hooks[i];
        const unsigned char* target = host.image_base + hs.rva;
        if (!readable_range(target, hs.prologue_len)) {
            out_err = HookErr::kBounds;
            return false;
        }
        if (std::memcmp(target, hs.prologue.data(), hs.prologue_len) != 0) {
            out_err = HookErr::kPrologue;
            return false;
        }
    }
    return true;
}

bool install_all_hooks(GraphicsState& st, HookErr& out_err) {
    using H01InstFn = std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, std::uint64_t, std::uint64_t,
                                                std::uint64_t, std::uint64_t);
    using H02InstFn =
        std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, std::uint64_t, std::uint64_t, std::uint64_t);
    H01InstFn const h01_fn = &detour_h01_init<std::uint64_t, std::uint64_t, std::uint64_t, std::uint64_t>;
    H02InstFn const h02_fn = &detour_h02_resize<std::uint64_t, std::uint64_t, std::uint64_t>;
    const std::array<void*, static_cast<std::size_t>(HookId::kCount)> detours = {
        reinterpret_cast<void*>(h01_fn),
        reinterpret_cast<void*>(h02_fn),
        reinterpret_cast<void*>(&detour_h03_begin_frame),
        reinterpret_cast<void*>(&detour_h03b_end_frame),
        reinterpret_cast<void*>(&detour_h05_perframe_cb),
        reinterpret_cast<void*>(&detour_h07_apply_pso),
        reinterpret_cast<void*>(&detour_h15_page_flip),
    };
    for (std::size_t i = 0; i < detours.size(); ++i) {
        const auto& hs = st.spec.hooks[i];
        const HookInstallRequest req{
            .rva = hs.rva,
            .patch_len = hs.patch_len,
            .prologue = hs.prologue.data(),
            .prologue_len = hs.prologue_len,
            .detour = detours[i],
            .trampoline_out = &st.trampolines[i],
        };
        const HookInstallResult res = st.host.install_hook(&req);
        if (res.ok == 0UL || res.trampoline == nullptr) {
            out_err = res.error;
            return false;
        }
    }
    out_err = HookErr::kNone;
    return true;
}

DWORD check_client_gfx_abi(DWORD host_abi, const char* revision) {
    const bool ok = host_abi == kClientHostAbi && revision != nullptr && kRevision == revision;
    return ok ? kClientHostAbi : 0UL;
}

} // namespace
} // namespace tgwv2::gfx

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_info(DWORD host_abi, const char* revision) {
    return tgwv2::gfx::check_client_gfx_abi(host_abi, revision);
}

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_arm(const tgwv2::ClientHostApi* host,
                                                               tgwv2::HookErr* hook_err) {
    using namespace tgwv2;
    using namespace tgwv2::gfx;
    set_hook_err(hook_err, HookErr::kBounds);
    if (!valid_client_host(host) || !d3d12::abi_layout_verified()) {
        return 0UL;
    }
    ClientGraphicsSpec spec{};
    if (!client_gfx_spec::load_spec(*host, spec)) {
        return 0UL;
    }
    HookErr err = HookErr::kNone;
    if (!preflight_all_hooks(*host, spec, err)) {
        set_hook_err(hook_err, err);
        return 0UL;
    }
    GraphicsState& st = gfx_state();
    st.host = *host;
    st.spec = spec;
    st.pso_override.configure(OverrideSlot::kToneMapHdr, spec.tonemap_ps_md5, kEmbeddedToneMapPs);
    st.pso_override.configure(OverrideSlot::kTempChromaLuma, spec.tempchromaluma_ps_md5, kEmbeddedTempChromaLumaPs);
    if (!install_all_hooks(st, err)) {
        set_hook_err(hook_err, err);
        return 0UL;
    }
    st.armed.store(true, std::memory_order_release);
    set_hook_err(hook_err, HookErr::kNone);
    return static_cast<DWORD>(HookId::kCount);
}
