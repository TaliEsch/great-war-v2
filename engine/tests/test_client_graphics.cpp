#include <windows.h>

#include <d3d12.h>

#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <limits>
#include <span>
#include <string>
#include <string_view>

#include "graphics/d3d12_abi.hpp"
#include "graphics/dx12_light_wb.hpp"
#include "graphics/dx12_motion_vectors.hpp"
#include "graphics/dx12_mv_proof.hpp"
#include "graphics/dx12_sampler_af.hpp"
#include "graphics/dx12_trial_cycle.hpp"
#include "graphics/dx12_upscale_base.hpp"
#include "graphics/dx12_upscale_provider.hpp"
#include "step.hpp"
#include "test_d3d12_abi_c.h"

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
using tgwv2::gfx::LookMode;

constexpr std::size_t kFakeImageSize = 0x10000U;
constexpr unsigned long kOffRtRes = 0xA0UL;
constexpr unsigned long kOffPsoDirty = 0x1UL;
constexpr unsigned long kOffPsoPs = 0x20UL;
constexpr unsigned long kOffSampDev = 0x12D8UL;
constexpr unsigned long kOffSampCpu = 0x1300UL;
constexpr unsigned long kOffSampGpu = 0x1308UL;
constexpr std::uint64_t kHeapCpuBase = 0x100000ULL;
constexpr std::uint64_t kHeapGpuBase = 0x200000ULL;

// Exact FAR_30X22_MAP_01_1918 Summer Clear daytime sun colour (R/B = 1.228) and day_night = 0.0.
constexpr std::array<float, 4> kSummerDaySun = {0.8863F, 0.8275F, 0.7216F, 1.0F};
constexpr std::array<float, 4> kWinterSun = {0.6824F, 0.7373F, 0.7922F, 1.0F};
constexpr std::array<float, 4> kDayFactor = {0.0F, 0.0F, 0.0F, 0.0F};
constexpr std::array<float, 4> kNightFactor = {1.0F, 1.0F, 1.0F, 1.0F};

constexpr std::array<unsigned char, 16> kToneMapMd5 = {
    0xA0U, 0x89U, 0x80U, 0x2EU, 0x1EU, 0x02U, 0xFEU, 0x8AU, 0x76U, 0x68U, 0x7AU, 0x20U, 0x8DU, 0x43U, 0x4EU, 0x10U,
};
constexpr std::array<unsigned char, 16> kTempChromaMd5 = {
    0x31U, 0x9BU, 0x4AU, 0x49U, 0x4EU, 0x2AU, 0xFBU, 0x8CU, 0xFFU, 0x88U, 0x05U, 0xADU, 0x88U, 0x65U, 0xE4U, 0xC6U,
};
// Synthetic 16-byte test digests for required Drop 2 SSAO & ShadowMask override verification.
constexpr std::array<unsigned char, 16> kTestSsaoMd5 = {
    0x11U, 0x22U, 0x33U, 0x44U, 0x55U, 0x66U, 0x77U, 0x88U, 0x99U, 0xAAU, 0xBBU, 0xCCU, 0xDDU, 0xEEU, 0xFFU, 0x10U,
};
constexpr std::array<unsigned char, 16> kTestShadowMaskMd5 = {
    0x21U, 0x32U, 0x43U, 0x54U, 0x65U, 0x76U, 0x87U, 0x98U, 0xA9U, 0xBAU, 0xCBU, 0xDCU, 0xEDU, 0xFEU, 0x0FU, 0x20U,
};
constexpr const char* kTestSsaoMd5Hex = "112233445566778899aabbccddeeff10";
constexpr const char* kTestShadowMaskMd5Hex = "2132435465768798a9bacbdcedfe0f20";
constexpr std::array<unsigned char, 16> kTestDirLightMd5 = {
    0x80U, 0xEAU, 0xBBU, 0x31U, 0x9BU, 0xDAU, 0x6CU, 0xB4U, 0x39U, 0x09U, 0x96U, 0xE9U, 0x3BU, 0x0DU, 0x5AU, 0xDBU,
};
constexpr const char* kTestDirLightMd5Hex = "80eabb319bda6cb4390996e93b0d5adb";
constexpr DWORD kExpectedHooks = 9UL;

struct FakeD3d12Env {
    alignas(64) std::array<unsigned char, kFakeImageSize> image{};
    alignas(64) std::array<unsigned char, 0x2000> dx12_ctx{};
    alignas(64) std::array<unsigned char, 0x400> perframe_cb{};
    alignas(64) std::array<unsigned char, 0x300> perdraw_cb{};
    alignas(64) std::array<unsigned char, 0x200> rt_hdr{};
    alignas(64) std::array<unsigned char, 0x200> rt_normal{};
    alignas(64) std::array<unsigned char, 0x200> rt_depth{};
    alignas(64) std::array<unsigned char, 0x40> stock_tm_dxbc{};
    alignas(64) std::array<unsigned char, 0x40> stock_tcl_dxbc{};
    alignas(64) std::array<unsigned char, 0x40> stock_ssao_dxbc{};
    alignas(64) std::array<unsigned char, 0x40> stock_shadow_dxbc{};
    alignas(64) std::array<unsigned char, 0x40> stock_dir_light_dxbc{};
    std::array<std::uint64_t, 6> timestamps{1000ULL, 3500ULL, 2000ULL, 4500ULL, 3000ULL, 5500ULL};
    std::array<SamplerDesc, tgwv2::gfx::kEngineSamplerCount> live_samplers{};
    std::array<void*, 9> detours{};
    const char* spec_log_only = "0";
    const char* spec_trial_vk = "0x0";
    const char* spec_trial_cycle_ms = "0";
    const char* spec_mv_proof = "0";
    const char* spec_ssao_md5 = kTestSsaoMd5Hex;
    const char* spec_shadow_mask_md5 = kTestShadowMaskMd5Hex;
    const char* spec_dir_light_md5 = kTestDirLightMd5Hex;
    std::string logs;
    const void* last_applied_ps_ptr = nullptr;
    std::size_t last_applied_ps_len = 0U;
    ComObject device{};
    ComObject queue{};
    ComObject cmd_list{};
    ComObject query_heap{};
    ComObject readback{};
    ComObject fence{};
    ComObject res_hdr{};
    ComObject res_normal{};
    ComObject res_depth{};
    HRESULT removed_reason = S_OK;
    std::uint32_t latch_clears = 0U;
    std::uint32_t fence_signals = 0U;
    std::uint32_t sampler_writes = 0U;
    std::uint32_t timer_releases = 0U;
    std::uint32_t orig_h02_saw_releases = 0U;
    std::uint32_t perdraw_uploads = 0U;
    std::uint32_t dirty_applies = 0U;
    std::uint32_t h04_calls = 0U;
    std::uint32_t h13_calls = 0U;
    float last_uploaded_sun_r = 0.0F;
    float last_uploaded_sun_b = 0.0F;
    float last_uploaded_sh_r00 = 0.0F;
    float last_uploaded_sh_all_b33 = 0.0F;
    float last_uploaded_sh_fill_b33 = 0.0F;
    GraphicsBridgeAtomicBlock bridge{};
    bool last_applied_dirty = false;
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
    *out = {.width = 1280ULL, .height = 720U, .format = 10U};
    return out;
}

ResourceDesc* WINAPI fake_res_desc_normal(const ComObject* /*r*/, ResourceDesc* out) {
    *out = {.width = 1280ULL, .height = 720U, .format = 28U};
    return out;
}

ResourceDesc* WINAPI fake_res_desc_depth(const ComObject* /*r*/, ResourceDesc* out) {
    *out = {.width = 1280ULL, .height = 720U, .format = 41U};
    return out;
}

void __fastcall orig_h04(const void* /*cam*/) {
    fake_env().h04_calls += 1U;
}

void __fastcall orig_h13(void* /*ctx*/, void* /*arg*/) {
    fake_env().h13_calls += 1U;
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

void __fastcall orig_h05_upload_cb(const void* /*dx12_ctx*/, const void* src_data, std::uint32_t size_bytes,
                                   std::uint64_t* out_gpu_va) {
    auto& env = fake_env();
    if (out_gpu_va != nullptr) {
        *out_gpu_va = 0x400000ULL;
    }
    if (src_data == env.perdraw_cb.data() && size_bytes == 0x2C0U) {
        env.perdraw_uploads += 1U;
        return;
    }
    if (src_data != env.perframe_cb.data() || size_bytes != tgwv2::gfx::kPerFrameCbSize) {
        return;
    }
    const auto* bytes = static_cast<const unsigned char*>(src_data);
    std::array<float, 4> sun{};
    std::memcpy(sun.data(), bytes + 0x40U, sizeof(sun));
    env.last_uploaded_sun_r = sun[0];
    env.last_uploaded_sun_b = sun[2];
    std::memcpy(&env.last_uploaded_sh_r00, bytes + 0x60U, sizeof(float));
    std::memcpy(&env.last_uploaded_sh_all_b33, bytes + 0x60U + 0xBCU, sizeof(float));
    std::memcpy(&env.last_uploaded_sh_fill_b33, bytes + 0x120U + 0xBCU, sizeof(float));
}

void __fastcall orig_h07(const void* ctx) {
    auto& env = fake_env();
    const auto* bytes = static_cast<const unsigned char*>(ctx);
    ShaderBytecode ps{};
    std::memcpy(&ps, bytes + kOffPsoPs, sizeof(ps));
    env.last_applied_dirty = bytes[kOffPsoDirty] != 0U;
    if (env.last_applied_dirty) {
        env.dirty_applies += 1U;
    }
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

bool copy_fake_spec_val(const char* val, DWORD out_cap, char* out, DWORD* out_len) {
    if (val == nullptr) {
        return false;
    }
    const std::size_t n = std::strlen(val);
    if (n + 1U > out_cap) {
        return false;
    }
    std::memcpy(out, val, n + 1U);
    *out_len = static_cast<DWORD>(n);
    return true;
}

bool find_dynamic_spec_key(const FakeD3d12Env& env, std::string_view want, const char*& out_val) {
    struct DynKv {
        std::string_view k;
        const char* v;
    };
    const std::array<DynKv, 7> dyn_table = {
        {
            {.k = "log_only", .v = env.spec_log_only},
            {.k = "trial_toggle_vk", .v = env.spec_trial_vk},
            {.k = "trial_cycle_ms", .v = env.spec_trial_cycle_ms},
            {.k = "mv_proof", .v = env.spec_mv_proof},
            {.k = "ssao_ps_md5", .v = env.spec_ssao_md5},
            {.k = "shadow_mask_ps_md5", .v = env.spec_shadow_mask_md5},
            {.k = "dir_light_shadow_ps_md5", .v = env.spec_dir_light_md5},
        },
    };
    for (const auto& entry : dyn_table) {
        if (want == entry.k) {
            out_val = entry.v;
            return true;
        }
    }
    return false;
}

bool read_fake_spec_key(const char* /*file*/, const char* key, char* out, DWORD out_cap, DWORD* out_len) {
    const auto& env = fake_env();
    const std::string_view want(key);
    const char* dyn = nullptr;
    if (find_dynamic_spec_key(env, want, dyn)) {
        return copy_fake_spec_val(dyn, out_cap, out, out_len);
    }
    struct Kv {
        const char* k;
        const char* v;
    };
    constexpr std::array<Kv, 63> kTable = {
        {
            {.k = "schema", .v = "1"},
            {.k = "build", .v = "17044257"},
            {.k = "image_size", .v = "0x10000"},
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
            {.k = "h04_set_camera_rva", .v = "0x11c0"},
            {.k = "h04_set_camera_patch_len", .v = "7"},
            {.k = "h04_set_camera_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h05_perframe_cb_rva", .v = "0x1100"},
            {.k = "h05_perframe_cb_patch_len", .v = "5"},
            {.k = "h05_perframe_cb_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h07_apply_pso_rva", .v = "0x1140"},
            {.k = "h07_apply_pso_patch_len", .v = "6"},
            {.k = "h07_apply_pso_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h13_render_particles_rva", .v = "0x1200"},
            {.k = "h13_render_particles_patch_len", .v = "6"},
            {.k = "h13_render_particles_prologue", .v = "90909090909090909090909090909090"},
            {.k = "h15_page_flip_rva", .v = "0x1180"},
            {.k = "h15_page_flip_patch_len", .v = "5"},
            {.k = "h15_page_flip_prologue", .v = "90909090909090909090909090909090"},
            {.k = "g_dx12_context_rva", .v = "0x2000"},
            {.k = "g_perframe_cb_rva", .v = "0x2008"},
            {.k = "g_perdraw_cb_rva", .v = "0x2060"},
            {.k = "g_sampler_handles_rva", .v = "0x2080"},
            {.k = "g_sampler_table_rva", .v = "0x2200"},
            {.k = "g_device_rva", .v = "0x2010"},
            {.k = "g_cmd_queue_rva", .v = "0x2018"},
            {.k = "g_frame_index_rva", .v = "0x2020"},
            {.k = "g_main_cmd_lists_rva", .v = "0x2028"},
            {.k = "g_rt_hdr_rva", .v = "0x2048"},
            {.k = "g_rt_normal_rva", .v = "0x2050"},
            {.k = "g_rt_depth_rva", .v = "0x2058"},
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
            {.k = "off_cb_sph_fill", .v = "0x120"},
            {.k = "off_cb_day_night", .v = "0x200"},
            {.k = "off_cb_near_far", .v = "0x340"},
            {.k = "off_cb_wet_params", .v = "0x370"},
            {.k = "off_cb_dirty", .v = "0x398"},
            {.k = "off_perdraw_view", .v = "0x40"},
            {.k = "off_perdraw_proj", .v = "0x80"},
            {.k = "off_perdraw_eye", .v = "0x240"},
            {.k = "tonemap_ps_md5", .v = "a089802e1e02fe8a76687a208d434e10"},
            {.k = "tempchromaluma_ps_md5", .v = "319b4a494e2afb8cff8805ad8865e4c6"},
        },
    };
    for (const auto& kv : kTable) {
        if (want == kv.k) {
            return copy_fake_spec_val(kv.v, out_cap, out, out_len);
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
    const std::array<unsigned long, 9> rvas = {
        0x1000UL, 0x1040UL, 0x1080UL, 0x10C0UL, 0x1100UL, 0x1140UL, 0x1180UL, 0x11C0UL, 0x1200UL,
    };
    const std::array<void*, 9> origs = {
        reinterpret_cast<void*>(h01_ptr),
        reinterpret_cast<void*>(h02_ptr),
        reinterpret_cast<void*>(&orig_h03),
        reinterpret_cast<void*>(&orig_h03b),
        reinterpret_cast<void*>(&orig_h05_upload_cb),
        reinterpret_cast<void*>(&orig_h07),
        reinterpret_cast<void*>(&orig_h15),
        reinterpret_cast<void*>(&orig_h04),
        reinterpret_cast<void*>(&orig_h13),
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
    static std::array<const void*, 12> depth_vtbl{};
    depth_vtbl[10] = reinterpret_cast<const void*>(&fake_res_desc_depth);

    auto& env = fake_env();
    env.device.vtbl = dev_vtbl.data();
    env.queue.vtbl = q_vtbl.data();
    env.fence.vtbl = f_vtbl.data();
    env.cmd_list.vtbl = cmd_vtbl.data();
    env.query_heap.vtbl = f_vtbl.data();
    env.readback.vtbl = rb_vtbl.data();
    env.res_hdr.vtbl = hdr_vtbl.data();
    env.res_normal.vtbl = norm_vtbl.data();
    env.res_depth.vtbl = depth_vtbl.data();
}

void write_summer_day_lights(FakeD3d12Env& env) {
    // Populate realistic FAR_30X22_MAP_01_1918 Summer Clear daytime CB:
    // day_night = 0.0 (daytime), Ambient = 0, Sun = (0.8863, 0.8275, 0.7216), float4x4[3] SH matrices.
    std::memset(env.perframe_cb.data(), 0, env.perframe_cb.size());
    std::memcpy(env.perframe_cb.data() + 0x40U, kSummerDaySun.data(), sizeof(kSummerDaySun));
    std::memcpy(env.perframe_cb.data() + 0x200U, kDayFactor.data(), sizeof(kDayFactor));
    // g_SphLightAll (+0x60): M_R[0][0]=-0.25, M_R[3][3]=0.85, M_G[3][3]=0.78, M_B[3][3]=0.62
    store_val(env.perframe_cb.data() + 0x60U, -0.25F);
    store_val(env.perframe_cb.data() + 0x60U + 0x3CU, 0.85F);
    store_val(env.perframe_cb.data() + 0x60U + 0x7CU, 0.78F);
    store_val(env.perframe_cb.data() + 0x60U + 0xBCU, 0.62F);
    // g_SphLightFill (+0x120): M_R[3][3]=0.60, M_G[3][3]=0.56, M_B[3][3]=0.44
    store_val(env.perframe_cb.data() + 0x120U + 0x3CU, 0.60F);
    store_val(env.perframe_cb.data() + 0x120U + 0x7CU, 0.56F);
    store_val(env.perframe_cb.data() + 0x120U + 0xBCU, 0.44F);
    env.perframe_cb[0x398U] = 1U;
    store_val(env.perframe_cb.data() + 0x3A0U, 999ULL);
}

void init_fake_image_and_state() {
    init_fake_vtables();
    auto& env = fake_env();
    std::memset(env.image.data() + 0x1000U, 0x90, 0x300U);

    const std::uint32_t frame_idx = 0U;
    store_ptr(env.image.data() + 0x2000U, env.dx12_ctx.data());
    store_ptr(env.image.data() + 0x2008U, env.perframe_cb.data());
    store_ptr(env.image.data() + 0x2010U, &env.device);
    store_ptr(env.image.data() + 0x2018U, &env.queue);
    store_val(env.image.data() + 0x2020U, frame_idx);
    store_ptr(env.image.data() + 0x2028U, &env.cmd_list);
    store_ptr(env.image.data() + 0x2048U, env.rt_hdr.data());
    store_ptr(env.image.data() + 0x2050U, env.rt_normal.data());
    store_ptr(env.image.data() + 0x2058U, env.rt_depth.data());
    store_ptr(env.image.data() + 0x2060U, env.perdraw_cb.data());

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
    store_ptr(env.rt_depth.data() + kOffRtRes, &env.res_depth);
    write_summer_day_lights(env);

    std::memcpy(env.stock_tm_dxbc.data(), "DXBC", 4U);
    std::memcpy(env.stock_tm_dxbc.data() + 4U, kToneMapMd5.data(), kToneMapMd5.size());
    std::memcpy(env.stock_tcl_dxbc.data(), "DXBC", 4U);
    std::memcpy(env.stock_tcl_dxbc.data() + 4U, kTempChromaMd5.data(), kTempChromaMd5.size());
    std::memcpy(env.stock_ssao_dxbc.data(), "DXBC", 4U);
    std::memcpy(env.stock_ssao_dxbc.data() + 4U, kTestSsaoMd5.data(), kTestSsaoMd5.size());
    std::memcpy(env.stock_shadow_dxbc.data(), "DXBC", 4U);
    std::memcpy(env.stock_shadow_dxbc.data() + 4U, kTestShadowMaskMd5.data(), kTestShadowMaskMd5.size());
    std::memcpy(env.stock_dir_light_dxbc.data(), "DXBC", 4U);
    std::memcpy(env.stock_dir_light_dxbc.data() + 4U, kTestDirLightMd5.data(), kTestDirLightMd5.size());
}

void apply_stock_ps(const std::array<unsigned char, 0x40>& stock_blob) {
    auto& env = fake_env();
    auto* const apply_pso = reinterpret_cast<void(__fastcall*)(void*)>(env.detours[5]);
    const ShaderBytecode ps{.bytecode = stock_blob.data(), .length = stock_blob.size()};
    std::memcpy(env.dx12_ctx.data() + kOffPsoPs, &ps, sizeof(ps));
    env.dx12_ctx[kOffPsoDirty] = 0U;
    apply_pso(env.dx12_ctx.data());
}

struct FrameRunOpts {
    bool do_postfx = true;
    bool do_drop2 = false;
    bool do_dir_light = false;
    bool scene_inputs = false;
};

void run_one_frame_opts(const FrameRunOpts& opts) {
    auto& env = fake_env();
    reinterpret_cast<void(__fastcall*)(void*)>(env.detours[2])(nullptr);
    auto* const upload_cb =
        reinterpret_cast<void(__fastcall*)(void*, void*, std::uint32_t, std::uint64_t*)>(env.detours[4]);
    std::uint64_t gpu_va = 0ULL;
    // Also exercise non-perframe CB pass-through alongside real 0x390 per-frame upload.
    upload_cb(env.dx12_ctx.data(), env.perdraw_cb.data(), 0x2C0U, &gpu_va);
    upload_cb(env.dx12_ctx.data(), env.perframe_cb.data(), tgwv2::gfx::kPerFrameCbSize, &gpu_va);
    if (opts.scene_inputs) {
        reinterpret_cast<void(__fastcall*)(const void*)>(env.detours[7])(nullptr);
        reinterpret_cast<void(__fastcall*)(void*, void*)>(env.detours[8])(nullptr, nullptr);
    }
    if (opts.do_dir_light) {
        apply_stock_ps(env.stock_dir_light_dxbc);
    }
    if (opts.do_drop2) {
        apply_stock_ps(env.stock_ssao_dxbc);
        apply_stock_ps(env.stock_shadow_dxbc);
    }
    if (opts.do_postfx) {
        apply_stock_ps(env.stock_tm_dxbc);
        apply_stock_ps(env.stock_tcl_dxbc);
    }
    reinterpret_cast<void(__fastcall*)(void*)>(env.detours[3])(nullptr);
    reinterpret_cast<void(__fastcall*)(void*, std::uint8_t)>(env.detours[6])(nullptr, 1U);
}

void run_one_frame(bool do_postfx) {
    run_one_frame_opts({.do_postfx = do_postfx, .do_drop2 = false});
}

std::uint8_t invoke_h01_1280x720() {
    const auto& env = fake_env();
    auto* const h01 =
        reinterpret_cast<std::uint8_t(__fastcall*)(void*, std::uint64_t, std::uint32_t, std::uint32_t, std::uint64_t,
                                                   std::uint64_t, std::uint64_t)>(env.detours[0]);
    return h01(nullptr, 0x14C9D600ULL, 1280U, 720U, 0ULL, 0ULL, 0ULL);
}

bool logs_contain_all(std::string_view logs, std::span<const char* const> needles) {
    return std::ranges::all_of(needles, [&](const char* needle) {
        if (logs.find(needle) == std::string_view::npos) {
            static_cast<void>(std::fprintf(stderr, "FAIL: missing log needle: %s\n", needle));
            return false;
        }
        return true;
    });
}

bool check_dx11_noop_and_off_frames() {
    auto& env = fake_env();
    run_one_frame(true);
    if (env.sampler_writes != 0U || env.last_applied_ps_ptr != env.stock_tcl_dxbc.data() ||
        std::fabs(env.last_uploaded_sun_r - kSummerDaySun[0]) > 1e-4F) {
        static_cast<void>(std::fprintf(stderr, "FAIL: DX11 no-op mutated state\n"));
        return false;
    }
    if (invoke_h01_1280x720() != 1U || env.bridge.dx12_active.load() != 1U) {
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

bool check_mode_c(const void*& out_mode_c_ps) {
    auto& env = fake_env();
    store_val(env.perframe_cb.data() + 0x3A0U, 777ULL);
    env.bridge.neutral_tonemap.store(1U);
    env.bridge.master_enabled.store(1U);
    run_one_frame(true);
    std::uint64_t stamp_after_c = 1ULL;
    std::memcpy(&stamp_after_c, env.perframe_cb.data() + 0x3A0U, sizeof(stamp_after_c));
    std::array<float, 4> restored_sun{};
    std::memcpy(restored_sun.data(), env.perframe_cb.data() + 0x40U, sizeof(restored_sun));
    ShaderBytecode restored_ps{};
    std::memcpy(&restored_ps, env.dx12_ctx.data() + kOffPsoPs, sizeof(restored_ps));

    const bool af_ok = env.fence_signals == 1U && env.live_samplers[1].max_anisotropy == 16U &&
                       env.live_samplers[4].max_anisotropy == 1U;
    const bool wb_ok = stamp_after_c == 0ULL && env.last_uploaded_sun_r < 0.87F && env.last_uploaded_sun_b > 0.78F &&
                       env.last_uploaded_sh_r00 < 0.0F && env.last_uploaded_sh_all_b33 > 0.66F &&
                       env.last_uploaded_sh_fill_b33 > 0.47F &&
                       std::fabs(restored_sun[0] - kSummerDaySun[0]) <= 1e-4F && env.perdraw_uploads > 0U;
    const bool pso_c_ok =
        env.last_applied_ps_ptr != env.stock_tcl_dxbc.data() && restored_ps.bytecode == env.stock_tcl_dxbc.data();
    out_mode_c_ps = env.last_applied_ps_ptr;
    if (!af_ok || !wb_ok || !pso_c_ok) {
        static_cast<void>(std::fprintf(
            stderr, "FAIL: Mode C check (af=%d wb=%d pso=%d sun=%.3f/%.3f sh=%.3f/%.3f)\n", static_cast<int>(af_ok),
            static_cast<int>(wb_ok), static_cast<int>(pso_c_ok), static_cast<double>(env.last_uploaded_sun_r),
            static_cast<double>(env.last_uploaded_sun_b), static_cast<double>(env.last_uploaded_sh_all_b33),
            static_cast<double>(env.last_uploaded_sh_fill_b33)));
        return false;
    }
    static_cast<void>(std::printf(
        "day_wb_proof: day_night=0.0 sun_in=%.4f/%.4f sun_out=%.4f/%.4f sh_all_b33=%.4f sh_fill_b33=%.4f "
        "stamp_after=%llu restored_r=%.4f\n",
        static_cast<double>(kSummerDaySun[0]), static_cast<double>(kSummerDaySun[2]),
        static_cast<double>(env.last_uploaded_sun_r), static_cast<double>(env.last_uploaded_sun_b),
        static_cast<double>(env.last_uploaded_sh_all_b33), static_cast<double>(env.last_uploaded_sh_fill_b33),
        static_cast<unsigned long long>(stamp_after_c), static_cast<double>(restored_sun[0])));
    return true;
}

void write_sh_dc(unsigned char* cb, unsigned long base_off, const std::array<float, 3>& dc) {
    store_val(cb + base_off + 0x3CU, dc[0]);
    store_val(cb + base_off + 0x7CU, dc[1]);
    store_val(cb + base_off + 0xBCU, dc[2]);
}

bool check_cool_probe_and_mood_guards() {
    auto& env = fake_env();
    // Cool sky fill probe control: warm sun + warm g_SphLightAll with bright cool g_SphLightFill
    // must neutralize the warm sun/all probe without over-cooling the cool fill probe.
    constexpr std::array<float, 3> kCoolFillDc = {0.40F, 0.50F, 0.65F};
    write_sh_dc(env.perframe_cb.data(), 0x120UL, kCoolFillDc);
    run_one_frame(true);
    const bool cool_probe_ok = env.last_uploaded_sun_b > 0.78F && env.last_uploaded_sh_all_b33 > 0.66F &&
                               std::fabs(env.last_uploaded_sh_fill_b33 - kCoolFillDc[2]) <= 1e-4F;
    write_summer_day_lights(env);
    // Verify Night (day_night=1.0) and Winter (cool R/B=0.86 + cool SH) do NOT mutate lights in Mode C.
    std::memcpy(env.perframe_cb.data() + 0x200U, kNightFactor.data(), sizeof(kNightFactor));
    run_one_frame(true);
    const bool night_untouched = std::fabs(env.last_uploaded_sun_b - kSummerDaySun[2]) <= 1e-4F;
    std::memcpy(env.perframe_cb.data() + 0x200U, kDayFactor.data(), sizeof(kDayFactor));
    std::memcpy(env.perframe_cb.data() + 0x40U, kWinterSun.data(), sizeof(kWinterSun));
    constexpr std::array<float, 3> kWinterShDc = {0.52F, 0.56F, 0.64F};
    write_sh_dc(env.perframe_cb.data(), 0x60UL, kWinterShDc);
    write_sh_dc(env.perframe_cb.data(), 0x120UL, kWinterShDc);
    run_one_frame(true);
    const bool winter_untouched = std::fabs(env.last_uploaded_sun_b - kWinterSun[2]) <= 1e-4F &&
                                  std::fabs(env.last_uploaded_sh_all_b33 - kWinterShDc[2]) <= 1e-4F &&
                                  std::fabs(env.last_uploaded_sh_fill_b33 - kWinterShDc[2]) <= 1e-4F;
    write_summer_day_lights(env);
    if (!cool_probe_ok || !night_untouched || !winter_untouched) {
        static_cast<void>(std::fprintf(stderr, "FAIL: mood/probe guard failed (cool=%d night=%d winter=%d)\n",
                                       static_cast<int>(cool_probe_ok), static_cast<int>(night_untouched),
                                       static_cast<int>(winter_untouched)));
        return false;
    }
    return true;
}

bool check_mood_guards_and_mode_b(const void* mode_c_ps) {
    if (!check_cool_probe_and_mood_guards()) {
        return false;
    }
    auto& env = fake_env();
    // Switch Mode C -> Mode B (Warm Film Enhanced — default when neutral_tonemap=0):
    // must clear +0x3A0 upload stamp for frozen-frame stock CB re-upload, swap distinct PS blob, 16x AF ON, zero WB.
    store_val(env.perframe_cb.data() + 0x3A0U, 888ULL);
    env.bridge.neutral_tonemap.store(0U);
    env.bridge.master_enabled.store(1U);
    run_one_frame(true);
    std::uint64_t stamp_after_b = 1ULL;
    std::memcpy(&stamp_after_b, env.perframe_cb.data() + 0x3A0U, sizeof(stamp_after_b));
    const bool mode_b_ok = stamp_after_b == 0ULL && env.live_samplers[1].max_anisotropy == 16U &&
                           std::fabs(env.last_uploaded_sun_b - kSummerDaySun[2]) <= 1e-4F &&
                           env.last_applied_ps_ptr != env.stock_tcl_dxbc.data() && env.last_applied_ps_ptr != mode_c_ps;
    if (!mode_b_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: Mode B check failed (stamp=%llu)\n",
                                       static_cast<unsigned long long>(stamp_after_b)));
        return false;
    }
    return true;
}

bool check_h02_resize_order() {
    auto& env = fake_env();
    auto* const h02 = reinterpret_cast<std::uint8_t(__fastcall*)(void*, std::uint32_t, std::uint32_t, std::uint64_t,
                                                                 std::uint64_t, std::uint64_t)>(env.detours[1]);
    env.timer_releases = 0U;
    if (h02(nullptr, 0U, 0U, 0ULL, 0ULL, 0ULL) != 1U || env.timer_releases != 0U) {
        static_cast<void>(std::fprintf(stderr, "FAIL: H02 0x0 resize released timer (%u)\n", env.timer_releases));
        return false;
    }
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
    env.bridge.neutral_tonemap.store(0U);
    run_one_frame(true);
    const bool off_ok = env.live_samplers[1].max_anisotropy == 1U && env.last_applied_dirty &&
                        env.last_applied_ps_ptr == env.stock_tcl_dxbc.data() &&
                        std::fabs(env.last_uploaded_sun_r - kSummerDaySun[0]) <= 1e-4F;
    if (!off_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: OFF restore check failed\n"));
        return false;
    }
    if (!check_h02_resize_order()) {
        return false;
    }
    env.bridge.neutral_tonemap.store(1U);
    env.bridge.light_wb.store(1U);
    env.bridge.af16.store(1U);
    env.bridge.master_enabled.store(1U);
    env.removed_reason = tgwv2::d3d12::kDxgiErrorDeviceRemoved;
    run_one_frame(false);
    const bool fault_clean = env.bridge.faulted.load() == 1U && env.bridge.master_enabled.load() == 0U &&
                             env.bridge.neutral_tonemap.load() == 0U && env.bridge.light_wb.load() == 0U &&
                             env.bridge.af16.load() == 0U && env.bridge.af_active.load() == 1U;
    if (!fault_clean) {
        static_cast<void>(std::fprintf(stderr, "FAIL: DEVICE_REMOVED fail-closed latch left stale fields\n"));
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
    static_cast<void>(clk.step({.now_ms = 30999ULL, .cycle_ms = kPeriod}));
    const auto s3 = clk.step({.now_ms = 31000ULL, .cycle_ms = kPeriod});
    static_cast<void>(clk.step({.now_ms = 45999ULL, .cycle_ms = kPeriod}));
    const auto s4 = clk.step({.now_ms = 46000ULL, .cycle_ms = kPeriod});
    const auto s_gap = clk.step({.now_ms = 61000ULL, .cycle_ms = kPeriod});
    const auto s5 = clk.step({.now_ms = 93000ULL, .cycle_ms = kPeriod});
    const auto s6 = clk.step({.now_ms = 20000ULL, .cycle_ms = kPeriod});
    const bool first_ok = s0.active && s0.want_look == LookMode::kOff && !s0.transitioned &&
                          s1.want_look == LookMode::kOff && !s1.transitioned && s1.elapsed_ms == 14999ULL;
    const bool seq_ok = s2.want_look == LookMode::kNeutralC && s2.transitioned && !s2.stalled && s2.phase == 1ULL &&
                        s3.want_look == LookMode::kWarmB && s3.transitioned && !s3.stalled && s3.phase == 2ULL &&
                        s4.want_look == LookMode::kOff && s4.transitioned && !s4.stalled && s4.phase == 3ULL;
    const bool edge_ok = s_gap.stalled && s_gap.transitioned && s_gap.phase == 4ULL &&
                         s_gap.want_look == LookMode::kNeutralC && s5.stalled && s5.transitioned && s5.phase == 6ULL &&
                         s5.want_look == LookMode::kOff && s6.clock_reverted && !s6.transitioned && s6.phase == 6ULL;
    if (!first_ok || !seq_ok || !edge_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: controlled 15000ms 3-state trial cycle check\n"));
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
    const bool armed_ok = arm_fn(&host, &err) == kExpectedHooks && err == HookErr::kNone;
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
    write_summer_day_lights(env);
    env.bridge.master_enabled.store(0U);
    env.bridge.neutral_tonemap.store(0U);
    env.bridge.dx12_active.store(0U);
    env.bridge.faulted.store(0U);
    env.removed_reason = S_OK;
    env.fence_signals = 0U;
    env.sampler_writes = 0U;
    if (arm_fn == nullptr || !check_cycle_fail_closed_and_arm(arm_fn, host)) {
        static_cast<void>(FreeLibrary(mod));
        return false;
    }
    static_cast<void>(invoke_h01_1280x720());
    // Step ~3.3s across 7 frames (~550ms apart) so phase advances 0 (OFF) -> 1 (C) -> 2 (B) -> 3 (OFF).
    for (int i = 0; i < 7; ++i) {
        run_one_frame(true);
        if (i < 6) {
            Sleep(550UL);
        }
    }
    static_cast<void>(FreeLibrary(mod));
    constexpr std::array<const char*, 12> kCycleNeedles = {
        "width=1280 height=720",
        "shaders=6",
        "cycle_ms=1000",
        "event=gfx_toggle from=0 to=1 look=c",
        "reason=cycle",
        "stalled=0 af_16x=1",
        "event=gfx_present_state state=1 look=c",
        "pso_swaps=2 wb_applied=1 wb_uploads=1 af_16x=1",
        "event=gfx_toggle from=1 to=2 look=b",
        "event=gfx_present_state state=2 look=b",
        "pso_swaps=2 wb_applied=0 wb_uploads=1 af_16x=1",
        "event=gfx_toggle from=2 to=0 look=off",
    };
    return logs_contain_all(env.logs, kCycleNeedles);
}

void seed_bridge_for_boot(bool seed_neutral_c) {
    auto& env = fake_env();
    init_fake_image_and_state();
    env.logs.clear();
    env.spec_trial_vk = "0x0";
    env.spec_trial_cycle_ms = "0";
    env.spec_ssao_md5 = kTestSsaoMd5Hex;
    env.spec_shadow_mask_md5 = kTestShadowMaskMd5Hex;
    const std::uint32_t want_neutral = seed_neutral_c ? 1U : 0U;
    env.bridge.neutral_tonemap.store(want_neutral);
    env.bridge.light_wb.store(want_neutral);
    env.bridge.master_enabled.store(1U);
    env.bridge.dx12_active.store(0U);
    env.bridge.faulted.store(0U);
    env.bridge.af_active.store(1U);
    env.removed_reason = S_OK;
    env.fence_signals = 0U;
    env.sampler_writes = 0U;
    env.last_applied_ps_ptr = nullptr;
    env.last_uploaded_sun_b = 0.0F;
}

std::size_t count_occurrences(const std::string& haystack, const char* needle) {
    std::size_t count = 0U;
    std::size_t pos = 0U;
    const std::size_t nlen = std::strlen(needle);
    while (nlen > 0U) {
        pos = haystack.find(needle, pos);
        if (pos == std::string::npos) {
            break;
        }
        count += 1U;
        pos += nlen;
    }
    return count;
}

bool verify_seeded_frame1_logs(const std::string& logs, bool seed_neutral_c) {
    constexpr std::array<const char*, 5> kWarmNeedles = {
        "event=gfx_toggle from=0 to=2 look=b",
        "reason=bridge",
        "event=gfx_present_state state=2 look=b",
        "event=gfx_first_3d_apply state=2 look=b",
        "pso_swaps=2 wb_applied=0 wb_uploads=1 af_16x=1",
    };
    constexpr std::array<const char*, 5> kNeutralNeedles = {
        "event=gfx_toggle from=0 to=1 look=c",
        "reason=bridge",
        "event=gfx_present_state state=1 look=c",
        "event=gfx_first_3d_apply state=1 look=c",
        "pso_swaps=2 wb_applied=1 wb_uploads=1 af_16x=1",
    };
    const bool needles_ok = logs_contain_all(logs, seed_neutral_c ? std::span<const char* const>(kNeutralNeedles)
                                                                  : std::span<const char* const>(kWarmNeedles));
    return needles_ok && count_occurrences(logs, "event=gfx_first_3d_apply") == 1U;
}

bool arm_and_verify_seeded_bridge(HMODULE mod, const ClientHostApi& host, std::uint32_t want_neutral) {
    auto* const arm_fn =
        reinterpret_cast<DWORD (*)(const ClientHostApi*, HookErr*)>(GetProcAddress(mod, "tgwv2_client_module_arm"));
    const auto& env = fake_env();
    HookErr err = HookErr::kBounds;
    if (arm_fn == nullptr || arm_fn(&host, &err) != kExpectedHooks || err != HookErr::kNone ||
        invoke_h01_1280x720() != 1U) {
        return false;
    }
    return env.bridge.master_enabled.load() == 1U && env.bridge.neutral_tonemap.load() == want_neutral &&
           env.bridge.light_wb.load() == want_neutral;
}

bool check_first_frame_seeded_look(const char* dll_path, const ClientHostApi& host, bool seed_neutral_c) {
    seed_bridge_for_boot(seed_neutral_c);
    HMODULE mod = LoadLibraryA(dll_path);
    if (mod == nullptr) {
        static_cast<void>(std::fprintf(stderr, "FAIL: reload DLL for seeded first-frame check failed\n"));
        return false;
    }
    const std::uint32_t want_neutral = seed_neutral_c ? 1U : 0U;
    const bool preserved_ok = arm_and_verify_seeded_bridge(mod, host, want_neutral);
    bool menu_ctrl_ok = false;
    if (preserved_ok) {
        // Menu control frame (no 3D PostFX): must NOT emit gfx_first_3d_apply.
        run_one_frame(false);
        menu_ctrl_ok = fake_env().logs.find("event=gfx_first_3d_apply") == std::string::npos;
        // Two 3D battle frames: must emit gfx_first_3d_apply exactly once.
        run_one_frame(true);
        run_one_frame(true);
    }
    static_cast<void>(FreeLibrary(mod));
    const auto& env = fake_env();
    const bool wb_ok = seed_neutral_c ? (env.last_uploaded_sun_b > 0.78F)
                                      : (std::fabs(env.last_uploaded_sun_b - kSummerDaySun[2]) <= 1e-4F);
    if (!menu_ctrl_ok || env.live_samplers[1].max_anisotropy != 16U || !wb_ok ||
        env.last_applied_ps_ptr == env.stock_tcl_dxbc.data()) {
        static_cast<void>(std::fprintf(stderr, "FAIL: seeded first-frame look check (neutral=%u)\n", want_neutral));
        return false;
    }
    return verify_seeded_frame1_logs(env.logs, seed_neutral_c);
}

struct Drop2SwapCapture {
    const void* ssao_ptr = nullptr;
    const void* shadow_ptr = nullptr;
    bool ssao_restored = false;
    bool shadow_restored = false;
    bool ssao_dirty = false;
    bool shadow_dirty = false;
};

Drop2SwapCapture capture_drop2_swaps() {
    const auto& env = fake_env();
    Drop2SwapCapture cap{};
    apply_stock_ps(env.stock_ssao_dxbc);
    cap.ssao_ptr = env.last_applied_ps_ptr;
    cap.ssao_dirty = env.last_applied_dirty;
    ShaderBytecode restored{};
    std::memcpy(&restored, env.dx12_ctx.data() + kOffPsoPs, sizeof(restored));
    cap.ssao_restored = restored.bytecode == env.stock_ssao_dxbc.data();

    apply_stock_ps(env.stock_shadow_dxbc);
    cap.shadow_ptr = env.last_applied_ps_ptr;
    cap.shadow_dirty = env.last_applied_dirty;
    std::memcpy(&restored, env.dx12_ctx.data() + kOffPsoPs, sizeof(restored));
    cap.shadow_restored = restored.bytecode == env.stock_shadow_dxbc.data();
    return cap;
}

bool check_contact_clock() {
    using tgwv2::gfx::ContactMode;
    tgwv2::gfx::TrialCycleClock clk{};
    const auto tick = [&clk](std::uint64_t ms) {
        return clk.step({.now_ms = ms, .cycle_ms = 30000U, .contact_trial = true});
    };
    const auto first = tick(1ULL);
    const auto before = tick(30000ULL);
    const auto a = tick(30001ULL);
    const auto reverted = tick(2ULL);
    const auto last_a = tick(60000ULL);
    const auto off = tick(60001ULL);
    const auto before_b = tick(90000ULL);
    const auto b = tick(90001ULL);
    const auto wrap = tick(120001ULL);
    const auto gap = tick(210001ULL);
    const std::array steps{first, before, a, reverted, last_a, off, before_b, b, wrap, gap};
    return std::ranges::all_of(steps, [](const auto& s) { return s.active && s.want_look == LookMode::kNeutralC; }) &&
           first.contact == ContactMode::kOff && before.contact == ContactMode::kOff && a.contact == ContactMode::kA &&
           a.transitioned && reverted.clock_reverted && reverted.contact == ContactMode::kA &&
           last_a.contact == ContactMode::kA && off.contact == ContactMode::kOff && off.transitioned &&
           before_b.contact == ContactMode::kOff && b.contact == ContactMode::kB && b.transitioned &&
           wrap.contact == ContactMode::kOff && gap.stalled && gap.phase == 7ULL && gap.contact == ContactMode::kB;
}

bool check_drop2_digests_and_arm(DWORD (*arm_fn)(const ClientHostApi*, HookErr*), const ClientHostApi& host) {
    auto& env = fake_env();
    HookErr err = HookErr::kNone;
    env.spec_ssao_md5 = "bad_digest";
    const bool bad_rejected = arm_fn != nullptr && arm_fn(&host, &err) == 0UL;
    env.spec_ssao_md5 = kTestSsaoMd5Hex;
    env.spec_shadow_mask_md5 = nullptr;
    const bool missing_rejected = bad_rejected && arm_fn(&host, &err) == 0UL;
    env.spec_shadow_mask_md5 = kTestShadowMaskMd5Hex;
    env.spec_dir_light_md5 = "bad_hex";
    const bool dir_rejected = missing_rejected && arm_fn(&host, &err) == 0UL;
    env.spec_dir_light_md5 = kTestDirLightMd5Hex;
    return dir_rejected && arm_fn(&host, &err) == kExpectedHooks && err == HookErr::kNone &&
           invoke_h01_1280x720() == 1U;
}

bool arm_contact_trial(DWORD (*arm_fn)(const ClientHostApi*, HookErr*), const ClientHostApi& host) {
    seed_bridge_for_boot(false);
    auto& env = fake_env();
    env.bridge.master_enabled.store(0U);
    HookErr err = HookErr::kBounds;
    const bool no_cycle_rejected = arm_fn(&host, &err) == 0UL;
    env.spec_trial_cycle_ms = "60000";
    const bool wrong_period_rejected = arm_fn(&host, &err) == 0UL;
    env.spec_trial_cycle_ms = "30000";
    env.spec_log_only = "1";
    const bool log_only_rejected = arm_fn(&host, &err) == 0UL;
    env.spec_log_only = "0";
    env.spec_trial_vk = "0x91";
    const bool key_rejected = arm_fn(&host, &err) == 0UL;
    env.spec_trial_vk = "0x0";
    env.spec_mv_proof = "1";
    const bool proof_rejected = arm_fn(&host, &err) == 0UL;
    env.spec_mv_proof = "0";
    return no_cycle_rejected && wrong_period_rejected && log_only_rejected && key_rejected && proof_rejected &&
           check_drop2_digests_and_arm(arm_fn, host);
}

struct ContactSample {
    const char* frame;
    const char* phase;
    const char* receipt;
};

bool check_contact_sample(const ContactSample& sample) {
    const auto& logs = fake_env().logs;
    const auto start = logs.find("event=gfx_perf ");
    if (start == std::string::npos) {
        return false;
    }
    const auto end = logs.find_first_of("\r\n", start);
    const std::string_view row(logs.data() + start, (end == std::string::npos ? logs.size() : end) - start);
    const std::array<const char*, 4> expected{
        "event=gfx_perf state=1 look=c ",
        sample.frame,
        sample.phase,
        " ssao_swaps=1 shadow_swaps=0 ",
    };
    return row.ends_with(sample.receipt) && logs_contain_all(row, expected);
}

const void* capture_contact_phase(bool advance) {
    auto& env = fake_env();
    env.logs.clear();
    // Drive the real DLL clock. One 30 s sleep would itself be a stalled frame.
    // 120 x 255 ms leaves a margin over each boundary even with tick rounding.
    for (unsigned int i = 0U; i < 120U; ++i) {
        if (advance) {
            Sleep(255UL);
        }
        run_one_frame_opts({.do_postfx = true, .do_drop2 = true});
    }
    const Drop2SwapCapture cap = capture_drop2_swaps();
    const bool ao_ok = cap.ssao_restored && cap.ssao_dirty && cap.ssao_ptr != env.stock_ssao_dxbc.data();
    const bool stock_mask = cap.shadow_restored && !cap.shadow_dirty && cap.shadow_ptr == env.stock_shadow_dxbc.data();
    return ao_ok && stock_mask ? cap.ssao_ptr : nullptr;
}

bool check_contact_trial(DWORD (*arm_fn)(const ClientHostApi*, HookErr*), const ClientHostApi& host) {
    constexpr std::array<const char*, 2> kContactLogs = {
        "shaders=8",
        "event=gfx_contact_trial build=contact_v2 cycle_ms=30000",
    };
    if (!arm_contact_trial(arm_fn, host) || !logs_contain_all(fake_env().logs, kContactLogs)) {
        return false;
    }
    constexpr const char* kOff = " contact_swaps=0 contact_phase=off contact_mode=off";
    constexpr std::array<ContactSample, 5> kSamples = {
        ContactSample{.frame = " frame=120 ", .phase = " phase=0 stalled=0 ", .receipt = kOff},
        ContactSample{
            .frame = " frame=240 ",
            .phase = " phase=1 stalled=0 ",
            .receipt = " contact_swaps=1 contact_phase=a contact_mode=a",
        },
        ContactSample{.frame = " frame=360 ", .phase = " phase=2 stalled=0 ", .receipt = kOff},
        ContactSample{
            .frame = " frame=480 ",
            .phase = " phase=3 stalled=0 ",
            .receipt = " contact_swaps=1 contact_phase=b contact_mode=b",
        },
        ContactSample{.frame = " frame=600 ", .phase = " phase=4 stalled=0 ", .receipt = kOff},
    };
    std::array<const void*, kSamples.size()> shaders{};
    for (std::size_t phase = 0U; phase < kSamples.size(); ++phase) {
        shaders[phase] = capture_contact_phase(phase != 0U);
        if (shaders[phase] == nullptr || !check_contact_sample(kSamples[phase])) {
            static_cast<void>(std::fprintf(stderr, "FAIL: contact phase %zu\n%s", phase, fake_env().logs.c_str()));
            return false;
        }
    }
    if (shaders[0] != shaders[2] || shaders[0] != shaders[4] || shaders[1] == shaders[0] || shaders[3] == shaders[0] ||
        shaders[3] == shaders[1]) {
        return false;
    }
    auto& logs = fake_env().logs;
    logs.clear();
    for (unsigned int i = 0U; i < 120U; ++i) {
        run_one_frame(true);
    }
    if (logs.find(" contact_swaps=0 contact_phase=off contact_mode=na") == std::string::npos) {
        return false;
    }
    return check_off_restore_and_fault() && check_contact_clock();
}

bool check_drop2_ssao_and_shadow_slots(const char* dll_path, const ClientHostApi& host) {
    seed_bridge_for_boot(true);
    auto& env = fake_env();
    HMODULE mod = LoadLibraryA(dll_path);
    if (mod == nullptr) {
        static_cast<void>(std::fprintf(stderr, "FAIL: reload DLL for Drop 2 check failed\n"));
        return false;
    }
    auto* const arm_fn =
        reinterpret_cast<DWORD (*)(const ClientHostApi*, HookErr*)>(GetProcAddress(mod, "tgwv2_client_module_arm"));
    const bool armed_ok = check_drop2_digests_and_arm(arm_fn, host);
    if (!armed_ok) {
        static_cast<void>(FreeLibrary(mod));
        static_cast<void>(std::fprintf(stderr, "FAIL: Drop 2 spec arm/reject check failed\n"));
        return false;
    }
    // Mode C: all 4 slots active.
    run_one_frame_opts({.do_postfx = true, .do_drop2 = true});
    const Drop2SwapCapture cap_c = capture_drop2_swaps();
    // Mode B: both Drop 2 shaders stay active identically alongside Warm look.
    env.bridge.neutral_tonemap.store(0U);
    env.bridge.light_wb.store(0U);
    run_one_frame_opts({.do_postfx = true, .do_drop2 = true});
    const Drop2SwapCapture cap_b = capture_drop2_swaps();
    // OFF: transition master off (PostFX restores first), then verify Drop 2 slots restore stock with dirty=1.
    env.bridge.master_enabled.store(0U);
    run_one_frame_opts({.do_postfx = true, .do_drop2 = false});
    const Drop2SwapCapture cap_off = capture_drop2_swaps();
    static_cast<void>(FreeLibrary(mod));
    env.spec_ssao_md5 = kTestSsaoMd5Hex;
    env.spec_shadow_mask_md5 = kTestShadowMaskMd5Hex;

    const bool active_ok = cap_c.ssao_ptr != nullptr && cap_c.ssao_ptr != env.stock_ssao_dxbc.data() &&
                           cap_c.shadow_ptr != nullptr && cap_c.shadow_ptr != env.stock_shadow_dxbc.data() &&
                           cap_c.ssao_ptr != cap_c.shadow_ptr && cap_c.ssao_restored && cap_c.shadow_restored &&
                           cap_c.ssao_dirty && cap_c.shadow_dirty && cap_b.ssao_ptr == cap_c.ssao_ptr &&
                           cap_b.shadow_ptr == cap_c.shadow_ptr;
    const bool off_ok = cap_off.ssao_ptr == env.stock_ssao_dxbc.data() &&
                        cap_off.shadow_ptr == env.stock_shadow_dxbc.data() && cap_off.ssao_dirty &&
                        cap_off.shadow_dirty;
    constexpr std::array<const char*, 7> kDrop2Needles = {
        "shaders=6",
        "event=gfx_present_state state=1 look=c",
        "pso_swaps=4 wb_applied=1 wb_uploads=1 af_16x=1",
        "ssao_swaps=1 shadow_swaps=1 pso_restores=0",
        "event=gfx_present_state state=2 look=b",
        "ssao_swaps=0 shadow_swaps=0 pso_restores=2",
        "event=gfx_present_state state=0 look=off",
    };
    if (!active_ok || !off_ok || !logs_contain_all(env.logs, kDrop2Needles)) {
        static_cast<void>(std::fprintf(stderr, "FAIL: Drop 2 SSAO/ShadowMask swap check (active=%d off=%d)\n",
                                       static_cast<int>(active_ok), static_cast<int>(off_ok)));
        return false;
    }
    return true;
}

struct PerspDesc {
    float fov_y_rad = 0.78539816F;
    float aspect = 16.0F / 9.0F;
    float near_z = 1.0F;
    float far_z = 12000.0F;
};

tgwv2::gfx::Mat4 make_rh_persp(const PerspDesc& desc) {
    const float y_scale = 1.0F / std::tan(desc.fov_y_rad * 0.5F);
    const float x_scale = y_scale / desc.aspect;
    const float z_scale = desc.far_z / (desc.near_z - desc.far_z);
    return {
        x_scale, 0.0F,  0.0F, 0.0F, 0.0F,
        y_scale, 0.0F,  0.0F, 0.0F, 0.0F,
        z_scale, -1.0F, 0.0F, 0.0F, desc.near_z * z_scale,
        0.0F,
    };
}

tgwv2::gfx::Mat4 make_lh_persp(const PerspDesc& desc) {
    const float y_scale = 1.0F / std::tan(desc.fov_y_rad * 0.5F);
    const float x_scale = y_scale / desc.aspect;
    const float z_scale = desc.far_z / (desc.far_z - desc.near_z);
    return {
        x_scale, 0.0F, 0.0F, 0.0F, 0.0F,
        y_scale, 0.0F, 0.0F, 0.0F, 0.0F,
        z_scale, 1.0F, 0.0F, 0.0F, -desc.near_z * z_scale,
        0.0F,
    };
}

tgwv2::gfx::Mat4 make_translation_view(float tx, float ty, float tz) {
    return {
        1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F, 0.0F, -tx, -ty, -tz, 1.0F,
    };
}

struct Vec4 {
    float x = 0.0F;
    float y = 0.0F;
    float z = 0.0F;
    float w = 1.0F;
};

struct RotatedCamDesc {
    tgwv2::gfx::Vec3 eye{};
    float yaw_rad = 0.0F;
    float pitch_rad = 0.0F;
};

struct RotatedCamBasis {
    tgwv2::gfx::Mat4 view{};
    tgwv2::gfx::Vec3 right{};
    tgwv2::gfx::Vec3 up{};
    tgwv2::gfx::Vec3 fwd{};
};

RotatedCamBasis make_rotated_rh_cam(const RotatedCamDesc& desc) {
    const float cp = std::cos(desc.pitch_rad);
    const float sp = std::sin(desc.pitch_rad);
    const float cy = std::cos(desc.yaw_rad);
    const float sy = std::sin(desc.yaw_rad);
    const tgwv2::gfx::Vec3 fwd{sy * cp, sp, -cy * cp};
    const float r_len = std::sqrt((fwd[2] * fwd[2]) + (fwd[0] * fwd[0]));
    const tgwv2::gfx::Vec3 right{-fwd[2] / r_len, 0.0F, fwd[0] / r_len};
    const tgwv2::gfx::Vec3 up{
        (right[1] * fwd[2]) - (right[2] * fwd[1]),
        (right[2] * fwd[0]) - (right[0] * fwd[2]),
        (right[0] * fwd[1]) - (right[1] * fwd[0]),
    };
    const tgwv2::gfx::Vec3 back{-fwd[0], -fwd[1], -fwd[2]};
    const auto dot3 = [](const tgwv2::gfx::Vec3& a, const tgwv2::gfx::Vec3& b) {
        return (a[0] * b[0]) + (a[1] * b[1]) + (a[2] * b[2]);
    };
    return {
        .view =
            {
                right[0],
                up[0],
                back[0],
                0.0F,
                right[1],
                up[1],
                back[1],
                0.0F,
                right[2],
                up[2],
                back[2],
                0.0F,
                -dot3(desc.eye, right),
                -dot3(desc.eye, up),
                -dot3(desc.eye, back),
                1.0F,
            },
        .right = right,
        .up = up,
        .fwd = fwd,
    };
}

Vec4 mul_vec4_mat4(const Vec4& v, const tgwv2::gfx::Mat4& m) {
    return {
        .x = (v.x * m[0]) + (v.y * m[4]) + (v.z * m[8]) + (v.w * m[12]),
        .y = (v.x * m[1]) + (v.y * m[5]) + (v.z * m[9]) + (v.w * m[13]),
        .z = (v.x * m[2]) + (v.y * m[6]) + (v.z * m[10]) + (v.w * m[14]),
        .w = (v.x * m[3]) + (v.y * m[7]) + (v.z * m[11]) + (v.w * m[15]),
    };
}

struct ProjectedSample {
    float ndc_x = 0.0F;
    float ndc_y = 0.0F;
    float ndc_z = 0.0F;
    float u = 0.0F;
    float v = 0.0F;
};

struct ViewProjPair {
    const tgwv2::gfx::Mat4* view = nullptr;
    const tgwv2::gfx::Mat4* proj = nullptr;
};

ProjectedSample project_world_sample(const Vec4& world_pt, const ViewProjPair& vp) {
    const tgwv2::gfx::Mat4& view = *vp.view;
    const tgwv2::gfx::Mat4& proj = *vp.proj;
    std::array<double, 4U> vpos{};
    for (std::size_t col = 0U; col < 4U; ++col) {
        vpos[col] = (static_cast<double>(world_pt.x) * static_cast<double>(view[0U + col])) +
                    (static_cast<double>(world_pt.y) * static_cast<double>(view[4U + col])) +
                    (static_cast<double>(world_pt.z) * static_cast<double>(view[8U + col])) +
                    (static_cast<double>(world_pt.w) * static_cast<double>(view[12U + col]));
    }
    std::array<double, 4U> clip{};
    for (std::size_t col = 0U; col < 4U; ++col) {
        clip[col] = (vpos[0] * static_cast<double>(proj[0U + col])) + (vpos[1] * static_cast<double>(proj[4U + col])) +
                    (vpos[2] * static_cast<double>(proj[8U + col])) + (vpos[3] * static_cast<double>(proj[12U + col]));
    }
    const double ndc_x = clip[0] / clip[3];
    const double ndc_y = clip[1] / clip[3];
    const double ndc_z = clip[2] / clip[3];
    return {
        .ndc_x = static_cast<float>(ndc_x),
        .ndc_y = static_cast<float>(ndc_y),
        .ndc_z = static_cast<float>(ndc_z),
        .u = static_cast<float>(0.5 + (0.5 * ndc_x)),
        .v = static_cast<float>(0.5 - (0.5 * ndc_y)),
    };
}

struct ReprojResult {
    Vec4 world_rec{};
    float prev_u = 0.0F;
    float prev_v = 0.0F;
};

ReprojResult reproject_via_cb(const tgwv2::gfx::MotionVectorConstants& cb, const ProjectedSample& sample) {
    const Vec4 world_h =
        mul_vec4_mat4({.x = sample.ndc_x, .y = sample.ndc_y, .z = sample.ndc_z, .w = 1.0F}, cb.inv_view_proj_curr);
    const Vec4 world_rec{
        .x = world_h.x / world_h.w,
        .y = world_h.y / world_h.w,
        .z = world_h.z / world_h.w,
        .w = 1.0F,
    };
    const Vec4 prev_clip = mul_vec4_mat4(world_rec, cb.view_proj_prev);
    return {
        .world_rec = world_rec,
        .prev_u = 0.5F + (0.5F * (prev_clip.x / prev_clip.w)),
        .prev_v = 0.5F - (0.5F * (prev_clip.y / prev_clip.w)),
    };
}

bool check_upscale_modes_and_jitter() {
    using namespace tgwv2::gfx;
    const bool modes_ok = upscale_mode_from_detail(0U) == UpscaleMode::kPerformance &&
                          upscale_mode_from_detail(1U) == UpscaleMode::kBalanced &&
                          upscale_mode_from_detail(2U) == UpscaleMode::kQuality &&
                          upscale_mode_from_detail(3U) == UpscaleMode::kNativeAa &&
                          upscale_mode_from_detail(4U) == UpscaleMode::kOff &&
                          upscale_mode_from_detail(99U) == UpscaleMode::kOff;
    const Resolution2D res_q = compute_render_resolution(1920U, 1080U, UpscaleMode::kQuality);
    const Resolution2D res_zero = compute_render_resolution(0U, 0U, UpscaleMode::kQuality);
    const bool res_ok = res_q.width == 1280U && res_q.height == 720U && res_zero.width == 0U && res_zero.height == 0U;
    const bool phases_ok =
        compute_jitter_phase_count(1280U, 1280U) == 8U && compute_jitter_phase_count(1280U, 1920U) == 18U &&
        compute_jitter_phase_count(640U, 1280U) == 32U && compute_jitter_phase_count(0U, 1280U) == 0U &&
        compute_jitter_phase_count(1U, 1000000U) == 128U && compute_jitter_phase_count(1U, 0xFFFFFFFFU) == 128U;
    const bool bias_ok = std::fabs(compute_mip_lod_bias(UpscaleMode::kOff, 1280U, 1280U)) < 1e-5F &&
                         std::fabs(compute_mip_lod_bias(UpscaleMode::kNativeAa, 1280U, 1280U) + 0.50F) < 1e-5F &&
                         std::fabs(compute_mip_lod_bias(UpscaleMode::kQuality, 1280U, 1920U) + 1.5849625F) < 1e-4F &&
                         std::fabs(compute_mip_lod_bias(UpscaleMode::kPerformance, 640U, 1280U) + 2.0F) < 1e-4F;
    if (!modes_ok || !res_ok || !phases_ok || !bias_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: upscale mode/resolution/phase/mip-bias checks\n"));
        return false;
    }
    for (std::uint32_t i = 0U; i < 18U; ++i) {
        const JitterOffset j = compute_jitter_offset(i, 18U);
        if (j.x < -0.5F || j.x > 0.5F || j.y < -0.5F || j.y > 0.5F) {
            static_cast<void>(std::fprintf(stderr, "FAIL: Halton jitter out of bounds at %u\n", i));
            return false;
        }
    }
    return true;
}

bool check_proj_jitter_handedness(const tgwv2::gfx::Mat4& persp, float z_view) {
    using namespace tgwv2::gfx;
    Mat4 jit_p = persp;
    const JitterOffset j_test{.x = 0.25F, .y = -0.375F};
    if (!apply_projection_jitter(jit_p, j_test, 1000U, 500U)) {
        return false;
    }
    const float ndc_x = (z_view * jit_p[8]) / (z_view * jit_p[11]);
    const float ndc_y = (z_view * jit_p[9]) / (z_view * jit_p[11]);
    return std::fabs((ndc_x * 0.5F) - (j_test.x / 1000.0F)) <= 1e-6F &&
           std::fabs((-ndc_y * 0.5F) - (j_test.y / 500.0F)) <= 1e-6F;
}

bool check_upscale_matrices_and_proj_jitter() {
    using namespace tgwv2::gfx;
    const Mat4 rh_persp = make_rh_persp({});
    const Mat4 lh_persp = make_lh_persp({});
    const Mat4 ortho = {1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F};
    if (!is_main_scene_perspective_projection(rh_persp, 1280U, 720U) ||
        !is_main_scene_perspective_projection(lh_persp, 1280U, 720U) ||
        is_main_scene_perspective_projection(ortho, 1280U, 720U) ||
        is_main_scene_perspective_projection(rh_persp, 0U, 0U)) {
        static_cast<void>(std::fprintf(stderr, "FAIL: projection filter mismatch\n"));
        return false;
    }
    const Mat4 vp0 = mat4_mul(make_translation_view(10.0F, 5.0F, 6.0F), rh_persp);
    Mat4 inv_vp0{};
    if (!mat4_invert(vp0, inv_vp0)) {
        static_cast<void>(std::fprintf(stderr, "FAIL: mat4_invert failed on valid VP\n"));
        return false;
    }
    const Mat4 id = mat4_mul(vp0, inv_vp0);
    for (std::size_t idx = 0U; idx < 16U; ++idx) {
        const float want = ((idx % 5U) == 0U) ? 1.0F : 0.0F;
        if (std::fabs(id[idx] - want) > 1e-4F) {
            static_cast<void>(std::fprintf(stderr, "FAIL: mat4 inverse residual too large\n"));
            return false;
        }
    }
    if (!check_proj_jitter_handedness(rh_persp, -100.0F) || !check_proj_jitter_handedness(lh_persp, 100.0F)) {
        static_cast<void>(std::fprintf(stderr, "FAIL: RH/LH projection jitter sign/scale mismatch\n"));
        return false;
    }
    return true;
}

struct CamPose {
    tgwv2::gfx::Mat4 view{};
    tgwv2::gfx::Mat4 proj{};
    tgwv2::gfx::Vec3 eye{};
    tgwv2::gfx::Vec3 fwd{};
};

tgwv2::gfx::CameraFrameInput make_quality_cam_input(const CamPose& pose) {
    return {
        .view = pose.view,
        .proj = pose.proj,
        .eye_pos = pose.eye,
        .forward_dir = pose.fwd,
        .near_z = 1.0F,
        .far_z = 12000.0F,
        .render_w = 1280U,
        .render_h = 720U,
        .display_w = 1920U,
        .display_h = 1080U,
        .mode = tgwv2::gfx::UpscaleMode::kQuality,
    };
}

bool check_rotated_far_world_roundtrip() {
    using namespace tgwv2::gfx;
    const Mat4 persp = make_rh_persp({});
    const Vec3 eye0{-14800.0F, 620.0F, 15200.0F};
    const RotatedCamBasis cam0 = make_rotated_rh_cam({.eye = eye0, .yaw_rad = 0.65F, .pitch_rad = -0.82F});
    const Vec4 world_pt{
        .x = eye0[0] + (850.0F * cam0.fwd[0]) + (180.0F * cam0.right[0]) - (90.0F * cam0.up[0]),
        .y = eye0[1] + (850.0F * cam0.fwd[1]) + (180.0F * cam0.right[1]) - (90.0F * cam0.up[1]),
        .z = eye0[2] + (850.0F * cam0.fwd[2]) + (180.0F * cam0.right[2]) - (90.0F * cam0.up[2]),
        .w = 1.0F,
    };
    UpscaleCameraTracker tracker{};
    CameraFrameInput in = make_quality_cam_input({.view = cam0.view, .proj = persp, .eye = eye0, .fwd = cam0.fwd});
    UpscaleFrameState s0{};
    UpscaleFrameState s1{};
    if (!tracker.begin_scene_camera(in, s0) || !tracker.begin_scene_camera(in, s1) || s1.reset) {
        static_cast<void>(std::fprintf(stderr, "FAIL: far-world static camera setup failed\n"));
        return false;
    }
    const ProjectedSample p0 = project_world_sample(world_pt, {.view = &cam0.view, .proj = &persp});
    const ReprojResult r_static = reproject_via_cb(s1.cb, p0);
    // MotionVectorConstants uses camera-relative space (p - curr_eye), keeping float32 reprojection sub-millipixel.
    const bool world_ok = std::fabs((r_static.world_rec.x + eye0[0]) - world_pt.x) < 0.01F &&
                          std::fabs((r_static.world_rec.y + eye0[1]) - world_pt.y) < 0.01F &&
                          std::fabs((r_static.world_rec.z + eye0[2]) - world_pt.z) < 0.01F;
    const bool static_mv_ok = std::fabs(r_static.prev_u - p0.u) < 1e-5F && std::fabs(r_static.prev_v - p0.v) < 1e-5F;

    const Vec3 eye2{eye0[0] + 15.0F, eye0[1], eye0[2] - 10.0F};
    const RotatedCamBasis cam2 = make_rotated_rh_cam({.eye = eye2, .yaw_rad = 0.65F, .pitch_rad = -0.82F});
    in.eye_pos = eye2;
    in.view = cam2.view;
    UpscaleFrameState s2{};
    if (!tracker.begin_scene_camera(in, s2) || s2.reset) {
        static_cast<void>(std::fprintf(stderr, "FAIL: far-world pan frame failed\n"));
        return false;
    }
    const ProjectedSample p2 = project_world_sample(world_pt, {.view = &cam2.view, .proj = &persp});
    const ReprojResult r_pan = reproject_via_cb(s2.cb, p2);
    const float mv_u = r_pan.prev_u - p2.u;
    const float mv_v = r_pan.prev_v - p2.v;
    const float want_u = p0.u - p2.u;
    const float want_v = p0.v - p2.v;
    const bool pan_ok = (std::fabs(want_u) > 1e-3F || std::fabs(want_v) > 1e-3F) && std::fabs(mv_u - want_u) < 1e-5F &&
                        std::fabs(mv_v - want_v) < 1e-5F;
    if (!world_ok || !static_mv_ok || !pan_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: far-world rotated round-trip (world=%d static=%d pan=%d)\n",
                                       static_cast<int>(world_ok), static_cast<int>(static_mv_ok),
                                       static_cast<int>(pan_ok)));
        return false;
    }
    return true;
}

bool check_cb_fields_and_jitter(const tgwv2::gfx::UpscaleFrameState& st, const tgwv2::gfx::CameraFrameInput& in,
                                tgwv2::gfx::JitterOffset prev_uv) {
    using namespace tgwv2::gfx;
    const auto rw = static_cast<float>(in.render_w);
    const auto rh = static_cast<float>(in.render_h);
    const bool vp_ok = std::fabs(st.cb.viewport_size[0] - rw) < 1e-4F &&
                       std::fabs(st.cb.viewport_size[1] - rh) < 1e-4F &&
                       std::fabs(st.cb.viewport_size[2] - (1.0F / rw)) < 1e-6F &&
                       std::fabs(st.cb.viewport_size[3] - (1.0F / rh)) < 1e-6F;
    const bool nf_ok = std::fabs(st.cb.near_far_params[0] - in.near_z) < 1e-5F &&
                       std::fabs(st.cb.near_far_params[1] - in.far_z) < 1e-3F &&
                       std::fabs(st.cb.near_far_params[2] - 0.08F) < 1e-5F &&
                       std::fabs(st.cb.near_far_params[3] - 1.0F) < 1e-5F;
    const bool jit_uv_ok = std::fabs(st.cb.jitter_uv[0] - (st.jitter_px.x / rw)) < 1e-6F &&
                           std::fabs(st.cb.jitter_uv[1] - (st.jitter_px.y / rh)) < 1e-6F &&
                           std::fabs(st.cb.jitter_uv[2] - prev_uv.x) < 1e-6F &&
                           std::fabs(st.cb.jitter_uv[3] - prev_uv.y) < 1e-6F;
    const float want_bias = compute_mip_lod_bias(in.mode, in.render_w, in.display_w);
    Mat4 want_proj = in.proj;
    if (st.jitter_phase_count > 0U) {
        static_cast<void>(apply_projection_jitter(want_proj, st.jitter_px, in.render_w, in.render_h));
    }
    const bool proj_ok =
        std::fabs(st.jittered_proj[8] - want_proj[8]) < 1e-6F && std::fabs(st.jittered_proj[9] - want_proj[9]) < 1e-6F;
    return vp_ok && nf_ok && jit_uv_ok && std::fabs(st.mip_lod_bias - want_bias) < 1e-5F && proj_ok;
}

bool check_upscale_camera_tracker_resets(tgwv2::gfx::UpscaleCameraTracker& tracker, tgwv2::gfx::CameraFrameInput& in) {
    using namespace tgwv2::gfx;
    UpscaleFrameState st{};
    in.forward_dir = {2.0F, 0.0F, -2.0F};
    const bool rot_reset = tracker.begin_scene_camera(in, st) && st.reset;
    in.forward_dir = {0.0F, 0.0F, 0.0F};
    const bool zero_fwd_reset = tracker.begin_scene_camera(in, st) && st.reset;
    in.forward_dir = {0.0F, 0.0F, -1.0F};
    in.eye_pos = {2500.0F, 500.0F, 600.0F};
    in.view = make_translation_view(2500.0F, 500.0F, 600.0F);
    const bool pos_jump_reset = tracker.begin_scene_camera(in, st) && st.reset;
    CameraFrameInput big_in = in;
    big_in.display_w = 20000U;
    const bool big_rejected = !tracker.begin_scene_camera(big_in, st);
    in.mode = UpscaleMode::kOff;
    const bool off_ok = tracker.begin_scene_camera(in, st) && st.reset && st.jitter_phase_count == 0U &&
                        std::fabs(st.jitter_px.x) < 1e-6F && std::fabs(st.jitter_px.y) < 1e-6F &&
                        std::fabs(st.mip_lod_bias) < 1e-6F && check_cb_fields_and_jitter(st, in, {});
    tracker.invalidate();
    const bool inv_ok = tracker.begin_scene_camera(in, st) && st.reset;
    return rot_reset && zero_fwd_reset && pos_jump_reset && big_rejected && off_ok && inv_ok;
}

bool check_upscale_camera_tracker_same_frame(const tgwv2::gfx::Mat4& persp,
                                             const tgwv2::gfx::CameraFrameInput& ortho_in) {
    using namespace tgwv2::gfx;
    UpscaleCameraTracker tracker{};
    tracker.begin_frame();
    const CameraFrameInput in = make_quality_cam_input({
        .view = make_translation_view(1000.0F, 500.0F, 600.0F),
        .proj = persp,
        .eye = {1000.0F, 500.0F, 600.0F},
        .fwd = {0.0F, 0.0F, -1.0F},
    });
    UpscaleFrameState sf0{};
    UpscaleFrameState sf0_dup{};
    UpscaleFrameState sf0_ortho{};
    const bool sf0_ok = tracker.begin_scene_camera_for_frame(in, sf0) && sf0.reset && sf0.jitter_index == 0U;
    CameraFrameInput dup_in = in;
    dup_in.eye_pos = {1005.0F, 500.0F, 600.0F};
    dup_in.view = make_translation_view(1005.0F, 500.0F, 600.0F);
    const std::uint64_t accepts_before_dup = tracker.camera_accept_count();
    const bool sf0_dup_ok = tracker.begin_scene_camera_for_frame(dup_in, sf0_dup) &&
                            sf0_dup.jitter_index == sf0.jitter_index &&
                            std::ranges::equal(sf0_dup.jittered_proj, sf0.jittered_proj) &&
                            tracker.camera_accept_count() == accepts_before_dup &&
                            !tracker.begin_scene_camera_for_frame(ortho_in, sf0_ortho);
    tracker.begin_frame();
    UpscaleFrameState sf1{};
    const bool sf1_ok = tracker.begin_scene_camera_for_frame(dup_in, sf1) && !sf1.reset && sf1.jitter_index == 1U;
    const Vec4 sample_pt{.x = 1050.0F, .y = 480.0F, .z = 200.0F, .w = 1.0F};
    const ProjectedSample pf0 = project_world_sample(sample_pt, {.view = &in.view, .proj = &persp});
    const ProjectedSample pf1 = project_world_sample(sample_pt, {.view = &dup_in.view, .proj = &persp});
    const ReprojResult rf1 = reproject_via_cb(sf1.cb, pf1);
    const bool sf_reproj_ok = std::fabs((rf1.prev_u - pf1.u) - (pf0.u - pf1.u)) < 1e-4F &&
                              std::fabs((rf1.prev_v - pf1.v) - (pf0.v - pf1.v)) < 1e-4F &&
                              std::fabs(pf0.u - pf1.u) > 1e-4F;
    return sf0_ok && sf0_dup_ok && sf1_ok && sf_reproj_ok;
}

bool check_upscale_camera_tracker() {
    using namespace tgwv2::gfx;
    const Mat4 persp = make_rh_persp({});
    const Mat4 ortho = {1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F, 0.0F, 0.0F, 0.0F, 0.0F, 1.0F};
    UpscaleCameraTracker tracker{};
    CameraFrameInput in = make_quality_cam_input({
        .view = make_translation_view(1000.0F, 500.0F, 600.0F),
        .proj = persp,
        .eye = {1000.0F, 500.0F, 600.0F},
        .fwd = {0.0F, 0.0F, -0.5F},
    });
    UpscaleFrameState s0{};
    UpscaleFrameState s1{};
    UpscaleFrameState s_ortho{};
    const bool ok0 = tracker.begin_scene_camera(in, s0) && s0.reset && s0.jitter_phase_count == 18U &&
                     check_cb_fields_and_jitter(s0, in, {.x = s0.cb.jitter_uv[0], .y = s0.cb.jitter_uv[1]});
    CameraFrameInput ortho_in = in;
    ortho_in.proj = ortho;
    const bool ortho_rejected = !tracker.begin_scene_camera(ortho_in, s_ortho);
    const Mat4 view0 = in.view;
    in.eye_pos = {1012.0F, 500.0F, 600.0F};
    in.view = make_translation_view(1012.0F, 500.0F, 600.0F);
    in.forward_dir = {0.0F, 0.0F, -2.5F};
    const bool ok1 = tracker.begin_scene_camera(in, s1) && !s1.reset && s1.jitter_index == 1U &&
                     check_cb_fields_and_jitter(s1, in, {.x = s0.cb.jitter_uv[0], .y = s0.cb.jitter_uv[1]});
    const Vec4 sample_pt{.x = 1050.0F, .y = 480.0F, .z = 200.0F, .w = 1.0F};
    const ProjectedSample p0 = project_world_sample(sample_pt, {.view = &view0, .proj = &persp});
    const ProjectedSample p1 = project_world_sample(sample_pt, {.view = &in.view, .proj = &persp});
    const ReprojResult r1 = reproject_via_cb(s1.cb, p1);
    const bool reproj_ok = std::fabs((r1.prev_u - p1.u) - (p0.u - p1.u)) < 1e-4F &&
                           std::fabs((r1.prev_v - p1.v) - (p0.v - p1.v)) < 1e-4F && std::fabs(p0.u - p1.u) > 1e-3F;
    const bool resets_ok = check_upscale_camera_tracker_resets(tracker, in);
    const bool counts_ok =
        tracker.reset_count() == 6ULL && tracker.camera_reject_count() == 2ULL && tracker.camera_accept_count() == 7ULL;
    const bool same_frame_ok = check_upscale_camera_tracker_same_frame(persp, ortho_in);
    if (!ok0 || !ortho_rejected || !ok1 || !reproj_ok || !resets_ok || !counts_ok || !same_frame_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: UpscaleCameraTracker sequence failed\n"));
        return false;
    }
    return true;
}

bool check_sampler_mip_lod_bias() {
    auto& env = fake_env();
    init_fake_image_and_state();
    std::array<std::uint64_t, tgwv2::gfx::kEngineSamplerCount> gpu_handles{};
    for (std::size_t i = 0U; i < gpu_handles.size(); ++i) {
        gpu_handles[i] = kHeapGpuBase + (static_cast<std::uint64_t>(i) * 32ULL);
    }
    env.live_samplers[2].mip_lod_bias = -4.0F;
    env.live_samplers[7].mip_lod_bias = std::numeric_limits<float>::quiet_NaN();
    tgwv2::gfx::SamplerAfController ctrl{};
    if (!ctrl.capture_stock_table(env.live_samplers.data(), env.live_samplers.size())) {
        return false;
    }
    const tgwv2::gfx::SamplerLiveContext ctx{
        .device = &env.device,
        .cmd_queue = &env.queue,
        .heap_cpu_start = kHeapCpuBase,
        .heap_gpu_start = kHeapGpuBase,
        .slot_gpu_handles = gpu_handles.data(),
    };
    const bool on_ok = ctrl.set_sampler_state(ctx, true, -1.58F) && env.live_samplers[1].max_anisotropy == 16U &&
                       std::fabs(env.live_samplers[1].mip_lod_bias + 1.58F) < 1e-4F &&
                       std::fabs(env.live_samplers[2].mip_lod_bias + 3.0F) < 1e-4F &&
                       std::fabs(env.live_samplers[7].mip_lod_bias + 1.58F) < 1e-4F &&
                       std::fabs(env.live_samplers[4].mip_lod_bias) < 1e-5F &&
                       std::fabs(env.live_samplers[10].mip_lod_bias) < 1e-5F;
    const bool off_ok = ctrl.set_sampler_state(ctx, false, 0.0F) && env.live_samplers[1].max_anisotropy == 1U &&
                        std::fabs(env.live_samplers[1].mip_lod_bias) < 1e-5F &&
                        std::fabs(env.live_samplers[2].mip_lod_bias + 4.0F) < 1e-5F;
    if (!on_ok || !off_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: sampler negative MIP LOD bias check\n"));
        return false;
    }
    return true;
}

struct FakeComputeDeviceState {
    HRESULT rs_hr = S_OK;
    HRESULT pso_hr = S_OK;
    std::uint32_t rs_releases = 0U;
    std::uint32_t pso_releases = 0U;
    std::uint32_t blob_releases = 0U;
    std::uint32_t set_rs_calls = 0U;
    std::uint32_t set_pso_calls = 0U;
    std::uint32_t set_cbv_calls = 0U;
    std::uint32_t set_table_calls = 0U;
    std::uint32_t barrier_calls = 0U;
    std::array<const ComObject*, 3U> last_barrier_res{};
    std::uint32_t last_barrier_count = 0U;
    std::uint32_t dispatch_gx = 0U;
    std::uint32_t dispatch_gy = 0U;
    std::uint32_t dispatch_gz = 0U;
    ComObject device{};
    ComObject cmd{};
    ComObject root_sig{};
    ComObject pso{};
    ComObject rs_blob{};
    ComObject mv_res{};
    ComObject reactive_res{};
    ComObject trans_comp_res{};
};

FakeComputeDeviceState& fake_compute_state() {
    static FakeComputeDeviceState st{};
    return st;
}

ULONG WINAPI fake_comp_release(const ComObject* obj) {
    auto& st = fake_compute_state();
    if (obj == &st.root_sig) {
        st.rs_releases += 1U;
    } else if (obj == &st.pso) {
        st.pso_releases += 1U;
    } else if (obj == &st.rs_blob) {
        st.blob_releases += 1U;
    }
    return 0UL;
}

template <typename... Args> HRESULT WINAPI fake_comp_create_rs(Args... args) {
    auto& st = fake_compute_state();
    void** const out = last_out_ptr(args...);
    if (st.rs_hr == S_OK && out != nullptr) {
        *out = &st.root_sig;
    }
    return st.rs_hr;
}

HRESULT WINAPI fake_comp_create_pso(const ComObject* /*dev*/, const tgwv2::d3d12::ComputePipelineStateDesc* /*desc*/,
                                    const tgwv2::d3d12::Guid* /*iid*/, void** out) {
    auto& st = fake_compute_state();
    if (st.pso_hr == S_OK) {
        *out = &st.pso;
    }
    return st.pso_hr;
}

void WINAPI fake_comp_set_rs(const ComObject* /*cmd*/, const ComObject* /*rs*/) {
    fake_compute_state().set_rs_calls += 1U;
}

void WINAPI fake_comp_set_pso(const ComObject* /*cmd*/, const ComObject* /*pso*/) {
    fake_compute_state().set_pso_calls += 1U;
}

void WINAPI fake_comp_set_cbv(const ComObject* /*cmd*/, std::uint32_t /*idx*/, std::uint64_t /*va*/) {
    fake_compute_state().set_cbv_calls += 1U;
}

void WINAPI fake_comp_set_table(const ComObject* /*cmd*/, std::uint32_t /*idx*/,
                                tgwv2::d3d12::GpuDescriptorHandle /*h*/) {
    fake_compute_state().set_table_calls += 1U;
}

template <typename... Args> void WINAPI fake_comp_dispatch(const ComObject* /*cmd*/, Args... args) {
    const std::array<std::uint32_t, 3> dims = {static_cast<std::uint32_t>(args)...};
    auto& st = fake_compute_state();
    st.dispatch_gx = dims[0];
    st.dispatch_gy = dims[1];
    st.dispatch_gz = dims[2];
}

void WINAPI fake_comp_barrier(const ComObject* /*cmd*/, std::uint32_t count, const tgwv2::d3d12::ResourceBarrier* bar) {
    auto& st = fake_compute_state();
    st.barrier_calls += count;
    st.last_barrier_count = count;
    st.last_barrier_res = {};
    for (std::uint32_t i = 0U; i < count && i < st.last_barrier_res.size() && bar != nullptr; ++i) {
        if (bar[i].type == tgwv2::d3d12::kResourceBarrierTypeUav) {
            tgwv2::d3d12::ResourceUavBarrier uav{};
            std::memcpy(&uav, bar[i].payload.data(), sizeof(uav));
            st.last_barrier_res[i] = uav.resource;
        }
    }
}

bool mock_serialize_rs_fail(void* /*user*/, tgwv2::gfx::RootSigBlob& out_blob) {
    out_blob = {};
    return false;
}

bool mock_serialize_rs_ok(void* /*user*/, tgwv2::gfx::RootSigBlob& out_blob) {
    static constexpr std::array<unsigned char, 16> kFakeRs = {1U, 2U, 3U, 4U};
    out_blob = {.data = kFakeRs.data(), .size = kFakeRs.size(), .owner = &fake_compute_state().rs_blob};
    return true;
}

void init_fake_compute_vtables(FakeComputeDeviceState& st) {
    using CreateRsFn =
        HRESULT(WINAPI*)(const ComObject*, std::uint32_t, const void*, std::size_t, const tgwv2::d3d12::Guid*, void**);
    using DispatchFn = void(WINAPI*)(const ComObject*, std::uint32_t, std::uint32_t, std::uint32_t);
    CreateRsFn create_rs_fn = &fake_comp_create_rs<const ComObject*, std::uint32_t, const void*, std::size_t,
                                                   const tgwv2::d3d12::Guid*, void**>;
    DispatchFn dispatch_fn = &fake_comp_dispatch<std::uint32_t, std::uint32_t, std::uint32_t>;
    static std::array<const void*, 44> dev_vtbl{};
    dev_vtbl[tgwv2::d3d12::kSlotDeviceCreateComputePso] = reinterpret_cast<const void*>(&fake_comp_create_pso);
    dev_vtbl[tgwv2::d3d12::kSlotDeviceCreateRootSignature] = reinterpret_cast<const void*>(create_rs_fn);
    static std::array<const void*, 44> cmd_vtbl{};
    cmd_vtbl[tgwv2::d3d12::kSlotCmdDispatch] = reinterpret_cast<const void*>(dispatch_fn);
    cmd_vtbl[tgwv2::d3d12::kSlotCmdSetPipelineState] = reinterpret_cast<const void*>(&fake_comp_set_pso);
    cmd_vtbl[tgwv2::d3d12::kSlotCmdResourceBarrier] = reinterpret_cast<const void*>(&fake_comp_barrier);
    cmd_vtbl[tgwv2::d3d12::kSlotCmdSetComputeRootSignature] = reinterpret_cast<const void*>(&fake_comp_set_rs);
    cmd_vtbl[tgwv2::d3d12::kSlotCmdSetComputeRootDescTable] = reinterpret_cast<const void*>(&fake_comp_set_table);
    cmd_vtbl[tgwv2::d3d12::kSlotCmdSetComputeRootCbv] = reinterpret_cast<const void*>(&fake_comp_set_cbv);
    static std::array<const void*, 4> obj_vtbl{};
    obj_vtbl[tgwv2::d3d12::kSlotRelease] = reinterpret_cast<const void*>(&fake_comp_release);
    st.device.vtbl = dev_vtbl.data();
    st.cmd.vtbl = cmd_vtbl.data();
    st.root_sig.vtbl = obj_vtbl.data();
    st.pso.vtbl = obj_vtbl.data();
    st.rs_blob.vtbl = obj_vtbl.data();
}

tgwv2::gfx::MotionVectorDispatchInputs make_mv_inputs(FakeComputeDeviceState& st, std::uint32_t w, std::uint32_t h) {
    return {
        .cmd_list = &st.cmd,
        .cb_gpu_va = 0x500000ULL,
        .srv_table_gpu = {.ptr = 0x600000ULL},
        .uav_table_gpu = {.ptr = 0x700000ULL},
        .mv_uav_res = &st.mv_res,
        .reactive_uav_res = &st.reactive_res,
        .trans_comp_uav_res = &st.trans_comp_res,
        .render_w = w,
        .render_h = h,
    };
}

bool check_motion_vector_dispatch_and_barriers(tgwv2::gfx::MotionVectorPipeline& pipe, FakeComputeDeviceState& st) {
    const bool reject_dims = !pipe.dispatch(make_mv_inputs(st, 32U, 720U)) &&
                             !pipe.dispatch(make_mv_inputs(st, 1280U, 20000U)) && pipe.dispatch_count() == 0ULL &&
                             st.barrier_calls == 0U;
    const bool disp_ok = pipe.dispatch(make_mv_inputs(st, 1280U, 720U)) && st.dispatch_gx == 160U &&
                         st.dispatch_gy == 90U && st.dispatch_gz == 1U && st.set_rs_calls == 1U &&
                         st.set_pso_calls == 1U && st.set_cbv_calls == 1U && st.set_table_calls == 2U &&
                         st.barrier_calls == 3U && st.last_barrier_count == 3U &&
                         st.last_barrier_res[0] == &st.mv_res && st.last_barrier_res[1] == &st.reactive_res &&
                         st.last_barrier_res[2] == &st.trans_comp_res && pipe.dispatch_count() == 1ULL;
    auto partial = make_mv_inputs(st, 1280U, 720U);
    partial.reactive_uav_res = nullptr;
    const bool disp_partial_ok = pipe.dispatch(partial) && st.last_barrier_count == 2U &&
                                 st.last_barrier_res[0] == &st.mv_res && st.last_barrier_res[1] == &st.trans_comp_res &&
                                 pipe.dispatch_count() == 2ULL;
    return reject_dims && disp_ok && disp_partial_ok;
}

bool check_motion_vector_pipeline() {
    auto& st = fake_compute_state();
    st = {};
    init_fake_compute_vtables(st);

    std::array<unsigned char, 64> valid_dxbc{};
    std::memcpy(valid_dxbc.data(), "DXBC", 4U);
    const auto sz = static_cast<std::uint32_t>(valid_dxbc.size());
    std::memcpy(valid_dxbc.data() + 24U, &sz, sizeof(sz));
    std::array<unsigned char, 64> bad_dxbc = valid_dxbc;
    bad_dxbc[0] = 'X';
    const tgwv2::gfx::EmbeddedDxbc good_blob{.data = valid_dxbc.data(), .size = valid_dxbc.size()};
    const tgwv2::gfx::EmbeddedDxbc bad_blob{.data = bad_dxbc.data(), .size = bad_dxbc.size()};

    tgwv2::gfx::MotionVectorPipeline pipe{};
    const bool reject_bad = !tgwv2::gfx::validate_dxbc_compute_blob(bad_blob) &&
                            !pipe.init(&st.device, bad_blob, {.fn = &mock_serialize_rs_ok, .user = nullptr}) &&
                            !pipe.init(&st.device, good_blob, {.fn = &mock_serialize_rs_fail, .user = nullptr});
    st.rs_hr = E_FAIL;
    const bool reject_rs = !pipe.init(&st.device, good_blob, {.fn = &mock_serialize_rs_ok, .user = nullptr});
    st.rs_hr = S_OK;
    st.pso_hr = E_FAIL;
    const bool reject_pso =
        !pipe.init(&st.device, good_blob, {.fn = &mock_serialize_rs_ok, .user = nullptr}) && st.rs_releases == 1U;
    st.pso_hr = S_OK;
    const bool init_ok =
        pipe.init(&st.device, good_blob, {.fn = &mock_serialize_rs_ok, .user = nullptr}) && pipe.ready();
    const bool disp_ok = check_motion_vector_dispatch_and_barriers(pipe, st);
    pipe.on_resize();
    const bool resize_ok = pipe.resize_count() == 1ULL;
    pipe.release();
    const bool rel_ok = !pipe.ready() && st.rs_releases == 2U && st.pso_releases == 1U && st.blob_releases == 3U;
    if (!reject_bad || !reject_rs || !reject_pso || !init_ok || !disp_ok || !resize_ok || !rel_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: MotionVectorPipeline unit check\n"));
        return false;
    }
    return true;
}

constexpr std::string_view kMockProviderSha256 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";

struct MockProviderState {
    DWORD file_attrs = FILE_ATTRIBUTE_NORMAL;
    bool sha256_ok = true;
    bool authenticode_ok = true;
    bool load_ok = true;
    bool drop_dispatch_export = false;
    tgwv2::gfx::ProviderReturnCode create_rc = tgwv2::gfx::kProviderReturnOk;
    tgwv2::gfx::ProviderReturnCode dispatch_rc = tgwv2::gfx::kProviderReturnOk;
    std::uint32_t load_calls = 0U;
    std::uint32_t free_calls = 0U;
    std::uint32_t create_calls = 0U;
    std::uint32_t destroy_calls = 0U;
    std::uint32_t dispatch_calls = 0U;
    std::uint64_t last_create_type = 0ULL;
    std::uint64_t last_dispatch_type = 0ULL;
    bool last_saw_reset = false;
    int fake_mod_tag = 1;
    int fake_ctx_tag = 2;
};

MockProviderState& mock_provider_state() {
    static MockProviderState st{};
    return st;
}

tgwv2::gfx::ProviderReturnCode mock_provider_create(tgwv2::gfx::ProviderContextHandle* ctx,
                                                    const tgwv2::gfx::ProviderDescHeader* desc, const void* /*alloc*/) {
    auto& st = mock_provider_state();
    st.create_calls += 1U;
    st.last_create_type = (desc != nullptr) ? desc->type : 0ULL;
    if (st.create_rc == tgwv2::gfx::kProviderReturnOk) {
        *ctx = &st.fake_ctx_tag;
    }
    return st.create_rc;
}

tgwv2::gfx::ProviderReturnCode mock_provider_destroy(tgwv2::gfx::ProviderContextHandle* ctx, const void* /*alloc*/) {
    auto& st = mock_provider_state();
    st.destroy_calls += 1U;
    *ctx = nullptr;
    return tgwv2::gfx::kProviderReturnOk;
}

tgwv2::gfx::ProviderReturnCode mock_provider_configure(tgwv2::gfx::ProviderContextHandle* /*ctx*/,
                                                       const tgwv2::gfx::ProviderDescHeader* /*desc*/) {
    return tgwv2::gfx::kProviderReturnOk;
}

tgwv2::gfx::ProviderReturnCode mock_provider_query(tgwv2::gfx::ProviderContextHandle* /*ctx*/,
                                                   tgwv2::gfx::ProviderDescHeader* /*desc*/) {
    return tgwv2::gfx::kProviderReturnOk;
}

tgwv2::gfx::ProviderReturnCode mock_provider_dispatch(tgwv2::gfx::ProviderContextHandle* /*ctx*/,
                                                      const tgwv2::gfx::ProviderDescHeader* desc) {
    auto& st = mock_provider_state();
    st.dispatch_calls += 1U;
    const auto* full = reinterpret_cast<const tgwv2::gfx::ProviderDispatchDesc*>(desc);
    st.last_dispatch_type = full->header.type;
    st.last_saw_reset = full->reset != 0U;
    return st.dispatch_rc;
}

DWORD mock_get_attrs(void* /*user*/, const wchar_t* /*path*/) {
    return mock_provider_state().file_attrs;
}

bool mock_verify_sha256(void* /*user*/, const wchar_t* /*path*/, std::string_view expected_sha256) {
    return mock_provider_state().sha256_ok && expected_sha256 == kMockProviderSha256;
}

bool mock_verify_authenticode(void* /*user*/, const wchar_t* /*path*/) {
    return mock_provider_state().authenticode_ok;
}

HMODULE mock_load_lib(void* /*user*/, const wchar_t* /*path*/) {
    auto& st = mock_provider_state();
    st.load_calls += 1U;
    return st.load_ok ? reinterpret_cast<HMODULE>(&st.fake_mod_tag) : nullptr;
}

template <typename Fn> FARPROC to_farproc(Fn fn) {
    FARPROC out = nullptr;
    std::memcpy(static_cast<void*>(&out), static_cast<const void*>(&fn), sizeof(out));
    return out;
}

FARPROC mock_get_proc(void* /*user*/, HMODULE /*mod*/, const char* name) {
    const auto& st = mock_provider_state();
    const std::string_view sv(name);
    if (sv == "tgwv2_upscaler_create_v1") {
        return to_farproc(&mock_provider_create);
    }
    if (sv == "tgwv2_upscaler_destroy_v1") {
        return to_farproc(&mock_provider_destroy);
    }
    if (sv == "tgwv2_upscaler_configure_v1") {
        return to_farproc(&mock_provider_configure);
    }
    if (sv == "tgwv2_upscaler_query_v1") {
        return to_farproc(&mock_provider_query);
    }
    if (sv == "tgwv2_upscaler_dispatch_v1" && !st.drop_dispatch_export) {
        return to_farproc(&mock_provider_dispatch);
    }
    return nullptr;
}

BOOL mock_free_lib(void* /*user*/, HMODULE /*mod*/) {
    mock_provider_state().free_calls += 1U;
    return TRUE;
}

bool check_upscale_provider_path_and_pin_rejections(const tgwv2::gfx::ProviderLoaderOps& ops) {
    using namespace tgwv2::gfx;
    auto& st = mock_provider_state();
    UpscalerProviderHost host{};
    st = {.file_attrs = FILE_ATTRIBUTE_NORMAL};
    const bool path_ok =
        host.load_library({.dll_path = L"provider.dll", .expected_sha256 = kMockProviderSha256}, &ops) ==
            ProviderStatus::kInvalidPath &&
        host.load_library({.dll_path = L"\\\\server\\share\\p.dll", .expected_sha256 = kMockProviderSha256}, &ops) ==
            ProviderStatus::kInvalidPath &&
        host.load_library({.dll_path = L"C:/mock/provider.dll", .expected_sha256 = kMockProviderSha256}, &ops) ==
            ProviderStatus::kInvalidPath &&
        host.load_library({.dll_path = L"C:\\mock\\..\\provider.dll", .expected_sha256 = kMockProviderSha256}, &ops) ==
            ProviderStatus::kInvalidPath &&
        st.load_calls == 0U;
    const ProviderLoadRequest no_auth_req{
        .dll_path = L"C:\\mock\\provider.dll",
        .expected_sha256 = kMockProviderSha256,
        .require_authenticode = false,
    };
    const bool pin_ok = host.load_library({.dll_path = L"C:\\mock\\provider.dll", .expected_sha256 = "bad"}, &ops) ==
                            ProviderStatus::kVerificationFailed &&
                        host.load_library(no_auth_req, &ops) == ProviderStatus::kVerificationFailed &&
                        st.load_calls == 0U;
    // Default loader ops (custom_ops == nullptr) must fail closed without loading any vendor DLL.
    const ProviderLoadRequest sys_req{
        .dll_path = L"C:\\Windows\\System32\\kernel32.dll",
        .expected_sha256 = kMockProviderSha256,
        .require_authenticode = true,
    };
    const bool default_fail_closed =
        host.load_library(sys_req) == ProviderStatus::kVerificationFailed && !host.library_loaded();
    return path_ok && pin_ok && default_fail_closed;
}

bool check_upscale_provider_rejections(const tgwv2::gfx::ProviderLoaderOps& ops) {
    using namespace tgwv2::gfx;
    if (!check_upscale_provider_path_and_pin_rejections(ops)) {
        return false;
    }
    auto& st = mock_provider_state();
    UpscalerProviderHost host{};
    const ProviderLoadRequest valid_req{
        .dll_path = L"C:\\mock\\provider.dll",
        .expected_sha256 = kMockProviderSha256,
        .require_authenticode = true,
    };
    st = {.file_attrs = INVALID_FILE_ATTRIBUTES};
    const bool absent_ok =
        host.load_library(valid_req, &ops) == ProviderStatus::kAbsent && !host.is_ready() && st.load_calls == 0U;
    st = {.file_attrs = FILE_ATTRIBUTE_REPARSE_POINT};
    const bool reparse_ok = host.load_library(valid_req, &ops) == ProviderStatus::kInvalidPath && st.load_calls == 0U;
    st = {.file_attrs = FILE_ATTRIBUTE_NORMAL, .sha256_ok = false};
    const bool sha_fail_ok =
        host.load_library(valid_req, &ops) == ProviderStatus::kVerificationFailed && st.load_calls == 0U;
    st = {.file_attrs = FILE_ATTRIBUTE_NORMAL, .authenticode_ok = false};
    const bool sig_fail_ok =
        host.load_library(valid_req, &ops) == ProviderStatus::kVerificationFailed && st.load_calls == 0U;
    st = {.file_attrs = FILE_ATTRIBUTE_NORMAL, .load_ok = false};
    const bool load_fail_ok = host.load_library(valid_req, &ops) == ProviderStatus::kLoadFailed;
    st = {.file_attrs = FILE_ATTRIBUTE_NORMAL, .load_ok = true, .drop_dispatch_export = true};
    const bool missing_exp_ok =
        host.load_library(valid_req, &ops) == ProviderStatus::kMissingExports && st.free_calls == 1U;
    st = {.file_attrs = FILE_ATTRIBUTE_NORMAL, .load_ok = true, .create_rc = 1U};
    ComObject dummy_dev{};
    const ProviderContextConfig cfg{
        .device = &dummy_dev,
        .max_render_w = 1280U,
        .max_render_h = 720U,
        .display_w = 1920U,
        .display_h = 1080U,
        .enable_hdr = true,
    };
    const bool ctx_fail_ok = host.load_library(valid_req, &ops) == ProviderStatus::kLoaded && host.library_loaded() &&
                             !host.ensure_context(cfg) && host.status() == ProviderStatus::kContextFailed &&
                             !host.library_loaded() && st.free_calls == 1U;
    return absent_ok && reparse_ok && sha_fail_ok && sig_fail_ok && load_fail_ok && missing_exp_ok && ctx_fail_ok;
}

bool check_upscale_provider_lifecycle_and_mocks() {
    using namespace tgwv2::gfx;
    const ProviderLoaderOps ops{
        .get_file_attributes = &mock_get_attrs,
        .verify_sha256 = &mock_verify_sha256,
        .verify_authenticode = &mock_verify_authenticode,
        .load_library = &mock_load_lib,
        .get_proc_address = &mock_get_proc,
        .free_library = &mock_free_lib,
        .user = nullptr,
    };
    if (!check_upscale_provider_rejections(ops)) {
        static_cast<void>(std::fprintf(stderr, "FAIL: UpscalerProviderHost rejection checks\n"));
        return false;
    }
    auto& st = mock_provider_state();
    st = {.file_attrs = FILE_ATTRIBUTE_NORMAL, .load_ok = true};
    UpscalerProviderHost host{};
    ComObject dummy{};
    const ProviderLoadRequest valid_req{
        .dll_path = L"C:\\mock\\provider.dll",
        .expected_sha256 = kMockProviderSha256,
        .require_authenticode = true,
    };
    const ProviderContextConfig cfg{
        .device = &dummy,
        .max_render_w = 854U,
        .max_render_h = 480U,
        .display_w = 1280U,
        .display_h = 720U,
        .enable_hdr = true,
    };
    if (host.load_library(valid_req, &ops) != ProviderStatus::kLoaded || !host.library_loaded() ||
        !host.ensure_context(cfg) || !host.is_ready() || !host.require_reset() ||
        st.last_create_type != kInternalDescTypeCreateV1) {
        static_cast<void>(std::fprintf(stderr, "FAIL: UpscalerProviderHost mock init\n"));
        return false;
    }
    UpscaleFrameState fs{};
    fs.valid = true;
    fs.reset = false;
    fs.cb.near_far_params = {1.0F, 12000.0F, 0.08F, 1.0F};
    const ProviderDispatchArgs dargs{
        .cmd_list = &dummy,
        .frame_state = &fs,
        .color_in = &dummy,
        .depth_in = &dummy,
        .mv_in = &dummy,
        .reactive_in = &dummy,
        .color_out = &dummy,
        .render_w = 854U,
        .render_h = 480U,
        .frame_time_ms = 16.67F,
    };
    bool eff_reset0 = false;
    bool eff_reset1 = true;
    const bool f0_ok = host.dispatch(dargs, eff_reset0) && eff_reset0 && st.last_saw_reset && !host.require_reset() &&
                       st.last_dispatch_type == kInternalDescTypeDispatchV1;
    const bool f1_ok = host.dispatch(dargs, eff_reset1) && !eff_reset1 && !st.last_saw_reset;
    host.on_resize();
    bool eff_reset2 = false;
    const bool resize_ok = host.status() == ProviderStatus::kLoaded && host.library_loaded() && !host.is_ready() &&
                           host.require_reset() && host.ensure_context(cfg) && host.dispatch(dargs, eff_reset2) &&
                           eff_reset2 && st.last_saw_reset && host.forced_reset_count() == 2ULL &&
                           host.resize_reset_count() == 1ULL;
    host.deactivate_off();
    const bool off_ok = host.status() == ProviderStatus::kLoaded && host.library_loaded() && !host.is_ready() &&
                        host.require_reset() && host.ensure_context(cfg);
    st.dispatch_rc = 2U;
    bool eff_fault = false;
    const bool fault_ok =
        !host.dispatch(dargs, eff_fault) && host.status() == ProviderStatus::kFaulted && !host.ensure_context(cfg);
    host.shutdown();
    if (!f0_ok || !f1_ok || !resize_ok || !off_ok || !fault_ok || host.status() != ProviderStatus::kUnloaded ||
        host.library_loaded() || st.free_calls != 1U) {
        static_cast<void>(std::fprintf(stderr, "FAIL: UpscalerProviderHost lifecycle/reset/fault check\n"));
        return false;
    }
    return true;
}

bool verify_drop3b_off_and_neutral_frames() {
    auto& env = fake_env();
    // OFF mode: zero per-draw passive dir_light work (dir_light_draws stays 0, stock untouched, zero MIP bias).
    run_one_frame_opts({.do_postfx = true, .do_drop2 = false, .do_dir_light = true});
    const bool off_ok = env.last_applied_ps_ptr == env.stock_tcl_dxbc.data() && !env.last_applied_dirty &&
                        std::fabs(env.live_samplers[1].mip_lod_bias) < 1e-5F;
    // Neutral C active: 80eabb31 counted passively via single read with ZERO PSO swap and ZERO dirty write.
    env.bridge.master_enabled.store(1U);
    env.bridge.neutral_tonemap.store(1U);
    env.bridge.light_wb.store(1U);
    reinterpret_cast<void(__fastcall*)(void*)>(env.detours[2])(nullptr);
    apply_stock_ps(env.stock_dir_light_dxbc);
    const bool dir_not_swapped = env.last_applied_ps_ptr == env.stock_dir_light_dxbc.data() && !env.last_applied_dirty;
    apply_stock_ps(env.stock_dir_light_dxbc);
    reinterpret_cast<void(__fastcall*)(void*)>(env.detours[3])(nullptr);
    reinterpret_cast<void(__fastcall*)(void*, std::uint8_t)>(env.detours[6])(nullptr, 1U);
    return off_ok && dir_not_swapped;
}

bool check_drop3b_passive_dir_light_and_off_path(const char* dll_path, const ClientHostApi& host) {
    auto& env = fake_env();
    init_fake_image_and_state();
    env.logs.clear();
    env.bridge.master_enabled.store(0U);
    env.bridge.neutral_tonemap.store(0U);
    env.bridge.light_wb.store(0U);
    env.bridge.af16.store(0U);
    env.bridge.dx12_active.store(0U);
    env.bridge.faulted.store(0U);
    HMODULE mod = LoadLibraryA(dll_path);
    if (mod == nullptr) {
        static_cast<void>(std::fprintf(stderr, "FAIL: reload DLL for Drop 3B passive check failed\n"));
        return false;
    }
    auto* const arm_fn =
        reinterpret_cast<DWORD (*)(const ClientHostApi*, HookErr*)>(GetProcAddress(mod, "tgwv2_client_module_arm"));
    HookErr err = HookErr::kNone;
    env.spec_dir_light_md5 = "bad_hex";
    const bool bad_rejected = arm_fn != nullptr && arm_fn(&host, &err) == 0UL;
    env.spec_dir_light_md5 = kTestDirLightMd5Hex;
    const bool armed_ok =
        bad_rejected && arm_fn(&host, &err) == kExpectedHooks && err == HookErr::kNone && invoke_h01_1280x720() == 1U;
    if (!armed_ok) {
        static_cast<void>(FreeLibrary(mod));
        static_cast<void>(std::fprintf(stderr, "FAIL: Drop 3B passive dir_light arm/reject failed\n"));
        return false;
    }
    const bool frames_ok = verify_drop3b_off_and_neutral_frames();
    static_cast<void>(FreeLibrary(mod));
    constexpr std::array<const char*, 3> kNeedles = {
        "event=gfx_present_state state=0 look=off",
        "dir_light_draws=0",
        "dir_light_draws=2",
    };
    if (!frames_ok || !logs_contain_all(env.logs, kNeedles)) {
        static_cast<void>(std::fprintf(stderr, "FAIL: Drop 3B passive dir_light / OFF path check\n"));
        return false;
    }
    return true;
}

bool check_base_logs_and_unwired_guards(const std::string& logs) {
    constexpr std::array<const char*, 10> kBaseNeedles = {
        "event=gfx_dx12_init",
        "width=1280 height=720",
        "shaders=6",
        "event=gfx_rt_formats",
        "event=gfx_latch_cleared",
        "event=gfx_toggle from=0 to=1 look=c",
        "event=gfx_present_state state=1 look=c",
        "event=gfx_toggle from=1 to=2 look=b",
        "event=gfx_toggle from=2 to=0 look=off",
        "event=gfx_fault",
    };
    // Unwired Drop 3 upscaler/MV modules must NOT run or emit live runtime telemetry in TGWV2_ClientGraphics.dll.
    const bool no_unwired_upscaler =
        logs.find("mv_cs=") == std::string::npos && logs.find("upscaler=") == std::string::npos;
    if (!no_unwired_upscaler) {
        static_cast<void>(std::fprintf(stderr, "FAIL: unexpected unwired upscaler/MV telemetry in live DLL\n"));
    }
    return logs_contain_all(logs, kBaseNeedles) && no_unwired_upscaler;
}

std::uint16_t encode_f16_test(float x) {
    const auto bits = std::bit_cast<std::uint32_t>(x);
    const std::uint32_t sign = (bits >> 16U) & 0x8000U;
    const int exp = static_cast<int>((bits >> 23U) & 0xFFU) - 127 + 15;
    const std::uint32_t mant = (bits >> 13U) & 0x03FFU;
    if (exp <= 0) {
        return static_cast<std::uint16_t>(sign);
    }
    if (exp >= 31) {
        return static_cast<std::uint16_t>(sign | 0x7C00U);
    }
    return static_cast<std::uint16_t>(sign | (static_cast<std::uint32_t>(exp) << 10U) | mant);
}

void write_hdr_f16_px(unsigned char* dst, float luma) {
    const std::uint16_t h = encode_f16_test(luma);
    std::memcpy(dst, &h, 2U);
    std::memcpy(dst + 2U, &h, 2U);
    std::memcpy(dst + 4U, &h, 2U);
    std::uint16_t one = encode_f16_test(1.0F);
    std::memcpy(dst + 6U, &one, 2U);
}

bool check_d3d12_sdk_abi_crosscheck() {
    using namespace tgwv2::d3d12;
    static_assert(sizeof(TextureCopyLocation) == sizeof(D3D12_TEXTURE_COPY_LOCATION));
    static_assert(sizeof(PlacedSubresourceFootprint) == sizeof(D3D12_PLACED_SUBRESOURCE_FOOTPRINT));
    static_assert(sizeof(SubresourceFootprint) == sizeof(D3D12_SUBRESOURCE_FOOTPRINT));
    static_assert(sizeof(Box) == sizeof(D3D12_BOX));
    constexpr std::array<std::size_t, 24U> kSdkLayout = {
        kSlotDeviceCreateCommandAllocator,
        kSlotDeviceCreateCommandList,
        kSlotAllocatorReset,
        kSlotCmdClose,
        kSlotCmdReset,
        kSlotCmdCopyTextureRegion,
        kSlotCmdCopyResource,
        kSlotCmdSetDescriptorHeaps,
        kSlotQueueExecuteCommandLists,
        kSlotQueueSignal,
        kSlotFenceGetCompletedValue,
        pipeline_ps::kBlendEnable,
        pipeline_ps::kSrcBlend,
        pipeline_ps::kDestBlend,
        pipeline_ps::kBlendOp,
        pipeline_ps::kSrcBlendAlpha,
        pipeline_ps::kDestBlendAlpha,
        pipeline_ps::kBlendOpAlpha,
        pipeline_ps::kWriteMask,
        pipeline_ps::kNumRenderTargets,
        pipeline_ps::kRtvFormats,
        pipeline_ps::kSampleDesc,
        pipeline_ps::kMaxTargets,
        sizeof(SampleDesc),
    };
    const GUID sdk_alloc = __uuidof(ID3D12CommandAllocator);
    const GUID sdk_list = __uuidof(ID3D12GraphicsCommandList);
    const bool iids_ok = std::memcmp(&sdk_alloc, &kIidId3d12CommandAllocator, sizeof(GUID)) == 0 &&
                         std::memcmp(&sdk_list, &kIidId3d12GraphicsCommandList, sizeof(GUID)) == 0;
    const bool layout_ok = tgwv2_verify_d3d12_sdk_layout(kSdkLayout.data(), kSdkLayout.size()) == 1;
    if (!iids_ok || !layout_ok || !abi_layout_verified()) {
        static_cast<void>(std::fprintf(stderr, "FAIL: D3D12 SDK ABI cross-check failed\n"));
        return false;
    }
    return true;
}

struct SynthBandSpec {
    float depth = 0.05F;
    float mv_scale_x = 1.0F;
    float mv_scale_y = 1.0F;
    bool use_override_mv = false;
    float override_mv_px_x = 0.0F;
    float override_mv_px_y = 0.0F;
    bool add_particle = false;
    std::uint8_t u1_val = 0U;
    std::uint8_t u2_val = 0U;
};

struct PxPt {
    std::uint32_t x = 0U;
    std::uint32_t y = 0U;
};

struct MvPair {
    float x = 0.0F;
    float y = 0.0F;
};

MvPair calc_synth_pixel_mv(const tgwv2::gfx::ReadbackSampleMeta& meta, const SynthBandSpec& spec, PxPt pt) {
    if (spec.use_override_mv) {
        return {.x = spec.override_mv_px_x, .y = spec.override_mv_px_y};
    }
    const auto near_p = static_cast<double>(meta.near_z);
    const auto far_p = static_cast<double>(meta.far_z);
    const double vz = std::min(-static_cast<double>(spec.depth) * far_p, -near_p);
    const double ndc_z = std::clamp((far_p / (far_p - near_p)) * (1.0 + (near_p / vz)), 0.0, 1.0);
    const double u = (static_cast<double>(pt.x) + 0.5) / static_cast<double>(meta.width);
    const double v = (static_cast<double>(pt.y) + 0.5) / static_cast<double>(meta.height);
    const std::array<double, 4U> ndc = {(u * 2.0) - 1.0, 1.0 - (v * 2.0), ndc_z, 1.0};
    std::array<double, 4U> wh{};
    for (std::size_t c = 0U; c < 4U; ++c) {
        wh[c] = (ndc[0] * meta.curr_inv_view_proj_d[c]) + (ndc[1] * meta.curr_inv_view_proj_d[4U + c]) +
                (ndc[2] * meta.curr_inv_view_proj_d[8U + c]) + (ndc[3] * meta.curr_inv_view_proj_d[12U + c]);
    }
    const std::array<double, 4U> wp = {wh[0] / wh[3], wh[1] / wh[3], wh[2] / wh[3], 1.0};
    std::array<double, 4U> pc{};
    for (std::size_t c = 0U; c < 4U; ++c) {
        pc[c] = (wp[0] * meta.prev_view_proj_d[c]) + (wp[1] * meta.prev_view_proj_d[4U + c]) +
                (wp[2] * meta.prev_view_proj_d[8U + c]) + (wp[3] * meta.prev_view_proj_d[12U + c]);
    }
    const double pu = ((pc[0] / pc[3]) * 0.5) + 0.5;
    const double pv = 0.5 - ((pc[1] / pc[3]) * 0.5);
    return {
        .x = static_cast<float>((pu - u) * static_cast<double>(meta.width)) * spec.mv_scale_x,
        .y = static_cast<float>((pv - v) * static_cast<double>(meta.height)) * spec.mv_scale_y,
    };
}

float synth_tex_luma(float x, float y) {
    return 0.35F + (0.25F * std::sin(x * 0.28F)) + (0.20F * std::cos(y * 0.31F));
}

void fill_synth_halo(unsigned char* band_base, const tgwv2::gfx::RoiRect& roi, MvPair shift) {
    using namespace tgwv2::gfx;
    for (std::uint32_t hy = 0U; hy < kMvProofHaloH; ++hy) {
        const auto row_off = static_cast<std::size_t>(hy) * kRbHaloPitch8B;
        for (std::uint32_t hx = 0U; hx < kMvProofHaloW; ++hx) {
            const auto sx = static_cast<float>(roi.halo_x + hx);
            const auto sy = static_cast<float>(roi.halo_y + hy);
            write_hdr_f16_px(band_base + kRbOffPrevHdr + row_off + (static_cast<std::size_t>(hx) * 8U),
                             synth_tex_luma(sx - shift.x, sy - shift.y));
        }
    }
}

void fill_synth_band(unsigned char* band_base, const tgwv2::gfx::ReadbackSampleMeta& meta, bool is_near,
                     const SynthBandSpec& spec) {
    using namespace tgwv2::gfx;
    const RoiRect roi = compute_band_roi(meta.width, meta.height, is_near);
    const MvPair center_mv = calc_synth_pixel_mv(meta, spec, {.x = roi.x + (roi.w / 2U), .y = roi.y + (roi.h / 2U)});
    fill_synth_halo(band_base, roi, center_mv);
    for (std::uint32_t ly = 0U; ly < kMvProofRoiH; ++ly) {
        const auto off4 = static_cast<std::size_t>(ly) * kRbPitch4B;
        const auto off1 = static_cast<std::size_t>(ly) * kRbPitch1B;
        const auto off8 = static_cast<std::size_t>(ly) * kRbPitch8B;
        for (std::uint32_t lx = 0U; lx < kMvProofRoiW; ++lx) {
            const MvPair mv = calc_synth_pixel_mv(meta, spec, {.x = roi.x + lx, .y = roi.y + ly});
            std::memcpy(band_base + kRbOffDepth + off4 + (static_cast<std::size_t>(lx) * 4U), &spec.depth, 4U);
            const std::uint16_t hu = encode_f16_test(mv.x / static_cast<float>(meta.width));
            const std::uint16_t hv = encode_f16_test(mv.y / static_cast<float>(meta.height));
            unsigned char* mv_p = band_base + kRbOffMv + off4 + (static_cast<std::size_t>(lx) * 4U);
            std::memcpy(mv_p, &hu, 2U);
            std::memcpy(mv_p + 2U, &hv, 2U);
            band_base[kRbOffU1 + off1 + lx] = spec.u1_val;
            band_base[kRbOffU2 + off1 + lx] = spec.u2_val;
            const float l_base = synth_tex_luma(static_cast<float>(roi.x + lx), static_cast<float>(roi.y + ly));
            const float l_post = (spec.add_particle && lx < 8U && ly < 8U) ? (l_base + 0.6F) : l_base;
            write_hdr_f16_px(band_base + kRbOffPreHdr + off8 + (static_cast<std::size_t>(lx) * 8U), l_base);
            write_hdr_f16_px(band_base + kRbOffPostHdr + off8 + (static_cast<std::size_t>(lx) * 8U), l_post);
        }
    }
}

tgwv2::gfx::ReadbackSampleMeta make_pan_meta(const tgwv2::gfx::UpscaleFrameState& fs, tgwv2::gfx::MvProofCandidate cand,
                                             bool pre_hdr) {
    return {
        .candidate = cand,
        .frame = 10ULL,
        .prev_cam_frame = 9ULL,
        .prev_hdr_frame = 9ULL,
        .has_prev_cam = true,
        .has_prev_hdr = true,
        .adjacent_history = true,
        .epoch = 1U,
        .burst_id = 1U,
        .gap_count = 0U,
        .capture_utc_ms = 1700000000000ULL,
        .width = 1280U,
        .height = 720U,
        .depth_fmt = 41U,
        .hdr_fmt = 10U,
        .reset = fs.reset,
        .reset_reason = fs.reset_reason,
        .delta_eye_u = fs.delta_eye_u,
        .fwd_dot = fs.fwd_dot,
        .view_max_delta = fs.view_max_delta,
        .proj_max_delta = fs.proj_max_delta,
        .near_z = 1.0F,
        .far_z = 12000.0F,
        .pre_hdr = pre_hdr,
        .curr_inv_view_proj_d = fs.curr_inv_view_proj_d,
        .prev_view_proj_d = fs.prev_view_proj_d,
    };
}

bool check_proof_decimal_fields() {
    using namespace tgwv2::gfx;
    ReadbackSampleMeta meta{};
    meta.delta_eye_u = 0.99999F;
    meta.fwd_dot = -0.03125F;
    meta.view_max_delta = std::numeric_limits<float>::infinity();
    ReadbackAnalysis res{};
    res.depth_p10 = 0.004F;
    res.mv_max_px = std::numeric_limits<float>::max();
    res.has_mv_compare = true;
    res.parallax_ratio = std::numeric_limits<float>::quiet_NaN();
    res.mv_cpu_x = -12.125F;
    res.mv_cpu_y = std::numeric_limits<float>::quiet_NaN();
    std::array<char, 1280> buf{};
    const std::size_t len = format_mv_proof_event(buf.data(), buf.size(), meta, res);
    const std::string_view line(buf.data(), len);
    return line.find("delta_eye_u=1.0000 fwd_dot=-0.031250 view_max_delta=nonfinite ") != std::string_view::npos &&
           line.find("depth_p10=0.00400 ") != std::string_view::npos &&
           line.find("parallax_ratio=na ") != std::string_view::npos &&
           line.find("mv_max_px=range mv_cpu_x=-12.1250 mv_cpu_y=nonfinite ") != std::string_view::npos;
}

bool check_mv_proof_worst_case_format(const tgwv2::gfx::ReadbackSampleMeta& base_meta,
                                      const tgwv2::gfx::ReadbackAnalysis& base_res) {
    using namespace tgwv2::gfx;
    ReadbackSampleMeta meta_wc = base_meta;
    meta_wc.frame = 999999999999ULL;
    meta_wc.prev_cam_frame = 999999999998ULL;
    meta_wc.prev_hdr_frame = 999999999998ULL;
    meta_wc.epoch = 999999U;
    meta_wc.burst_id = 999999U;
    meta_wc.gap_count = 999999U;
    meta_wc.capture_utc_ms = 1999999999999ULL;
    meta_wc.reset_reason = CameraResetReason::kInvalidFwd;
    meta_wc.delta_eye_u = 123456.7891F;
    meta_wc.view_max_delta = 12345.6789F;
    meta_wc.proj_max_delta = 12345.6789F;
    ReadbackAnalysis a_wc = base_res;
    a_wc.trigger = MvProofTrigger::kPanSubthreshold;
    a_wc.y_sign = YSignStatus::kNotExercised;
    a_wc.warp_status = WarpStatus::kInconclusiveOobOrEmpty;
    a_wc.u1_status = U1Status::kNotExercisedNoParticles;
    a_wc.mv_p50_px = 1234.5678F;
    a_wc.mv_p99_px = 1234.5678F;
    a_wc.mv_max_px = 1234.5678F;
    a_wc.mv_cpu_x = -1234.5678F;
    a_wc.mv_cpu_y = -1234.5678F;
    a_wc.mv_gpu_x = -1234.5678F;
    a_wc.mv_gpu_y = -1234.5678F;
    a_wc.mv_err_px = 1234.5678F;
    a_wc.near_band.mv_err_px = 1234.5678F;
    a_wc.far_band.mv_err_px = 1234.5678F;
    a_wc.near_band.err_base = 1234.5678F;
    a_wc.near_band.err_warp = 1234.5678F;
    a_wc.far_band.err_base = 1234.5678F;
    a_wc.far_band.err_warp = 1234.5678F;
    a_wc.parallax_ratio = 1234.5678F;
    std::array<char, 1280> fmt_buf{};
    const std::size_t wc_len = format_mv_proof_event(fmt_buf.data(), fmt_buf.size(), meta_wc, a_wc);
    std::array<char, 1536> framed_buf{};
    const std::size_t framed_len =
        (wc_len > 0U) ? tgwv2::format_utc_log_line(framed_buf, {fmt_buf.data(), wc_len}) : 0U;
    return wc_len > 900U && wc_len < fmt_buf.size() && framed_len > wc_len && framed_len < framed_buf.size();
}

bool check_mv_proof_analyzer_pan_and_u1(unsigned char* rb, const tgwv2::gfx::UpscaleFrameState& fs_pan) {
    using namespace tgwv2::gfx;
    static ReadbackScratch scratch{};
    const ReadbackSampleMeta meta_pan = make_pan_meta(fs_pan, MvProofCandidate::kMove, true);
    fill_synth_band(rb, meta_pan, true, {.depth = 0.04F, .add_particle = true, .u1_val = 120U, .u2_val = 60U});
    fill_synth_band(rb + kRbBandBytes, meta_pan, false,
                    {.depth = 0.12F, .add_particle = false, .u1_val = 0U, .u2_val = 0U});
    const ReadbackAnalysis a_pan = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_pan, scratch);
    const bool pan_ok = a_pan.trigger == MvProofTrigger::kPan && a_pan.mv_nan == 0U && a_pan.depth_nan == 0U &&
                        a_pan.mv_dot_sign == 1 && a_pan.mv_err_px < 0.15F && a_pan.y_sign == YSignStatus::kOk &&
                        a_pan.warp_status == WarpStatus::kOk && a_pan.has_parallax && a_pan.parallax_ratio > 1.5F &&
                        a_pan.u1_status == U1Status::kObserved && a_pan.hdr_diff_px > 0U && a_pan.hdr_diff_u1_px > 0U;
    std::array<char, 1280> fmt_buf{};
    const std::size_t fmt_len = format_mv_proof_event(fmt_buf.data(), fmt_buf.size(), meta_pan, a_pan);
    const std::string_view line(fmt_buf.data(), fmt_len);
    const bool fmt_ok = fmt_len > 100U && line.find("event=gfx_mv_proof trigger=pan ") != std::string_view::npos &&
                        line.find("depth_units=norm_linear_01") != std::string_view::npos &&
                        line.find("u1_status=observed") != std::string_view::npos &&
                        check_mv_proof_worst_case_format(meta_pan, a_pan);
    // Broken all-zero u1 mask with HDR diff MUST report changed_uncorrelated (never not_exercised_no_particles).
    fill_synth_band(rb, meta_pan, true, {.depth = 0.04F, .add_particle = true, .u1_val = 0U, .u2_val = 0U});
    const ReadbackAnalysis a_uncorr = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_pan, scratch);
    // Missing H13 (pre_hdr=0) MUST emit pre_hdr_unavailable while MV/warp stay operational.
    const ReadbackSampleMeta meta_no_pre = make_pan_meta(fs_pan, MvProofCandidate::kMove, false);
    const ReadbackAnalysis a_nopre = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_no_pre, scratch);
    // Reversed depth (1 - d) & hyperbolic depth negative controls must fail mv_err_px.
    fill_synth_band(rb, meta_pan, true, {.depth = 0.04F});
    fill_synth_band(rb + kRbBandBytes, meta_pan, false, {.depth = 0.12F});
    for (std::uint32_t ly = 0U; ly < kMvProofRoiH; ++ly) {
        for (std::uint32_t lx = 0U; lx < kMvProofRoiW; ++lx) {
            const float rev_d = 1.0F - 0.04F;
            const auto cell_off = (static_cast<std::size_t>(ly) * kRbPitch4B) + (static_cast<std::size_t>(lx) * 4U);
            std::memcpy(rb + kRbOffDepth + cell_off, &rev_d, 4U);
        }
    }
    const ReadbackAnalysis a_rev = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_pan, scratch);
    for (std::uint32_t ly = 0U; ly < kMvProofRoiH; ++ly) {
        for (std::uint32_t lx = 0U; lx < kMvProofRoiW; ++lx) {
            const float hyp_d = 0.99F;
            const auto cell_off = (static_cast<std::size_t>(ly) * kRbPitch4B) + (static_cast<std::size_t>(lx) * 4U);
            std::memcpy(rb + kRbOffDepth + cell_off, &hyp_d, 4U);
        }
    }
    const ReadbackAnalysis a_hyp = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_pan, scratch);
    return pan_ok && fmt_ok && a_uncorr.u1_status == U1Status::kChangedUncorrelated && a_uncorr.hdr_diff_px > 0U &&
           a_uncorr.hdr_diff_u1_px == 0U && a_nopre.u1_status == U1Status::kPreHdrUnavailable &&
           a_nopre.warp_status == WarpStatus::kOk && a_rev.mv_err_px > 2.0F && a_hyp.mv_err_px > 2.0F;
}

bool check_mv_proof_analyzer_edge_triggers(unsigned char* rb, const tgwv2::gfx::UpscaleFrameState& fs_pan,
                                           const tgwv2::gfx::UpscaleFrameState& fs_sub) {
    using namespace tgwv2::gfx;
    static ReadbackScratch scratch{};
    // Subthreshold pan (<2.0 px) -> pan_subthreshold.
    const ReadbackSampleMeta meta_sub = make_pan_meta(fs_sub, MvProofCandidate::kMove, true);
    fill_synth_band(rb, meta_sub, true, {.depth = 0.04F});
    fill_synth_band(rb + kRbBandBytes, meta_sub, false, {.depth = 0.12F});
    const ReadbackAnalysis a_sub = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_sub, scratch);
    // Empty sky band -> pan_unknown + inconclusive_oob_or_empty.
    const ReadbackSampleMeta meta_pan = make_pan_meta(fs_pan, MvProofCandidate::kMove, true);
    fill_synth_band(rb, meta_pan, true, {.depth = 1.0F});
    fill_synth_band(rb + kRbBandBytes, meta_pan, false, {.depth = 0.12F});
    const ReadbackAnalysis a_empty = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_pan, scratch);
    // Halo OOB (>64px displacement) -> inconclusive_oob_or_empty.
    fill_synth_band(rb, meta_pan, true, {.depth = 0.04F, .use_override_mv = true, .override_mv_px_x = 80.0F});
    fill_synth_band(rb + kRbBandBytes, meta_pan, false, {.depth = 0.12F});
    const ReadbackAnalysis a_oob = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_pan, scratch);
    // recover_pan requires adjacent_history==true; non-adjacent recovers as kRecover only (Prep2 15073).
    ReadbackSampleMeta meta_rec = make_pan_meta(fs_pan, MvProofCandidate::kRecover, true);
    fill_synth_band(rb, meta_rec, true, {.depth = 0.04F});
    fill_synth_band(rb + kRbBandBytes, meta_rec, false, {.depth = 0.12F});
    const ReadbackAnalysis a_rec_pan = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_rec, scratch);
    meta_rec.adjacent_history = false;
    const ReadbackAnalysis a_rec_nonadj = analyze_mv_proof_readback(rb, kRbTotalBytes, meta_rec, scratch);
    return a_sub.trigger == MvProofTrigger::kPanSubthreshold && a_sub.u1_status == U1Status::kNotExercisedNoParticles &&
           a_empty.trigger == MvProofTrigger::kPanUnknown &&
           a_empty.warp_status == WarpStatus::kInconclusiveOobOrEmpty &&
           a_oob.warp_status == WarpStatus::kInconclusiveOobOrEmpty &&
           a_rec_pan.trigger == MvProofTrigger::kRecoverPan && a_rec_nonadj.trigger == MvProofTrigger::kRecover;
}

bool check_mv_proof_analyzer_fixtures() {
    using namespace tgwv2::gfx;
    static std::array<unsigned char, static_cast<std::size_t>(kRbTotalBytes)> rb{};
    const Mat4 persp = make_rh_persp({});
    UpscaleCameraTracker tr{};
    CameraFrameInput in = make_quality_cam_input({
        .view = make_translation_view(0.0F, 0.0F, 0.0F),
        .proj = persp,
        .eye = {0.0F, 0.0F, 0.0F},
        .fwd = {0.0F, 0.0F, -1.0F},
    });
    in.mode = UpscaleMode::kOff;
    in.display_w = 1280U;
    in.display_h = 720U;
    UpscaleFrameState fs0{};
    UpscaleFrameState fs_pan{};
    UpscaleFrameState fs_sub{};
    if (!tr.begin_scene_camera(in, fs0) || fs0.reset_reason != CameraResetReason::kInit) {
        return false;
    }
    in.eye_pos = {14.0F, -6.0F, 0.0F};
    in.view = make_translation_view(14.0F, -6.0F, 0.0F);
    if (!tr.begin_scene_camera(in, fs_pan) || fs_pan.reset || fs_pan.reset_reason != CameraResetReason::kNone) {
        return false;
    }
    in.eye_pos = {14.15F, -6.0F, 0.0F};
    in.view = make_translation_view(14.15F, -6.0F, 0.0F);
    if (!tr.begin_scene_camera(in, fs_sub) || fs_sub.reset) {
        return false;
    }
    // Reject auxiliary short-far perspective camera (far_z=100 < 500).
    CameraFrameInput aux = in;
    aux.far_z = 100.0F;
    aux.proj = make_rh_persp({.far_z = 100.0F});
    UpscaleFrameState fs_aux{};
    if (tr.begin_scene_camera(aux, fs_aux)) {
        return false;
    }
    if (!check_proof_decimal_fields() || !check_mv_proof_analyzer_pan_and_u1(rb.data(), fs_pan) ||
        !check_mv_proof_analyzer_edge_triggers(rb.data(), fs_pan, fs_sub)) {
        static_cast<void>(std::fprintf(stderr, "FAIL: MvProof analyzer fixtures failed\n"));
        return false;
    }
    return true;
}

struct MockMvGpuState {
    ComObject device{};
    ComObject queue{};
    ComObject main_cmd{};
    ComObject priv_cmd{};
    ComObject fence{};
    ComObject heap{};
    ComObject root_sig{};
    ComObject pso{};
    ComObject hdr_rt{};
    ComObject depth_rt{};
    std::array<ComObject, 128> alloc_objs{};
    std::size_t alloc_next = 0U;
    std::array<unsigned char, 256> cb_mem{};
    std::uint64_t completed_fence = 0ULL;
    std::uint64_t last_signaled = 0ULL;
    HRESULT removed_reason = S_OK;
    bool fail_signal = false;
    bool fail_cmd_reset = false;
    bool fail_create_fence = false;
    std::uint32_t rt_width = 1280U;
    std::uint32_t depth_fmt = 41U;
    std::uint32_t hdr_fmt = 10U;
    std::uint32_t last_depth_rb_fp_fmt = 0U;
    std::uint32_t cmd_close_calls = 0U;
    std::uint32_t cmd_reset_calls = 0U;
    std::uint32_t first_close_before_reset = 0U;
    std::uint32_t copy_region_calls = 0U;
    std::uint32_t copy_res_calls = 0U;
    std::uint32_t main_barriers = 0U;
    std::uint32_t priv_barriers = 0U;
    std::uint32_t srv_writes = 0U;
    std::uint32_t releases = 0U;
    std::uint32_t addrefs = 0U;
    std::array<std::uint32_t, 3> alloc_reset_count{};
    std::array<const ComObject*, 3> slot_alloc_ptrs{};
    std::size_t slot_alloc_n = 0U;
    std::string logs;
};

MockMvGpuState& mock_mv_gpu() {
    static MockMvGpuState s{};
    return s;
}

ComObject* mock_mv_alloc_obj() {
    auto& g = mock_mv_gpu();
    ComObject* o = &g.alloc_objs[g.alloc_next % g.alloc_objs.size()];
    g.alloc_next += 1U;
    return o;
}

ULONG WINAPI mmv_addref(ComObject* /*o*/) {
    mock_mv_gpu().addrefs += 1U;
    return 2UL;
}
ULONG WINAPI mmv_release(ComObject* /*o*/) {
    mock_mv_gpu().releases += 1U;
    return 0UL;
}
HRESULT WINAPI mmv_alloc_reset(const ComObject* a);

const void* const* mmv_alloc_vtbl() {
    static const std::array<const void*, 12> k_alloc_v = [] {
        std::array<const void*, 12> v{};
        v[2] = reinterpret_cast<const void*>(&mmv_release);
        v[8] = reinterpret_cast<const void*>(&mmv_alloc_reset);
        return v;
    }();
    return k_alloc_v.data();
}

HRESULT WINAPI mmv_create_alloc(const ComObject* /*d*/, std::uint32_t /*t*/, const tgwv2::d3d12::Guid* /*i*/,
                                void** out) {
    auto& g = mock_mv_gpu();
    ComObject* o = mock_mv_alloc_obj();
    o->vtbl = mmv_alloc_vtbl();
    if (g.slot_alloc_n < 3U) {
        g.slot_alloc_ptrs[g.slot_alloc_n++] = o;
    }
    *out = o;
    return S_OK;
}
HRESULT WINAPI mmv_create_pso(const ComObject* /*d*/, const tgwv2::d3d12::ComputePipelineStateDesc* /*p*/,
                              const tgwv2::d3d12::Guid* /*i*/, void** out) {
    *out = &mock_mv_gpu().pso;
    return S_OK;
}
template <typename... Args> HRESULT WINAPI mmv_create_cmd(Args... args) {
    void** const out = last_out_ptr(args...);
    *out = &mock_mv_gpu().priv_cmd;
    return S_OK;
}
HRESULT WINAPI mmv_create_heap(const ComObject* /*d*/, const tgwv2::d3d12::DescriptorHeapDesc* /*hd*/,
                               const tgwv2::d3d12::Guid* /*i*/, void** out) {
    *out = &mock_mv_gpu().heap;
    return S_OK;
}
std::uint32_t WINAPI mmv_desc_inc(const ComObject* /*d*/, std::uint32_t /*t*/) {
    return 32U;
}
template <typename... Args> HRESULT WINAPI mmv_create_rs(Args... args) {
    void** const out = last_out_ptr(args...);
    *out = &mock_mv_gpu().root_sig;
    return S_OK;
}
void WINAPI mmv_create_srv(const ComObject* /*d*/, const ComObject* /*r*/,
                           const tgwv2::d3d12::ShaderResourceViewDesc* /*s*/, CpuDescriptorHandle /*h*/) {
    mock_mv_gpu().srv_writes += 1U;
}
void WINAPI mmv_create_uav(const ComObject* /*d*/, const ComObject* /*r*/, const ComObject* /*c*/,
                           const tgwv2::d3d12::UnorderedAccessViewDesc* /*u*/, CpuDescriptorHandle /*h*/) {
}
template <typename... Args> HRESULT WINAPI mmv_create_res(Args... args) {
    void** const out = last_out_ptr(args...);
    *out = mock_mv_alloc_obj();
    return S_OK;
}
HRESULT WINAPI mmv_create_fence(const ComObject* /*d*/, std::uint64_t /*v*/, std::uint32_t /*f*/,
                                const tgwv2::d3d12::Guid* /*i*/, void** out) {
    if (mock_mv_gpu().fail_create_fence) {
        *out = nullptr;
        return E_FAIL;
    }
    *out = &mock_mv_gpu().fence;
    return S_OK;
}
HRESULT WINAPI mmv_removed_reason(const ComObject* /*d*/) {
    return mock_mv_gpu().removed_reason;
}
HRESULT WINAPI mmv_alloc_reset(const ComObject* a) {
    auto& g = mock_mv_gpu();
    for (std::size_t i = 0U; i < 3U; ++i) {
        if (g.slot_alloc_ptrs[i] == a) {
            g.alloc_reset_count[i] += 1U;
        }
    }
    return S_OK;
}
HRESULT WINAPI mmv_cmd_close(const ComObject* /*c*/) {
    auto& g = mock_mv_gpu();
    if (g.cmd_reset_calls == 0U) {
        g.first_close_before_reset += 1U;
    }
    g.cmd_close_calls += 1U;
    return S_OK;
}
HRESULT WINAPI mmv_cmd_reset(const ComObject* /*c*/, const ComObject* /*a*/, const ComObject* /*p*/) {
    auto& g = mock_mv_gpu();
    g.cmd_reset_calls += 1U;
    return g.fail_cmd_reset ? E_FAIL : S_OK;
}
void WINAPI mmv_cmd_dispatch(const ComObject* /*c*/, std::uint32_t /*x*/, std::uint32_t /*y*/, std::uint32_t /*z*/) {
}
template <typename... Args>
void WINAPI mmv_cmd_copy_region(const ComObject* /*c*/, const tgwv2::d3d12::TextureCopyLocation* dst,
                                Args... /*args*/) {
    auto& g = mock_mv_gpu();
    g.copy_region_calls += 1U;
    if (dst != nullptr && dst->type == tgwv2::d3d12::kTextureCopyTypePlacedFootprint) {
        tgwv2::d3d12::PlacedSubresourceFootprint fp{};
        std::memcpy(&fp, dst->payload.data(), sizeof(fp));
        if (fp.offset == tgwv2::gfx::kRbOffDepth && fp.footprint.width == tgwv2::gfx::kMvProofRoiW) {
            g.last_depth_rb_fp_fmt = fp.footprint.format;
        }
    }
}
void WINAPI mmv_cmd_copy_res(const ComObject* /*c*/, const ComObject* /*d*/, const ComObject* /*s*/) {
    mock_mv_gpu().copy_res_calls += 1U;
}
void WINAPI mmv_cmd_noop_ptr(const ComObject* /*c*/, const ComObject* /*p*/) {
}
void WINAPI mmv_cmd_barriers(const ComObject* c, std::uint32_t n, const tgwv2::d3d12::ResourceBarrier* /*b*/) {
    auto& g = mock_mv_gpu();
    if (c == &g.main_cmd) {
        g.main_barriers += n;
    } else {
        g.priv_barriers += n;
    }
}
void WINAPI mmv_cmd_set_heaps(const ComObject* /*c*/, std::uint32_t /*n*/, const ComObject* const* /*h*/) {
}
void WINAPI mmv_cmd_set_table(const ComObject* /*c*/, std::uint32_t /*i*/, tgwv2::d3d12::GpuDescriptorHandle /*h*/) {
}
void WINAPI mmv_cmd_set_cbv(const ComObject* /*c*/, std::uint32_t /*i*/, std::uint64_t /*va*/) {
}
void WINAPI mmv_exec(const ComObject* /*q*/, std::uint32_t /*n*/, const ComObject* const* /*l*/) {
}
HRESULT WINAPI mmv_signal(const ComObject* /*q*/, const ComObject* /*f*/, std::uint64_t v) {
    auto& g = mock_mv_gpu();
    if (g.fail_signal) {
        return E_FAIL;
    }
    g.last_signaled = v;
    return S_OK;
}
std::uint64_t WINAPI mmv_completed(const ComObject* /*f*/) {
    return mock_mv_gpu().completed_fence;
}
CpuDescriptorHandle* WINAPI mmv_heap_cpu(const ComObject* /*h*/, CpuDescriptorHandle* out) {
    *out = {.ptr = 0x500000U};
    return out;
}
tgwv2::d3d12::GpuDescriptorHandle* WINAPI mmv_heap_gpu(const ComObject* /*h*/, tgwv2::d3d12::GpuDescriptorHandle* out) {
    *out = {.ptr = 0x600000ULL};
    return out;
}
HRESULT WINAPI mmv_map(const ComObject* /*r*/, std::uint32_t /*s*/, const tgwv2::d3d12::Range* /*rng*/, void** out) {
    static std::array<unsigned char, static_cast<std::size_t>(tgwv2::gfx::kRbTotalBytes)> dummy_rb{};
    *out = dummy_rb.data();
    return S_OK;
}
void WINAPI mmv_unmap(const ComObject* /*r*/, std::uint32_t /*s*/, const tgwv2::d3d12::Range* /*rng*/) {
}
ResourceDesc* WINAPI mmv_get_desc(const ComObject* r, ResourceDesc* out) {
    const auto& g = mock_mv_gpu();
    const std::uint32_t fmt = (r == &g.depth_rt) ? g.depth_fmt : g.hdr_fmt;
    *out = {.width = g.rt_width, .height = 720U, .format = fmt};
    return out;
}
std::uint64_t WINAPI mmv_gpu_va(const ComObject* /*r*/) {
    return 0x700000ULL;
}
bool mmv_serialize_rs(void* /*u*/, tgwv2::gfx::RootSigBlob& out) {
    static constexpr std::array<unsigned char, 8> kBlob = {1U, 2U, 3U, 4U, 5U, 6U, 7U, 8U};
    out = {.data = kBlob.data(), .size = kBlob.size(), .owner = nullptr};
    return true;
}
void mmv_log_sink(void* /*u*/, std::string_view line) {
    mock_mv_gpu().logs.append(line);
    mock_mv_gpu().logs.push_back('\n');
}

tgwv2::gfx::EmbeddedDxbc make_mock_dxbc() {
    static std::array<unsigned char, 40> blob{};
    std::memcpy(blob.data(), "DXBC", 4U);
    const auto sz = static_cast<std::uint32_t>(blob.size());
    std::memcpy(blob.data() + 24U, &sz, sizeof(sz));
    return {.data = blob.data(), .size = blob.size()};
}

const void* const* mmv_dev_vtbl() {
    using CreateCmdFn = HRESULT(WINAPI*)(const ComObject*, std::uint32_t, std::uint32_t, const ComObject*,
                                         const ComObject*, const tgwv2::d3d12::Guid*, void**);
    using CreateRsFn =
        HRESULT(WINAPI*)(const ComObject*, std::uint32_t, const void*, std::size_t, const tgwv2::d3d12::Guid*, void**);
    using CreateResFn =
        HRESULT(WINAPI*)(const ComObject*, const tgwv2::d3d12::HeapProperties*, std::uint32_t, const ResourceDesc*,
                         std::uint32_t, const void*, const tgwv2::d3d12::Guid*, void**);
    CreateCmdFn cmd_fn = &mmv_create_cmd<const ComObject*, std::uint32_t, std::uint32_t, const ComObject*,
                                         const ComObject*, const tgwv2::d3d12::Guid*, void**>;
    CreateRsFn rs_fn =
        &mmv_create_rs<const ComObject*, std::uint32_t, const void*, std::size_t, const tgwv2::d3d12::Guid*, void**>;
    CreateResFn cr_fn =
        &mmv_create_res<const ComObject*, const tgwv2::d3d12::HeapProperties*, std::uint32_t, const ResourceDesc*,
                        std::uint32_t, const void*, const tgwv2::d3d12::Guid*, void**>;
    static std::array<const void*, 44> v{};
    v[0] = reinterpret_cast<const void*>(&fake_qi_fail);
    v[1] = reinterpret_cast<const void*>(&mmv_addref);
    v[2] = reinterpret_cast<const void*>(&mmv_release);
    v[9] = reinterpret_cast<const void*>(&mmv_create_alloc);
    v[11] = reinterpret_cast<const void*>(&mmv_create_pso);
    v[12] = reinterpret_cast<const void*>(cmd_fn);
    v[14] = reinterpret_cast<const void*>(&mmv_create_heap);
    v[15] = reinterpret_cast<const void*>(&mmv_desc_inc);
    v[16] = reinterpret_cast<const void*>(rs_fn);
    v[18] = reinterpret_cast<const void*>(&mmv_create_srv);
    v[19] = reinterpret_cast<const void*>(&mmv_create_uav);
    v[22] = reinterpret_cast<const void*>(&fake_create_sampler);
    v[27] = reinterpret_cast<const void*>(cr_fn);
    v[36] = reinterpret_cast<const void*>(&mmv_create_fence);
    v[37] = reinterpret_cast<const void*>(&mmv_removed_reason);
    return v.data();
}

const void* const* mmv_cmd_vtbl() {
    using CopyRegFn =
        void(WINAPI*)(const ComObject*, const tgwv2::d3d12::TextureCopyLocation*, std::uint32_t, std::uint32_t,
                      std::uint32_t, const tgwv2::d3d12::TextureCopyLocation*, const tgwv2::d3d12::Box*);
    CopyRegFn reg_fn = &mmv_cmd_copy_region<std::uint32_t, std::uint32_t, std::uint32_t,
                                            const tgwv2::d3d12::TextureCopyLocation*, const tgwv2::d3d12::Box*>;
    static std::array<const void*, 40> v{};
    v[2] = reinterpret_cast<const void*>(&mmv_release);
    v[9] = reinterpret_cast<const void*>(&mmv_cmd_close);
    v[10] = reinterpret_cast<const void*>(&mmv_cmd_reset);
    v[14] = reinterpret_cast<const void*>(&mmv_cmd_dispatch);
    v[16] = reinterpret_cast<const void*>(reg_fn);
    v[17] = reinterpret_cast<const void*>(&mmv_cmd_copy_res);
    v[25] = reinterpret_cast<const void*>(&mmv_cmd_noop_ptr);
    v[26] = reinterpret_cast<const void*>(&mmv_cmd_barriers);
    v[28] = reinterpret_cast<const void*>(&mmv_cmd_set_heaps);
    v[29] = reinterpret_cast<const void*>(&mmv_cmd_noop_ptr);
    v[31] = reinterpret_cast<const void*>(&mmv_cmd_set_table);
    v[37] = reinterpret_cast<const void*>(&mmv_cmd_set_cbv);
    return v.data();
}

HRESULT WINAPI mmv_no_timestamp_timer(const ComObject* /*q*/, std::uint64_t* out) {
    *out = 0ULL;
    return E_FAIL;
}

void init_mock_mv_gpu() {
    static std::array<const void*, 20> q_v{};
    q_v[2] = reinterpret_cast<const void*>(&mmv_release);
    q_v[10] = reinterpret_cast<const void*>(&mmv_exec);
    q_v[14] = reinterpret_cast<const void*>(&mmv_signal);
    q_v[16] = reinterpret_cast<const void*>(&mmv_no_timestamp_timer);
    static std::array<const void*, 16> obj_v{};
    obj_v[1] = reinterpret_cast<const void*>(&mmv_addref);
    obj_v[2] = reinterpret_cast<const void*>(&mmv_release);
    obj_v[8] = reinterpret_cast<const void*>(&mmv_map);
    obj_v[9] = reinterpret_cast<const void*>(&mmv_unmap);
    obj_v[10] = reinterpret_cast<const void*>(&mmv_get_desc);
    obj_v[11] = reinterpret_cast<const void*>(&mmv_gpu_va);
    static std::array<const void*, 12> heap_v{};
    heap_v[2] = reinterpret_cast<const void*>(&mmv_release);
    heap_v[9] = reinterpret_cast<const void*>(&mmv_heap_cpu);
    heap_v[10] = reinterpret_cast<const void*>(&mmv_heap_gpu);
    static std::array<const void*, 12> f_v{};
    f_v[2] = reinterpret_cast<const void*>(&mmv_release);
    f_v[8] = reinterpret_cast<const void*>(&mmv_completed);
    auto& g = mock_mv_gpu();
    g = {};
    g.device.vtbl = mmv_dev_vtbl();
    g.queue.vtbl = q_v.data();
    g.main_cmd.vtbl = mmv_cmd_vtbl();
    g.priv_cmd.vtbl = mmv_cmd_vtbl();
    g.fence.vtbl = f_v.data();
    g.heap.vtbl = heap_v.data();
    g.root_sig.vtbl = obj_v.data();
    g.pso.vtbl = obj_v.data();
    g.hdr_rt.vtbl = obj_v.data();
    g.depth_rt.vtbl = obj_v.data();
    for (ComObject& o : g.alloc_objs) {
        o.vtbl = obj_v.data();
    }
}

struct MockMvFrameOpts {
    std::uint64_t frame_id = 1ULL;
    float eye_x = 0.0F;
    bool do_h13 = true;
    bool do_h07 = true;
};

tgwv2::gfx::MvProofCameraRaw make_raw_perdraw_cam(float eye_x) {
    using namespace tgwv2::gfx;
    const Mat4 view = make_translation_view(eye_x, 0.0F, 0.0F);
    const Mat4 proj = make_rh_persp({});
    return {
        .perdraw_view = mat4_transpose(view),
        .perdraw_proj = mat4_transpose(proj),
        .eye_pos = {eye_x, 0.0F, 0.0F},
        .near_z = 1.0F,
        .far_z = 12000.0F,
        .render_w = 1280U,
        .render_h = 720U,
        .capture_utc_ms = 1700000000000ULL,
    };
}

void run_mock_mv_frame(tgwv2::gfx::MvProofController& ctl, const MockMvFrameOpts& opt) {
    auto& g = mock_mv_gpu();
    ctl.on_begin_frame({
        .device = &g.device,
        .queue = &g.queue,
        .frame_id = opt.frame_id,
        .now_ms = opt.frame_id * 16ULL,
    });
    static_cast<void>(ctl.on_set_camera(make_raw_perdraw_cam(opt.eye_x)));
    if (opt.do_h13) {
        ctl.on_pre_particles(&g.main_cmd, &g.hdr_rt, tgwv2::d3d12::kResourceStateRenderTarget);
    }
    if (opt.do_h07) {
        ctl.on_tonemap_hdr({
            .main_cmd = &g.main_cmd,
            .hdr_res = &g.hdr_rt,
            .hdr_state = tgwv2::d3d12::kResourceStateCopySource,
            .depth_res = &g.depth_rt,
            .depth_state = tgwv2::d3d12::kResourceStatePixelShaderResource,
        });
    }
    ctl.on_end_frame(&g.queue, opt.frame_id * 16ULL);
}

tgwv2::gfx::MvProofInitConfig make_mmv_cfg(bool spec_enabled) {
    return {
        .spec_enabled = spec_enabled,
        .cs_blob = make_mock_dxbc(),
        .serializer = {.fn = &mmv_serialize_rs},
        .log_sink = {.fn = &mmv_log_sink},
    };
}

bool check_mv_proof_off_and_init_slot_custody() {
    using namespace tgwv2::gfx;
    init_mock_mv_gpu();
    auto& g = mock_mv_gpu();
    MvProofController ctl_off{};
    ctl_off.configure(make_mmv_cfg(false));
    run_mock_mv_frame(ctl_off, {.frame_id = 1ULL});
    ctl_off.disable_fail_closed(&g.device, "graphics_fault", false);
    const MvProofCounters c_spec_off = ctl_off.counters();
    const bool off_zero = !c_spec_off.proof_active && !c_spec_off.proof_faulted &&
                          c_spec_off.proof_dispatches == 0ULL && c_spec_off.proof_hdr_copies == 0ULL &&
                          c_spec_off.proof_readbacks == 0ULL && c_spec_off.proof_h07_inspections == 0ULL &&
                          c_spec_off.proof_events_emitted == 0ULL && g.logs.empty();
    MvProofController ctl{};
    ctl.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl, {.frame_id = 1ULL});
    const bool init_ok = g.first_close_before_reset == 1U && g.copy_region_calls == 2U &&
                         ctl.slot_state(0U) == SlotState::kCopyQueued && ctl.slot_retire_fence(0U) == 1ULL &&
                         g.alloc_reset_count[0] == 1U;
    run_mock_mv_frame(ctl, {.frame_id = 2ULL, .do_h13 = false, .do_h07 = true});
    const bool frame2_ok = g.alloc_reset_count[0] == 1U && ctl.slot_state(1U) == SlotState::kInFlight &&
                           g.main_barriers == 2U && g.addrefs == 0U &&
                           g.logs.find("path=h04_h13_h07_h03b h14_hooked=0") != std::string::npos;
    const std::uint32_t srv_before_resize = g.srv_writes;
    ctl.on_resize(&g.device, {.width = 1920U, .height = 1080U});
    const bool resize_ok = ctl.slot_state(1U) == SlotState::kInFlight && ctl.slot_discard_readback(1U) &&
                           ctl.slot_descriptors_dirty(1U) && g.srv_writes == srv_before_resize &&
                           ctl.counters().deferred_pending > 0U;
    g.completed_fence = g.last_signaled;
    ctl.on_begin_frame({.device = &g.device, .queue = &g.queue, .frame_id = 3ULL, .now_ms = 48ULL});
    const bool resize_drain_ok = ctl.slot_state(1U) == SlotState::kFree && ctl.counters().deferred_pending == 0U &&
                                 ctl.counters().proof_events_emitted == 0ULL && ctl.counters().proof_active;
    return off_zero && init_ok && frame2_ok && resize_ok && resize_drain_ok;
}

bool check_mv_proof_idle_and_viewport_guard() {
    using namespace tgwv2::gfx;
    init_mock_mv_gpu();
    auto& g = mock_mv_gpu();
    MvProofController ctl{};
    ctl.configure(make_mmv_cfg(true));
    for (std::uint64_t frame = 1ULL; frame <= 8ULL; ++frame) {
        g.completed_fence = g.last_signaled;
        const bool scene = frame == 3ULL || frame == 4ULL;
        run_mock_mv_frame(ctl, {.frame_id = frame, .do_h13 = scene, .do_h07 = scene});
    }
    const bool one_gap = ctl.counters().gap_count == 1U &&
                         g.logs.find("reason=missing_copy frame=5 last_good_frame=4") != std::string::npos;
    init_mock_mv_gpu();
    g.rt_width = 1024U;
    MvProofController mismatch{};
    mismatch.configure(make_mmv_cfg(true));
    run_mock_mv_frame(mismatch, {.frame_id = 1ULL});
    run_mock_mv_frame(mismatch, {.frame_id = 2ULL});
    const auto bad = mismatch.counters();
    return one_gap && bad.proof_faulted && bad.proof_dispatches == 0ULL && bad.proof_readbacks == 0ULL &&
           g.last_signaled == 2ULL && std::string_view(bad.proof_fault_reason) == "getdesc_mismatch";
}

bool check_mv_proof_format_and_resize_churn() {
    using namespace tgwv2::gfx;
    init_mock_mv_gpu();
    auto& g = mock_mv_gpu();
    g.depth_fmt = 40U;
    MvProofController ctl_fmt{};
    ctl_fmt.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl_fmt, {.frame_id = 1ULL});
    const bool bad_fmt_ok = ctl_fmt.counters().proof_faulted &&
                            g.logs.find("reason=getdesc_mismatch") != std::string::npos &&
                            g.logs.find("depth_fmt=40") != std::string::npos;
    init_mock_mv_gpu();
    g.depth_fmt = 39U;
    MvProofController ctl_typeless{};
    ctl_typeless.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl_typeless, {.frame_id = 1ULL});
    run_mock_mv_frame(ctl_typeless, {.frame_id = 2ULL});
    const bool typeless_ok = !ctl_typeless.counters().proof_faulted && ctl_typeless.counters().depth_fmt == 39U &&
                             g.last_depth_rb_fp_fmt == tgwv2::d3d12::kDxgiFormatR32Float;
    // Repeated resize churn stays non-blocking, keeps all 3 slots safe, and drains deferred queue to 0 on fence retire.
    init_mock_mv_gpu();
    MvProofController ctl_churn{};
    ctl_churn.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl_churn, {.frame_id = 1ULL});
    ctl_churn.on_resize(&g.device, {.width = 1280U, .height = 720U});
    run_mock_mv_frame(ctl_churn, {.frame_id = 2ULL});
    ctl_churn.on_resize(&g.device, {.width = 1280U, .height = 720U});
    const bool queued_ok = !ctl_churn.counters().proof_faulted && ctl_churn.counters().deferred_pending >= 32U;
    g.completed_fence = g.last_signaled;
    ctl_churn.poll_deferred_release(&g.device);
    const bool drained_ok = ctl_churn.counters().deferred_pending == 0U;
    // Burst guard (Prep2 15073): new motion burst increments burst_id and clears pan_qualified_in_motion without still.
    init_mock_mv_gpu();
    MvProofController ctl_burst{};
    ctl_burst.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl_burst, {.frame_id = 1ULL, .eye_x = 0.0F});
    g.completed_fence = g.last_signaled;
    run_mock_mv_frame(ctl_burst, {.frame_id = 2ULL, .eye_x = 0.0F});
    // Retire the reset sample so frames 3-5 can occupy all three slots without a gap.
    g.completed_fence = g.last_signaled;
    run_mock_mv_frame(ctl_burst, {.frame_id = 3ULL, .eye_x = 12.0F});
    const std::uint32_t b1 = ctl_burst.motion_burst_id();
    run_mock_mv_frame(ctl_burst, {.frame_id = 4ULL, .eye_x = 12.0F});
    run_mock_mv_frame(ctl_burst, {.frame_id = 5ULL, .eye_x = 24.0F});
    const std::uint32_t b2 = ctl_burst.motion_burst_id();
    g.completed_fence = g.last_signaled;
    ctl_burst.poll_deferred_release(&g.device);
    const bool burst_ok = b1 == 1U && b2 == 2U && !ctl_burst.pan_qualified_in_motion() &&
                          g.logs.find("trigger=reset frame=2 ") != std::string::npos &&
                          ctl_burst.counters().gap_count == 0U;
    return bad_fmt_ok && typeless_ok && queued_ok && drained_ok && burst_ok;
}

bool check_mv_proof_first_fault_and_early_release() {
    using namespace tgwv2::gfx;
    init_mock_mv_gpu();
    auto& g = mock_mv_gpu();
    g.fail_signal = true;
    MvProofController ctl_init_sig{};
    ctl_init_sig.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl_init_sig, {.frame_id = 1ULL});
    const bool init_sig_ok = ctl_init_sig.counters().proof_faulted &&
                             std::string_view(ctl_init_sig.counters().proof_fault_reason) == "signal_failed";
    init_mock_mv_gpu();
    g.fail_create_fence = true;
    MvProofController ctl_early{};
    ctl_early.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl_early, {.frame_id = 1ULL});
    const bool early_rel_ok = ctl_early.counters().proof_faulted && g.releases >= 2U;
    return init_sig_ok && early_rel_ok;
}

bool check_mv_proof_fault_and_custody_fixtures() {
    using namespace tgwv2::gfx;
    init_mock_mv_gpu();
    auto& g = mock_mv_gpu();
    MvProofController ctl{};
    ctl.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl, {.frame_id = 1ULL});
    g.completed_fence = g.last_signaled;
    run_mock_mv_frame(ctl, {.frame_id = 2ULL, .do_h13 = true, .do_h07 = false});
    const bool partial_ok = ctl.slot_state(0U) == SlotState::kCopyQueued && ctl.counters().proof_dispatches == 0ULL &&
                            g.logs.find("event=gfx_mv_proof_gap reason=missing_copy") != std::string::npos;
    g.completed_fence = g.last_signaled;
    ctl.on_begin_frame({
        .device = &g.device,
        .queue = &g.queue,
        .frame_id = 3ULL,
        .now_ms = 48ULL,
    });
    ctl.on_pre_particles(&g.main_cmd, &g.hdr_rt, tgwv2::d3d12::kResourceStateRenderTarget);
    const std::uint32_t rel_before = g.releases;
    ctl.on_begin_frame({
        .device = &g.device,
        .queue = &g.queue,
        .frame_id = 4ULL,
        .now_ms = 64ULL,
    });
    const bool missed_ok = ctl.slot_state(0U) == SlotState::kOwnershipUncertain && ctl.counters().proof_faulted &&
                           ctl.counters().gpu_ownership_uncertain && g.releases == rel_before;
    init_mock_mv_gpu();
    MvProofController ctl_sig{};
    ctl_sig.configure(make_mmv_cfg(true));
    run_mock_mv_frame(ctl_sig, {.frame_id = 1ULL});
    g.completed_fence = g.last_signaled;
    // Release the completed bootstrap upload before measuring ownership after a failed signal.
    ctl_sig.poll_deferred_release(&g.device);
    g.fail_signal = true;
    const std::uint32_t rel_sig_before = g.releases;
    run_mock_mv_frame(ctl_sig, {.frame_id = 2ULL});
    const bool sig_ok = ctl_sig.slot_state(0U) == SlotState::kOwnershipUncertain && ctl_sig.counters().proof_faulted &&
                        ctl_sig.counters().gpu_ownership_uncertain && g.releases == rel_sig_before;
    g.fail_signal = false;
    g.removed_reason = tgwv2::d3d12::kDxgiErrorDeviceRemoved;
    g.completed_fence = tgwv2::d3d12::kFenceValueDeviceLost;
    ctl_sig.on_begin_frame({
        .device = &g.device,
        .queue = &g.queue,
        .frame_id = 3ULL,
        .now_ms = 48ULL,
    });
    const bool dev_lost_ok = g.releases > rel_sig_before;
    const std::uint32_t epoch_faulted = ctl_sig.counters().scene_epoch;
    ctl_sig.on_resize(&g.device, {.width = 1920U, .height = 1080U});
    const bool fault_resize_ok = ctl_sig.counters().scene_epoch == epoch_faulted &&
                                 std::string_view(ctl_sig.counters().proof_fault_reason) == "signal_failed";
    return partial_ok && missed_ok && sig_ok && dev_lost_ok && fault_resize_ok &&
           check_mv_proof_first_fault_and_early_release() && check_mv_proof_format_and_resize_churn();
}

bool check_dll_mv_proof_inert_and_h04_h13(const char* dll_path, const ClientHostApi& host) {
    auto& env = fake_env();
    init_fake_image_and_state();
    env.logs.clear();
    env.spec_mv_proof = nullptr;
    HMODULE mod = LoadLibraryA(dll_path);
    if (mod == nullptr) {
        return false;
    }
    auto* const arm_fn =
        reinterpret_cast<DWORD (*)(const ClientHostApi*, HookErr*)>(GetProcAddress(mod, "tgwv2_client_module_arm"));
    HookErr err = HookErr::kNone;
    env.spec_mv_proof = "2";
    const bool bad_val_rejected = arm_fn != nullptr && arm_fn(&host, &err) == 0UL;
    env.spec_mv_proof = nullptr;
    const bool absent_armed = bad_val_rejected && arm_fn(&host, &err) == kExpectedHooks && invoke_h01_1280x720() == 1U;
    if (absent_armed) {
        env.bridge.master_enabled.store(1U);
        env.bridge.neutral_tonemap.store(1U);
        run_one_frame(true);
        reinterpret_cast<void(__fastcall*)(const void*)>(env.detours[7])(nullptr);
        reinterpret_cast<void(__fastcall*)(void*, void*)>(env.detours[8])(nullptr, nullptr);
    }
    static_cast<void>(FreeLibrary(mod));
    env.spec_mv_proof = "0";
    const bool inert_ok = absent_armed && env.h04_calls == 1U && env.h13_calls == 1U &&
                          env.logs.find("event=gfx_mv_proof") == std::string::npos;
    if (!inert_ok) {
        static_cast<void>(std::fprintf(stderr, "FAIL: DLL mv_proof absent/inert or H04/H13 forwarding check\n"));
    }
    return inert_ok;
}

void prepare_native_proof_scene() {
    auto& env = fake_env();
    auto& g = mock_mv_gpu();
    store_ptr(env.image.data() + 0x2010U, &g.device);
    store_ptr(env.image.data() + 0x2018U, &g.queue);
    store_ptr(env.image.data() + 0x2028U, &g.main_cmd);
    store_ptr(env.rt_hdr.data() + kOffRtRes, &g.hdr_rt);
    store_ptr(env.rt_depth.data() + kOffRtRes, &g.depth_rt);
    store_val(env.rt_hdr.data() + 0x15cU, tgwv2::d3d12::kResourceStateRenderTarget);
    store_val(env.rt_depth.data() + 0x15cU, tgwv2::d3d12::kResourceStatePixelShaderResource);
    const auto cam = make_raw_perdraw_cam(0.0F);
    store_val(env.perdraw_cb.data() + 0x40U, cam.perdraw_view);
    store_val(env.perdraw_cb.data() + 0x80U, cam.perdraw_proj);
    store_val(env.perdraw_cb.data() + 0x240U, cam.eye_pos);
    store_val(env.perframe_cb.data() + 0x340U, std::array<float, 4>{cam.near_z, cam.far_z});
    using Pipeline = D3D12_GRAPHICS_PIPELINE_STATE_DESC;
    auto* const desc = env.dx12_ctx.data() + kOffPsoPs - offsetof(Pipeline, PS);
    store_val(desc + offsetof(Pipeline, NumRenderTargets), 1U);
    store_val(desc + offsetof(Pipeline, RTVFormats), DXGI_FORMAT_R16G16B16A16_FLOAT);
    store_val(desc + offsetof(Pipeline, SampleDesc), DXGI_SAMPLE_DESC{.Count = 1U, .Quality = 0U});
    const D3D12_RENDER_TARGET_BLEND_DESC blend{
        .BlendEnable = TRUE,
        .LogicOpEnable = FALSE,
        .SrcBlend = D3D12_BLEND_ONE,
        .DestBlend = D3D12_BLEND_ONE,
        .BlendOp = D3D12_BLEND_OP_ADD,
        .SrcBlendAlpha = D3D12_BLEND_ONE,
        .DestBlendAlpha = D3D12_BLEND_ZERO,
        .BlendOpAlpha = D3D12_BLEND_OP_ADD,
        .LogicOp = D3D12_LOGIC_OP_NOOP,
        .RenderTargetWriteMask = 7U,
    };
    store_val(desc + offsetof(Pipeline, BlendState) + offsetof(D3D12_BLEND_DESC, RenderTarget), blend);
}

bool run_native_proof_scene() {
    auto& env = fake_env();
    auto& g = mock_mv_gpu();
    // Cover idle menus, bootstrap upload, first dispatch, fence retirement and a sampled H15.
    for (unsigned int i = 0U; i < 117U; ++i) {
        run_one_frame(false);
    }
    for (unsigned int i = 0U; i < 3U; ++i) {
        g.completed_fence = g.last_signaled;
        run_one_frame_opts({.do_postfx = true, .do_drop2 = true, .do_dir_light = true, .scene_inputs = true});
    }
    constexpr std::array<const char*, 8> kNeedles = {
        "event=gfx_mv_proof_state proof_active=1 mv_proof_spec=1 faulted=0",
        "event=gfx_mv_proof trigger=reset frame=119 ",
        "mv_max_px=0.0000 mv_cpu_x=na ",
        "event=gfx_perf state=0 look=off frame=120 ",
        "pso_swaps=0 wb_applied=0 wb_uploads=1 af_16x=0",
        "ssao_swaps=0 shadow_swaps=0 pso_restores=0 dir_light_draws=1",
        "event=gfx_dir_pending frame=120 rt_count=1 rt0_fmt=10 samples=1 blend=1 ",
        "src=2 dst=2 op=1 src_a=2 dst_a=1 op_a=1 write_mask=7",
    };
    const bool scene_ok = env.h04_calls == 3U && env.h13_calls == 3U && g.main_barriers == 12U &&
                          env.logs.find("event=gfx_mv_proof_gap") == std::string::npos;
    const bool stock = env.sampler_writes == 0U && env.dirty_applies == 0U &&
                       env.last_applied_ps_ptr == env.stock_tcl_dxbc.data() &&
                       env.last_uploaded_sun_r == kSummerDaySun[0];
    return stock && scene_ok && logs_contain_all(env.logs, kNeedles);
}

bool check_dll_native_proof(const char* dll_path, const ClientHostApi& host) {
    init_fake_image_and_state();
    init_mock_mv_gpu();
    auto& env = fake_env();
    env.logs.clear();
    env.spec_trial_vk = "0x0";
    env.spec_trial_cycle_ms = "0";
    env.spec_mv_proof = "1";
    env.dirty_applies = 0U;
    env.sampler_writes = 0U;
    env.h04_calls = 0U;
    env.h13_calls = 0U;
    prepare_native_proof_scene();
    GraphicsBridgeAtomicBlock unseeded{};
    ClientHostApi loader = host;
    loader.graphics_bridge = &unseeded;
    // The production serializer resolves the already loaded system module. No real device is created.
    HMODULE runtime = LoadLibraryExW(L"d3d12.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    HMODULE mod = LoadLibraryA(dll_path);
    auto* const arm_fn = mod == nullptr ? nullptr
                                        : reinterpret_cast<DWORD (*)(const ClientHostApi*, HookErr*)>(
                                              GetProcAddress(mod, "tgwv2_client_module_arm"));
    HookErr err = HookErr::kNone;
    const bool ok = runtime != nullptr && arm_fn != nullptr && arm_fn(&loader, &err) == kExpectedHooks &&
                    invoke_h01_1280x720() == 1U && run_native_proof_scene() && unseeded.master_enabled.load() == 0U;
    if (mod != nullptr) {
        static_cast<void>(FreeLibrary(mod));
    }
    if (runtime != nullptr) {
        static_cast<void>(FreeLibrary(runtime));
    }
    env.spec_mv_proof = "0";
    if (!ok) {
        static_cast<void>(
            std::fprintf(stderr, "FAIL: native loader motion proof: barriers=%u, dirty=%u, samplers=%u\n%s",
                         mock_mv_gpu().main_barriers, env.dirty_applies, env.sampler_writes, env.logs.c_str()));
    }
    return ok;
}

bool check_drop3b_unit_suites() {
    return check_d3d12_sdk_abi_crosscheck() && check_upscale_modes_and_jitter() &&
           check_upscale_matrices_and_proj_jitter() && check_rotated_far_world_roundtrip() &&
           check_upscale_camera_tracker() && check_sampler_mip_lod_bias() && check_motion_vector_pipeline() &&
           check_upscale_provider_lifecycle_and_mocks() && check_mv_proof_analyzer_fixtures() &&
           check_mv_proof_off_and_init_slot_custody() && check_mv_proof_idle_and_viewport_guard() &&
           check_mv_proof_fault_and_custody_fixtures();
}

int run_default_suite(const char* dll_path, HMODULE mod, DWORD (*arm_fn)(const ClientHostApi*, HookErr*),
                      const ClientHostApi& host) {
    const auto& env = fake_env();
    HookErr err = HookErr::kBounds;
    const DWORD hooks = arm_fn(&host, &err);
    if (hooks != kExpectedHooks || err != HookErr::kNone) {
        static_cast<void>(
            std::fprintf(stderr, "FAIL: arm returned hooks=%lu err=%lu\n", hooks, static_cast<unsigned long>(err)));
        static_cast<void>(FreeLibrary(mod));
        return 1;
    }
    const void* mode_c_ps = nullptr;
    if (!check_dx11_noop_and_off_frames() || !check_mode_c(mode_c_ps) || !check_mood_guards_and_mode_b(mode_c_ps) ||
        !check_off_restore_and_fault()) {
        static_cast<void>(FreeLibrary(mod));
        return 1;
    }
    const bool base_ok = check_base_logs_and_unwired_guards(env.logs);
    static_cast<void>(FreeLibrary(mod));
    if (!base_ok || env.logs.find("event=gfx_contact_trial") != std::string::npos || !check_contact_clock() ||
        !check_controlled_trial_cycle() || !check_live_timed_cycle(dll_path, host) ||
        !check_first_frame_seeded_look(dll_path, host, false) || !check_first_frame_seeded_look(dll_path, host, true) ||
        !check_drop2_ssao_and_shadow_slots(dll_path, host) ||
        !check_drop3b_passive_dir_light_and_off_path(dll_path, host) ||
        !check_dll_mv_proof_inert_and_h04_h13(dll_path, host) || !check_dll_native_proof(dll_path, host) ||
        !check_drop3b_unit_suites()) {
        return 1;
    }
    static_cast<void>(
        std::printf("test_client_graphics: ALL PASS (hooks=%lu, logs=%zu bytes)\n", hooks, env.logs.size()));
    return 0;
}

} // namespace

int main(int argc, const char* const* argv) {
    const bool contact_trial = argc == 4 && std::string_view(argv[3]) == "--contact-trial";
    if (argc != 3 && !contact_trial) {
        static_cast<void>(std::fprintf(stderr, "usage: test_client_graphics <dll-path> <git-sha> [--contact-trial]\n"));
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
    if (contact_trial) {
        const bool ok = check_contact_trial(arm_fn, host) && check_drop3b_unit_suites();
        static_cast<void>(FreeLibrary(mod));
        static_cast<void>(std::printf("test_client_graphics: contact trial %s\n", ok ? "PASS" : "FAIL"));
        return ok ? 0 : 1;
    }
    return run_default_suite(argv[1], mod, arm_fn, host);
}
