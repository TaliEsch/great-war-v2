#ifndef TGWV2_DX12_GPU_TIMER_HPP
#define TGWV2_DX12_GPU_TIMER_HPP

#include <array>
#include <cstdint>

#include "graphics/d3d12_abi.hpp"

namespace tgwv2::gfx {

inline constexpr std::uint32_t kTimerFrames = 3U;
inline constexpr std::uint32_t kQueriesPerFrame = 2U;
inline constexpr std::uint32_t kTotalTimestampQueries = kTimerFrames * kQueriesPerFrame;

// Non-blocking 3-frame-behind D3D12 timestamp query ring (zero CPU/GPU stall).
class GpuFrameTimer {
  public:
    bool init(const d3d12::ComObject* device, const d3d12::ComObject* cmd_queue);
    void release();
    void begin_frame(const d3d12::ComObject* cmd_list, std::uint32_t frame_idx) const;
    void end_frame(const d3d12::ComObject* cmd_list, std::uint32_t frame_idx);
    bool read_completed_us(std::uint32_t frame_idx, std::uint32_t& out_us) const;
    [[nodiscard]] std::uint64_t frequency_hz() const {
        return freq_hz_;
    }
    [[nodiscard]] bool ready() const {
        return ready_;
    }

  private:
    d3d12::ComObject* query_heap_ = nullptr;
    d3d12::ComObject* readback_buf_ = nullptr;
    std::uint64_t freq_hz_ = 0ULL;
    std::array<bool, kTimerFrames> frame_recorded_{};
    bool ready_ = false;
};

} // namespace tgwv2::gfx

#endif
