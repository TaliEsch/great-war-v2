#include <windows.h>

#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <string_view>

#include "graphics/d3d12_abi.hpp"
#include "graphics/dx12_light_wb.hpp"
#include "graphics/dx12_sampler_af.hpp"
#include "graphics/dx12_trial_cycle.hpp"
#include "step.hpp"

namespace {

using tgwv2::ClientHostApi;
using tgwv2::GraphicsBridgeAtomicBlock;
using tgwv2::HookErr;
using tgwv2::HookInstallResult;
using tgwv2::HookRequest;
using tgwv2::d3d12::ComObject;
using tgwv2::d3d12::CpuDescriptorHandle;
using tgwv2::d3d12::ResourceDesc;
using tgwv2::d3d12::SamplerDesc;
using tgwv2::d3d12::ShaderBytecode;

constexpr std::size_t kFakeImageSize = 0x10000U;
constexpr unsigned long kOffRtRes = 0xA0UL;
constexpr unsigned long kOffPsoDirty = 0x1UL;
constexpr unsigned long kOffPsoPs = 0x20UL;
constexpr unsigned long kOffSampDev = 0x12D8UL;
constexpr unsigned long kOffSampCpu = 0x1300UL;
constexpr unsigned long kOffSampGpu = 0x1308UL;
constexpr std::uint64_t kHeapCpuBase = 0x100000ULL;
constexpr std::uint64_t kHeapGpuBase = 0x200000ULL;

constexpr std::array<unsigned char, 16> kToneMapMd5 = {
    0xA0U, 0x89U, 0x80U, 0x2EU, 0x1EU, 0x02U, 0xFEU, 0x8AU, 0x76U, 0x68U, 0x7AU, 0x20U, 0x8DU, 0x43U, 0x4EU, 0x10U,
};
constexpr std::array<unsigned char, 16> kTempChromaMd5 = {
    0x31U, 0x9BU, 0x4AU, 0x49U, 0x4EU, 0x2AU, 0xFBU, 0x8CU, 0xFFU, 0x88U, 0x05U, 0xADU, 0x88U, 0x65U, 0xE4U, 0xC6U,
};

struct FakeD3d12Env {
    alignas(64) std::array<unsigned char, kFakeImageSize> image{};
    alignas(64) std::array<unsigned char, 0x2000> dx12_ctx{};
    alignas(64) std::array<unsigned char, 0x400> perframe_cb{};
    alignas(64) std::array<unsigned char, 0x200> rt_hdr{};
    alignas(64) std::array<unsigned char, 0x200> rt_normal{};
    alignas(64) std::array<unsigned char, 0x40> stock_tm_dxbc{};
    alignas(64) std::array<unsigned char, 0x40> stock_tcl_dxbc{};
    std::array<std::uint64_t, 6> timestamps{1000ULL, 3500ULL, 2000ULL, 4500ULL, 3000ULL, 5500ULL};
    std::array<SamplerDesc, tgwv2::gfx::kEngineSamplerCount> live_samplers{};
    std::array<void*, 7> detours{};
    GraphicsBridgeAtomicBlock bridge{};
    const char* spec_trial_vk = "0x0";
    const char* spec_trial_cycle_ms = "0";
    std::string logs;
    HRESULT removed_reason = S_OK;
    std::uint32_t latch_clears = 0U;
    std::uint32_t fence_signals = 0U;
    std::uint32_t sampler_writes = 0U;
    std::uint32_t timer_releases = 0U;
    std::uint32_t orig_h02_saw_releases = 0U;
    float last_uploaded_sun_r = 0.0F;
    float last_uploaded_sun_b = 0.0F;
    float last_uploaded_sh1_r = 0.0F;
    const void* last_applied_ps_ptr = nullptr;
    std::size_t last_applied_ps_len = 0U;
    bool last_applied_dirty = false;
    ComObject device{};
    ComObject queue{};
    ComObject cmd_list{};
    ComObject query_heap{};
    ComObject readback{};
    ComObject fence{};
    ComObject res_hdr{};
    ComObject res_normal{};
};

FakeD3d12Env& fake_env() {
    static FakeD3d12Env env{};
    return env;
}

void store_ptr(unsigned char* dst, const void* ptr) {
    std::memcpy(dst, static_cast<const void*>(&ptr), sizeof(std::uintptr_t));
}

template <typename T> void store_val(unsigned char* dst, const T& val) {
    std::memcpy(dst, &val, sizeof(T));
}

template <typename T> void** last_out_ptr(T* last) {
    return last;
}

template <typename First, typename... Rest> void** last_out_ptr(First /*ignored*/, Rest... rest) {
    return last_out_ptr(rest...);
}

ULONG WINAPI fake_release(const ComObject* obj) {
    auto& env = fake_env();
    if (obj == &env.query_heap || obj == &env.readback) {
        env.timer_releases += 1U;
    }
    return 0UL;
}

HRESULT WINAPI fake_qi_fail(const ComObject* /*obj*/, const tgwv2::d3d12::Guid* /*iid*/, void** out) {
    if (out != nullptr) {
        *out = nullptr;
    }
    return E_NOINTERFACE;
}

HRESULT WINAPI fake_create_query_heap(const ComObject* /*dev*/, const tgwv2::d3d12::QueryHeapDesc* /*d*/,
                                      const tgwv2::d3d12::Guid* /*iid*/, void** out) {
    *out = &fake_env().query_heap;
    return S_OK;
}

template <typename... Args> HRESULT WINAPI fake_create_resource(Args... args) {
    void** const out = last_out_ptr(args...);
    if (out != nullptr) {
        *out = &fake_env().readback;
    }
    return S_OK;
}

void WINAPI fake_create_sampler(const ComObject* /*dev*/, const SamplerDesc* desc, CpuDescriptorHandle dest) {
    auto& env = fake_env();
    if (desc != nullptr && dest.ptr >= kHeapCpuBase) {
        const std::size_t slot = (dest.ptr - static_cast<std::size_t>(kHeapCpuBase)) / 32U;
        if (slot < env.live_samplers.size()) {
            env.live_samplers[slot] = *desc;
            env.sampler_writes += 1U;
        }
    }
}

HRESULT WINAPI fake_create_fence(const ComObject* /*dev*/, std::uint64_t /*init*/, std::uint32_t /*flags*/,
                                 const tgwv2::d3d12::Guid* /*iid*/, void** out) {
    *out = &fake_env().fence;
    return S_OK;
}

HRESULT WINAPI fake_removed_reason(const ComObject* /*dev*/) {
    return fake_env().removed_reason;
}

HRESULT WINAPI fake_queue_signal(const ComObject* /*q*/, const ComObject* /*f*/, std::uint64_t /*v*/) {
    fake_env().fence_signals += 1U;
    return S_OK;
}

HRESULT WINAPI fake_queue_freq(const ComObject* /*q*/, std::uint64_t* out) {
    *out = 1000000ULL;
    return S_OK;
}

std::uint64_t WINAPI fake_fence_completed(const ComObject* /*f*/) {
    return 1ULL;
}

HRESULT WINAPI fake_fence_set_event(const ComObject* /*f*/, std::uint64_t /*v*/, HANDLE /*ev*/) {
    return S_OK;
}

void WINAPI fake_cmd_end_query(const ComObject* /*c*/, const ComObject* /*h*/, std::uint32_t /*t*/,
                               std::uint32_t /*idx*/) {
}

template <typename... Args> void WINAPI fake_cmd_resolve(Args... /*args*/) {
}

HRESULT WINAPI fake_res_map(const ComObject* /*r*/, std::uint32_t /*sub*/, const tgwv2::d3d12::Range* /*rng*/,
                            void** out) {
    *out = fake_env().timestamps.data();
    return S_OK;
}

void WINAPI fake_res_unmap(const ComObject* /*r*/, std::uint32_t /*sub*/, const tgwv2::d3d12::Range* /*rng*/) {
}

ResourceDesc* WINAPI fake_res_desc_hdr(const ComObject* /*r*/, ResourceDesc* out) {
    *out = {.format = 10U};
    return out;
}

ResourceDesc* WINAPI fake_res_desc_normal(const ComObject* /*r*/, ResourceDesc* out) {
    *out = {.format = 11U};
    return out;
}

template <typename... Args> std::uint8_t __fastcall orig_h01(Args... /*args*/) {
    return 1U;
}

template <typename... Args> std::uint8_t __fastcall orig_h02(Args... /*args*/) {
    auto& env = fake_env();
    env.orig_h02_saw_releases = env.timer_releases;
    return 1U;
}

void __fastcall orig_h03(const void* /*self*/) {
}
void __fastcall orig_h03b(const void* /*self*/) {
}

void __fastcall orig_h05() {
    auto& env = fake_env();
    std::array<float, 4> sun{};
    std::array<float, 4> sh1{};
    std::memcpy(sun.data(), env.perframe_cb.data() + 0x40U, sizeof(sun));
    std::memcpy(sh1.data(), env.perframe_cb.data() + 0x70U, sizeof(sh1));
    env.last_uploaded_sun_r = sun[0];
    env.last_uploaded_sun_b = sun[2];
    env.last_uploaded_sh1_r = sh1[0];
}

void __fastcall orig_h07(const void* ctx) {
    auto& env = fake_env();
    const auto* bytes = static_cast<const unsigned char*>(ctx);
    ShaderBytecode ps{};
    std::memcpy(&ps, bytes + kOffPsoPs, sizeof(ps));
    env.last_applied_dirty = bytes[kOffPsoDirty] != 0U;
    env.last_applied_ps_ptr = ps.bytecode;
    env.last_applied_ps_len = ps.length;
}

void __fastcall orig_h15(const void* /*self*/, std::uint8_t /*do_present*/) {
}

bool write_fake_log(const char* data, DWORD len) {
    if (data != nullptr && len > 0UL) {
        fake_env().logs.append(data, static_cast<std::size_t>(len));
    }
    return true;
}

bool fake_verify_prologue(unsigned long rva, const unsigned char* expected, unsigned long len) {
    const auto& env = fake_env();
    if (expected == nullptr || len == 0UL || rva >= env.image.size() || len > env.image.size() - rva) {
        return false;
    }
    return std::memcmp(env.image.data() + rva, expected, len) == 0;
}

void clear_fake_latch() {
    fake_env().latch_clears += 1U;
}

bool read_fake_spec_key(const char* /*file*/, const char* key, char* out, DWORD out_cap, DWORD* out_len) {
    const auto& env = fake_env();
    const std::string_view want(key);
    if (want == "trial_toggle_vk" || want == "trial_cycle_ms") {
        const char* dyn = want == "trial_toggle_vk" ? env.spec_trial_vk : env.spec_trial_cycle_ms;
        const std::size_t n = std::strlen(dyn);
        if (n + 1U > out_cap) {
            return false;
        }
        std::memcpy(out, dyn, n + 1U);
        *out_len = static_cast<DWORD>(n);
        return true;
    }
    struct Kv {
        const char* k;
        const char* v;
    };
    constexpr std::array<Kv, 52> kTable = {
        {
            {.k = "schema", .v = "1"},
            {.k = "build", .v = "17044257"},
            {.k = "image_size", .v = "0x10000"},
            {.k = "log_only", .v = "0"},
            {.k = "h01_init_rva", .v = "0x1000"},
            {.k = "h01_init_patch_len", .v = "5"},
            {.k = "h01_init_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h02_resize_rva", .v = "0x1040"},
            {.k = "h02_resize_patch_len", .v = "5"},
            {.k = "h02_resize_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h03_begin_frame_rva", .v = "0x1080"},
            {.k = "h03_begin_frame_patch_len", .v = "5"},
            {.k = "h03_begin_frame_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h03b_end_frame_rva", .v = "0x10c0"},
            {.k = "h03b_end_frame_patch_len", .v = "6"},
            {.k = "h03b_end_frame_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h05_perframe_cb_rva", .v = "0x1100"},
            {.k = "h05_perframe_cb_patch_len", .v = "6"},
            {.k = "h05_perframe_cb_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h07_apply_pso_rva", .v = "0x1140"},
            {.k = "h07_apply_pso_patch_len", .v = "6"},
            {.k = "h07_apply_pso_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h15_page_flip_rva", .v = "0x1180"},
            {.k = "h15_page_flip_patch_len", .v = "5"},
            {.k = "h15_page_flip_prologue", .v = "90909090909090909090909090909090"},
            {.k = "g_dx12_context_rva", .v = "0x2000"},
            {.k = "g_perframe_cb_rva", .v = "0x2008"},
            {.k = "g_sampler_handles_rva", .v = "0x2080"},
            {.k = "g_sampler_table_rva", .v = "0x2200"},
            {.k = "g_device_rva", .v = "0x2010"},
            {.k = "g_cmd_queue_rva", .v = "0x2018"},
            {.k = "g_frame_index_rva", .v = "0x2020"},
            {.k = "g_main_cmd_lists_rva", .v = "0x2028"},
            {.k = "g_rt_hdr_rva", .v = "0x2048"},
            {.k = "g_rt_normal_rva", .v = "0x2050"},
            {.k = "off_rt_resource", .v = "0xa0"},
            {.k = "off_rt_format", .v = "0x144"},
            {.k = "off_rt_state", .v = "0x15c"},
            {.k = "off_ctx_pso_dirty", .v = "0x1"},
            {.k = "off_ctx_pso_ps", .v = "0x20"},
            {.k = "off_ctx_sampler_dev", .v = "0x12d8"},
            {.k = "off_ctx_sampler_cpu", .v = "0x1300"},
            {.k = "off_ctx_sampler_gpu", .v = "0x1308"},
            {.k = "off_cb_ambient", .v = "0x20"},
            {.k = "off_cb_light0_diff", .v = "0x40"},
            {.k = "off_cb_sph_all", .v = "0x60"},
            {.k = "off_cb_sph_fill", .v = "0xf0"},
            {.k = "off_cb_day_night", .v = "0x200"},
            {.k = "off_cb_wet_params", .v = "0x370"},
            {.k = "off_cb_dirty", .v = "0x398"},
            {.k = "tonemap_ps_md5", .v = "a089802e1e02fe8a76687a208d434e10"},
            {.k = "tempchromaluma_ps_md5", .v = "319b4a494e2afb8cff8805ad8865e4c6"},
        },
    };
    for (const auto& kv : kTable) {
        if (want == kv.k) {
            const std::size_t n = std::strlen(kv.v);
            if (n + 1U > out_cap) {
                return false;
            }
            std::memcpy(out, kv.v, n + 1U);
            *out_len = static_cast<DWORD>(n);
            return true;
        }
    }
    return false;
}

HookInstallResult fake_install_hook(const HookRequest* req) {
    auto& env = fake_env();
    using H01Fn = std::uint8_t(__fastcall*)(void*, std::uint64_t, std::uint32_t, std::uint32_t, std::uint64_t,
                                            std::uint64_t, std::uint64_t);
    using H02Fn =
        std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, std::uint64_t, std::uint64_t, std::uint64_t);
    H01Fn h01_ptr =
        &orig_h01<void*, std::uint64_t, std::uint32_t, std::uint32_t, std::uint64_t, std::uint64_t, std::uint64_t>;
    H02Fn h02_ptr = &orig_h02<void*, std::uint32_t, std::uint32_t, std::uint64_t, std::uint64_t, std::uint64_t>;
    const std::array<unsigned long, 7> rvas = {0x1000UL, 0x1040UL, 0x1080UL, 0x10C0UL, 0x1100UL, 0x1140UL, 0x1180UL};
    const std::array<void*, 7> origs = {
        reinterpret_cast<void*>(h01_ptr),    reinterpret_cast<void*>(h02_ptr),   reinterpret_cast<void*>(&orig_h03),
        reinterpret_cast<void*>(&orig_h03b), reinterpret_cast<void*>(&orig_h05), reinterpret_cast<void*>(&orig_h07),
        reinterpret_cast<void*>(&orig_h15),
    };
    for (std::size_t i = 0; i < rvas.size(); ++i) {
        if (req->rva == rvas[i]) {
            env.detours[i] = req->detour;
            *req->trampoline_out = origs[i];
            return {.ok = 1UL, .trampoline = origs[i], .error = HookErr::kNone};
        }
    }
    return {.ok = 0UL, .trampoline = nullptr, .error = HookErr::kBounds};
}

void init_fake_vtables() {
    using CreateResFn =
        HRESULT(WINAPI*)(ComObject*, const tgwv2::d3d12::HeapProperties*, std::uint32_t, const ResourceDesc*,
                         std::uint32_t, const void*, const tgwv2::d3d12::Guid*, void**);
    using ResolveFn =
        void(WINAPI*)(ComObject*, ComObject*, std::uint32_t, std::uint32_t, std::uint32_t, ComObject*, std::uint64_t);
    CreateResFn create_res_fn =
        &fake_create_resource<ComObject*, const tgwv2::d3d12::HeapProperties*, std::uint32_t, const ResourceDesc*,
                              std::uint32_t, const void*, const tgwv2::d3d12::Guid*, void**>;
    ResolveFn resolve_fn = &fake_cmd_resolve<ComObject*, ComObject*, std::uint32_t, std::uint32_t, std::uint32_t,
                                             ComObject*, std::uint64_t>;

    static std::array<const void*, 44> dev_vtbl{};
    dev_vtbl[0] = reinterpret_cast<const void*>(&fake_qi_fail);
    dev_vtbl[2] = reinterpret_cast<const void*>(&fake_release);
    dev_vtbl[22] = reinterpret_cast<const void*>(&fake_create_sampler);
    dev_vtbl[27] = reinterpret_cast<const void*>(create_res_fn);
    dev_vtbl[36] = reinterpret_cast<const void*>(&fake_create_fence);
    dev_vtbl[37] = reinterpret_cast<const void*>(&fake_removed_reason);
    dev_vtbl[39] = reinterpret_cast<const void*>(&fake_create_query_heap);

    static std::array<const void*, 20> q_vtbl{};
    q_vtbl[14] = reinterpret_cast<const void*>(&fake_queue_signal);
    q_vtbl[16] = reinterpret_cast<const void*>(&fake_queue_freq);

    static std::array<const void*, 12> f_vtbl{};
    f_vtbl[2] = reinterpret_cast<const void*>(&fake_release);
    f_vtbl[8] = reinterpret_cast<const void*>(&fake_fence_completed);
    f_vtbl[9] = reinterpret_cast<const void*>(&fake_fence_set_event);

    static std::array<const void*, 56> cmd_vtbl{};
    cmd_vtbl[53] = reinterpret_cast<const void*>(&fake_cmd_end_query);
    cmd_vtbl[54] = reinterpret_cast<const void*>(resolve_fn);

    static std::array<const void*, 12> rb_vtbl{};
    rb_vtbl[2] = reinterpret_cast<const void*>(&fake_release);
    rb_vtbl[8] = reinterpret_cast<const void*>(&fake_res_map);
    rb_vtbl[9] = reinterpret_cast<const void*>(&fake_res_unmap);

    static std::array<const void*, 12> hdr_vtbl{};
    hdr_vtbl[10] = reinterpret_cast<const void*>(&fake_res_desc_hdr);
    static std::array<const void*, 12> norm_vtbl{};
    norm_vtbl[10] = reinterpret_cast<const void*>(&fake_res_desc_normal);

    auto& env = fake_env();
    env.device.vtbl = dev_vtbl.data();
    env.queue.vtbl = q_vtbl.data();
    env.fence.vtbl = f_vtbl.data();
    env.cmd_list.vtbl = cmd_vtbl.data();
    env.query_heap.vtbl = f_vtbl.data();
    env.readback.vtbl = rb_vtbl.data();
    env.res_hdr.vtbl = hdr_vtbl.data();
    env.res_normal.vtbl = norm_vtbl.data();
}

void init_fake_image_and_state() {
    init_fake_vtables();
    auto& env = fake_env();
    std::memset(env.image.data() + 0x1000U, 0x90, 0x200U);

    const std::uint32_t frame_idx = 0U;
    store_ptr(env.image.data() + 0x2000U, env.dx12_ctx.data());
    store_ptr(env.image.data() + 0x2008U, env.perframe_cb.data());
    store_ptr(env.image.data() + 0x2010U, &env.device);
    store_ptr(env.image.data() + 0x2018U, &env.queue);
    store_val(env.image.data() + 0x2020U, frame_idx);
    store_ptr(env.image.data() + 0x2028U, &env.cmd_list);
    store_ptr(env.image.data() + 0x2048U, env.rt_hdr.data());
    store_ptr(env.image.data() + 0x2050U, env.rt_normal.data());

    store_ptr(env.dx12_ctx.data() + kOffSampDev, &env.device);
    store_val(env.dx12_ctx.data() + kOffSampCpu, kHeapCpuBase);
    store_val(env.dx12_ctx.data() + kOffSampGpu, kHeapGpuBase);
    for (std::size_t i = 0; i < tgwv2::gfx::kEngineSamplerCount; ++i) {
        const std::uint64_t gpu_h = kHeapGpuBase + (static_cast<std::uint64_t>(i) * 32ULL);
        store_val(env.image.data() + 0x2080U + (i * 8U), gpu_h);
        const SamplerDesc sd{.filter = 0x15U, .address_u = 1U, .address_v = 1U, .address_w = 1U, .max_anisotropy = 1U};
        env.live_samplers[i] = sd;
        store_val(env.image.data() + 0x2200U + (i * sizeof(SamplerDesc)), sd);
    }

    store_ptr(env.rt_hdr.data() + kOffRtRes, &env.res_hdr);
    store_ptr(env.rt_normal.data() + kOffRtRes, &env.res_normal);

    const std::array<float, 4> orange_sun = {0.976F, 0.871F, 0.635F, 1.0F};
    const std::array<float, 4> sh_dc = {0.827F, 0.557F, 0.016F, 1.0F};
    const std::array<float, 4> sh_neg = {-0.25F, -0.10F, -0.05F, 0.0F};
    const std::array<float, 4> day = {1.0F, 0.0F, 0.0F, 0.0F};
    std::memcpy(env.perframe_cb.data() + 0x40U, orange_sun.data(), sizeof(orange_sun));
    std::memcpy(env.perframe_cb.data() + 0x60U, sh_dc.data(), sizeof(sh_dc));
    std::memcpy(env.perframe_cb.data() + 0x70U, sh_neg.data(), sizeof(sh_neg));
    std::memcpy(env.perframe_cb.data() + 0x200U, day.data(), sizeof(day));

    std::memcpy(env.stock_tm_dxbc.data(), "DXBC", 4U);
    std::memcpy(env.stock_tm_dxbc.data() + 4U, kToneMapMd5.data(), kToneMapMd5.size());
    std::memcpy(env.stock_tcl_dxbc.data(), "DXBC", 4U);
    std::memcpy(env.stock_tcl_dxbc.data() + 4U, kTempChromaMd5.data(), kTempChromaMd5.size());
}

void run_one_frame(bool do_postfx) {
    auto& env = fake_env();
    reinterpret_cast<void(__fastcall*)(void*)>(env.detours[2])(nullptr);
    reinterpret_cast<void(__fastcall*)()>(env.detours[4])();
    if (do_postfx) {
        auto* const apply_pso = reinterpret_cast<void(__fastcall*)(void*)>(env.detours[5]);
        const ShaderBytecode tm_ps{.bytecode = env.stock_tm_dxbc.data(), .length = env.stock_tm_dxbc.size()};
        std::memcpy(env.dx12_ctx.data() + kOffPsoPs, &tm_ps, sizeof(tm_ps));
        env.dx12_ctx[kOffPsoDirty] = 0U;
        apply_pso(env.dx12_ctx.data());

        const ShaderBytecode tcl_ps{.bytecode = env.stock_tcl_dxbc.data(), .length = env.stock_tcl_dxbc.size()};
        std::memcpy(env.dx12_ctx.data() + kOffPsoPs, &tcl_ps, sizeof(tcl_ps));
        env.dx12_ctx[kOffPsoDirty] = 0U;
        apply_pso(env.dx12_ctx.data());
    }
    reinterpret_cast<void(__fastcall*)(void*)>(env.detours[3])(nullptr);
    reinterpret_cast<void(__fastcall*)(void*, std::uint8_t)>(env.detours[6])(nullptr, 1U);
}

bool check_dx11_noop_and_off_frames() {
    auto& env = fake_env();
    run_one_frame(true);
    if (env.sampler_writes != 0U || env.last_applied_ps_ptr != env.stock_tcl_dxbc.data() ||
        std::fabs(env.last_uploaded_sun_r - 0.976F) > 1e-4F) {
        static_cast<void>(std::fprintf(stderr, "FAIL: DX11 no-op mutated state\n"));
        return false;
    }
    auto* const h01 =
        reinterpret_cast<std::uint8_t(__fastcall*)(void*, std::uint64_t, std::uint32_t, std::uint32_t, std::uint64_t,
                                                   std::uint64_t, std::uint64_t)>(env.detours[0]);
    if (h01(nullptr, 0x14C9D600ULL, 1280U, 720U, 0ULL, 0ULL, 0ULL) != 1U || env.bridge.dx12_active.load() != 1U) {
        static_cast<void>(std::fprintf(stderr, "FAIL: H01 init failed\n"));
        return false;
    }
    for (int i = 0; i < 3; ++i) {
        run_one_frame(true);
    }
    if (env.latch_clears != 1U || env.sampler_writes != 0U || env.last_applied_ps_ptr != env.stock_tcl_dxbc.data()) {
        static_cast<void>(std::fprintf(stderr, "FAIL: OFF state mismatch (clears=%u)\n", env.latch_clears));
        return false;
    }
    return true;
}

bool check_on_state() {
    auto& env = fake_env();
    env.bridge.master_enabled.store(1U);
    run_one_frame(true);
    std::array<float, 4> restored_sun{};
    std::memcpy(restored_sun.data(), env.perframe_cb.data() + 0x40U, sizeof(restored_sun));
    ShaderBytecode restored_ps{};
    std::memcpy(&restored_ps, env.dx12_ctx.data() + kOffPsoPs, sizeof(restored_ps));
    const bool af_ok = env.fence_signals == 1U && env.live_samplers[1].max_anisotropy == 16U &&
                       env.live_samplers[4].max_anisotropy == 1U;
    const bool wb_ok = env.last_uploaded_sun_b > 0.65F && env.last_uploaded_sh1_r < 0.0F &&
                       std::fabs(restored_sun[0] - 0.976F) <= 1e-4F;
    const bool pso_ok =
        env.last_applied_ps_ptr != env.stock_tcl_dxbc.data() && restored_ps.bytecode == env.stock_tcl_dxbc.data();
    if (!af_ok || !wb_ok || !pso_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: ON state check (af=%d wb=%d pso=%d)\n", static_cast<int>(af_ok),
                                       static_cast<int>(wb_ok), static_cast<int>(pso_ok)));
        return false;
    }
    return true;
}

bool check_h02_resize_order() {
    auto& env = fake_env();
    auto* const h02 = reinterpret_cast<std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, std::uint64_t,
                                                                 std::uint64_t, std::uint64_t)>(env.detours[1]);
    // 0x0 minimize resize must NOT release in-flight timer resources.
    env.timer_releases = 0U;
    if (h02(nullptr, 0U, 0U, 0ULL, 0ULL, 0ULL) != 1U || env.timer_releases != 0U) {
        static_cast<void>(std::fprintf(stderr, "FAIL: H02 0x0 resize released timer (%u)\n", env.timer_releases));
        return false;
    }
    // Non-zero resize must NOT release timer BEFORE orig drains the GPU, and MUST re-init AFTER orig succeeds.
    if (h02(nullptr, 1280U, 720U, 0ULL, 0ULL, 0ULL) != 1U || env.orig_h02_saw_releases != 0U ||
        env.timer_releases == 0U) {
        static_cast<void>(std::fprintf(stderr, "FAIL: H02 resize order (before=%u after=%u)\n",
                                       env.orig_h02_saw_releases, env.timer_releases));
        return false;
    }
    return true;
}

bool check_off_restore_and_fault() {
    auto& env = fake_env();
    env.bridge.master_enabled.store(0U);
    run_one_frame(true);
    const bool off_ok = env.live_samplers[1].max_anisotropy == 1U && env.last_applied_dirty &&
                        env.last_applied_ps_ptr == env.stock_tcl_dxbc.data() &&
                        std::fabs(env.last_uploaded_sun_r - 0.976F) <= 1e-4F;
    if (!off_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: OFF restore check failed\n"));
        return false;
    }
    if (!check_h02_resize_order()) {
        return false;
    }
    env.bridge.master_enabled.store(1U);
    env.removed_reason = tgwv2::d3d12::kDxgiErrorDeviceRemoved;
    run_one_frame(false);
    if (env.bridge.faulted.load() != 1U || env.bridge.master_enabled.load() != 0U) {
        static_cast<void>(std::fprintf(stderr, "FAIL: DEVICE_REMOVED fail-closed latch did not trip\n"));
        return false;
    }
    return true;
}

bool check_controlled_trial_cycle() {
    tgwv2::gfx::TrialCycleClock clk{};
    constexpr std::uint32_t kPeriod = 15000U;
    const auto s0 = clk.step({.now_ms = 1000ULL, .cycle_ms = kPeriod});
    const auto s1 = clk.step({.now_ms = 15999ULL, .cycle_ms = kPeriod});
    const auto s2 = clk.step({.now_ms = 16000ULL, .cycle_ms = kPeriod});
    const auto s3 = clk.step({.now_ms = 30999ULL, .cycle_ms = kPeriod});
    const auto s4 = clk.step({.now_ms = 31000ULL, .cycle_ms = kPeriod});
    const auto s5 = clk.step({.now_ms = 63000ULL, .cycle_ms = kPeriod});
    const auto s6 = clk.step({.now_ms = 20000ULL, .cycle_ms = kPeriod});
    const bool first_ok = s0.active && !s0.want_enabled && !s0.transitioned && !s1.want_enabled && !s1.transitioned &&
                          s1.elapsed_ms == 14999ULL;
    const bool flip_ok = s2.want_enabled && s2.transitioned && !s2.stalled && s2.phase == 1ULL && s3.want_enabled &&
                         !s3.transitioned && !s4.want_enabled && s4.transitioned && !s4.stalled && s4.phase == 2ULL;
    const bool edge_ok = s5.stalled && s5.transitioned && s5.phase == 4ULL && !s5.want_enabled && s6.clock_reverted &&
                         !s6.transitioned && s6.phase == 4ULL;
    if (!first_ok || !flip_ok || !edge_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: controlled 15000ms trial cycle boundary/stall check\n"));
        return false;
    }
    return true;
}

bool check_cycle_fail_closed_and_arm(DWORD (*arm_fn)(const ClientHostApi*, HookErr*), const ClientHostApi& host) {
    auto& env = fake_env();
    HookErr err = HookErr::kNone;
    env.spec_trial_vk = "0x91";
    env.spec_trial_cycle_ms = "15000";
    const bool rejected_both = arm_fn(&host, &err) == 0UL;
    env.spec_trial_vk = "0x0";
    env.spec_trial_cycle_ms = "500";
    const bool rejected_short = arm_fn(&host, &err) == 0UL;
    env.spec_trial_cycle_ms = "1000";
    const bool armed_ok = arm_fn(&host, &err) == 7UL && err == HookErr::kNone;
    if (!rejected_both || !rejected_short || !armed_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: cycle fail-closed/arm check (%d,%d,%d)\n",
                                       static_cast<int>(rejected_both), static_cast<int>(rejected_short),
                                       static_cast<int>(armed_ok)));
        return false;
    }
    return true;
}

bool check_live_timed_cycle(const char* dll_path, const ClientHostApi& host) {
    HMODULE mod = LoadLibraryA(dll_path);
    if (mod == nullptr) {
        static_cast<void>(std::fprintf(stderr, "FAIL: reload DLL for timed cycle failed\n"));
        return false;
    }
    auto* const arm_fn =
        reinterpret_cast<DWORD (*)(const ClientHostApi*, HookErr*)>(GetProcAddress(mod, "tgwv2_client_module_arm"));
    auto& env = fake_env();
    env.logs.clear();
    env.bridge.master_enabled.store(0U);
    env.bridge.dx12_active.store(0U);
    env.bridge.faulted.store(0U);
    env.removed_reason = S_OK;
    env.fence_signals = 0U;
    env.sampler_writes = 0U;
    if (arm_fn == nullptr || !check_cycle_fail_closed_and_arm(arm_fn, host)) {
        static_cast<void>(FreeLibrary(mod));
        return false;
    }
    auto* const h01 =
        reinterpret_cast<std::uint8_t(__fastcall*)(void*, std::uint64_t, std::uint32_t, std::uint32_t, std::uint64_t,
                                                   std::uint64_t, std::uint64_t)>(env.detours[0]);
    static_cast<void>(h01(nullptr, 0x14C9D600ULL, 1280U, 720U, 0ULL, 0ULL, 0ULL));
    run_one_frame(true);
    Sleep(550UL);
    run_one_frame(true);
    Sleep(550UL);
    run_one_frame(true);
    Sleep(550UL);
    run_one_frame(true);
    Sleep(550UL);
    run_one_frame(true);
    static_cast<void>(FreeLibrary(mod));
    for (const char* needle : {
             "width=1280 height=720",
             "cycle_ms=1000",
             "event=gfx_toggle from=0 to=1",
             "reason=cycle",
             "stalled=0 af_16x=1",
             "event=gfx_present_state state=1",
             "pso_swaps=2 wb_applied=1 af_16x=1",
             "event=gfx_toggle from=1 to=0",
         }) {
        if (env.logs.find(needle) == std::string::npos) {
            static_cast<void>(std::fprintf(stderr, "FAIL: live timed cycle missing needle: %s\n", needle));
            return false;
        }
    }
    return true;
}

} // namespace

int main(int argc, const char* const* argv) {
    if (argc != 3) {
        static_cast<void>(std::fprintf(stderr, "usage: test_client_graphics <dll-path> <git-sha>\n"));
        return 2;
    }
    init_fake_image_and_state();
    HMODULE mod = LoadLibraryA(argv[1]);
    if (mod == nullptr) {
        static_cast<void>(std::fprintf(stderr, "FAIL: LoadLibraryA(%s) failed\n", argv[1]));
        return 1;
    }
    auto* const info_fn =
        reinterpret_cast<DWORD (*)(DWORD, const char*)>(GetProcAddress(mod, "tgwv2_client_module_info"));
    auto* const arm_fn =
        reinterpret_cast<DWORD (*)(const ClientHostApi*, HookErr*)>(GetProcAddress(mod, "tgwv2_client_module_arm"));
    if (info_fn == nullptr || arm_fn == nullptr || info_fn(tgwv2::kClientHostAbi, argv[2]) != tgwv2::kClientHostAbi) {
        static_cast<void>(std::fprintf(stderr, "FAIL: ABI/export mismatch\n"));
        static_cast<void>(FreeLibrary(mod));
        return 1;
    }
    auto& env = fake_env();
    const ClientHostApi host{
        .abi = tgwv2::kClientHostAbi,
        .size = sizeof(ClientHostApi),
        .revision = argv[2],
        .image_base = env.image.data(),
        .image_size = static_cast<DWORD>(env.image.size()),
        .is_dry_run = false,
        .write_log = &write_fake_log,
        .install_hook = &fake_install_hook,
        .verify_prologue = &fake_verify_prologue,
        .read_spec_key = &read_fake_spec_key,
        .workshop_ext = nullptr,
        .graphics_bridge = &env.bridge,
        .clear_graphics_latch = &clear_fake_latch,
    };
    HookErr err = HookErr::kBounds;
    const DWORD hooks = arm_fn(&host, &err);
    if (hooks != 7UL || err != HookErr::kNone) {
        static_cast<void>(
            std::fprintf(stderr, "FAIL: arm returned hooks=%lu err=%lu\n", hooks, static_cast<unsigned long>(err)));
        static_cast<void>(FreeLibrary(mod));
        return 1;
    }
    if (!check_dx11_noop_and_off_frames() || !check_on_state() || !check_off_restore_and_fault()) {
        static_cast<void>(FreeLibrary(mod));
        return 1;
    }
    for (const char* needle : {
             "event=gfx_dx12_init",
             "width=1280 height=720",
             "event=gfx_rt_formats",
             "event=gfx_latch_cleared",
             "event=gfx_toggle from=0 to=1",
             "event=gfx_present_state state=1",
             "event=gfx_toggle from=1 to=0",
             "event=gfx_fault",
         }) {
        if (env.logs.find(needle) == std::string::npos) {
            static_cast<void>(std::fprintf(stderr, "FAIL: missing log needle: %s\n", needle));
            static_cast<void>(FreeLibrary(mod));
            return 1;
        }
    }
    static_cast<void>(FreeLibrary(mod));
    if (!check_controlled_trial_cycle() || !check_live_timed_cycle(argv[1], host)) {
        return 1;
    }
    static_cast<void>(
        std::printf("test_client_graphics: ALL PASS (hooks=%lu, logs=%zu bytes)\n", hooks, env.logs.size()));
    return 0;
}
