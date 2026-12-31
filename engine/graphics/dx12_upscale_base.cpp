#include "graphics/dx12_upscale_base.hpp"

#include <algorithm>
#include <bit>
#include <numbers>

namespace tgwv2::gfx {
namespace {

constexpr std::uint32_t kMinRenderDim = 64U;
constexpr std::uint32_t kMaxRenderDim = 16384U;
constexpr std::uint32_t kBaseJitterPhases = 8U;
constexpr std::uint32_t kMaxJitterPhases = 128U;
constexpr double kMinMatrixDetD = 1e-12;
constexpr float kOrthoWThreshold = 0.01F;
constexpr float kMinProjScale = 1e-4F;
constexpr float kMinPerspZToW = 0.5F;
constexpr float kNativeAaMipBias = -0.50F;
constexpr float kMinMipLodBias = -3.0F;
// GlyphX world units (terrain cell = 40 units): >400 units in 1 frame indicates minimap jump/cut.
constexpr double kJumpCutDistSqD = 400.0 * 400.0;
constexpr double kJumpCutMinFwdDotSqD = 0.90 * 0.90;
constexpr float kDefaultParticleThresh = 0.08F;

using Mat4D = std::array<double, 16U>;

struct JumpCheck {
    Vec3 prev_eye{};
    Vec3 curr_eye{};
    Vec3 prev_fwd{};
    Vec3 curr_fwd{};
};

bool finite_f32(float x) {
    return (std::bit_cast<std::uint32_t>(x) & 0x7F800000U) != 0x7F800000U;
}

bool finite_f64(double x) {
    return (std::bit_cast<std::uint64_t>(x) & 0x7FF0000000000000ULL) != 0x7FF0000000000000ULL;
}

float abs_f32(float x) {
    return std::bit_cast<float>(std::bit_cast<std::uint32_t>(x) & 0x7FFFFFFFU);
}

double abs_f64(double x) {
    return std::bit_cast<double>(std::bit_cast<std::uint64_t>(x) & 0x7FFFFFFFFFFFFFFFULL);
}

bool all_finite(const Mat4& m) {
    return std::ranges::all_of(m, finite_f32);
}

bool all_finite_d(const Mat4D& m) {
    return std::ranges::all_of(m, finite_f64);
}

bool all_finite_vec3(const Vec3& v) {
    return finite_f32(v[0]) && finite_f32(v[1]) && finite_f32(v[2]);
}

Mat4D mat4_to_d(const Mat4& m) {
    Mat4D out{};
    for (std::size_t i = 0U; i < 16U; ++i) {
        out[i] = static_cast<double>(m[i]);
    }
    return out;
}

Mat4 mat4_from_d(const Mat4D& m) {
    Mat4 out{};
    for (std::size_t i = 0U; i < 16U; ++i) {
        out[i] = static_cast<float>(m[i]);
    }
    return out;
}

// Applies T(+eye) * vp in double so camera-relative points (p - eye) project identically to world points p.
Mat4D shift_vp_by_eye(const Vec3& eye, const Mat4D& vp) {
    Mat4D out = vp;
    const auto ex = static_cast<double>(eye[0]);
    const auto ey = static_cast<double>(eye[1]);
    const auto ez = static_cast<double>(eye[2]);
    for (std::size_t col = 0U; col < 4U; ++col) {
        out[12U + col] = (ex * vp[0U + col]) + (ey * vp[4U + col]) + (ez * vp[8U + col]) + vp[12U + col];
    }
    return out;
}

Mat4D mat4_mul_d(const Mat4& lhs, const Mat4& rhs) {
    Mat4D out{};
    for (std::size_t row = 0U; row < 4U; ++row) {
        for (std::size_t col = 0U; col < 4U; ++col) {
            out[(row * 4U) + col] = (static_cast<double>(lhs[(row * 4U) + 0U]) * static_cast<double>(rhs[0U + col])) +
                                    (static_cast<double>(lhs[(row * 4U) + 1U]) * static_cast<double>(rhs[4U + col])) +
                                    (static_cast<double>(lhs[(row * 4U) + 2U]) * static_cast<double>(rhs[8U + col])) +
                                    (static_cast<double>(lhs[(row * 4U) + 3U]) * static_cast<double>(rhs[12U + col]));
        }
    }
    return out;
}

bool mat4_invert_d(const Mat4D& m, Mat4& out) {
    if (!all_finite_d(m)) {
        return false;
    }
    const double s0 = (m[0] * m[5]) - (m[4] * m[1]);
    const double s1 = (m[0] * m[6]) - (m[4] * m[2]);
    const double s2 = (m[0] * m[7]) - (m[4] * m[3]);
    const double s3 = (m[1] * m[6]) - (m[5] * m[2]);
    const double s4 = (m[1] * m[7]) - (m[5] * m[3]);
    const double s5 = (m[2] * m[7]) - (m[6] * m[3]);

    const double c5 = (m[10] * m[15]) - (m[14] * m[11]);
    const double c4 = (m[9] * m[15]) - (m[13] * m[11]);
    const double c3 = (m[9] * m[14]) - (m[13] * m[10]);
    const double c2 = (m[8] * m[15]) - (m[12] * m[11]);
    const double c1 = (m[8] * m[14]) - (m[12] * m[10]);
    const double c0 = (m[8] * m[13]) - (m[12] * m[9]);

    const double det = (s0 * c5) - (s1 * c4) + (s2 * c3) + (s3 * c2) - (s4 * c1) + (s5 * c0);
    if (!finite_f64(det) || abs_f64(det) <= kMinMatrixDetD) {
        return false;
    }
    const double inv_det = 1.0 / det;
    out[0] = static_cast<float>(((m[5] * c5) - (m[6] * c4) + (m[7] * c3)) * inv_det);
    out[1] = static_cast<float>(((-m[1] * c5) + (m[2] * c4) - (m[3] * c3)) * inv_det);
    out[2] = static_cast<float>(((m[13] * s5) - (m[14] * s4) + (m[15] * s3)) * inv_det);
    out[3] = static_cast<float>(((-m[9] * s5) + (m[10] * s4) - (m[11] * s3)) * inv_det);

    out[4] = static_cast<float>(((-m[4] * c5) + (m[6] * c2) - (m[7] * c1)) * inv_det);
    out[5] = static_cast<float>(((m[0] * c5) - (m[2] * c2) + (m[3] * c1)) * inv_det);
    out[6] = static_cast<float>(((-m[12] * s5) + (m[14] * s2) - (m[15] * s1)) * inv_det);
    out[7] = static_cast<float>(((m[8] * s5) - (m[10] * s2) + (m[11] * s1)) * inv_det);

    out[8] = static_cast<float>(((m[4] * c4) - (m[5] * c2) + (m[7] * c0)) * inv_det);
    out[9] = static_cast<float>(((-m[0] * c4) + (m[1] * c2) - (m[3] * c0)) * inv_det);
    out[10] = static_cast<float>(((m[12] * s4) - (m[13] * s2) + (m[15] * s0)) * inv_det);
    out[11] = static_cast<float>(((-m[8] * s4) + (m[9] * s2) - (m[11] * s0)) * inv_det);

    out[12] = static_cast<float>(((-m[4] * c3) + (m[5] * c1) - (m[6] * c0)) * inv_det);
    out[13] = static_cast<float>(((m[0] * c3) - (m[1] * c1) + (m[2] * c0)) * inv_det);
    out[14] = static_cast<float>(((-m[12] * s3) + (m[13] * s1) - (m[14] * s0)) * inv_det);
    out[15] = static_cast<float>(((m[8] * s3) - (m[9] * s1) + (m[10] * s0)) * inv_det);
    return all_finite(out);
}

// -nostdlib log2(x) for positive finite float32 using IEEE-754 exponent + atanh series (<1e-6 error).
float log2_pos_f32(float x) {
    const auto bits = std::bit_cast<std::uint32_t>(x);
    const int exp = static_cast<int>((bits >> 23U) & 0xFFU) - 127;
    const auto mant = std::bit_cast<float>((bits & 0x007FFFFFU) | 0x3F800000U);
    const float t = (mant - 1.0F) / (mant + 1.0F);
    const float t2 = t * t;
    const float poly =
        1.0F + (t2 * ((1.0F / 3.0F) + (t2 * ((1.0F / 5.0F) + (t2 * ((1.0F / 7.0F) + (t2 * (1.0F / 9.0F))))))));
    const float ln_mant = 2.0F * t * poly;
    return static_cast<float>(exp) + (ln_mant * std::numbers::log2e_v<float>);
}

std::uint32_t scale_dim_even(std::uint32_t dim, UpscaleMode mode) {
    std::uint32_t num = dim;
    std::uint32_t den = 1U;
    switch (mode) {
    case UpscaleMode::kPerformance:
        den = 2U;
        break;
    case UpscaleMode::kBalanced:
        num = dim * 10U;
        den = 17U;
        break;
    case UpscaleMode::kQuality:
        num = dim * 2U;
        den = 3U;
        break;
    case UpscaleMode::kUltraPerformance:
        den = 3U;
        break;
    case UpscaleMode::kNativeAa:
    case UpscaleMode::kOff:
    default:
        return dim;
    }
    std::uint32_t scaled = (num + (den / 2U)) / den;
    scaled &= ~1U;
    return std::clamp(scaled, kMinRenderDim, dim);
}

bool camera_jumped(const JumpCheck& jc) {
    const double dx = static_cast<double>(jc.curr_eye[0]) - static_cast<double>(jc.prev_eye[0]);
    const double dy = static_cast<double>(jc.curr_eye[1]) - static_cast<double>(jc.prev_eye[1]);
    const double dz = static_cast<double>(jc.curr_eye[2]) - static_cast<double>(jc.prev_eye[2]);
    const double dist_sq = (dx * dx) + (dy * dy) + (dz * dz);
    if (!finite_f64(dist_sq) || dist_sq > kJumpCutDistSqD) {
        return true;
    }
    const double prev_len2 = (static_cast<double>(jc.prev_fwd[0]) * static_cast<double>(jc.prev_fwd[0])) +
                             (static_cast<double>(jc.prev_fwd[1]) * static_cast<double>(jc.prev_fwd[1])) +
                             (static_cast<double>(jc.prev_fwd[2]) * static_cast<double>(jc.prev_fwd[2]));
    const double curr_len2 = (static_cast<double>(jc.curr_fwd[0]) * static_cast<double>(jc.curr_fwd[0])) +
                             (static_cast<double>(jc.curr_fwd[1]) * static_cast<double>(jc.curr_fwd[1])) +
                             (static_cast<double>(jc.curr_fwd[2]) * static_cast<double>(jc.curr_fwd[2]));
    if (!finite_f64(prev_len2) || !finite_f64(curr_len2) || prev_len2 <= 0.0 || curr_len2 <= 0.0) {
        return true;
    }
    const double dot_fwd = (static_cast<double>(jc.prev_fwd[0]) * static_cast<double>(jc.curr_fwd[0])) +
                           (static_cast<double>(jc.prev_fwd[1]) * static_cast<double>(jc.curr_fwd[1])) +
                           (static_cast<double>(jc.prev_fwd[2]) * static_cast<double>(jc.curr_fwd[2]));
    if (!finite_f64(dot_fwd) || dot_fwd <= 0.0) {
        return true;
    }
    return (dot_fwd * dot_fwd) < (kJumpCutMinFwdDotSqD * prev_len2 * curr_len2);
}

bool valid_camera_input(const CameraFrameInput& in) {
    const bool dims_ok = in.display_w >= kMinRenderDim && in.display_h >= kMinRenderDim &&
                         in.display_w <= kMaxRenderDim && in.display_h <= kMaxRenderDim &&
                         in.render_w <= in.display_w && in.render_h <= in.display_h;
    const bool planes_ok = finite_f32(in.near_z) && finite_f32(in.far_z) && in.near_z > 0.0F && in.far_z > in.near_z;
    return dims_ok && planes_ok && all_finite(in.view) && all_finite_vec3(in.eye_pos) &&
           all_finite_vec3(in.forward_dir) && is_main_scene_perspective_projection(in.proj, in.render_w, in.render_h);
}

struct FrameFillArgs {
    const CameraFrameInput* in = nullptr;
    const Mat4* inv_curr_vp = nullptr;
    const Mat4* prev_vp = nullptr;
    JitterOffset jitter_px{};
    JitterOffset curr_jitter_uv{};
    JitterOffset prev_jitter_uv{};
    std::uint32_t phases = 0U;
    std::uint32_t frame_index = 0U;
    bool reset = true;
};

void fill_frame_state(const FrameFillArgs& args, UpscaleFrameState& out) {
    const CameraFrameInput& in = *args.in;
    out.valid = true;
    out.reset = args.reset;
    out.jitter_phase_count = args.phases;
    out.jitter_index = (args.phases > 0U) ? (args.frame_index % args.phases) : 0U;
    out.jitter_px = args.jitter_px;
    out.mip_lod_bias = compute_mip_lod_bias(in.mode, in.render_w, in.display_w);
    out.jittered_proj = in.proj;
    if (args.phases > 0U) {
        static_cast<void>(apply_projection_jitter(out.jittered_proj, args.jitter_px, in.render_w, in.render_h));
    }
    out.cb.inv_view_proj_curr = *args.inv_curr_vp;
    out.cb.view_proj_prev = *args.prev_vp;
    out.cb.viewport_size = {
        static_cast<float>(in.render_w),
        static_cast<float>(in.render_h),
        1.0F / static_cast<float>(in.render_w),
        1.0F / static_cast<float>(in.render_h),
    };
    out.cb.jitter_uv = {args.curr_jitter_uv.x, args.curr_jitter_uv.y, args.prev_jitter_uv.x, args.prev_jitter_uv.y};
    out.cb.near_far_params = {in.near_z, in.far_z, kDefaultParticleThresh, 1.0F};
}

} // namespace

UpscaleMode upscale_mode_from_detail(std::uint32_t upscale_detail) {
    switch (upscale_detail) {
    case 0U:
        return UpscaleMode::kPerformance;
    case 1U:
        return UpscaleMode::kBalanced;
    case 2U:
        return UpscaleMode::kQuality;
    case 3U:
        return UpscaleMode::kNativeAa;
    case 4U:
        return UpscaleMode::kOff;
    case 5U:
        return UpscaleMode::kUltraPerformance;
    default:
        return UpscaleMode::kOff;
    }
}

Resolution2D compute_render_resolution(std::uint32_t display_w, std::uint32_t display_h, UpscaleMode mode) {
    if (display_w < kMinRenderDim || display_h < kMinRenderDim || display_w > kMaxRenderDim ||
        display_h > kMaxRenderDim) {
        return {};
    }
    return {.width = scale_dim_even(display_w, mode), .height = scale_dim_even(display_h, mode)};
}

std::uint32_t compute_jitter_phase_count(std::uint32_t render_w, std::uint32_t display_w) {
    if (render_w == 0U || display_w == 0U || render_w > display_w) {
        return 0U;
    }
    const float ratio = static_cast<float>(display_w) / static_cast<float>(render_w);
    const float raw = static_cast<float>(kBaseJitterPhases) * ratio * ratio;
    if (!finite_f32(raw) || raw >= static_cast<float>(kMaxJitterPhases)) {
        return kMaxJitterPhases;
    }
    const auto floored = static_cast<std::uint32_t>(raw);
    const std::uint32_t ceiled = (raw > static_cast<float>(floored)) ? (floored + 1U) : floored;
    return std::clamp(ceiled, kBaseJitterPhases, kMaxJitterPhases);
}

float halton_radical_inverse(std::uint32_t index, HaltonBase base) {
    const auto base_u32 = static_cast<std::uint32_t>(base);
    if (base_u32 < 2U) {
        return 0.0F;
    }
    float f = 1.0F;
    float r = 0.0F;
    const float inv_base = 1.0F / static_cast<float>(base_u32);
    std::uint32_t i = index;
    while (i > 0U) {
        f *= inv_base;
        r += f * static_cast<float>(i % base_u32);
        i /= base_u32;
    }
    return r;
}

JitterOffset compute_jitter_offset(std::uint32_t frame_index, std::uint32_t phase_count) {
    if (phase_count == 0U) {
        return {};
    }
    const std::uint32_t halton_idx = (frame_index % phase_count) + 1U;
    return {
        .x = halton_radical_inverse(halton_idx, HaltonBase::kBase2) - 0.5F,
        .y = halton_radical_inverse(halton_idx, HaltonBase::kBase3) - 0.5F,
    };
}

bool apply_projection_jitter(Mat4& proj, JitterOffset px_jitter, std::uint32_t render_w, std::uint32_t render_h) {
    if (render_w == 0U || render_h == 0U || !finite_f32(px_jitter.x) || !finite_f32(px_jitter.y)) {
        return false;
    }
    const float z_to_w = proj[11];
    if (!finite_f32(z_to_w) || abs_f32(z_to_w) < kMinPerspZToW) {
        return false;
    }
    // Scale by proj[2][3] so jitter shifts screen UV by (+jx/W, +jy/H) for both RH (m23=-1) and LH (m23=+1).
    proj[8] += ((2.0F * px_jitter.x) / static_cast<float>(render_w)) * z_to_w;
    proj[9] += ((-2.0F * px_jitter.y) / static_cast<float>(render_h)) * z_to_w;
    return true;
}

bool is_main_scene_perspective_projection(const Mat4& proj, std::uint32_t render_w, std::uint32_t render_h) {
    if (render_w < kMinRenderDim || render_h < kMinRenderDim || !all_finite(proj)) {
        return false;
    }
    // Reject orthographic projections (shadowmaps, UI) where proj[3][3] == 1.
    if (abs_f32(proj[15]) > kOrthoWThreshold) {
        return false;
    }
    // Require valid non-degenerate perspective projection terms (m00, m11, m23).
    return abs_f32(proj[0]) >= kMinProjScale && abs_f32(proj[5]) >= kMinProjScale && abs_f32(proj[11]) >= kMinPerspZToW;
}

Mat4 mat4_mul(const Mat4& lhs, const Mat4& rhs) {
    return mat4_from_d(mat4_mul_d(lhs, rhs));
}

bool mat4_invert(const Mat4& m, Mat4& out) {
    if (!all_finite(m)) {
        return false;
    }
    return mat4_invert_d(mat4_to_d(m), out);
}

float compute_mip_lod_bias(UpscaleMode mode, std::uint32_t render_w, std::uint32_t display_w) {
    if (mode == UpscaleMode::kOff || render_w == 0U || display_w == 0U || render_w > display_w) {
        return 0.0F;
    }
    if (mode == UpscaleMode::kNativeAa || render_w == display_w) {
        return kNativeAaMipBias;
    }
    const float ratio = static_cast<float>(render_w) / static_cast<float>(display_w);
    return std::clamp(log2_pos_f32(ratio) - 1.0F, kMinMipLodBias, 0.0F);
}

void UpscaleCameraTracker::invalidate() {
    valid_ = false;
    frame_camera_captured_ = false;
    cached_frame_state_ = {};
    frame_index_ = 0U;
    prev_jitter_uv_ = {};
}

void UpscaleCameraTracker::begin_frame() {
    frame_camera_captured_ = false;
    cached_frame_state_ = {};
}

bool UpscaleCameraTracker::begin_scene_camera_for_frame(const CameraFrameInput& in, UpscaleFrameState& out) {
    out = {};
    if (!valid_camera_input(in)) {
        ++camera_reject_count_;
        return false;
    }
    if (frame_camera_captured_) {
        out = cached_frame_state_;
        return true;
    }
    if (!begin_scene_camera(in, out)) {
        return false;
    }
    cached_frame_state_ = out;
    frame_camera_captured_ = true;
    return true;
}

bool UpscaleCameraTracker::begin_scene_camera(const CameraFrameInput& in, UpscaleFrameState& out) {
    out = {};
    if (!valid_camera_input(in)) {
        ++camera_reject_count_;
        return false;
    }
    const Mat4D curr_vp_d = mat4_mul_d(in.view, in.proj);
    const Mat4D curr_rel_d = shift_vp_by_eye(in.eye_pos, curr_vp_d);
    Mat4 inv_curr_rel{};
    if (!mat4_invert_d(curr_rel_d, inv_curr_rel)) {
        ++camera_reject_count_;
        return false;
    }
    const bool state_changed = !valid_ || in.render_w != render_w_ || in.render_h != render_h_ ||
                               in.display_w != display_w_ || in.display_h != display_h_ || in.mode != mode_;
    const bool reset =
        state_changed ||
        camera_jumped(
            {.prev_eye = prev_eye_, .curr_eye = in.eye_pos, .prev_fwd = prev_fwd_, .curr_fwd = in.forward_dir});
    const Mat4 prev_rel = mat4_from_d(reset ? curr_rel_d : shift_vp_by_eye(in.eye_pos, prev_view_proj_d_));
    if (!all_finite(prev_rel)) {
        ++camera_reject_count_;
        return false;
    }
    if (reset) {
        frame_index_ = 0U;
        ++reset_count_;
    }
    const std::uint32_t phases =
        (in.mode == UpscaleMode::kOff) ? 0U : compute_jitter_phase_count(in.render_w, in.display_w);
    const JitterOffset jitter_px = compute_jitter_offset(frame_index_, phases);
    const JitterOffset curr_jitter_uv{
        .x = jitter_px.x / static_cast<float>(in.render_w),
        .y = jitter_px.y / static_cast<float>(in.render_h),
    };
    fill_frame_state(
        {
            .in = &in,
            .inv_curr_vp = &inv_curr_rel,
            .prev_vp = &prev_rel,
            .jitter_px = jitter_px,
            .curr_jitter_uv = curr_jitter_uv,
            .prev_jitter_uv = reset ? curr_jitter_uv : prev_jitter_uv_,
            .phases = phases,
            .frame_index = frame_index_,
            .reset = reset,
        },
        out);
    valid_ = true;
    render_w_ = in.render_w;
    render_h_ = in.render_h;
    display_w_ = in.display_w;
    display_h_ = in.display_h;
    mode_ = in.mode;
    prev_view_proj_d_ = curr_vp_d;
    prev_eye_ = in.eye_pos;
    prev_fwd_ = in.forward_dir;
    prev_jitter_uv_ = curr_jitter_uv;
    ++frame_index_;
    ++camera_accept_count_;
    return true;
}

} // namespace tgwv2::gfx
