#ifndef TGWV2_DX12_SAMPLER_AF_HPP
#define TGWV2_DX12_SAMPLER_AF_HPP

#include <array>
#include <cstdint>

#include "graphics/d3d12_abi.hpp"

namespace tgwv2::gfx {

inline constexpr std::size_t kEngineSamplerCount = 14U;
inline constexpr std::uint32_t kTargetAnisotropy = 16U;

struct SamplerLiveContext {
    const d3d12::ComObject* device = nullptr;
    const d3d12::ComObject* cmd_queue = nullptr;
    std::uint64_t heap_cpu_start = 0ULL;
    std::uint64_t heap_gpu_start = 0ULL;
    const std::uint64_t* slot_gpu_handles = nullptr;
};

// Caches stock 14-slot D3D12_SAMPLER_DESC table and supports fence-flushed
// live OFF<->ON 16x AF switching on wrap slots s1, s2, s7, s8 while leaving
// PostFX/UI clamp slots (s4, s10) completely untouched.
class SamplerAfController {
  public:
    bool capture_stock_table(const d3d12::SamplerDesc* table, std::size_t count);
    bool set_anisotropic_16x(const SamplerLiveContext& ctx, bool enable_16x);
    [[nodiscard]] bool active_16x() const {
        return active_16x_;
    }
    [[nodiscard]] bool stock_captured() const {
        return stock_captured_;
    }

  private:
    std::array<d3d12::SamplerDesc, kEngineSamplerCount> stock_{};
    bool stock_captured_ = false;
    bool active_16x_ = false;
};

} // namespace tgwv2::gfx

#endif
