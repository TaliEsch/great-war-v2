#ifndef TGWV2_DX12_MV_PROOF_HPP
#define TGWV2_DX12_MV_PROOF_HPP

#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>

#include "graphics/d3d12_abi.hpp"
#include "graphics/dx12_motion_vectors.hpp"
#include "graphics/dx12_trial_cycle.hpp"
#include "graphics/dx12_upscale_base.hpp"
#include "graphics/embedded_shaders.hpp"

namespace tgwv2::gfx {

template <std::size_t N> inline std::size_t format_gfx_utc_line(std::array<char, N>& line, std::string_view body) {
    constexpr std::size_t kPrefix = 25U;
    if (body.empty() || body.size() + kPrefix + 1U >= line.size()) {
        return 0U;
    }
    SYSTEMTIME t{};
    GetSystemTime(&t);
    const int hdr = _snprintf(line.data(), kPrefix + 1U, "utc=%04u-%02u-%02uT%02u:%02u:%02uZ ",
                              static_cast<unsigned int>(t.wYear), static_cast<unsigned int>(t.wMonth),
                              static_cast<unsigned int>(t.wDay), static_cast<unsigned int>(t.wHour),
                              static_cast<unsigned int>(t.wMinute), static_cast<unsigned int>(t.wSecond));
    if (hdr != static_cast<int>(kPrefix)) {
        return 0U;
    }
    std::memcpy(line.data() + kPrefix, body.data(), body.size());
    const std::size_t total = kPrefix + body.size();
    line[total] = '\n';
    return total + 1U;
}

struct MvProofExtent {
    std::uint32_t width = 0U;
    std::uint32_t height = 0U;
};

inline constexpr std::size_t kMvProofSlots = 3U;
inline constexpr std::size_t kDeferredReleaseCap = 64U;
inline constexpr std::uint32_t kMvProofDescriptorsPerSlot = 8U;
inline constexpr std::uint32_t kMvProofRoiW = 64U;
inline constexpr std::uint32_t kMvProofRoiH = 32U;
inline constexpr std::uint32_t kMvProofHaloX = 64U;
inline constexpr std::uint32_t kMvProofHaloY = 32U;
inline constexpr std::uint32_t kMvProofHaloW = kMvProofRoiW + (2U * kMvProofHaloX);
inline constexpr std::uint32_t kMvProofHaloH = kMvProofRoiH + (2U * kMvProofHaloY);

// Fixed 256-byte row-pitch / 512-byte placement-aligned sparse readback layout (208 KiB/band, 416 KiB/slot).
inline constexpr std::uint32_t kRbPitch4B = 256U;
inline constexpr std::uint32_t kRbPitch1B = 256U;
inline constexpr std::uint32_t kRbPitch8B = 512U;
inline constexpr std::uint32_t kRbHaloPitch8B = 1536U;
inline constexpr std::uint64_t kRbPlane4BBytes = static_cast<std::uint64_t>(kMvProofRoiH) * kRbPitch4B;
inline constexpr std::uint64_t kRbPlane1BBytes = static_cast<std::uint64_t>(kMvProofRoiH) * kRbPitch1B;
inline constexpr std::uint64_t kRbPlane8BBytes = static_cast<std::uint64_t>(kMvProofRoiH) * kRbPitch8B;
inline constexpr std::uint64_t kRbHaloBytes = static_cast<std::uint64_t>(kMvProofHaloH) * kRbHaloPitch8B;

inline constexpr std::uint64_t kRbOffDepth = 0ULL;
inline constexpr std::uint64_t kRbOffMv = kRbOffDepth + kRbPlane4BBytes;
inline constexpr std::uint64_t kRbOffU1 = kRbOffMv + kRbPlane4BBytes;
inline constexpr std::uint64_t kRbOffU2 = kRbOffU1 + kRbPlane1BBytes;
inline constexpr std::uint64_t kRbOffPreHdr = kRbOffU2 + kRbPlane1BBytes;
inline constexpr std::uint64_t kRbOffPostHdr = kRbOffPreHdr + kRbPlane8BBytes;
inline constexpr std::uint64_t kRbOffPrevHdr = kRbOffPostHdr + kRbPlane8BBytes;
inline constexpr std::uint64_t kRbBandBytes = kRbOffPrevHdr + kRbHaloBytes;
inline constexpr std::uint64_t kRbTotalBytes = 2ULL * kRbBandBytes;

enum class SlotState : std::uint8_t {
    kFree = 0U,
    kRecording = 1U,
    kCopyQueued = 2U,
    kDispatchQueued = 3U,
    kInFlight = 4U,
    kOwnershipUncertain = 5U,
};

enum class MvProofGapReason : std::uint8_t {
    kSlotBusy = 0U,
    kSlotUnconsumed = 1U,
    kMissedH03b = 2U,
    kMissingCopy = 3U,
    kMissingCam = 4U,
    kResize = 5U,
};

enum class MvProofCandidate : std::uint8_t {
    kNone = 0U,
    kStill = 1U,
    kMove = 2U,
    kReset = 3U,
    kRecover = 4U,
};

enum class MvProofTrigger : std::uint8_t {
    kNone = 0U,
    kStill = 1U,
    kPan = 2U,
    kPanSubthreshold = 3U,
    kPanUnknown = 4U,
    kReset = 5U,
    kRecover = 6U,
    kRecoverPan = 7U,
};

enum class WarpStatus : std::uint8_t {
    kNa = 0U,
    kOk = 1U,
    kFail = 2U,
    kInconclusiveLowSignal = 3U,
    kInconclusiveOobOrEmpty = 4U,
};

enum class U1Status : std::uint8_t {
    kPreHdrUnavailable = 0U,
    kNotExercisedNoParticles = 1U,
    kObserved = 2U,
    kChangedUncorrelated = 3U,
};

enum class YSignStatus : std::uint8_t {
    kNotExercised = 0U,
    kOk = 1U,
    kFail = 2U,
};

const char* mv_proof_gap_reason_name(MvProofGapReason reason);
const char* mv_proof_trigger_name(MvProofTrigger trigger);
const char* warp_status_name(WarpStatus status);
const char* u1_status_name(U1Status status);
const char* y_sign_status_name(YSignStatus status);

struct MvProofLogSink {
    void (*fn)(void* user, std::string_view line) = nullptr;
    void* user = nullptr;
};

struct MvProofCounters {
    bool proof_active = false;
    bool proof_faulted = false;
    bool gpu_ownership_uncertain = false;
    const char* proof_fault_reason = "off";
    std::uint64_t proof_dispatches = 0ULL;
    std::uint64_t proof_hdr_copies = 0ULL;
    std::uint64_t proof_readbacks = 0ULL;
    std::uint64_t proof_h07_inspections = 0ULL;
    std::uint64_t proof_events_emitted = 0ULL;
    std::uint64_t h13_seen = 0ULL;
    std::uint64_t h07_seen = 0ULL;
    std::uint32_t scene_epoch = 0U;
    std::uint32_t gap_count = 0U;
    std::uint32_t deferred_pending = 0U;
    std::uint32_t depth_fmt = 0U;
    std::uint32_t hdr_fmt = 0U;
};

struct RoiRect {
    std::uint32_t x = 0U;
    std::uint32_t y = 0U;
    std::uint32_t w = 0U;
    std::uint32_t h = 0U;
    std::uint32_t halo_x = 0U;
    std::uint32_t halo_y = 0U;
    std::uint32_t halo_w = 0U;
    std::uint32_t halo_h = 0U;
};

RoiRect compute_band_roi(std::uint32_t width, std::uint32_t height, bool is_near);

struct ReadbackSampleMeta {
    MvProofCandidate candidate = MvProofCandidate::kNone;
    std::uint64_t frame = 0ULL;
    std::uint64_t prev_cam_frame = 0ULL;
    std::uint64_t prev_hdr_frame = 0ULL;
    bool has_prev_cam = false;
    bool has_prev_hdr = false;
    bool adjacent_history = false;
    std::uint32_t epoch = 0U;
    std::uint32_t burst_id = 0U;
    std::uint32_t gap_count = 0U;
    std::uint64_t capture_utc_ms = 0ULL;
    std::uint32_t width = 0U;
    std::uint32_t height = 0U;
    std::uint32_t depth_fmt = 0U;
    std::uint32_t hdr_fmt = 0U;
    bool reset = false;
    CameraResetReason reset_reason = CameraResetReason::kNone;
    float delta_eye_u = 0.0F;
    float fwd_dot = 1.0F;
    float view_max_delta = 0.0F;
    float proj_max_delta = 0.0F;
    float near_z = 1.0F;
    float far_z = 12000.0F;
    bool pre_hdr = false;
    std::array<double, 16U> curr_inv_view_proj_d{};
    std::array<double, 16U> prev_view_proj_d{};
};

struct BandMetrics {
    std::uint32_t valid_n = 0U;
    std::uint32_t oob_n = 0U;
    float depth_med = 0.0F;
    float mv_cpu_x = 0.0F;
    float mv_cpu_y = 0.0F;
    float mv_gpu_x = 0.0F;
    float mv_gpu_y = 0.0F;
    float mv_err_px = 0.0F;
    float err_base = 0.0F;
    float err_warp = 0.0F;
    bool has_warp_signal = false;
};

struct ReadbackAnalysis {
    MvProofTrigger trigger = MvProofTrigger::kNone;
    std::uint32_t depth_nan = 0U;
    float depth_p10 = 0.0F;
    float depth_p90 = 0.0F;
    std::uint32_t mv_nan = 0U;
    float mv_p50_px = 0.0F;
    float mv_p99_px = 0.0F;
    float mv_max_px = 0.0F;
    bool has_mv_compare = false;
    float mv_cpu_x = 0.0F;
    float mv_cpu_y = 0.0F;
    float mv_gpu_x = 0.0F;
    float mv_gpu_y = 0.0F;
    int mv_dot_sign = 0;
    float mv_err_px = 0.0F;
    YSignStatus y_sign = YSignStatus::kNotExercised;
    WarpStatus warp_status = WarpStatus::kNa;
    BandMetrics near_band{};
    BandMetrics far_band{};
    bool has_parallax = false;
    float parallax_ratio = 0.0F;
    std::uint8_t u1_max_raw = 0U;
    std::uint8_t u2_max_raw = 0U;
    bool has_hdr_diff = false;
    std::uint32_t hdr_diff_px = 0U;
    std::uint32_t hdr_diff_u1_px = 0U;
    U1Status u1_status = U1Status::kPreHdrUnavailable;
};

ReadbackAnalysis analyze_mv_proof_readback(const unsigned char* rb_bytes, std::size_t rb_size,
                                           const ReadbackSampleMeta& meta);
std::size_t format_mv_proof_event(char* out_buf, std::size_t cap, const ReadbackSampleMeta& meta,
                                  const ReadbackAnalysis& res);

struct MvProofInitConfig {
    bool spec_enabled = false;
    EmbeddedDxbc cs_blob{};
    MotionVectorSerializer serializer{.fn = &serialize_default_mv_root_sig, .user = nullptr};
    MvProofLogSink log_sink{};
};

struct MvProofFrameInputs {
    const d3d12::ComObject* device = nullptr;
    const d3d12::ComObject* queue = nullptr;
    std::uint64_t frame_id = 0ULL;
    std::uint64_t now_ms = 0ULL;
    LookMode active_look = LookMode::kOff;
};

struct MvProofCameraRaw {
    Mat4 perdraw_view{};
    Mat4 perdraw_proj{};
    Vec3 eye_pos{};
    float near_z = 0.0F;
    float far_z = 0.0F;
    std::uint32_t render_w = 0U;
    std::uint32_t render_h = 0U;
    std::uint64_t capture_utc_ms = 0ULL;
};

struct MvProofRtCopyArgs {
    const d3d12::ComObject* main_cmd = nullptr;
    d3d12::ComObject* hdr_res = nullptr;
    std::uint32_t hdr_state = 0U;
    d3d12::ComObject* depth_res = nullptr;
    std::uint32_t depth_state = 0U;
};

class MvProofController {
  public:
    void configure(const MvProofInitConfig& cfg);
    void on_begin_frame(const MvProofFrameInputs& in);
    bool on_set_camera(const MvProofCameraRaw& raw);
    void on_pre_particles(const d3d12::ComObject* main_cmd, d3d12::ComObject* hdr_res, std::uint32_t hdr_state);
    void on_tonemap_hdr(const MvProofRtCopyArgs& args);
    void on_end_frame(const d3d12::ComObject* queue, std::uint64_t now_ms);
    void on_resize(const d3d12::ComObject* device, MvProofExtent extent);
    void disable_fail_closed(const d3d12::ComObject* device, const char* reason, bool device_lost);
    void poll_deferred_release(const d3d12::ComObject* device);

    [[nodiscard]] MvProofCounters counters() const;
    [[nodiscard]] SlotState slot_state(std::size_t idx) const;
    [[nodiscard]] bool slot_descriptors_dirty(std::size_t idx) const;
    [[nodiscard]] bool slot_discard_readback(std::size_t idx) const;
    [[nodiscard]] std::uint64_t slot_retire_fence(std::size_t idx) const;
    [[nodiscard]] std::uint32_t motion_burst_id() const {
        return motion_burst_id_;
    }
    [[nodiscard]] bool pan_qualified_in_motion() const {
        return pan_qualified_in_motion_;
    }

  private:
    struct DeferredEntry {
        d3d12::ComObject* obj = nullptr;
        std::uint64_t retire_fence = 0ULL;
    };
    struct Slot {
        SlotState state = SlotState::kFree;
        bool cpu_consumed = true;
        bool any_copy_recorded = false;
        bool discard_readback = false;
        bool descriptors_dirty = true;
        bool bound_pre_hdr = false;
        std::uint64_t retire_fence_val = 0ULL;
        d3d12::ComObject* cmd_alloc = nullptr;
        d3d12::ComObject* cb_upload = nullptr;
        unsigned char* cb_mapped = nullptr;
        std::uint64_t cb_gpu_va = 0ULL;
        d3d12::ComObject* t0_depth = nullptr;
        d3d12::ComObject* t1_pre_hdr = nullptr;
        d3d12::ComObject* t2_post_hdr = nullptr;
        d3d12::ComObject* rb_buf = nullptr;
        ReadbackSampleMeta pending_meta{};
    };

    struct SizeTargetSpec {
        std::uint32_t width = 0U;
        std::uint32_t height = 0U;
        std::uint32_t depth_fmt = 0U;
        std::uint32_t hdr_fmt = 0U;
    };

    struct DeviceQueuePair {
        const d3d12::ComObject* device = nullptr;
        const d3d12::ComObject* queue = nullptr;
    };

    struct MotionSelectCtx {
        std::uint64_t now_ms = 0ULL;
        bool cam_moved = false;
        bool adjacent = false;
    };

    enum class SubmitKind : std::uint8_t {
        kSignalOnly = 0U,
        kExecuteAndSignal = 1U,
    };

    void emit_log(std::string_view line) const;
    void emit_state_event(const char* reason) const;
    void emit_gap_event(MvProofGapReason reason, std::uint64_t frame_id);
    bool defer_or_release_obj(d3d12::ComObject*& obj, std::uint64_t retire_fence);
    void drain_deferred_queue(std::uint64_t completed);
    void release_all_immediate();
    [[nodiscard]] static bool slot_is_idle(const Slot& s, std::uint64_t completed);
    [[nodiscard]] bool all_gpu_work_proven_idle(std::uint64_t completed) const;
    void try_release_if_idle(const d3d12::ComObject* device, bool device_lost);
    bool poll_fence_and_retire(const d3d12::ComObject* device, bool suppress_emit);
    void emit_readback_analysis(const ReadbackSampleMeta& meta, const ReadbackAnalysis& res);
    void consume_completed_slot(std::size_t idx, bool suppress_emit);
    static bool init_core_slot(const d3d12::ComObject* device, Slot& s);
    bool create_core_heaps_and_cmd(const d3d12::ComObject* device);
    bool ensure_core_init(const DeviceQueuePair& dq);
    void record_zero_upload_copies(d3d12::ComObject* upload) const;
    bool signal_slot_fence(const DeviceQueuePair& dq, std::size_t idx, SubmitKind kind);
    bool run_zero_init_upload(const DeviceQueuePair& dq);
    bool ensure_size_targets(const d3d12::ComObject* device, const SizeTargetSpec& spec);
    bool validate_tonemap_targets(const MvProofRtCopyArgs& args, SizeTargetSpec& out_spec);
    bool ensure_ready_for_tonemap(const SizeTargetSpec& spec);
    void retire_old_size_targets(const d3d12::ComObject* device, std::uint64_t retire_fence);
    void bind_slot_descriptors(std::size_t idx, bool pre_hdr);
    void break_history();
    void update_motion_burst(bool cam_moved);
    MvProofCandidate select_steady_or_move(const MotionSelectCtx& ctx);
    MvProofCandidate select_candidate(std::uint64_t now_ms, bool& out_adjacent);
    void record_private_readback_pass(std::size_t idx);
    void record_private_restore_barriers(std::size_t idx, bool do_readback);
    bool record_private_dispatch(std::size_t idx, bool do_readback);
    void record_band_readback(const d3d12::ComObject* cmd, std::size_t idx, bool is_near);
    void fence_copy_only_slot(const d3d12::ComObject* queue, std::size_t idx);
    void record_good_frame_history();
    [[nodiscard]] ReadbackSampleMeta snapshot_pending_meta(MvProofCandidate cand, bool adjacent) const;
    bool invalidate_slots_on_off(const d3d12::ComObject* device);
    void handle_on_to_off(const d3d12::ComObject* device);
    void check_stuck_recording(const d3d12::ComObject* device, std::uint64_t frame_id);
    void acquire_frame_slot(std::uint64_t frame_id);
    bool retire_slots_for_resize(std::uint64_t& out_max_fence);

    static constexpr std::size_t kNoSlot = kMvProofSlots;
    UpscaleFrameState frame_cam_state_{};
    UpscaleCameraTracker camera_tracker_{};
    const char* proof_fault_reason_ = "off";
    const d3d12::ComObject* last_device_ = nullptr;
    const d3d12::ComObject* last_queue_ = nullptr;
    d3d12::ComObject* fence_ = nullptr;
    std::uint64_t fence_val_ = 0ULL;
    d3d12::ComObject* cmd_list_ = nullptr;
    d3d12::ComObject* srv_uav_heap_ = nullptr;
    d3d12::ComObject* t3_zero_ = nullptr;
    d3d12::ComObject* t4_zero_ = nullptr;
    d3d12::ComObject* prev_hdr_copy_ = nullptr;
    d3d12::ComObject* u0_mv_ = nullptr;
    d3d12::ComObject* u1_reactive_ = nullptr;
    d3d12::ComObject* u2_trans_ = nullptr;
    std::size_t cur_slot_ = kNoSlot;
    std::uint64_t cur_frame_id_ = 0ULL;
    std::uint64_t frame_capture_utc_ms_ = 0ULL;
    std::uint64_t last_still_rb_ms_ = 0ULL;
    std::uint64_t last_pan_rb_ms_ = 0ULL;
    std::uint64_t prev_cam_frame_ = 0ULL;
    std::uint64_t prev_hdr_frame_ = 0ULL;
    std::uint64_t last_good_frame_ = 0ULL;
    std::uint64_t proof_dispatches_ = 0ULL;
    std::uint64_t proof_hdr_copies_ = 0ULL;
    std::uint64_t proof_readbacks_ = 0ULL;
    std::uint64_t proof_h07_inspections_ = 0ULL;
    std::uint64_t proof_events_emitted_ = 0ULL;
    std::uint64_t h13_seen_ = 0ULL;
    std::uint64_t h07_seen_ = 0ULL;
    EmbeddedDxbc cs_blob_{};
    MotionVectorSerializer serializer_{.fn = &serialize_default_mv_root_sig, .user = nullptr};
    MvProofLogSink log_sink_{};
    MotionVectorPipeline mv_pipeline_{};
    std::array<DeferredEntry, kDeferredReleaseCap> deferred_{};
    std::array<Slot, kMvProofSlots> slots_{};
    std::uint32_t desc_inc_size_ = 0U;
    std::uint32_t deferred_count_ = 0U;
    std::uint32_t width_ = 0U;
    std::uint32_t height_ = 0U;
    std::uint32_t depth_fmt_ = 0U;
    std::uint32_t hdr_fmt_ = 0U;
    std::uint32_t scene_epoch_ = 0U;
    std::uint32_t motion_burst_id_ = 0U;
    std::uint32_t consec_still_frames_ = 0U;
    std::uint32_t prev_cam_epoch_ = 0U;
    std::uint32_t prev_hdr_epoch_ = 0U;
    std::uint32_t gap_count_ = 0U;
    bool spec_enabled_ = false;
    bool proof_active_ = false;
    bool proof_faulted_ = false;
    bool gpu_ownership_uncertain_ = false;
    bool was_active_on_ = false;
    bool core_ready_ = false;
    bool sized_ready_ = false;
    bool frame_cam_captured_ = false;
    bool frame_pre_hdr_copied_ = false;
    bool frame_post_copied_ = false;
    bool frame_h07_done_ = false;
    bool in_motion_ = false;
    bool pan_qualified_in_motion_ = false;
    bool last_frame_was_reset_ = false;
    bool prev_cam_valid_ = false;
    bool prev_hdr_valid_ = false;
};

} // namespace tgwv2::gfx

#endif
