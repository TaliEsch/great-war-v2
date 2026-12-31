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
constexpr float kMinSceneFarZ = 500.0F;
constexpr float kMinFarNearRatio = 100.0F;
constexpr float kAspectMinScale = 0.85F;
constexpr float kAspectMaxScale = 1.15F;
constexpr float kZRowMinScale = 0.85F;
constexpr float kZRowMaxScale = 1.15F;
constexpr float kNativeAaMipBias = -0.50F;
constexpr float kMinMipLodBias = -3.0F;
// GlyphX world units (terrain cell = 40 units): >400 units in 1 frame indicates minimap jump/cut.
constexpr double kJumpCutDistSqD = 400.0 * 400.0;
constexpr double kJumpCutMinFwdDotD = 0.90;
constexpr float kDefaultParticleThresh = 0.08F;

using Mat4D = std::array<double, 16U>;

struct JumpCheck {
    Vec3 prev_eye{};
    Vec3 curr_eye{};
    Vec3 prev_fwd{};
    Vec3 curr_fwd{};
};

struct JumpEval {
    CameraResetReason reason = CameraResetReason::kNone;
    float delta_eye_u = 0.0F;
    float fwd_dot = 1.0F;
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

// -nostdlib double square root for positive finite inputs (6 Newton steps -> full 53-bit precision).
double sqrt_pos_f64(double x) {
    if (!finite_f64(x) || x <= 0.0) {
        return 0.0;
    }
    const auto bits = std::bit_cast<std::uint64_t>(x);
    const std::uint64_t guess_bits = ((bits >> 1U) + (0x3FF0000000000000ULL >> 1U)) & 0x7FFFFFFFFFFFFFFFULL;
    double y = std::bit_cast<double>(guess_bits);
    for (int i = 0; i < 6; ++i) {
        y = 0.5 * (y + (x / y));
    }
    return y;
}

float max_mat4_delta(const Mat4& a, const Mat4& b) {
    float max_d = 0.0F;
    for (std::size_t i = 0U; i < 16U; ++i) {
        const float d = abs_f32(a[i] - b[i]);
        if (d > max_d) {
            max_d = d;
        }
    }
    return max_d;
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

bool mat4_invert_d_full(const Mat4D& m, Mat4D& out_d) {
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
    out_d[0] = ((m[5] * c5) - (m[6] * c4) + (m[7] * c3)) * inv_det;
    out_d[1] = ((-m[1] * c5) + (m[2] * c4) - (m[3] * c3)) * inv_det;
    out_d[2] = ((m[13] * s5) - (m[14] * s4) + (m[15] * s3)) * inv_det;
    out_d[3] = ((-m[9] * s5) + (m[10] * s4) - (m[11] * s3)) * inv_det;

    out_d[4] = ((-m[4] * c5) + (m[6] * c2) - (m[7] * c1)) * inv_det;
    out_d[5] = ((m[0] * c5) - (m[2] * c2) + (m[3] * c1)) * inv_det;
    out_d[6] = ((-m[12] * s5) + (m[14] * s2) - (m[15] * s1)) * inv_det;
    out_d[7] = ((m[8] * s5) - (m[10] * s2) + (m[11] * s1)) * inv_det;

    out_d[8] = ((m[4] * c4) - (m[5] * c2) + (m[7] * c0)) * inv_det;
    out_d[9] = ((-m[0] * c4) + (m[1] * c2) - (m[3] * c0)) * inv_det;
    out_d[10] = ((m[12] * s4) - (m[13] * s2) + (m[15] * s0)) * inv_det;
    out_d[11] = ((-m[8] * s4) + (m[9] * s2) - (m[11] * s0)) * inv_det;

    out_d[12] = ((-m[4] * c3) + (m[5] * c1) - (m[6] * c0)) * inv_det;
    out_d[13] = ((m[0] * c3) - (m[1] * c1) + (m[2] * c0)) * inv_det;
    out_d[14] = ((-m[12] * s3) + (m[13] * s1) - (m[14] * s0)) * inv_det;
    out_d[15] = ((m[8] * s3) - (m[9] * s1) + (m[10] * s0)) * inv_det;
    return all_finite_d(out_d);
}

bool mat4_invert_d(const Mat4D& m, Mat4& out) {
    Mat4D inv_d{};
    if (!mat4_invert_d_full(m, inv_d)) {
        return false;
    }
    out = mat4_from_d(inv_d);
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

JumpEval evaluate_camera_jump(const JumpCheck& jc) {
    JumpEval out{};
    const double dx = static_cast<double>(jc.curr_eye[0]) - static_cast<double>(jc.prev_eye[0]);
    const double dy = static_cast<double>(jc.curr_eye[1]) - static_cast<double>(jc.prev_eye[1]);
    const double dz = static_cast<double>(jc.curr_eye[2]) - static_cast<double>(jc.prev_eye[2]);
    const double dist_sq = (dx * dx) + (dy * dy) + (dz * dz);
    out.delta_eye_u = finite_f64(dist_sq) ? static_cast<float>(sqrt_pos_f64(dist_sq)) : 0.0F;
    const double prev_len2 = (static_cast<double>(jc.prev_fwd[0]) * static_cast<double>(jc.prev_fwd[0])) +
                             (static_cast<double>(jc.prev_fwd[1]) * static_cast<double>(jc.prev_fwd[1])) +
                             (static_cast<double>(jc.prev_fwd[2]) * static_cast<double>(jc.prev_fwd[2]));
    const double curr_len2 = (static_cast<double>(jc.curr_fwd[0]) * static_cast<double>(jc.curr_fwd[0])) +
                             (static_cast<double>(jc.curr_fwd[1]) * static_cast<double>(jc.curr_fwd[1])) +
                             (static_cast<double>(jc.curr_fwd[2]) * static_cast<double>(jc.curr_fwd[2]));
    const bool fwd_valid = finite_f64(prev_len2) && finite_f64(curr_len2) && prev_len2 > 0.0 && curr_len2 > 0.0;
    const double dot_raw = (static_cast<double>(jc.prev_fwd[0]) * static_cast<double>(jc.curr_fwd[0])) +
                           (static_cast<double>(jc.prev_fwd[1]) * static_cast<double>(jc.curr_fwd[1])) +
                           (static_cast<double>(jc.prev_fwd[2]) * static_cast<double>(jc.curr_fwd[2]));
    const double norm_dot =
        (fwd_valid && finite_f64(dot_raw)) ? (dot_raw / sqrt_pos_f64(prev_len2 * curr_len2)) : -1.0;
    out.fwd_dot = finite_f64(norm_dot) ? static_cast<float>(std::clamp(norm_dot, -1.0, 1.0)) : -1.0F;
    if (!finite_f64(dist_sq) || dist_sq > kJumpCutDistSqD) {
        out.reason = CameraResetReason::kPosJump;
    } else if (!fwd_valid || !finite_f64(dot_raw)) {
        out.reason = CameraResetReason::kInvalidFwd;
    } else if (norm_dot < kJumpCutMinFwdDotD) {
        out.reason = CameraResetReason::kRotJump;
    }
    return out;
}

bool proj_z_row_matches_planes(const Mat4& proj, float near_z, float far_z) {
    const float expected_z_scale = far_z / (far_z - near_z);
    const float expected_z_off = near_z * expected_z_scale;
    const float got_scale = abs_f32(proj[10]);
    const float got_off = abs_f32(proj[14]);
    const bool scale_ok =
        got_scale >= (expected_z_scale * kZRowMinScale) && got_scale <= (expected_z_scale * kZRowMaxScale);
    const bool off_ok = got_off >= (expected_z_off * kZRowMinScale) && got_off <= (expected_z_off * kZRowMaxScale);
    return scale_ok && off_ok;
}

bool valid_camera_input(const CameraFrameInput& in) {
    const bool dims_ok = in.display_w >= kMinRenderDim && in.display_h >= kMinRenderDim &&
                         in.display_w <= kMaxRenderDim && in.display_h <= kMaxRenderDim &&
                         in.render_w <= in.display_w && in.render_h <= in.display_h;
    const bool planes_ok = finite_f32(in.near_z) && finite_f32(in.far_z) && in.near_z > 0.0F && in.far_z > in.near_z &&
                           in.far_z >= kMinSceneFarZ && (in.far_z / in.near_z) >= kMinFarNearRatio;
    return dims_ok && planes_ok && all_finite(in.view) && all_finite_vec3(in.eye_pos) &&
           all_finite_vec3(in.forward_dir) && is_main_scene_perspective_projection(in.proj, in.render_w, in.render_h) &&
           proj_z_row_matches_planes(in.proj, in.near_z, in.far_z);
}

struct FrameFillArgs {
    const CameraFrameInput* in = nullptr;
    const Mat4* inv_curr_vp = nullptr;
    const Mat4* prev_vp = nullptr;
    const Mat4D* inv_curr_vp_d = nullptr;
    const Mat4D* prev_vp_d = nullptr;
    JitterOffset jitter_px{};
    JitterOffset curr_jitter_uv{};
    JitterOffset prev_jitter_uv{};
    std::uint32_t phases = 0U;
    std::uint32_t frame_index = 0U;
    CameraResetReason reset_reason = CameraResetReason::kNone;
    float delta_eye_u = 0.0F;
    float fwd_dot = 1.0F;
    float view_max_delta = 0.0F;
    float proj_max_delta = 0.0F;
};

void fill_frame_state(const FrameFillArgs& args, UpscaleFrameState& out) {
    const CameraFrameInput& in = *args.in;
    out.valid = true;
    out.reset = args.reset_reason != CameraResetReason::kNone;
    out.reset_reason = args.reset_reason;
    out.delta_eye_u = args.delta_eye_u;
    out.fwd_dot = args.fwd_dot;
    out.view_max_delta = args.view_max_delta;
    out.proj_max_delta = args.proj_max_delta;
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
    out.curr_inv_view_proj_d = *args.inv_curr_vp_d;
    out.prev_view_proj_d = *args.prev_vp_d;
    out.cb.viewport_size = {
        static_cast<float>(in.render_w),
        static_cast<float>(in.render_h),
        1.0F / static_cast<float>(in.render_w),
        1.0F / static_cast<float>(in.render_h),
    };
    out.cb.jitter_uv = {args.curr_jitter_uv.x, args.curr_jitter_uv.y, args.prev_jitter_uv.x, args.prev_jitter_uv.y};
    out.cb.near_far_params = {in.near_z, in.far_z, kDefaultParticleThresh, 1.0F};
}

struct ResetClassifyInput {
    bool valid = false;
    bool dims_changed = false;
    bool mode_changed = false;
    CameraResetReason jump_reason = CameraResetReason::kNone;
};

CameraResetReason classify_reset_reason(const ResetClassifyInput& in) {
    if (!in.valid) {
        return CameraResetReason::kInit;
    }
    if (in.dims_changed) {
        return CameraResetReason::kResize;
    }
    if (in.mode_changed) {
        return CameraResetReason::kMode;
    }
    return in.jump_reason;
}

} // namespace

const char* camera_reset_reason_name(CameraResetReason reason) {
    switch (reason) {
    case CameraResetReason::kNone:
        return "none";
    case CameraResetReason::kInit:
        return "init";
    case CameraResetReason::kResize:
        return "resize";
    case CameraResetReason::kMode:
        return "mode";
    case CameraResetReason::kPosJump:
        return "pos_jump";
    case CameraResetReason::kRotJump:
        return "rot_jump";
    case CameraResetReason::kInvalidFwd:
        return "invalid_fwd";
    }
    return "init";
}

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
    // Require valid non-degenerate perspective projection terms (m00, m11, m23) matching viewport aspect.
    const float sx = abs_f32(proj[0]);
    const float sy = abs_f32(proj[5]);
    if (sx < kMinProjScale || sy < kMinProjScale || abs_f32(proj[11]) < kMinPerspZToW) {
        return false;
    }
    const float want_aspect = static_cast<float>(render_w) / static_cast<float>(render_h);
    const float proj_aspect = sy / sx;
    return proj_aspect >= (want_aspect * kAspectMinScale) && proj_aspect <= (want_aspect * kAspectMaxScale);
}

Mat4 mat4_transpose(const Mat4& m) {
    Mat4 out{};
    for (std::size_t r = 0U; r < 4U; ++r) {
        for (std::size_t c = 0U; c < 4U; ++c) {
            out[(r * 4U) + c] = m[(c * 4U) + r];
        }
    }
    return out;
}

Vec3 extract_rh_forward_from_view(const Mat4& row_vec_view) {
    // Right-handed view space (view_z = -lin_depth * far_p): look-forward (-Z_view) is column 2 negated.
    const double fx = -static_cast<double>(row_vec_view[2]);
    const double fy = -static_cast<double>(row_vec_view[6]);
    const double fz = -static_cast<double>(row_vec_view[10]);
    const double len2 = (fx * fx) + (fy * fy) + (fz * fz);
    if (!finite_f64(len2) || len2 <= 0.0) {
        return {0.0F, 0.0F, 0.0F};
    }
    const double inv_len = 1.0 / sqrt_pos_f64(len2);
    return {static_cast<float>(fx * inv_len), static_cast<float>(fy * inv_len), static_cast<float>(fz * inv_len)};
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
    Mat4D inv_curr_rel_d{};
    if (!mat4_invert_d_full(curr_rel_d, inv_curr_rel_d)) {
        ++camera_reject_count_;
        return false;
    }
    const Mat4 inv_curr_rel = mat4_from_d(inv_curr_rel_d);
    if (!all_finite(inv_curr_rel)) {
        ++camera_reject_count_;
        return false;
    }
    JumpEval je{};
    float view_delta = 0.0F;
    float proj_delta = 0.0F;
    if (valid_) {
        je = evaluate_camera_jump(
            {.prev_eye = prev_eye_, .curr_eye = in.eye_pos, .prev_fwd = prev_fwd_, .curr_fwd = in.forward_dir});
        view_delta = max_mat4_delta(in.view, prev_view_);
        proj_delta = max_mat4_delta(in.proj, prev_proj_);
    }
    const bool dims_changed = in.render_w != render_w_ || in.render_h != render_h_ || in.display_w != display_w_ ||
                              in.display_h != display_h_;
    const CameraResetReason reason = classify_reset_reason({
        .valid = valid_,
        .dims_changed = dims_changed,
        .mode_changed = in.mode != mode_,
        .jump_reason = je.reason,
    });
    const bool reset = reason != CameraResetReason::kNone;
    const Mat4D prev_rel_d = reset ? curr_rel_d : shift_vp_by_eye(in.eye_pos, prev_view_proj_d_);
    const Mat4 prev_rel = mat4_from_d(prev_rel_d);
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
            .inv_curr_vp_d = &inv_curr_rel_d,
            .prev_vp_d = &prev_rel_d,
            .jitter_px = jitter_px,
            .curr_jitter_uv = curr_jitter_uv,
            .prev_jitter_uv = reset ? curr_jitter_uv : prev_jitter_uv_,
            .phases = phases,
            .frame_index = frame_index_,
            .reset_reason = reason,
            .delta_eye_u = je.delta_eye_u,
            .fwd_dot = je.fwd_dot,
            .view_max_delta = view_delta,
            .proj_max_delta = proj_delta,
        },
        out);
    valid_ = true;
    render_w_ = in.render_w;
    render_h_ = in.render_h;
    display_w_ = in.display_w;
    display_h_ = in.display_h;
    mode_ = in.mode;
    prev_view_proj_d_ = curr_vp_d;
    prev_view_ = in.view;
    prev_proj_ = in.proj;
    prev_eye_ = in.eye_pos;
    prev_fwd_ = in.forward_dir;
    prev_jitter_uv_ = curr_jitter_uv;
    ++frame_index_;
    ++camera_accept_count_;
    return true;
}

} // namespace tgwv2::gfx
