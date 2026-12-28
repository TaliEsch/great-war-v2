#ifndef TGWV2_DX12_TRIAL_CYCLE_HPP
#define TGWV2_DX12_TRIAL_CYCLE_HPP

#include <cstdint>

namespace tgwv2::gfx {

struct TrialTick {
    std::uint64_t now_ms = 0ULL;
    std::uint32_t cycle_ms = 0U;
};

struct TrialCycleStep {
    bool active = false;
    bool want_enabled = false;
    bool transitioned = false;
    bool stalled = false;
    bool clock_reverted = false;
    std::uint64_t elapsed_ms = 0ULL;
    std::uint64_t phase = 0ULL;
};

// Monotonic timed trial switch for controlled OFF/ON capture with zero external input.
// Inactive whenever cycle_ms == 0 (the committed player default). Anchors on the first
// tick after DX12 init, clamps backwards clock jumps without flipping state, and flags
// stalled frames (single-frame delta >= cycle_ms or skipped phase) for graders.
class TrialCycleClock {
  public:
    TrialCycleStep step(TrialTick tick) {
        TrialCycleStep out{};
        if (tick.cycle_ms == 0U) {
            return out;
        }
        out.active = true;
        if (!started_) {
            started_ = true;
            origin_ms_ = tick.now_ms;
            last_ms_ = tick.now_ms;
            last_phase_ = 0ULL;
            return out;
        }
        if (tick.now_ms < last_ms_) {
            out.clock_reverted = true;
            out.elapsed_ms = last_ms_ - origin_ms_;
            out.phase = last_phase_;
            out.want_enabled = (last_phase_ & 1ULL) != 0ULL;
            return out;
        }
        const std::uint64_t frame_delta = tick.now_ms - last_ms_;
        const std::uint64_t elapsed = tick.now_ms - origin_ms_;
        const std::uint64_t phase = elapsed / static_cast<std::uint64_t>(tick.cycle_ms);
        out.elapsed_ms = elapsed;
        out.phase = phase;
        out.want_enabled = (phase & 1ULL) != 0ULL;
        out.transitioned = (phase != last_phase_);
        out.stalled = frame_delta >= static_cast<std::uint64_t>(tick.cycle_ms) || (phase > last_phase_ + 1ULL);
        last_ms_ = tick.now_ms;
        last_phase_ = phase;
        return out;
    }

    [[nodiscard]] std::uint64_t last_elapsed_ms() const {
        return started_ ? (last_ms_ - origin_ms_) : 0ULL;
    }

    [[nodiscard]] std::uint64_t last_phase() const {
        return last_phase_;
    }

  private:
    bool started_ = false;
    std::uint64_t origin_ms_ = 0ULL;
    std::uint64_t last_ms_ = 0ULL;
    std::uint64_t last_phase_ = 0ULL;
};

} // namespace tgwv2::gfx

#endif
