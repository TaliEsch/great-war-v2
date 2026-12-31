#ifndef TGWV2_DX12_TRIAL_CYCLE_HPP
#define TGWV2_DX12_TRIAL_CYCLE_HPP

#include <cstdint>

namespace tgwv2::gfx {

enum class LookMode : std::uint8_t {
    kOff = 0U,
    kNeutralC = 1U,
    kWarmB = 2U,
};

constexpr const char* look_mode_name(LookMode mode) {
    switch (mode) {
    case LookMode::kNeutralC:
        return "c";
    case LookMode::kWarmB:
        return "b";
    case LookMode::kOff:
    default:
        return "off";
    }
}

constexpr LookMode look_mode_from_phase(std::uint64_t phase) {
    switch (phase % 3ULL) {
    case 1ULL:
        return LookMode::kNeutralC;
    case 2ULL:
        return LookMode::kWarmB;
    case 0ULL:
    default:
        return LookMode::kOff;
    }
}

enum class ContactMode : std::uint8_t { kOff, kA, kB, kMissing, kMismatch };

constexpr ContactMode contact_from_phase(std::uint64_t phase) {
    switch (phase % 4ULL) {
    case 1ULL:
        return ContactMode::kA;
    case 3ULL:
        return ContactMode::kB;
    default:
        return ContactMode::kOff;
    }
}

constexpr const char* contact_name(ContactMode mode) {
    switch (mode) {
    case ContactMode::kOff:
        return "off";
    case ContactMode::kA:
        return "a";
    case ContactMode::kB:
        return "b";
    case ContactMode::kMismatch:
        return "mismatch";
    case ContactMode::kMissing:
    default:
        return "na";
    }
}

struct TrialTick {
    std::uint64_t now_ms = 0ULL;
    std::uint32_t cycle_ms = 0U;
    bool contact_trial = false;
};

struct TrialCycleStep {
    bool active = false;
    LookMode want_look = LookMode::kOff;
    ContactMode contact = ContactMode::kOff;
    bool transitioned = false;
    bool stalled = false;
    bool clock_reverted = false;
    std::uint64_t elapsed_ms = 0ULL;
    std::uint64_t phase = 0ULL;
};

// Monotonic timed trial switch cycling OFF -> C (Neutral Daylight) -> B (Warm Film
// Enhanced) -> OFF with zero external input. Inactive whenever cycle_ms == 0 (the
// committed player default). Anchors on the first tick after DX12 init, clamps
// backwards clock jumps without flipping state, and flags stalled frames for graders.
class TrialCycleClock {
  public:
    TrialCycleStep step(TrialTick tick) {
        TrialCycleStep out{};
        if (tick.cycle_ms == 0U) {
            return out;
        }
        out.active = true;
        // A contact comparison must keep its colour grade and base AO fixed.
        out.want_look = tick.contact_trial ? LookMode::kNeutralC : LookMode::kOff;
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
            select_variant(out, tick.contact_trial);
            return out;
        }
        const std::uint64_t frame_delta = tick.now_ms - last_ms_;
        const std::uint64_t elapsed = tick.now_ms - origin_ms_;
        const std::uint64_t phase = elapsed / static_cast<std::uint64_t>(tick.cycle_ms);
        out.elapsed_ms = elapsed;
        out.phase = phase;
        select_variant(out, tick.contact_trial);
        out.transitioned = (phase != last_phase_);
        out.stalled = frame_delta >= static_cast<std::uint64_t>(tick.cycle_ms) || (phase > last_phase_ + 1ULL);
        last_ms_ = tick.now_ms;
        last_phase_ = phase;
        return out;
    }

  private:
    static void select_variant(TrialCycleStep& out, bool contact_trial) {
        out.want_look = contact_trial ? LookMode::kNeutralC : look_mode_from_phase(out.phase);
        out.contact = contact_trial ? contact_from_phase(out.phase) : ContactMode::kOff;
    }

    bool started_ = false;
    std::uint64_t origin_ms_ = 0ULL;
    std::uint64_t last_ms_ = 0ULL;
    std::uint64_t last_phase_ = 0ULL;
};

} // namespace tgwv2::gfx

#endif
