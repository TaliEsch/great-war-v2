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
#include "graphics/dx12_mv_proof.hpp"
#include "graphics/dx12_sampler_af.hpp"
#include "graphics/dx12_shader_override.hpp"
#include "graphics/dx12_trial_cycle.hpp"
#include "graphics/embedded_shaders.hpp"
#include "step.hpp"

namespace tgwv2::gfx {
namespace {

using client_gfx_spec::ClientGraphicsSpec;
using client_gfx_spec::GlobalId;
using client_gfx_spec::HookId;
using client_gfx_spec::OffId;

constexpr bool kContactTrial = kEmbeddedContactAPs.size >= 32U && kEmbeddedContactBPs.size >= 32U;
#ifdef TGWV2_CONTACT_TRIAL
static_assert(kContactTrial);
#endif
constexpr std::uint32_t kCleanBattleFramesToClear = 3U;
constexpr std::uint64_t kGpuLogIntervalFrames = 120ULL;
constexpr std::uint32_t kToggleDebounceFrames = 10U;

using BeginFrameFn = void(__fastcall*)(void* self);
using EndFrameFn = void(__fastcall*)(void* self);
using SetCameraFn = void(__fastcall*)(const void* camera_obj);
using UploadCbFn = void(__fastcall*)(void* dx12_ctx, void* src_data, std::uint32_t size_bytes,
                                     std::uint64_t* out_gpu_va);
using ApplyPsoFn = void(__fastcall*)(void* ctx);
using RenderParticlesFn = void(__fastcall*)(void* scene_ctx, void* render_arg);
using PageFlipFn = void(__fastcall*)(void* self, std::uint8_t do_present);
using GetAsyncKeyStateFn = SHORT(WINAPI*)(int vkey);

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
    TrialCycleClock trial_cycle{};
    MvProofController mv_proof{};
    std::array<void*, static_cast<std::size_t>(HookId::kCount)> trampolines{};
    GetAsyncKeyStateFn get_async_key_state = nullptr;
    bool key_fn_resolved = false;
    bool toggle_baseline_ready = false;
    bool prev_key_down = false;
    std::uint32_t toggle_cooldown = 0U;
    LookMode trial_look = LookMode::kOff;
    LookMode active_look = LookMode::kOff;
    bool wb_force_dirty = false;
    bool initial_receipt_logged = false;
    bool pending_present_receipt = false;
    bool frame_wb_applied = false;
    std::uint32_t frame_wb_uploads = 0U;
    std::uint32_t frame_pso_swaps = 0U;
    std::uint32_t frame_ssao_swaps = 0U;
    std::uint32_t frame_contact_swaps = 0U;
    std::uint32_t frame_shadow_swaps = 0U;
    std::uint32_t frame_pso_restores = 0U;
    std::uint32_t frame_dir_light_draws = 0U;
    std::array<char, 320> pending_dir_pso{};
    std::uint32_t last_gpu_us = 0U;
    std::uint32_t width = 0U;
    std::uint32_t height = 0U;
    std::uint32_t last_normal_fmt = 0U;
    std::uint32_t last_hdr_fmt = 0U;
    std::uint32_t clean_battle_frames = 0U;
    std::uint64_t frame_count = 0ULL;
    std::uint64_t last_cycle_elapsed_ms = 0ULL;
    std::uint64_t last_cycle_phase = 0ULL;
    bool last_cycle_stalled = false;
    bool contact_cancelled = false;
    ContactMode frame_contact = ContactMode::kMissing;
    bool first_3d_apply_logged = false;
};

GraphicsState& gfx_state() {
    static GraphicsState state{};
    return state;
}

void set_hook_err(HookErr* out, HookErr err) {
    if (out != nullptr) {
        *out = err;
    }
}

bool valid_client_host(const ClientHostApi* host) {
    return host != nullptr && host->abi == kClientHostAbi && host->size >= sizeof(ClientHostApi) &&
           host->revision != nullptr && kRevision == host->revision && host->image_base != nullptr &&
           host->image_size != 0UL && host->install_hook != nullptr && host->verify_prologue != nullptr &&
           host->read_spec_key != nullptr && host->write_log != nullptr && host->workshop_ext == nullptr;
}

bool is_dx12_live(const GraphicsState& st) {
    return st.armed.load(std::memory_order_acquire) && st.dx12_init_seen.load(std::memory_order_acquire) &&
           !st.faulted.load(std::memory_order_acquire);
}

template <typename Fn> Fn load_trampoline(const GraphicsState& st, HookId id) {
    const void* raw = st.trampolines[static_cast<std::size_t>(id)];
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
    std::memcpy(static_cast<void*>(&out), ptr, sizeof(T));
    return true;
}

template <typename T> bool read_offset(const void* base, unsigned long off, T& out) {
    if (base == nullptr) {
        return false;
    }
    const auto* ptr = static_cast<const unsigned char*>(base) + off;
    if (!readable_range(ptr, sizeof(T))) {
        return false;
    }
    std::memcpy(static_cast<void*>(&out), ptr, sizeof(T));
    return true;
}

void log_gfx_line(GraphicsState& st, std::string_view body) {
    if (st.host.write_log == nullptr) {
        return;
    }
    std::array<char, 1536> line{};
    const std::size_t len = format_utc_log_line(line, body);
    if (len == 0U) {
        return;
    }
    AcquireSRWLockExclusive(&st.log_lock);
    static_cast<void>(st.host.write_log(line.data(), static_cast<DWORD>(len)));
    ReleaseSRWLockExclusive(&st.log_lock);
}

void mv_proof_log_cb(void* user, std::string_view line) {
    if (user != nullptr) {
        log_gfx_line(*static_cast<GraphicsState*>(user), line);
    }
}

std::uint64_t current_utc_ms() {
    FILETIME ft{};
    GetSystemTimeAsFileTime(&ft);
    const std::uint64_t ticks =
        (static_cast<std::uint64_t>(ft.dwHighDateTime) << 32U) | static_cast<std::uint64_t>(ft.dwLowDateTime);
    constexpr std::uint64_t kUnixEpochOffset100Ns = 116444736000000000ULL;
    return (ticks >= kUnixEpochOffset100Ns) ? ((ticks - kUnixEpochOffset100Ns) / 10000ULL) : 0ULL;
}

template <std::size_t N> void emit_gfx_buf(GraphicsState& st, const std::array<char, N>& body, int written) {
    if (written > 0 && std::cmp_less(written, N)) {
        log_gfx_line(st, {body.data(), static_cast<std::size_t>(written)});
    }
}

void log_gfx_state(GraphicsState& st, const char* event_name) {
    std::array<char, 512> body{};
    emit_gfx_buf(
        st, body,
        _snprintf(body.data(), body.size(),
                  "event=%s state=%u look=%s frame=%llu elapsed_ms=%llu phase=%llu stalled=%u pso_swaps=%u "
                  "wb_applied=%u wb_uploads=%u af_16x=%u gpu_us=%u ssao_swaps=%u shadow_swaps=%u "
                  "pso_restores=%u dir_light_draws=%u contact_swaps=%u contact_phase=%s contact_mode=%s",
                  event_name, static_cast<unsigned int>(st.active_look), look_mode_name(st.active_look),
                  static_cast<unsigned long long>(st.frame_count),
                  static_cast<unsigned long long>(st.last_cycle_elapsed_ms),
                  static_cast<unsigned long long>(st.last_cycle_phase), st.last_cycle_stalled ? 1U : 0U,
                  st.frame_pso_swaps, st.frame_wb_applied ? 1U : 0U, st.frame_wb_uploads,
                  st.sampler_af.active_16x() ? 1U : 0U, st.last_gpu_us, st.frame_ssao_swaps, st.frame_shadow_swaps,
                  st.frame_pso_restores, st.frame_dir_light_draws, st.frame_contact_swaps,
                  kContactTrial && !st.contact_cancelled ? contact_name(contact_from_phase(st.last_cycle_phase)) : "na",
                  contact_name(st.frame_contact)));
}

void trigger_fail_closed(GraphicsState& st, const char* reason, HRESULT hr) {
    if (st.faulted.exchange(true, std::memory_order_acq_rel)) {
        return;
    }
    st.active_look = LookMode::kOff;
    st.trial_look = LookMode::kOff;
    if (has_client_graphics_api(&st.host)) {
        st.host.graphics_bridge->faulted.store(1U, std::memory_order_release);
        st.host.graphics_bridge->master_enabled.store(0U, std::memory_order_release);
        st.host.graphics_bridge->neutral_tonemap.store(0U, std::memory_order_release);
        st.host.graphics_bridge->light_wb.store(0U, std::memory_order_release);
        st.host.graphics_bridge->af16.store(0U, std::memory_order_release);
        st.host.graphics_bridge->af_active.store(1U, std::memory_order_release);
    }
    st.timer.release();
    d3d12::ComObject* device = nullptr;
    static_cast<void>(read_global(st, GlobalId::kDevice, device));
    st.mv_proof.disable_fail_closed(device, reason, d3d12::is_device_lost(hr));
    std::array<char, 192> body{};
    emit_gfx_buf(st, body,
                 _snprintf(body.data(), body.size(), "event=gfx_fault reason=%s hr=0x%08lx fail_closed=1", reason,
                           static_cast<unsigned long>(hr)));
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

const d3d12::ComObject* active_cmd_list(const GraphicsState& st, std::uint32_t& out_frame_idx) {
    std::uint32_t idx = 0U;
    if (!read_global(st, GlobalId::kFrameIndex, idx) || idx >= kTimerFrames) {
        return nullptr;
    }
    out_frame_idx = idx;
    const unsigned long list_rva = client_gfx_spec::global_rva(st.spec, GlobalId::kMainCmdLists);
    const unsigned long slot_off =
        list_rva + (static_cast<unsigned long>(idx) * static_cast<unsigned long>(sizeof(std::uintptr_t)));
    if (st.host.image_base == nullptr || slot_off >= st.host.image_size ||
        sizeof(std::uintptr_t) > st.host.image_size - slot_off) {
        return nullptr;
    }
    d3d12::ComObject* cmd = nullptr;
    const unsigned char* ptr = st.host.image_base + slot_off;
    if (!readable_range(ptr, sizeof(std::uintptr_t))) {
        return nullptr;
    }
    std::memcpy(static_cast<void*>(&cmd), ptr, sizeof(std::uintptr_t));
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

void record_rt_formats(GraphicsState& st, std::uint32_t normal_fmt, std::uint32_t hdr_fmt, bool has_hdr) {
    if (normal_fmt == st.last_normal_fmt && (!has_hdr || hdr_fmt == st.last_hdr_fmt)) {
        return;
    }
    st.last_normal_fmt = normal_fmt;
    st.last_hdr_fmt = hdr_fmt;
    if (has_client_graphics_api(&st.host)) {
        st.host.graphics_bridge->normal_rt_format.store(normal_fmt, std::memory_order_release);
        st.host.graphics_bridge->hdr_rt_format.store(hdr_fmt, std::memory_order_release);
    }
    std::array<char, 192> body{};
    emit_gfx_buf(st, body,
                 _snprintf(body.data(), body.size(),
                           "event=gfx_rt_formats normal_rt_fmt=%u hdr_rt_fmt=%u width=%u height=%u", normal_fmt,
                           hdr_fmt, st.width, st.height));
}

void advance_battle_latch(GraphicsState& st) {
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
}

void inspect_rt_formats_and_latch(GraphicsState& st) {
    std::uint32_t normal_fmt = 0U;
    std::uint32_t hdr_fmt = 0U;
    if (!read_rt_format(st, GlobalId::kRtNormal, normal_fmt)) {
        return;
    }
    const bool has_hdr = read_rt_format(st, GlobalId::kRtHdr, hdr_fmt);
    record_rt_formats(st, normal_fmt, hdr_fmt, has_hdr);
    advance_battle_latch(st);
    if (!st.initial_receipt_logged) {
        st.initial_receipt_logged = true;
        log_gfx_state(st, "gfx_present_state");
    }
}

void resolve_key_fn(GraphicsState& st) {
    if (st.key_fn_resolved) {
        return;
    }
    st.key_fn_resolved = true;
    HMODULE user32 = GetModuleHandleW(L"user32.dll");
    if (user32 == nullptr) {
        return;
    }
    FARPROC aks = GetProcAddress(user32, "GetAsyncKeyState");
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
    if (st.get_async_key_state == nullptr) {
        return false;
    }
    // Use thread-independent GetAsyncKeyState: bit 0 catches sub-frame xdotool taps
    // without relying on X11 lock modifiers or a message loop on the render thread;
    // rising edge of bit 15 covers held presses; 10-frame cooldown collapses both to 1 edge.
    const auto bits = static_cast<unsigned short>(st.get_async_key_state(static_cast<int>(st.spec.trial_toggle_vk)));
    const bool down = (bits & 0x8000U) != 0U;
    const bool pressed_since = (bits & 0x0001U) != 0U;
    const bool rising_edge = down && !st.prev_key_down;
    st.prev_key_down = down;
    if (!st.toggle_baseline_ready) {
        st.toggle_baseline_ready = true;
        return false;
    }
    if (st.toggle_cooldown > 0U) {
        st.toggle_cooldown -= 1U;
        return false;
    }
    if (pressed_since || rising_edge) {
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

LookMode look_from_bridge(const GraphicsBridgeAtomicBlock& bridge) {
    if (bridge.master_enabled.load(std::memory_order_acquire) == 0U) {
        return LookMode::kOff;
    }
    return bridge.neutral_tonemap.load(std::memory_order_acquire) != 0U ? LookMode::kNeutralC : LookMode::kWarmB;
}

void store_look_to_bridge(GraphicsBridgeAtomicBlock& bridge, LookMode look) {
    const std::uint32_t enabled = look != LookMode::kOff ? 1U : 0U;
    const std::uint32_t neutral = look == LookMode::kNeutralC ? 1U : 0U;
    bridge.neutral_tonemap.store(neutral, std::memory_order_release);
    bridge.light_wb.store(neutral, std::memory_order_release);
    bridge.master_enabled.store(enabled, std::memory_order_release);
}

LookMode next_look_mode(LookMode cur) {
    switch (cur) {
    case LookMode::kOff:
        return LookMode::kNeutralC;
    case LookMode::kNeutralC:
        return LookMode::kWarmB;
    case LookMode::kWarmB:
    default:
        return LookMode::kOff;
    }
}

LookMode read_or_cycle_master_look(GraphicsState& st, bool vk_triggered) {
    if (has_client_graphics_api(&st.host)) {
        LookMode cur = look_from_bridge(*st.host.graphics_bridge);
        if (vk_triggered) {
            cur = next_look_mode(cur);
            store_look_to_bridge(*st.host.graphics_bridge, cur);
        }
        return cur;
    }
    if (vk_triggered) {
        st.trial_look = next_look_mode(st.trial_look);
    }
    return st.trial_look;
}

struct ToggleReceipt {
    LookMode prev = LookMode::kOff;
    LookMode want = LookMode::kOff;
    bool vk_triggered = false;
    bool from_cycle = false;
    bool stalled = false;
    std::uint64_t elapsed_ms = 0ULL;
    std::uint64_t phase = 0ULL;
};

const char* toggle_reason_label(const ToggleReceipt& rec) {
    if (rec.from_cycle) {
        return "cycle";
    }
    return rec.vk_triggered ? "vk" : "bridge";
}

void log_toggle_event(GraphicsState& st, const ToggleReceipt& rec) {
    std::array<char, 256> body{};
    const char* reason = toggle_reason_label(rec);
    emit_gfx_buf(st, body,
                 _snprintf(body.data(), body.size(),
                           "event=gfx_toggle from=%u to=%u look=%s frame=%llu vk=0x%lx reason=%s elapsed_ms=%llu "
                           "phase=%llu stalled=%u af_16x=%u",
                           static_cast<unsigned int>(rec.prev), static_cast<unsigned int>(rec.want),
                           look_mode_name(rec.want), static_cast<unsigned long long>(st.frame_count),
                           rec.vk_triggered ? st.spec.trial_toggle_vk : 0UL, reason,
                           static_cast<unsigned long long>(rec.elapsed_ms), static_cast<unsigned long long>(rec.phase),
                           rec.stalled ? 1U : 0U, st.sampler_af.active_16x() ? 1U : 0U));
}

void sync_sampler_af(GraphicsState& st, bool want) {
    SamplerLiveContext sctx{};
    if (!build_sampler_live_ctx(st, sctx)) {
        return;
    }
    static_cast<void>(st.sampler_af.set_anisotropic_16x(sctx, want));
    if (has_client_graphics_api(&st.host)) {
        st.host.graphics_bridge->af_active.store(st.sampler_af.active_16x() ? 16U : 1U, std::memory_order_release);
    }
}

void apply_desired_look(GraphicsState& st, LookMode want) {
    if (want == st.active_look) {
        return;
    }
    const bool want_af = want != LookMode::kOff;
    if (want_af != (st.active_look != LookMode::kOff)) {
        sync_sampler_af(st, want_af);
    }
    st.active_look = want;
    st.wb_force_dirty = true;
}

constexpr EmbeddedDxbc trial_ao_shader(ContactMode mode) {
    switch (mode) {
    case ContactMode::kA:
        return kEmbeddedContactAPs;
    case ContactMode::kB:
        return kEmbeddedContactBPs;
    default:
        return kEmbeddedXegtaoPs;
    }
}

void poll_cycle_and_sync_state(GraphicsState& st) {
    const TrialCycleStep step = st.trial_cycle.step({
        .now_ms = GetTickCount64(),
        .cycle_ms = static_cast<std::uint32_t>(st.spec.trial_cycle_ms),
        .contact_trial = kContactTrial,
    });
    const bool stalled = step.stalled || step.clock_reverted;
    st.last_cycle_elapsed_ms = step.elapsed_ms;
    st.last_cycle_phase = step.phase;
    st.last_cycle_stalled = stalled;
    const LookMode want = step.want_look;
    if (kContactTrial && (step.transitioned || stalled)) {
        const EmbeddedDxbc ao = trial_ao_shader(step.contact);
        st.pso_override.configure(OverrideSlot::kSsao, st.spec.ssao_ps_md5, ao, ao);
    }
    if (has_client_graphics_api(&st.host)) {
        store_look_to_bridge(*st.host.graphics_bridge, want);
    }
    if (!step.transitioned && !stalled && want == st.active_look) {
        return;
    }
    const LookMode prev = st.active_look;
    apply_desired_look(st, want);
    st.pending_present_receipt = true;
    log_toggle_event(st, {
                             .prev = prev,
                             .want = want,
                             .vk_triggered = false,
                             .from_cycle = true,
                             .stalled = stalled,
                             .elapsed_ms = step.elapsed_ms,
                             .phase = step.phase,
                         });
}

void poll_toggle_and_sync_state(GraphicsState& st) {
    if (st.host.is_dry_run) {
        return;
    }
    // A trial starts with a possibly unseeded bridge. Once Neutral is active,
    // respect a host master-off request instead of re-enabling it on every tick.
    if (kContactTrial && st.active_look != LookMode::kOff && has_client_graphics_api(&st.host) &&
        look_from_bridge(*st.host.graphics_bridge) == LookMode::kOff) {
        st.contact_cancelled = true;
        store_look_to_bridge(*st.host.graphics_bridge, LookMode::kOff);
    }
    if (st.spec.trial_cycle_ms != 0UL && !st.contact_cancelled) {
        poll_cycle_and_sync_state(st);
        return;
    }
    const bool vk_triggered = poll_trial_toggle_edge(st);
    const LookMode want = st.contact_cancelled ? LookMode::kOff : read_or_cycle_master_look(st, vk_triggered);
    if (want == st.active_look && !vk_triggered) {
        return;
    }
    const LookMode prev = st.active_look;
    apply_desired_look(st, want);
    // Always emit toggle + next-present receipt on every keypress, even if state/effect was unchanged.
    st.pending_present_receipt = true;
    log_toggle_event(st, {.prev = prev, .want = want, .vk_triggered = vk_triggered});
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

std::uint32_t count_embedded_ps() {
    std::uint32_t count = 0U;
    const std::array<EmbeddedDxbc, 8> shaders = {
        kEmbeddedToneMapCPs, kEmbeddedTempChromaLumaCPs, kEmbeddedToneMapBPs, kEmbeddedTempChromaLumaBPs,
        kEmbeddedXegtaoPs,   kEmbeddedShadowMaskPs,      kEmbeddedContactAPs, kEmbeddedContactBPs,
    };
    for (const EmbeddedDxbc& shader : shaders) {
        if (shader.size >= 32U) {
            count += 1U;
        }
    }
    return count;
}

void publish_dx12_init_telemetry(GraphicsState& st, bool dxr11, std::uint32_t width, std::uint32_t height) {
    if (has_client_graphics_api(&st.host)) {
        st.host.graphics_bridge->dx12_active.store(1U, std::memory_order_release);
        st.host.graphics_bridge->dxr_tier11.store(dxr11 ? 1U : 0U, std::memory_order_release);
    }
    const std::uint32_t embedded_cnt = count_embedded_ps();
    std::array<char, 256> body{};
    emit_gfx_buf(st, body,
                 _snprintf(body.data(), body.size(),
                           "event=gfx_dx12_init dxr11=%u width=%u height=%u timer=%u shaders=%u af_stock=%u "
                           "log_only=%lu cycle_ms=%lu",
                           dxr11 ? 1U : 0U, width, height, st.timer.ready() ? 1U : 0U, embedded_cnt,
                           st.sampler_af.stock_captured() ? 1U : 0U, st.spec.log_only, st.spec.trial_cycle_ms));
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
    publish_dx12_init_telemetry(st, dxr11, width, height);
    if (kContactTrial) {
        log_gfx_line(st, "event=gfx_contact_trial build=contact_v2 cycle_ms=30000");
    }
}

struct ResizeResult {
    std::uint32_t width = 0U;
    std::uint32_t height = 0U;
    std::uint8_t ok = 0U;
};

void on_dx12_resize_post(GraphicsState& st, const ResizeResult& res) {
    if (res.width == 0U || res.height == 0U) {
        return;
    }
    st.width = res.width;
    st.height = res.height;
    d3d12::ComObject* device = nullptr;
    if (!read_global(st, GlobalId::kDevice, device) || device == nullptr) {
        return;
    }
    const HRESULT reason = d3d12::device_get_removed_reason(device);
    if (d3d12::is_device_lost(reason)) {
        trigger_fail_closed(st, "resize_device_lost", reason);
        return;
    }
    d3d12::ComObject* queue = nullptr;
    if (res.ok != 0U && read_global(st, GlobalId::kCmdQueue, queue) && queue != nullptr) {
        st.timer.release();
        static_cast<void>(st.timer.init(device, queue));
    }
    if (st.spec.mv_proof != 0UL && !st.host.is_dry_run) {
        st.mv_proof.on_resize(device, {.width = res.width, .height = res.height});
    }
}

bool check_device_lost_on_present(GraphicsState& st) {
    d3d12::ComObject* device = nullptr;
    if (!read_global(st, GlobalId::kDevice, device) || device == nullptr) {
        return false;
    }
    const HRESULT reason = d3d12::device_get_removed_reason(device);
    if (d3d12::is_device_lost(reason)) {
        trigger_fail_closed(st, "page_flip_device_lost", reason);
        return true;
    }
    return false;
}

LightWbOffsets build_light_wb_offsets(const ClientGraphicsSpec& spec) {
    return {
        .cb_ambient = client_gfx_spec::offset(spec, OffId::kCbAmbient),
        .cb_light0_diff = client_gfx_spec::offset(spec, OffId::kCbLight0Diff),
        .cb_sph_all = client_gfx_spec::offset(spec, OffId::kCbSphAll),
        .cb_sph_fill = client_gfx_spec::offset(spec, OffId::kCbSphFill),
        .cb_day_night = client_gfx_spec::offset(spec, OffId::kCbDayNight),
        .cb_wet_params = client_gfx_spec::offset(spec, OffId::kCbWetParams),
        .cb_dirty = client_gfx_spec::offset(spec, OffId::kCbDirty),
    };
}

template <typename... Args>
std::uint8_t __fastcall detour_h01_init(void* arg1, std::uint64_t arg2, std::uint32_t width, std::uint32_t height,
                                        Args... rest) {
    using OrigFn = std::uint8_t(__fastcall*)(void*, std::uint64_t, std::uint32_t, std::uint32_t, Args...);
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<OrigFn>(st, HookId::kH01Init);
    const std::uint8_t ok = orig != nullptr ? orig(arg1, arg2, width, height, rest...) : 0U;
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
    const std::uint8_t ok = orig != nullptr ? orig(self, width, height, rest...) : 0U;
    if (is_dx12_live(st)) {
        on_dx12_resize_post(st, {.width = width, .height = height, .ok = ok});
    }
    return ok;
}

void mark_perframe_cb_dirty_if_needed(GraphicsState& st) {
    if (st.host.is_dry_run || (st.active_look != LookMode::kNeutralC && !st.wb_force_dirty)) {
        return;
    }
    unsigned char* cb_ptr = nullptr;
    if (read_global(st, GlobalId::kPerFrameCb, cb_ptr) && cb_ptr != nullptr &&
        writable_range(cb_ptr, kPerFrameCbGuardSize)) {
        mark_perframe_cb_dirty(cb_ptr, client_gfx_spec::offset(st.spec, OffId::kCbDirty));
    }
    st.wb_force_dirty = false;
}

void __fastcall detour_h03_begin_frame(void* self) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<BeginFrameFn>(st, HookId::kH03BeginFrame);
    if (orig != nullptr) {
        orig(self);
    }
    if (!is_dx12_live(st)) {
        return;
    }
    st.frame_pso_swaps = 0U;
    st.frame_ssao_swaps = 0U;
    st.frame_contact_swaps = 0U;
    st.frame_contact = ContactMode::kMissing;
    st.frame_shadow_swaps = 0U;
    st.frame_pso_restores = 0U;
    st.frame_dir_light_draws = 0U;
    st.pending_dir_pso[0] = '\0';
    st.frame_wb_applied = false;
    st.frame_wb_uploads = 0U;
    poll_toggle_and_sync_state(st);
    mark_perframe_cb_dirty_if_needed(st);
    if (st.spec.mv_proof != 0UL && !st.host.is_dry_run) {
        d3d12::ComObject* device = nullptr;
        d3d12::ComObject* queue = nullptr;
        static_cast<void>(read_global(st, GlobalId::kDevice, device));
        static_cast<void>(read_global(st, GlobalId::kCmdQueue, queue));
        st.mv_proof.on_begin_frame({
            .device = device,
            .queue = queue,
            .frame_id = st.frame_count + 1ULL,
            .now_ms = GetTickCount64(),
        });
    }
    std::uint32_t idx = 0U;
    const d3d12::ComObject* cmd = active_cmd_list(st, idx);
    if (cmd == nullptr) {
        return;
    }
    std::uint32_t gpu_us = 0U;
    if (st.timer.read_completed_us(idx, gpu_us)) {
        st.last_gpu_us = gpu_us;
        if (has_client_graphics_api(&st.host)) {
            st.host.graphics_bridge->gpu_frame_us.store(gpu_us, std::memory_order_release);
        }
    }
    st.timer.begin_frame(cmd, idx);
}

LightWbConfig build_light_wb_cfg(const GraphicsState& st) {
    const bool wb_on = st.active_look == LookMode::kNeutralC;
    const std::uint32_t wet_override =
        has_client_graphics_api(&st.host) ? st.host.graphics_bridge->wet_override.load(std::memory_order_acquire) : 0U;
    return {
        .enabled = wb_on,
        .force_dirty = false,
        .wet_override = st.active_look != LookMode::kOff ? wet_override : 0U,
    };
}

bool match_perframe_cb_upload(const GraphicsState& st, const void* src_data, std::uint32_t size_bytes,
                              unsigned char*& out_cb) {
    out_cb = nullptr;
    if (!is_dx12_live(st) || st.host.is_dry_run || src_data == nullptr || size_bytes != kPerFrameCbSize) {
        return false;
    }
    unsigned char* cb_ptr = nullptr;
    if (!read_global(st, GlobalId::kPerFrameCb, cb_ptr) || cb_ptr == nullptr ||
        static_cast<const void*>(cb_ptr) != src_data || !writable_range(cb_ptr, kPerFrameCbGuardSize)) {
        return false;
    }
    out_cb = cb_ptr;
    return true;
}

void __fastcall detour_h05_perframe_cb(void* dx12_ctx, void* src_data, std::uint32_t size_bytes,
                                       std::uint64_t* out_gpu_va) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<UploadCbFn>(st, HookId::kH05PerFrameCb);
    unsigned char* cb_ptr = nullptr;
    if (!match_perframe_cb_upload(st, src_data, size_bytes, cb_ptr)) {
        if (orig != nullptr) {
            orig(dx12_ctx, src_data, size_bytes, out_gpu_va);
        }
        return;
    }
    const LightWbOffsets offs = build_light_wb_offsets(st.spec);
    LightWbBackup backup{};
    const bool prepared = prepare_perframe_light_wb(cb_ptr, offs, build_light_wb_cfg(st), backup);
    if (orig != nullptr) {
        orig(dx12_ctx, src_data, size_bytes, out_gpu_va);
    }
    if (prepared) {
        restore_perframe_light_wb(cb_ptr, offs, backup);
        st.frame_wb_applied = st.frame_wb_applied || (st.active_look == LookMode::kNeutralC && backup.mutated);
    }
    st.frame_wb_uploads += 1U;
}

// Count the bytecode actually present on return from H07, never the clock's
// requested mode. A missing apply or conflicting applies cannot grade as Off.
void record_contact_shader(GraphicsState& st, const unsigned char* ps_bytes) {
    d3d12::ShaderBytecode applied{};
    std::memcpy(&applied, ps_bytes, sizeof(applied));
    ContactMode observed = ContactMode::kMismatch;
    constexpr std::array kModes{ContactMode::kOff, ContactMode::kA, ContactMode::kB};
    for (const ContactMode mode : kModes) {
        const auto shader = trial_ao_shader(mode);
        if (applied.bytecode == shader.data && applied.length == shader.size) {
            observed = mode;
            break;
        }
    }
    if (observed == ContactMode::kA || observed == ContactMode::kB) {
        st.frame_contact_swaps += 1U;
    }
    if (st.frame_contact != ContactMode::kMissing && st.frame_contact != observed) {
        observed = ContactMode::kMismatch;
    }
    st.frame_contact = observed;
}

void finish_pso_swap(GraphicsState& st, unsigned char* ctx_bytes, unsigned long off_ps, const PsoSwapGuard& guard) {
    if (guard.swapped) {
        if (kContactTrial && guard.slot == OverrideSlot::kSsao) {
            record_contact_shader(st, ctx_bytes + off_ps);
        }
        PsoOverrideTable::end_apply_pso(ctx_bytes, off_ps, guard);
        st.frame_pso_swaps += 1U;
        if (guard.slot == OverrideSlot::kSsao) {
            st.frame_ssao_swaps += 1U;
        } else if (guard.slot == OverrideSlot::kShadowMask) {
            st.frame_shadow_swaps += 1U;
        }
        return;
    }
    if (guard.restored) {
        st.frame_pso_restores += 1U;
    } else if (guard.matched_passive_dir_light) {
        st.frame_dir_light_draws += 1U;
    }
}

void call_apply_pso_orig(ApplyPsoFn orig, void* ctx) {
    if (orig != nullptr) {
        orig(ctx);
    }
}

void capture_h04_camera_for_mv_proof(GraphicsState& st) {
    const void* perdraw_cb = nullptr;
    const void* perframe_cb = nullptr;
    if (!read_global(st, GlobalId::kPerDrawCb, perdraw_cb) || perdraw_cb == nullptr ||
        !read_global(st, GlobalId::kPerFrameCb, perframe_cb) || perframe_cb == nullptr) {
        return;
    }
    Mat4 raw_view{};
    Mat4 raw_proj{};
    std::array<float, 4U> raw_eye{};
    std::array<float, 4U> raw_nf{};
    if (!read_offset(perdraw_cb, client_gfx_spec::offset(st.spec, OffId::kPerDrawView), raw_view) ||
        !read_offset(perdraw_cb, client_gfx_spec::offset(st.spec, OffId::kPerDrawProj), raw_proj) ||
        !read_offset(perdraw_cb, client_gfx_spec::offset(st.spec, OffId::kPerDrawEye), raw_eye) ||
        !read_offset(perframe_cb, client_gfx_spec::offset(st.spec, OffId::kCbNearFar), raw_nf)) {
        return;
    }
    static_cast<void>(st.mv_proof.on_set_camera({
        .perdraw_view = raw_view,
        .perdraw_proj = raw_proj,
        .eye_pos = {raw_eye[0], raw_eye[1], raw_eye[2]},
        .near_z = raw_nf[0],
        .far_z = raw_nf[1],
        .render_w = st.width,
        .render_h = st.height,
        .capture_utc_ms = current_utc_ms(),
    }));
}

bool read_rt_res_and_state(const GraphicsState& st, GlobalId rt_id, d3d12::ComObject*& out_res,
                           std::uint32_t& out_state) {
    out_res = nullptr;
    out_state = 0U;
    void* rt_ptr = nullptr;
    if (!read_global(st, rt_id, rt_ptr) || rt_ptr == nullptr) {
        return false;
    }
    return read_offset(rt_ptr, client_gfx_spec::offset(st.spec, OffId::kRtResource), out_res) && out_res != nullptr &&
           read_offset(rt_ptr, client_gfx_spec::offset(st.spec, OffId::kRtState), out_state);
}

void copy_pre_particle_hdr_for_mv_proof(GraphicsState& st) {
    std::uint32_t idx = 0U;
    const d3d12::ComObject* cmd = active_cmd_list(st, idx);
    d3d12::ComObject* hdr_res = nullptr;
    std::uint32_t hdr_state = 0U;
    if (cmd != nullptr && read_rt_res_and_state(st, GlobalId::kRtHdr, hdr_res, hdr_state)) {
        st.mv_proof.on_pre_particles(cmd, hdr_res, hdr_state);
    }
}

void copy_tonemap_inputs_for_mv_proof(GraphicsState& st) {
    std::uint32_t idx = 0U;
    const d3d12::ComObject* cmd = active_cmd_list(st, idx);
    d3d12::ComObject* hdr_res = nullptr;
    std::uint32_t hdr_state = 0U;
    d3d12::ComObject* depth_res = nullptr;
    std::uint32_t depth_state = 0U;
    if (cmd != nullptr && read_rt_res_and_state(st, GlobalId::kRtHdr, hdr_res, hdr_state) &&
        read_rt_res_and_state(st, GlobalId::kRtDepth, depth_res, depth_state)) {
        st.mv_proof.on_tonemap_hdr({
            .main_cmd = cmd,
            .hdr_res = hdr_res,
            .hdr_state = hdr_state,
            .depth_res = depth_res,
            .depth_state = depth_state,
        });
    }
}

void __fastcall detour_h04_set_camera(const void* camera_obj) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<SetCameraFn>(st, HookId::kH04SetCamera);
    if (orig != nullptr) {
        orig(camera_obj);
    }
    if (is_dx12_live(st) && st.mv_proof.active()) {
        capture_h04_camera_for_mv_proof(st);
    }
}

void __fastcall detour_h13_render_particles(void* scene_ctx, void* render_arg) {
    GraphicsState& st = gfx_state();
    if (is_dx12_live(st) && st.mv_proof.active()) {
        copy_pre_particle_hdr_for_mv_proof(st);
    }
    auto orig = load_trampoline<RenderParticlesFn>(st, HookId::kH13RenderParticles);
    if (orig != nullptr) {
        orig(scene_ctx, render_arg);
    }
}

// Pending SDK fields only, relative to the known PS member. No RT lookup, draw or channel inference.
void sample_pending_directional_pso(GraphicsState& st, const unsigned char* ps) {
    if (st.frame_dir_light_draws != 0U || (st.frame_count + 1ULL) % kGpuLogIntervalFrames != 0ULL) {
        return;
    }
    namespace layout = d3d12::pipeline_ps;
    if (!readable_range(ps, layout::kSampleDesc + sizeof(d3d12::SampleDesc))) {
        return;
    }
    // Read integers, not arbitrary enum or pointer values from the pending descriptor.
    const auto field = [ps](std::size_t off) {
        std::uint32_t value = 0U;
        std::memcpy(&value, ps + off, sizeof(value));
        return value;
    };
    const auto rt = field(layout::kNumRenderTargets);
    const auto count = field(layout::kSampleDesc);
    if (rt == 0U || rt > layout::kMaxTargets || count == 0U || count > 32U) {
        return;
    }
    auto& line = st.pending_dir_pso;
    const int n =
        _snprintf(line.data(), line.size(),
                  "event=gfx_dir_pending frame=%llu rt_count=%u rt0_fmt=%u samples=%u blend=%u src=%u dst=%u op=%u "
                  "src_a=%u dst_a=%u op_a=%u write_mask=%u",
                  st.frame_count + 1ULL, rt, field(layout::kRtvFormats), count, field(layout::kBlendEnable),
                  field(layout::kSrcBlend), field(layout::kDestBlend), field(layout::kBlendOp),
                  field(layout::kSrcBlendAlpha), field(layout::kDestBlendAlpha), field(layout::kBlendOpAlpha),
                  static_cast<unsigned int>(ps[layout::kWriteMask]));
    if (n <= 0 || std::cmp_greater_equal(n, line.size())) {
        line[0] = '\0';
    }
}

PsoSwapGuard inspect_pending_pso(GraphicsState& st, unsigned char* ctx, const PsoOffsets& offs) {
    if (st.active_look == LookMode::kOff && !st.pso_override.has_active_override()) {
        d3d12::ShaderBytecode ps{};
        if (st.mv_proof.active() && read_offset(ctx, offs.off_ps, ps)) {
            return st.pso_override.match_ps(ps);
        }
        return {};
    }
    if (!writable_range(ctx + offs.off_dirty, 1U) ||
        !writable_range(ctx + offs.off_ps, sizeof(d3d12::ShaderBytecode))) {
        return {};
    }
    return st.pso_override.begin_apply_pso(ctx, offs, st.active_look);
}

void __fastcall detour_h07_apply_pso(void* ctx) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<ApplyPsoFn>(st, HookId::kH07ApplyPso);
    if (!is_dx12_live(st) || st.host.is_dry_run || ctx == nullptr) {
        call_apply_pso_orig(orig, ctx);
        return;
    }
    const PsoOffsets pso_offs{
        .off_dirty = client_gfx_spec::offset(st.spec, OffId::kCtxPsoDirty),
        .off_ps = client_gfx_spec::offset(st.spec, OffId::kCtxPsoPs),
    };
    auto* ctx_bytes = static_cast<unsigned char*>(ctx);
    const PsoSwapGuard guard = inspect_pending_pso(st, ctx_bytes, pso_offs);
    if (st.mv_proof.active()) {
        if (guard.slot == OverrideSlot::kToneMapHdr) {
            copy_tonemap_inputs_for_mv_proof(st);
        } else if (guard.matched_passive_dir_light) {
            sample_pending_directional_pso(st, ctx_bytes + pso_offs.off_ps);
        }
    }
    call_apply_pso_orig(orig, ctx);
    finish_pso_swap(st, ctx_bytes, pso_offs.off_ps, guard);
}

void __fastcall detour_h03b_end_frame(void* self) {
    GraphicsState& st = gfx_state();
    if (is_dx12_live(st)) {
        std::uint32_t idx = 0U;
        const d3d12::ComObject* cmd = active_cmd_list(st, idx);
        if (cmd != nullptr) {
            st.timer.end_frame(cmd, idx);
        }
    }
    auto orig = load_trampoline<EndFrameFn>(st, HookId::kH03bEndFrame);
    if (orig != nullptr) {
        orig(self);
    }
    if (is_dx12_live(st) && st.spec.mv_proof != 0UL && !st.host.is_dry_run) {
        d3d12::ComObject* queue = nullptr;
        if (read_global(st, GlobalId::kCmdQueue, queue) && queue != nullptr) {
            st.mv_proof.on_end_frame(queue, GetTickCount64());
        }
    }
}

void __fastcall detour_h15_page_flip(void* self, std::uint8_t do_present) {
    GraphicsState& st = gfx_state();
    auto orig = load_trampoline<PageFlipFn>(st, HookId::kH15PageFlip);
    if (orig != nullptr) {
        orig(self, do_present);
    }
    if (!is_dx12_live(st) || check_device_lost_on_present(st)) {
        return;
    }
    st.frame_count += 1ULL;
    inspect_rt_formats_and_latch(st);
    if (!st.first_3d_apply_logged && st.active_look != LookMode::kOff && st.frame_pso_swaps > 0U) {
        st.first_3d_apply_logged = true;
        log_gfx_state(st, "gfx_first_3d_apply");
    }
    if (st.pending_present_receipt) {
        st.pending_present_receipt = false;
        log_gfx_state(st, "gfx_present_state");
    }
    if ((st.frame_count % kGpuLogIntervalFrames) == 0ULL) {
        log_gfx_state(st, "gfx_perf");
        if (st.pending_dir_pso[0] != '\0') {
            log_gfx_line(st, st.pending_dir_pso.data());
        }
    }
}

bool preflight_all_hooks(const ClientHostApi& host, const ClientGraphicsSpec& spec, HookErr& out_err) {
    out_err = HookErr::kNone;
    for (std::size_t i = 0; i < static_cast<std::size_t>(HookId::kCount); ++i) {
        const auto& hs = spec.hooks[i];
        if (hs.rva >= host.image_size || hs.prologue_len > host.image_size - hs.rva) {
            out_err = HookErr::kBounds;
            return false;
        }
        if (!host.verify_prologue(hs.rva, hs.prologue.data(), hs.prologue_len)) {
            out_err = HookErr::kPrologueMismatch;
            return false;
        }
    }
    return true;
}

bool install_all_hooks(GraphicsState& st, HookErr& out_err) {
    using H01InstFn = std::uint8_t(__fastcall*)(void*, std::uint64_t, std::uint32_t, std::uint32_t, std::uint64_t,
                                                std::uint64_t, std::uint64_t);
    using H02InstFn =
        std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, std::uint64_t, std::uint64_t, std::uint64_t);
    H01InstFn h01_fn = &detour_h01_init<std::uint64_t, std::uint64_t, std::uint64_t>;
    H02InstFn h02_fn = &detour_h02_resize<std::uint64_t, std::uint64_t, std::uint64_t>;
    const std::array<void*, static_cast<std::size_t>(HookId::kCount)> detours = {
        reinterpret_cast<void*>(h01_fn),
        reinterpret_cast<void*>(h02_fn),
        reinterpret_cast<void*>(&detour_h03_begin_frame),
        reinterpret_cast<void*>(&detour_h03b_end_frame),
        reinterpret_cast<void*>(&detour_h04_set_camera),
        reinterpret_cast<void*>(&detour_h05_perframe_cb),
        reinterpret_cast<void*>(&detour_h07_apply_pso),
        reinterpret_cast<void*>(&detour_h13_render_particles),
        reinterpret_cast<void*>(&detour_h15_page_flip),
    };
    for (std::size_t i = 0; i < detours.size(); ++i) {
        const auto& hs = st.spec.hooks[i];
        const HookRequest req{
            .rva = hs.rva,
            .patch_len = hs.patch_len,
            .prologue_len = hs.prologue_len,
            .prologue = hs.prologue.data(),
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

DWORD arm_graphics_plugin(const ClientHostApi* host, HookErr* hook_err) {
    set_hook_err(hook_err, HookErr::kBounds);
    if (!valid_client_host(host) || !d3d12::abi_layout_verified()) {
        return 0UL;
    }
    ClientGraphicsSpec spec{};
    if (!client_gfx_spec::load_spec(*host, spec)) {
        return 0UL;
    }
    if (kContactTrial && (spec.log_only != 0UL || spec.trial_cycle_ms != 30000UL || spec.trial_toggle_vk != 0UL ||
                          spec.mv_proof != 0UL)) {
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
    st.pso_override = {};
    st.pso_override.configure(OverrideSlot::kToneMapHdr, spec.tonemap_ps_md5, kEmbeddedToneMapCPs, kEmbeddedToneMapBPs);
    st.pso_override.configure(OverrideSlot::kTempChromaLuma, spec.tempchromaluma_ps_md5, kEmbeddedTempChromaLumaCPs,
                              kEmbeddedTempChromaLumaBPs);
    st.pso_override.configure(OverrideSlot::kSsao, spec.ssao_ps_md5, kEmbeddedXegtaoPs, kEmbeddedXegtaoPs);
    if (!kContactTrial) {
        st.pso_override.configure(OverrideSlot::kShadowMask, spec.shadow_mask_ps_md5, kEmbeddedShadowMaskPs,
                                  kEmbeddedShadowMaskPs);
    }
    st.pso_override.configure_passive_dir_light(spec.dir_light_shadow_ps_md5);
    st.mv_proof.configure({
        .spec_enabled = (spec.mv_proof != 0UL && !host->is_dry_run),
        .cs_blob = kEmbeddedMotionVectorsCs,
        .serializer = {.fn = &serialize_default_mv_root_sig, .user = nullptr},
        .log_sink = {.fn = &mv_proof_log_cb, .user = &st},
    });
    if (!install_all_hooks(st, err)) {
        set_hook_err(hook_err, err);
        return 0UL;
    }
    st.armed.store(true, std::memory_order_release);
    set_hook_err(hook_err, HookErr::kNone);
    return static_cast<DWORD>(HookId::kCount);
}

} // namespace
} // namespace tgwv2::gfx

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_info(DWORD host_abi, const char* revision) {
    if (host_abi != tgwv2::kClientHostAbi || revision == nullptr || tgwv2::kRevision != revision) {
        return 0UL;
    }
    return tgwv2::kClientHostAbi;
}

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_arm(const tgwv2::ClientHostApi* host,
                                                               tgwv2::HookErr* hook_err) {
    return tgwv2::gfx::arm_graphics_plugin(host, hook_err);
}
