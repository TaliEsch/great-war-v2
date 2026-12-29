#include "graphics/dx12_sampler_af.hpp"

#include <algorithm>
#include <bit>

namespace tgwv2::gfx {
namespace {

// Terrain, unit, and world wrap-bilinear/aniso slots; never touches clamp PostFX/UI s4/s10.
constexpr std::array<std::size_t, 4> kWrapAnisoSlots = {1U, 2U, 7U, 8U};
constexpr DWORD kFenceFlushTimeoutMs = 2000UL;
constexpr float kMipBiasEpsilon = 1e-4F;

bool finite_bias(float v) {
    return (std::bit_cast<std::uint32_t>(v) & 0x7F800000U) != 0x7F800000U;
}

float abs_diff(float a, float b) {
    const float d = a - b;
    return std::bit_cast<float>(std::bit_cast<std::uint32_t>(d) & 0x7FFFFFFFU);
}

d3d12::SamplerDesc build_wrap_sampler_desc(const d3d12::SamplerDesc& stock, bool enable_16x, float clamped_bias) {
    d3d12::SamplerDesc desc = stock;
    if (enable_16x) {
        desc.filter = d3d12::kFilterAnisotropic;
        desc.max_anisotropy = kTargetAnisotropy;
    }
    if (clamped_bias < 0.0F) {
        const float base_bias = finite_bias(desc.mip_lod_bias) ? desc.mip_lod_bias : 0.0F;
        desc.mip_lod_bias = std::max(base_bias + clamped_bias, kMinSamplerMipLodBias);
    }
    return desc;
}

bool flush_gpu_queue(const d3d12::ComObject* device, const d3d12::ComObject* queue) {
    if (device == nullptr || queue == nullptr) {
        return false;
    }
    d3d12::ComObject* fence = nullptr;
    if (d3d12::hr_failed(d3d12::device_create_fence(device, 0ULL, 0U, fence)) || fence == nullptr) {
        return false;
    }
    HANDLE evt = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    if (evt == nullptr) {
        static_cast<void>(d3d12::com_release(fence));
        return false;
    }
    bool flushed = false;
    if (d3d12::hr_ok(d3d12::queue_signal(queue, fence, 1ULL))) {
        if (d3d12::fence_get_completed_value(fence) >= 1ULL) {
            flushed = true;
        } else if (d3d12::hr_ok(d3d12::fence_set_event(fence, 1ULL, evt))) {
            flushed = WaitForSingleObject(evt, kFenceFlushTimeoutMs) == WAIT_OBJECT_0;
        }
    }
    CloseHandle(evt);
    static_cast<void>(d3d12::com_release(fence));
    return flushed;
}

} // namespace

bool SamplerAfController::capture_stock_table(const d3d12::SamplerDesc* table, std::size_t count) {
    if (table == nullptr || count < kEngineSamplerCount) {
        return false;
    }
    for (std::size_t i = 0; i < kEngineSamplerCount; ++i) {
        stock_[i] = table[i];
    }
    stock_captured_ = true;
    return true;
}

bool SamplerAfController::set_sampler_state(const SamplerLiveContext& ctx, bool enable_16x, float mip_lod_bias) {
    if (!stock_captured_ || ctx.device == nullptr || ctx.cmd_queue == nullptr || ctx.slot_gpu_handles == nullptr ||
        ctx.heap_cpu_start == 0ULL || ctx.heap_gpu_start == 0ULL || !finite_bias(mip_lod_bias)) {
        return false;
    }
    const float clamped_bias = std::clamp(mip_lod_bias, kMinSamplerMipLodBias, 0.0F);
    if (active_16x_ == enable_16x && abs_diff(active_mip_lod_bias_, clamped_bias) <= kMipBiasEpsilon) {
        return true;
    }
    // Pre-validate every wrap-aniso slot handle before draining the GPU or mutating descriptors.
    for (const std::size_t slot : kWrapAnisoSlots) {
        if (ctx.slot_gpu_handles[slot] < ctx.heap_gpu_start) {
            return false;
        }
    }
    // Drain GPU before rewriting live shader-visible sampler descriptors (D3D12 spec requirement).
    if (!flush_gpu_queue(ctx.device, ctx.cmd_queue)) {
        return false;
    }
    for (const std::size_t slot : kWrapAnisoSlots) {
        const std::uint64_t delta = ctx.slot_gpu_handles[slot] - ctx.heap_gpu_start;
        const d3d12::CpuDescriptorHandle cpu_h{.ptr = static_cast<std::size_t>(ctx.heap_cpu_start + delta)};
        const d3d12::SamplerDesc desc = build_wrap_sampler_desc(stock_[slot], enable_16x, clamped_bias);
        d3d12::device_create_sampler(ctx.device, &desc, cpu_h);
    }
    active_16x_ = enable_16x;
    active_mip_lod_bias_ = clamped_bias;
    return true;
}

} // namespace tgwv2::gfx
