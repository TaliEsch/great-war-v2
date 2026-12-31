#ifndef TGWV2_DX12_UPSCALE_BASE_HPP
#define TGWV2_DX12_UPSCALE_BASE_HPP

#include <array>
#include <bit>
#include <cstdint>

namespace tgwv2::gfx {

inline bool finite_f32(float x) {
    return (std::bit_cast<std::uint32_t>(x) & 0x7F800000U) != 0x7F800000U;
}

inline bool finite_f64(double x) {
    return (std::bit_cast<std::uint64_t>(x) & 0x7FF0000000000000ULL) != 0x7FF0000000000000ULL;
}

inline float abs_f32(float x) {
    return std::bit_cast<float>(std::bit_cast<std::uint32_t>(x) & 0x7FFFFFFFU);
}

inline double abs_f64(double x) {
    return std::bit_cast<double>(std::bit_cast<std::uint64_t>(x) & 0x7FFFFFFFFFFFFFFFULL);
}

// -nostdlib double square root for positive finite inputs (6 Newton steps -> full 53-bit precision).
inline double sqrt_pos_f64(double x) {
    if (!finite_f64(x) || x <= 0.0) {
        return 0.0;
    }
    const auto bits = std::bit_cast<std::uint64_t>(x);
    const std::uint64_t guess_bits = ((bits >> 1U) + (0x3FF0000000000000ULL >> 1U)) & 0x7FFFFFFFFFFFFFFFULL;
    auto y = std::bit_cast<double>(guess_bits);
    for (int i = 0; i < 6; ++i) {
        y = 0.5 * (y + (x / y));
    }
    return y;
}

// Matches stock Options -> Video UpscaleDetail values (0..4) plus optional Ultra Performance.
enum class UpscaleMode : std::uint8_t {
    kPerformance = 0U,
    kBalanced = 1U,
    kQuality = 2U,
    kNativeAa = 3U,
    kOff = 4U,
    kUltraPerformance = 5U,
};

struct Resolution2D {
    std::uint32_t width = 0U;
    std::uint32_t height = 0U;
};

struct JitterOffset {
    float x = 0.0F;
    float y = 0.0F;
};

// Row-major 4x4 matrix stored for row-vector multiplication (v * M, matching ww1_motion_vectors_cs.hlsl).
// Stock PerDrawCB matrices read by ww1_xegtao_ps.hlsl / ww1_shadow_mask_ps.hlsl use column-vector (M * v)
// layout, so Drop 3B callers feeding PerDrawCB matrices here must transpose them explicitly.
using Mat4 = std::array<float, 16U>;
using Vec3 = std::array<float, 3U>;

// 16-byte aligned constant buffer matching engine/graphics/shaders/ww1_motion_vectors_cs.hlsl (b0).
// UpscaleCameraTracker populates inv_view_proj_curr and view_proj_prev in camera-relative space (p - curr_eye)
// so float32 GPU reprojection stays sub-millipixel accurate at +-15000 GlyphX battlefield coordinates.
struct alignas(16) MotionVectorConstants {
    Mat4 inv_view_proj_curr{};
    Mat4 view_proj_prev{};
    std::array<float, 4U> viewport_size{};
    std::array<float, 4U> jitter_uv{};
    std::array<float, 4U> near_far_params{};
};

static_assert(sizeof(MotionVectorConstants) == 176U, "MotionVectorConstants must match HLSL MotionVectorCB");

// Unjittered scene camera input; view and proj must use row-major / row-vector (v * M) convention.
struct CameraFrameInput {
    Mat4 view{};
    Mat4 proj{};
    Vec3 eye_pos{};
    Vec3 forward_dir{};
    float near_z = 1.0F;
    float far_z = 12000.0F;
    std::uint32_t render_w = 0U;
    std::uint32_t render_h = 0U;
    std::uint32_t display_w = 0U;
    std::uint32_t display_h = 0U;
    UpscaleMode mode = UpscaleMode::kOff;
};

enum class CameraResetReason : std::uint8_t {
    kNone = 0U,
    kInit = 1U,
    kResize = 2U,
    kMode = 3U,
    kPosJump = 4U,
    kRotJump = 5U,
    kInvalidFwd = 6U,
};

struct UpscaleFrameState {
    bool valid = false;
    bool reset = true;
    CameraResetReason reset_reason = CameraResetReason::kInit;
    float delta_eye_u = 0.0F;
    float fwd_dot = 1.0F;
    float view_max_delta = 0.0F;
    float proj_max_delta = 0.0F;
    std::uint32_t jitter_phase_count = 0U;
    std::uint32_t jitter_index = 0U;
    JitterOffset jitter_px{};
    float mip_lod_bias = 0.0F;
    Mat4 jittered_proj{};
    MotionVectorConstants cb{};
    std::array<double, 16U> curr_inv_view_proj_d{};
    std::array<double, 16U> prev_view_proj_d{};
};

enum class HaltonBase : std::uint8_t {
    kBase2 = 2U,
    kBase3 = 3U,
};

const char* camera_reset_reason_name(CameraResetReason reason);
UpscaleMode upscale_mode_from_detail(std::uint32_t upscale_detail);
Resolution2D compute_render_resolution(std::uint32_t display_w, std::uint32_t display_h, UpscaleMode mode);
std::uint32_t compute_jitter_phase_count(std::uint32_t render_w, std::uint32_t display_w);
float halton_radical_inverse(std::uint32_t index, HaltonBase base);
JitterOffset compute_jitter_offset(std::uint32_t frame_index, std::uint32_t phase_count);
bool apply_projection_jitter(Mat4& proj, JitterOffset px_jitter, std::uint32_t render_w, std::uint32_t render_h);
bool is_main_scene_perspective_projection(const Mat4& proj, std::uint32_t render_w, std::uint32_t render_h);
Mat4 mat4_transpose(const Mat4& m);
Vec3 extract_rh_forward_from_view(const Mat4& row_vec_view);
Mat4 mat4_mul(const Mat4& lhs, const Mat4& rhs);
bool mat4_invert(const Mat4& m, Mat4& out);
float compute_mip_lod_bias(UpscaleMode mode, std::uint32_t render_w, std::uint32_t display_w);

// Tracks unjittered camera ViewProj history, filters non-scene/ortho passes, computes Halton(2,3)
// sub-pixel jitter, detects jump-cut/resize resets, and populates MotionVectorCB for FSR/DLSS.
class UpscaleCameraTracker {
  public:
    void invalidate();
    void begin_frame();
    bool begin_scene_camera(const CameraFrameInput& in, UpscaleFrameState& out);
    bool begin_scene_camera_for_frame(const CameraFrameInput& in, UpscaleFrameState& out);

    [[nodiscard]] std::uint64_t reset_count() const {
        return reset_count_;
    }
    [[nodiscard]] std::uint64_t camera_accept_count() const {
        return camera_accept_count_;
    }
    [[nodiscard]] std::uint64_t camera_reject_count() const {
        return camera_reject_count_;
    }

  private:
    void commit_camera_state(const CameraFrameInput& in, const std::array<double, 16U>& curr_vp_d,
                             JitterOffset curr_jitter_uv);

    bool valid_ = false;
    bool frame_camera_captured_ = false;
    UpscaleFrameState cached_frame_state_{};
    std::uint32_t frame_index_ = 0U;
    std::uint32_t render_w_ = 0U;
    std::uint32_t render_h_ = 0U;
    std::uint32_t display_w_ = 0U;
    std::uint32_t display_h_ = 0U;
    UpscaleMode mode_ = UpscaleMode::kOff;
    std::array<double, 16U> prev_view_proj_d_{};
    Mat4 prev_view_{};
    Mat4 prev_proj_{};
    Vec3 prev_eye_{};
    Vec3 prev_fwd_{};
    JitterOffset prev_jitter_uv_{};
    std::uint64_t reset_count_ = 0ULL;
    std::uint64_t camera_accept_count_ = 0ULL;
    std::uint64_t camera_reject_count_ = 0ULL;
};

} // namespace tgwv2::gfx

#endif
