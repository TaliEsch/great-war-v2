#include "graphics/dx12_mv_proof.hpp"

#include <algorithm>
#include <bit>
#include <cstdio>
#include <cstring>
#include <utility>

namespace tgwv2::gfx {
namespace {

constexpr std::uint32_t kMinProofDim = 256U;
constexpr std::uint32_t kMaxProofDim = 16384U;
constexpr std::uint32_t kCbAlignedBytes = 256U;
constexpr std::uint64_t kZeroUploadBytes = 512ULL;
constexpr std::uint32_t kStillFramesRequired = 3U;
constexpr std::uint64_t kStillThrottleMs = 2000ULL;
constexpr std::uint64_t kPanThrottleMs = 500ULL;
constexpr std::uint32_t kMinBandValidPx = 32U;
constexpr std::uint32_t kHaloSafeMarginPx = 4U;
constexpr float kSkyDepthThreshold = 0.9999F;
constexpr float kMinWarpGrad = 0.03F;
constexpr float kMinWarpBaseErr = 1e-4F;
constexpr float kParticleDiffEps = 0.08F;
constexpr float kLumaFloor = 0.08F;
constexpr float kPanMinCpuPx = 2.0F;
constexpr float kYSignMinCpuPx = 0.5F;
constexpr float kParallaxMinFarPx = 0.25F;
constexpr double kMinClipWD = 1e-5;
constexpr std::size_t kBandPixels = static_cast<std::size_t>(kMvProofRoiW) * kMvProofRoiH;
constexpr std::size_t kTotalPixels = 2U * kBandPixels;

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

double sqrt_pos_f64(double x) {
    if (!finite_f64(x) || x <= 0.0) {
        return 0.0;
    }
    const auto bits = std::bit_cast<std::uint64_t>(x);
    const std::uint64_t guess = ((bits >> 1U) + (0x3FF0000000000000ULL >> 1U)) & 0x7FFFFFFFFFFFFFFFULL;
    double y = std::bit_cast<double>(guess);
    for (int i = 0; i < 6; ++i) {
        y = 0.5 * (y + (x / y));
    }
    return y;
}

float hypot_f32(float x, float y) {
    const double dx = static_cast<double>(x);
    const double dy = static_cast<double>(y);
    return static_cast<float>(sqrt_pos_f64((dx * dx) + (dy * dy)));
}

bool decode_f16(std::uint16_t bits, float& out) {
    const std::uint32_t exp = (bits >> 10U) & 0x1FU;
    const std::uint32_t mant = bits & 0x03FFU;
    const bool sign = (bits & 0x8000U) != 0U;
    if (exp == 0x1FU) {
        out = 0.0F;
        return false;
    }
    if (exp == 0U) {
        const float mag = static_cast<float>(mant) * (1.0F / 16777216.0F);
        out = sign ? -mag : mag;
        return true;
    }
    const std::uint32_t f32_bits = (sign ? 0x80000000U : 0U) | ((exp + 112U) << 23U) | (mant << 13U);
    out = std::bit_cast<float>(f32_bits);
    return true;
}

float read_f32_le(const unsigned char* p) {
    float v = 0.0F;
    std::memcpy(&v, p, sizeof(v));
    return v;
}

std::uint16_t read_u16_le(const unsigned char* p) {
    std::uint16_t v = 0U;
    std::memcpy(&v, p, sizeof(v));
    return v;
}

bool read_hdr_luma(const unsigned char* px_ptr, float& out_luma) {
    float r = 0.0F;
    float g = 0.0F;
    float b = 0.0F;
    const bool ok = decode_f16(read_u16_le(px_ptr), r) && decode_f16(read_u16_le(px_ptr + 2U), g) &&
                    decode_f16(read_u16_le(px_ptr + 4U), b);
    if (!ok) {
        out_luma = 0.0F;
        return false;
    }
    const float cr = std::max(r, 0.0F);
    const float cg = std::max(g, 0.0F);
    const float cb = std::max(b, 0.0F);
    out_luma = (0.2126F * cr) + (0.7152F * cg) + (0.0722F * cb);
    return true;
}

bool sample_halo_luma_bilinear(const unsigned char* halo_base, float lx, float ly, float& out_luma) {
    const auto x0 = static_cast<std::uint32_t>(lx);
    const auto y0 = static_cast<std::uint32_t>(ly);
    if (x0 + 1U >= kMvProofHaloW || y0 + 1U >= kMvProofHaloH) {
        return false;
    }
    const float fx = lx - static_cast<float>(x0);
    const float fy = ly - static_cast<float>(y0);
    const auto row0 = static_cast<std::size_t>(y0) * kRbHaloPitch8B;
    const auto row1 = static_cast<std::size_t>(y0 + 1U) * kRbHaloPitch8B;
    const auto col0 = static_cast<std::size_t>(x0) * 8U;
    const auto col1 = static_cast<std::size_t>(x0 + 1U) * 8U;
    float l00 = 0.0F;
    float l10 = 0.0F;
    float l01 = 0.0F;
    float l11 = 0.0F;
    if (!read_hdr_luma(halo_base + row0 + col0, l00) || !read_hdr_luma(halo_base + row0 + col1, l10) ||
        !read_hdr_luma(halo_base + row1 + col0, l01) || !read_hdr_luma(halo_base + row1 + col1, l11)) {
        return false;
    }
    const float top = l00 + (fx * (l10 - l00));
    const float bot = l01 + (fx * (l11 - l01));
    out_luma = top + (fy * (bot - top));
    return true;
}

struct CpuMvResult {
    bool valid = false;
    float mv_x = 0.0F;
    float mv_y = 0.0F;
};

CpuMvResult reproject_cpu_px(const ReadbackSampleMeta& meta, std::uint32_t px, std::uint32_t py, float lin_depth) {
    if (meta.width == 0U || meta.height == 0U || meta.far_z <= meta.near_z) {
        return {};
    }
    const double near_p = std::max(static_cast<double>(meta.near_z), 0.01);
    const double far_p = std::max(static_cast<double>(meta.far_z), near_p + 1.0);
    const double view_z = -static_cast<double>(lin_depth) * far_p;
    const double denom_z = (view_z < -near_p) ? view_z : -near_p;
    const double ndc_z = std::clamp((far_p / (far_p - near_p)) * (1.0 + (near_p / denom_z)), 0.0, 1.0);
    const double u = (static_cast<double>(px) + 0.5) / static_cast<double>(meta.width);
    const double v = (static_cast<double>(py) + 0.5) / static_cast<double>(meta.height);
    const std::array<double, 4U> ndc = {(u * 2.0) - 1.0, 1.0 - (v * 2.0), ndc_z, 1.0};
    std::array<double, 4U> wh{};
    for (std::size_t col = 0U; col < 4U; ++col) {
        wh[col] = (ndc[0] * meta.curr_inv_view_proj_d[0U + col]) + (ndc[1] * meta.curr_inv_view_proj_d[4U + col]) +
                  (ndc[2] * meta.curr_inv_view_proj_d[8U + col]) + (ndc[3] * meta.curr_inv_view_proj_d[12U + col]);
    }
    if (!finite_f64(wh[3]) || abs_f64(wh[3]) <= kMinClipWD) {
        return {};
    }
    const std::array<double, 4U> wp = {wh[0] / wh[3], wh[1] / wh[3], wh[2] / wh[3], 1.0};
    std::array<double, 4U> pc{};
    for (std::size_t col = 0U; col < 4U; ++col) {
        pc[col] = (wp[0] * meta.prev_view_proj_d[0U + col]) + (wp[1] * meta.prev_view_proj_d[4U + col]) +
                  (wp[2] * meta.prev_view_proj_d[8U + col]) + (wp[3] * meta.prev_view_proj_d[12U + col]);
    }
    if (!finite_f64(pc[3]) || pc[3] <= kMinClipWD) {
        return {};
    }
    const double prev_u = ((pc[0] / pc[3]) * 0.5) + 0.5;
    const double prev_v = 0.5 - ((pc[1] / pc[3]) * 0.5);
    return {
        .valid = true,
        .mv_x = static_cast<float>((prev_u - u) * static_cast<double>(meta.width)),
        .mv_y = static_cast<float>((prev_v - v) * static_cast<double>(meta.height)),
    };
}

void sort_f32_prefix(float* data, std::size_t count) {
    // Iterative heapsort: O(n log n) worst-case, zero recursion, zero heap allocation (-nostdlib safe).
    if (count < 2U) {
        return;
    }
    const auto sift = [&](std::size_t start, std::size_t end) {
        std::size_t root = start;
        while ((root * 2U) + 1U <= end) {
            std::size_t child = (root * 2U) + 1U;
            if (child + 1U <= end && data[child] < data[child + 1U]) {
                child += 1U;
            }
            if (data[root] >= data[child]) {
                return;
            }
            std::swap(data[root], data[child]);
            root = child;
        }
    };
    for (std::size_t i = count / 2U; i > 0U; --i) {
        sift(i - 1U, count - 1U);
    }
    for (std::size_t end = count - 1U; end > 0U; --end) {
        std::swap(data[0], data[end]);
        sift(0U, end - 1U);
    }
}

float sorted_percentile(const float* data, std::size_t count, std::size_t num, std::size_t den) {
    if (count == 0U || den == 0U) {
        return 0.0F;
    }
    const std::size_t idx = std::min(((count - 1U) * num) / den, count - 1U);
    return data[idx];
}

struct GlobalAccum {
    std::array<float, kTotalPixels> depths{};
    std::size_t depth_n = 0U;
    std::array<float, kTotalPixels> mv_mags{};
    std::size_t mv_n = 0U;
    std::uint32_t depth_nan = 0U;
    std::uint32_t mv_nan = 0U;
    std::uint8_t u1_max = 0U;
    std::uint8_t u2_max = 0U;
    std::uint32_t hdr_diff_px = 0U;
    std::uint32_t hdr_diff_u1_px = 0U;
};

struct BandAccum {
    std::array<float, kBandPixels> valid_depths{};
    std::array<float, kBandPixels> post_luma{};
    std::array<std::uint8_t, kBandPixels> luma_valid{};
    double cpu_x_sum = 0.0;
    double cpu_y_sum = 0.0;
    double gpu_x_sum = 0.0;
    double gpu_y_sum = 0.0;
    double err_sum = 0.0;
    double warp_base_sum = 0.0;
    double warp_err_sum = 0.0;
    std::uint32_t warp_n = 0U;
    std::uint32_t valid_n = 0U;
    std::uint32_t oob_n = 0U;
};

struct PixelCoord {
    std::uint32_t lx = 0U;
    std::uint32_t ly = 0U;
};

struct PixelWarpInput {
    const unsigned char* halo_base = nullptr;
    const ReadbackSampleMeta* meta = nullptr;
    const RoiRect* roi = nullptr;
    PixelCoord coord{};
    float gx = 0.0F;
    float gy = 0.0F;
};

void sample_pixel_hdr_diff(const unsigned char* pre_ptr, float post_luma, std::uint8_t u1, GlobalAccum& ga) {
    float pre_l = 0.0F;
    if (!read_hdr_luma(pre_ptr, pre_l)) {
        return;
    }
    const float rel = abs_f32(post_luma - pre_l) / std::max(pre_l + kLumaFloor, kLumaFloor);
    if (rel <= kParticleDiffEps) {
        return;
    }
    ga.hdr_diff_px += 1U;
    if (u1 > 0U) {
        ga.hdr_diff_u1_px += 1U;
    }
}

void sample_pixel_scalars(const unsigned char* band_base, const ReadbackSampleMeta& meta, PixelCoord c,
                          GlobalAccum& ga, BandAccum& ba) {
    const auto off4 = (static_cast<std::size_t>(c.ly) * kRbPitch4B) + (static_cast<std::size_t>(c.lx) * 4U);
    const auto off1 = (static_cast<std::size_t>(c.ly) * kRbPitch1B) + c.lx;
    const auto off8 = (static_cast<std::size_t>(c.ly) * kRbPitch8B) + (static_cast<std::size_t>(c.lx) * 8U);
    const float d = read_f32_le(band_base + kRbOffDepth + off4);
    if (finite_f32(d)) {
        ga.depths[ga.depth_n++] = d;
    } else {
        ga.depth_nan += 1U;
    }
    const unsigned char* mv_p = band_base + kRbOffMv + off4;
    float mvu = 0.0F;
    float mvv = 0.0F;
    if (decode_f16(read_u16_le(mv_p), mvu) && decode_f16(read_u16_le(mv_p + 2U), mvv)) {
        const float mag = hypot_f32(mvu * static_cast<float>(meta.width), mvv * static_cast<float>(meta.height));
        ga.mv_mags[ga.mv_n++] = mag;
    } else {
        ga.mv_nan += 1U;
    }
    const std::uint8_t u1 = band_base[kRbOffU1 + off1];
    const std::uint8_t u2 = band_base[kRbOffU2 + off1];
    ga.u1_max = std::max(ga.u1_max, u1);
    ga.u2_max = std::max(ga.u2_max, u2);
    const std::size_t cell = (static_cast<std::size_t>(c.ly) * kMvProofRoiW) + c.lx;
    float post_l = 0.0F;
    const bool post_ok = read_hdr_luma(band_base + kRbOffPostHdr + off8, post_l);
    ba.post_luma[cell] = post_l;
    ba.luma_valid[cell] = post_ok ? 1U : 0U;
    if (meta.pre_hdr && post_ok) {
        sample_pixel_hdr_diff(band_base + kRbOffPreHdr + off8, post_l, u1, ga);
    }
}

void accumulate_band_scalars(const unsigned char* band_base, const ReadbackSampleMeta& meta, GlobalAccum& ga,
                             BandAccum& ba) {
    for (std::uint32_t ly = 0U; ly < kMvProofRoiH; ++ly) {
        for (std::uint32_t lx = 0U; lx < kMvProofRoiW; ++lx) {
            sample_pixel_scalars(band_base, meta, {.lx = lx, .ly = ly}, ga, ba);
        }
    }
}

void eval_pixel_warp(const PixelWarpInput& in, BandAccum& ba) {
    const ReadbackSampleMeta& meta = *in.meta;
    const RoiRect& roi = *in.roi;
    const std::uint32_t lx = in.coord.lx;
    const std::uint32_t ly = in.coord.ly;
    if (!meta.has_prev_hdr || lx == 0U || lx + 1U >= kMvProofRoiW || ly == 0U || ly + 1U >= kMvProofRoiH) {
        return;
    }
    const std::size_t idx = (static_cast<std::size_t>(ly) * kMvProofRoiW) + lx;
    const bool neigh_ok = ba.luma_valid[idx] != 0U && ba.luma_valid[idx - 1U] != 0U && ba.luma_valid[idx + 1U] != 0U &&
                          ba.luma_valid[idx - kMvProofRoiW] != 0U && ba.luma_valid[idx + kMvProofRoiW] != 0U;
    if (!neigh_ok) {
        return;
    }
    const float grad = abs_f32(ba.post_luma[idx + 1U] - ba.post_luma[idx - 1U]) +
                       abs_f32(ba.post_luma[idx + kMvProofRoiW] - ba.post_luma[idx - kMvProofRoiW]);
    if (grad <= kMinWarpGrad) {
        return;
    }
    const float px = static_cast<float>(roi.x + lx);
    const float py = static_cast<float>(roi.y + ly);
    const float sx = px + in.gx;
    const float sy = py + in.gy;
    const auto margin = static_cast<float>(kHaloSafeMarginPx);
    const bool screen_ok = sx >= margin && sx < static_cast<float>(meta.width) - margin && sy >= margin &&
                           sy < static_cast<float>(meta.height) - margin;
    const bool halo_ok = sx >= static_cast<float>(roi.halo_x) + margin &&
                         sx <= static_cast<float>(roi.halo_x + roi.halo_w - 1U) - margin &&
                         sy >= static_cast<float>(roi.halo_y) + margin &&
                         sy <= static_cast<float>(roi.halo_y + roi.halo_h - 1U) - margin;
    if (!screen_ok || !halo_ok) {
        ba.oob_n += 1U;
        return;
    }
    float base_l = 0.0F;
    float warp_l = 0.0F;
    if (sample_halo_luma_bilinear(in.halo_base, px - static_cast<float>(roi.halo_x),
                                  py - static_cast<float>(roi.halo_y), base_l) &&
        sample_halo_luma_bilinear(in.halo_base, sx - static_cast<float>(roi.halo_x),
                                  sy - static_cast<float>(roi.halo_y), warp_l)) {
        ba.warp_base_sum += static_cast<double>(abs_f32(ba.post_luma[idx] - base_l));
        ba.warp_err_sum += static_cast<double>(abs_f32(ba.post_luma[idx] - warp_l));
        ba.warp_n += 1U;
    }
}

void eval_band_pixel(const unsigned char* band_base, const ReadbackSampleMeta& meta, const RoiRect& roi, PixelCoord c,
                     BandAccum& ba) {
    const auto off4 = (static_cast<std::size_t>(c.ly) * kRbPitch4B) + (static_cast<std::size_t>(c.lx) * 4U);
    const float d = read_f32_le(band_base + kRbOffDepth + off4);
    if (!finite_f32(d) || d <= 0.0F || d >= kSkyDepthThreshold) {
        return;
    }
    const unsigned char* mv_p = band_base + kRbOffMv + off4;
    float mvu = 0.0F;
    float mvv = 0.0F;
    if (!decode_f16(read_u16_le(mv_p), mvu) || !decode_f16(read_u16_le(mv_p + 2U), mvv)) {
        return;
    }
    const CpuMvResult cpu = reproject_cpu_px(meta, roi.x + c.lx, roi.y + c.ly, d);
    if (!cpu.valid) {
        return;
    }
    const float gx = mvu * static_cast<float>(meta.width);
    const float gy = mvv * static_cast<float>(meta.height);
    ba.valid_depths[ba.valid_n++] = d;
    ba.cpu_x_sum += static_cast<double>(cpu.mv_x);
    ba.cpu_y_sum += static_cast<double>(cpu.mv_y);
    ba.gpu_x_sum += static_cast<double>(gx);
    ba.gpu_y_sum += static_cast<double>(gy);
    ba.err_sum += static_cast<double>(hypot_f32(gx - cpu.mv_x, gy - cpu.mv_y));
    eval_pixel_warp(
        {
            .halo_base = band_base + kRbOffPrevHdr,
            .meta = &meta,
            .roi = &roi,
            .coord = c,
            .gx = gx,
            .gy = gy,
        },
        ba);
}

BandMetrics finalize_band(const unsigned char* band_base, const ReadbackSampleMeta& meta, bool is_near,
                          GlobalAccum& ga) {
    BandAccum ba{};
    accumulate_band_scalars(band_base, meta, ga, ba);
    const RoiRect roi = compute_band_roi(meta.width, meta.height, is_near);
    for (std::uint32_t ly = 0U; ly < kMvProofRoiH; ++ly) {
        for (std::uint32_t lx = 0U; lx < kMvProofRoiW; ++lx) {
            eval_band_pixel(band_base, meta, roi, {.lx = lx, .ly = ly}, ba);
        }
    }
    BandMetrics bm{.valid_n = ba.valid_n, .oob_n = ba.oob_n};
    if (ba.valid_n > 0U) {
        sort_f32_prefix(ba.valid_depths.data(), ba.valid_n);
        bm.depth_med = sorted_percentile(ba.valid_depths.data(), ba.valid_n, 1U, 2U);
        const auto inv_n = 1.0 / static_cast<double>(ba.valid_n);
        bm.mv_cpu_x = static_cast<float>(ba.cpu_x_sum * inv_n);
        bm.mv_cpu_y = static_cast<float>(ba.cpu_y_sum * inv_n);
        bm.mv_gpu_x = static_cast<float>(ba.gpu_x_sum * inv_n);
        bm.mv_gpu_y = static_cast<float>(ba.gpu_y_sum * inv_n);
        bm.mv_err_px = static_cast<float>(ba.err_sum * inv_n);
    }
    if (ba.warp_n >= kMinBandValidPx) {
        const auto inv_w = 1.0 / static_cast<double>(ba.warp_n);
        bm.err_base = static_cast<float>(ba.warp_base_sum * inv_w);
        bm.err_warp = static_cast<float>(ba.warp_err_sum * inv_w);
        bm.has_warp_signal = bm.err_base > kMinWarpBaseErr;
    }
    return bm;
}

MvProofTrigger classify_trigger(const ReadbackSampleMeta& meta, bool both_ok, float mv_cpu_mag) {
    if (meta.candidate == MvProofCandidate::kReset) {
        return MvProofTrigger::kReset;
    }
    if (meta.candidate == MvProofCandidate::kStill) {
        return MvProofTrigger::kStill;
    }
    if (meta.candidate == MvProofCandidate::kRecover) {
        if (meta.adjacent_history && both_ok && mv_cpu_mag >= kPanMinCpuPx) {
            return MvProofTrigger::kRecoverPan;
        }
        const bool moved = meta.view_max_delta > 0.0F || meta.proj_max_delta > 0.0F;
        if (meta.adjacent_history && !both_ok && moved) {
            return MvProofTrigger::kPanUnknown;
        }
        return MvProofTrigger::kRecover;
    }
    if (meta.candidate == MvProofCandidate::kMove) {
        if (!both_ok) {
            return MvProofTrigger::kPanUnknown;
        }
        return (mv_cpu_mag >= kPanMinCpuPx) ? MvProofTrigger::kPan : MvProofTrigger::kPanSubthreshold;
    }
    return MvProofTrigger::kNone;
}

WarpStatus classify_warp(const ReadbackSampleMeta& meta, const BandMetrics& near_b, const BandMetrics& far_b,
                         float mv_cpu_mag) {
    if (meta.candidate == MvProofCandidate::kReset || meta.candidate == MvProofCandidate::kStill ||
        !meta.has_prev_hdr) {
        return WarpStatus::kNa;
    }
    const bool both_ok = near_b.valid_n >= kMinBandValidPx && far_b.valid_n >= kMinBandValidPx;
    if (!both_ok || near_b.oob_n > 0U || far_b.oob_n > 0U) {
        return WarpStatus::kInconclusiveOobOrEmpty;
    }
    if (!near_b.has_warp_signal || !far_b.has_warp_signal || mv_cpu_mag < kPanMinCpuPx) {
        return WarpStatus::kInconclusiveLowSignal;
    }
    return (near_b.err_warp < near_b.err_base && far_b.err_warp < far_b.err_base) ? WarpStatus::kOk : WarpStatus::kFail;
}

U1Status classify_u1(bool pre_hdr, std::uint32_t hdr_diff_px, std::uint32_t hdr_diff_u1_px) {
    if (!pre_hdr) {
        return U1Status::kPreHdrUnavailable;
    }
    if (hdr_diff_px == 0U) {
        return U1Status::kNotExercisedNoParticles;
    }
    return (hdr_diff_u1_px > 0U) ? U1Status::kObserved : U1Status::kChangedUncorrelated;
}

d3d12::ResourceDesc make_tex2d_desc(std::uint32_t w, std::uint32_t h, std::uint32_t fmt, std::uint32_t flags) {
    return {
        .dimension = d3d12::kResourceDimensionTexture2d,
        .alignment = 0ULL,
        .width = w,
        .height = h,
        .depth_or_array_size = 1U,
        .mip_levels = 1U,
        .format = fmt,
        .sample_desc = {.count = 1U, .quality = 0U},
        .layout = 0U,
        .flags = flags,
    };
}

d3d12::ResourceDesc make_buffer_desc(std::uint64_t bytes) {
    return {
        .dimension = d3d12::kResourceDimensionBuffer,
        .alignment = 0ULL,
        .width = bytes,
        .height = 1U,
        .depth_or_array_size = 1U,
        .mip_levels = 1U,
        .format = 0U,
        .sample_desc = {.count = 1U, .quality = 0U},
        .layout = d3d12::kTextureLayoutRowMajor,
        .flags = 0U,
    };
}

bool create_default_tex2d(const d3d12::ComObject* device, const d3d12::ResourceDesc& desc, std::uint32_t init_state,
                          d3d12::ComObject*& out) {
    const d3d12::CommittedResourceRequest req{
        .heap_props = {.type = d3d12::kHeapTypeDefault},
        .heap_flags = 0U,
        .desc = desc,
        .initial_state = init_state,
    };
    return d3d12::hr_ok(d3d12::device_create_committed_resource(device, req, out)) && out != nullptr;
}

bool create_buffer(const d3d12::ComObject* device, std::uint32_t heap_type, std::uint64_t bytes,
                   std::uint32_t init_state, d3d12::ComObject*& out) {
    const d3d12::CommittedResourceRequest req{
        .heap_props = {.type = heap_type},
        .heap_flags = 0U,
        .desc = make_buffer_desc(bytes),
        .initial_state = init_state,
    };
    return d3d12::hr_ok(d3d12::device_create_committed_resource(device, req, out)) && out != nullptr;
}

struct RtBarrierCopy {
    d3d12::ComObject* dst = nullptr;
    d3d12::ComObject* src = nullptr;
    std::uint32_t cur_state = 0U;
};

void copy_rt_with_barrier_guard(const d3d12::ComObject* cmd, const RtBarrierCopy& op) {
    const bool need_barrier = op.cur_state != d3d12::kResourceStateCopySource;
    if (need_barrier) {
        const d3d12::ResourceBarrier to_src = d3d12::make_transition_barrier({
            .resource = op.src,
            .subresource = d3d12::kResourceBarrierAllSubresources,
            .state_before = op.cur_state,
            .state_after = d3d12::kResourceStateCopySource,
        });
        d3d12::cmd_resource_barrier(cmd, 1U, &to_src);
    }
    d3d12::cmd_copy_resource(cmd, op.dst, op.src);
    if (need_barrier) {
        const d3d12::ResourceBarrier restore = d3d12::make_transition_barrier({
            .resource = op.src,
            .subresource = d3d12::kResourceBarrierAllSubresources,
            .state_before = d3d12::kResourceStateCopySource,
            .state_after = op.cur_state,
        });
        d3d12::cmd_resource_barrier(cmd, 1U, &restore);
    }
}

void populate_combined_mv(ReadbackAnalysis& out, float& out_cpu_mag) {
    const auto n_tot = static_cast<double>(out.near_band.valid_n + out.far_band.valid_n);
    const auto wn = static_cast<double>(out.near_band.valid_n) / n_tot;
    const auto wf = static_cast<double>(out.far_band.valid_n) / n_tot;
    out.has_mv_compare = true;
    out.mv_cpu_x = static_cast<float>((wn * out.near_band.mv_cpu_x) + (wf * out.far_band.mv_cpu_x));
    out.mv_cpu_y = static_cast<float>((wn * out.near_band.mv_cpu_y) + (wf * out.far_band.mv_cpu_y));
    out.mv_gpu_x = static_cast<float>((wn * out.near_band.mv_gpu_x) + (wf * out.far_band.mv_gpu_x));
    out.mv_gpu_y = static_cast<float>((wn * out.near_band.mv_gpu_y) + (wf * out.far_band.mv_gpu_y));
    out.mv_err_px = static_cast<float>((wn * out.near_band.mv_err_px) + (wf * out.far_band.mv_err_px));
    const double dot = (static_cast<double>(out.mv_cpu_x) * static_cast<double>(out.mv_gpu_x)) +
                       (static_cast<double>(out.mv_cpu_y) * static_cast<double>(out.mv_gpu_y));
    out.mv_dot_sign = (dot > 0.0) ? 1 : ((dot < 0.0) ? -1 : 0);
    out_cpu_mag = hypot_f32(out.mv_cpu_x, out.mv_cpu_y);
    if (abs_f32(out.mv_cpu_y) >= kYSignMinCpuPx) {
        out.y_sign = ((out.mv_cpu_y * out.mv_gpu_y) > 0.0F) ? YSignStatus::kOk : YSignStatus::kFail;
    }
    const float near_mag = hypot_f32(out.near_band.mv_cpu_x, out.near_band.mv_cpu_y);
    const float far_mag = hypot_f32(out.far_band.mv_cpu_x, out.far_band.mv_cpu_y);
    if (far_mag >= kParallaxMinFarPx) {
        out.has_parallax = true;
        out.parallax_ratio = near_mag / far_mag;
    }
}

struct FormattedOptFields {
    std::array<char, 24> pcam{};
    std::array<char, 24> phdr{};
    std::array<char, 24> cx{};
    std::array<char, 24> cy{};
    std::array<char, 24> gx{};
    std::array<char, 24> gy{};
    std::array<char, 16> dot{};
    std::array<char, 24> err{};
    std::array<char, 24> nerr{};
    std::array<char, 24> ferr{};
    std::array<char, 24> nbase{};
    std::array<char, 24> nwarp{};
    std::array<char, 24> fbase{};
    std::array<char, 24> fwarp{};
    std::array<char, 24> ndep{};
    std::array<char, 24> fdep{};
    std::array<char, 24> par{};
    std::array<char, 24> hdiff{};
    std::array<char, 24> hu1{};
};

void fmt_opt_f32(char* out, std::size_t cap, bool valid, float val);
void fmt_opt_u64(char* out, std::size_t cap, bool valid, std::uint64_t val);
void fmt_opt_i32(char* out, std::size_t cap, bool valid, int val);
void fmt_opt_u32(char* out, std::size_t cap, bool valid, std::uint32_t val);

void populate_opt_fields(const ReadbackSampleMeta& meta, const ReadbackAnalysis& res, FormattedOptFields& f) {
    fmt_opt_u64(f.pcam.data(), f.pcam.size(), meta.has_prev_cam, meta.prev_cam_frame);
    fmt_opt_u64(f.phdr.data(), f.phdr.size(), meta.has_prev_hdr, meta.prev_hdr_frame);
    fmt_opt_f32(f.cx.data(), f.cx.size(), res.has_mv_compare, res.mv_cpu_x);
    fmt_opt_f32(f.cy.data(), f.cy.size(), res.has_mv_compare, res.mv_cpu_y);
    fmt_opt_f32(f.gx.data(), f.gx.size(), res.has_mv_compare, res.mv_gpu_x);
    fmt_opt_f32(f.gy.data(), f.gy.size(), res.has_mv_compare, res.mv_gpu_y);
    fmt_opt_i32(f.dot.data(), f.dot.size(), res.has_mv_compare, res.mv_dot_sign);
    fmt_opt_f32(f.err.data(), f.err.size(), res.has_mv_compare, res.mv_err_px);
    const bool near_v = res.near_band.valid_n > 0U;
    const bool far_v = res.far_band.valid_n > 0U;
    fmt_opt_f32(f.nerr.data(), f.nerr.size(), near_v, res.near_band.mv_err_px);
    fmt_opt_f32(f.ferr.data(), f.ferr.size(), far_v, res.far_band.mv_err_px);
    fmt_opt_f32(f.nbase.data(), f.nbase.size(), res.near_band.has_warp_signal, res.near_band.err_base);
    fmt_opt_f32(f.nwarp.data(), f.nwarp.size(), res.near_band.has_warp_signal, res.near_band.err_warp);
    fmt_opt_f32(f.fbase.data(), f.fbase.size(), res.far_band.has_warp_signal, res.far_band.err_base);
    fmt_opt_f32(f.fwarp.data(), f.fwarp.size(), res.far_band.has_warp_signal, res.far_band.err_warp);
    fmt_opt_f32(f.ndep.data(), f.ndep.size(), near_v, res.near_band.depth_med);
    fmt_opt_f32(f.fdep.data(), f.fdep.size(), far_v, res.far_band.depth_med);
    fmt_opt_f32(f.par.data(), f.par.size(), res.has_parallax, res.parallax_ratio);
    fmt_opt_u32(f.hdiff.data(), f.hdiff.size(), res.has_hdr_diff, res.hdr_diff_px);
    fmt_opt_u32(f.hu1.data(), f.hu1.size(), res.has_hdr_diff, res.hdr_diff_u1_px);
}

bool is_valid_depth_fmt(std::uint32_t fmt) {
    return fmt == d3d12::kDxgiFormatR32Float || fmt == d3d12::kDxgiFormatR32Typeless;
}

bool is_valid_rt_state(std::uint32_t state) {
    // Reject obvious uninitialized/corrupt state bitmasks while accepting all standard D3D12 resource states.
    return (state & 0xFFFF0000U) == 0U;
}

void fmt_opt_f32(char* out, std::size_t cap, bool valid, float val) {
    if (!valid) {
        static_cast<void>(_snprintf(out, cap, "na"));
        return;
    }
    static_cast<void>(_snprintf(out, cap, "%.4f", static_cast<double>(val)));
}

void fmt_opt_u64(char* out, std::size_t cap, bool valid, std::uint64_t val) {
    if (!valid) {
        static_cast<void>(_snprintf(out, cap, "na"));
        return;
    }
    static_cast<void>(_snprintf(out, cap, "%llu", static_cast<unsigned long long>(val)));
}

void fmt_opt_i32(char* out, std::size_t cap, bool valid, int val) {
    if (!valid) {
        static_cast<void>(_snprintf(out, cap, "na"));
        return;
    }
    static_cast<void>(_snprintf(out, cap, "%d", val));
}

void fmt_opt_u32(char* out, std::size_t cap, bool valid, std::uint32_t val) {
    if (!valid) {
        static_cast<void>(_snprintf(out, cap, "na"));
        return;
    }
    static_cast<void>(_snprintf(out, cap, "%u", val));
}

} // namespace

const char* mv_proof_gap_reason_name(MvProofGapReason reason) {
    switch (reason) {
    case MvProofGapReason::kSlotBusy:
        return "slot_busy";
    case MvProofGapReason::kSlotUnconsumed:
        return "slot_unconsumed";
    case MvProofGapReason::kMissedH03b:
        return "missed_h03b";
    case MvProofGapReason::kMissingCopy:
        return "missing_copy";
    case MvProofGapReason::kMissingCam:
        return "missing_cam";
    case MvProofGapReason::kResize:
        return "resize";
    }
    return "missing_copy";
}

const char* mv_proof_trigger_name(MvProofTrigger trigger) {
    switch (trigger) {
    case MvProofTrigger::kStill:
        return "still";
    case MvProofTrigger::kPan:
        return "pan";
    case MvProofTrigger::kPanSubthreshold:
        return "pan_subthreshold";
    case MvProofTrigger::kPanUnknown:
        return "pan_unknown";
    case MvProofTrigger::kReset:
        return "reset";
    case MvProofTrigger::kRecover:
        return "recover";
    case MvProofTrigger::kRecoverPan:
        return "recover_pan";
    case MvProofTrigger::kNone:
    default:
        return "none";
    }
}

const char* warp_status_name(WarpStatus status) {
    switch (status) {
    case WarpStatus::kOk:
        return "ok";
    case WarpStatus::kFail:
        return "fail";
    case WarpStatus::kInconclusiveLowSignal:
        return "inconclusive_low_signal";
    case WarpStatus::kInconclusiveOobOrEmpty:
        return "inconclusive_oob_or_empty";
    case WarpStatus::kNa:
    default:
        return "na";
    }
}

const char* u1_status_name(U1Status status) {
    switch (status) {
    case U1Status::kObserved:
        return "observed";
    case U1Status::kNotExercisedNoParticles:
        return "not_exercised_no_particles";
    case U1Status::kChangedUncorrelated:
        return "changed_uncorrelated";
    case U1Status::kPreHdrUnavailable:
    default:
        return "pre_hdr_unavailable";
    }
}

const char* y_sign_status_name(YSignStatus status) {
    switch (status) {
    case YSignStatus::kOk:
        return "ok";
    case YSignStatus::kFail:
        return "fail";
    case YSignStatus::kNotExercised:
    default:
        return "not_exercised";
    }
}

RoiRect compute_band_roi(std::uint32_t width, std::uint32_t height, bool is_near) {
    RoiRect r{};
    if (width < kMvProofHaloW || height < kMvProofHaloH) {
        return r;
    }
    const std::uint32_t cx = width / 2U;
    const std::uint32_t cy = is_near ? ((height * 68U) / 100U) : ((height * 38U) / 100U);
    r.w = kMvProofRoiW;
    r.h = kMvProofRoiH;
    r.x = (cx > (r.w / 2U)) ? std::min(cx - (r.w / 2U), width - r.w) : 0U;
    r.y = (cy > (r.h / 2U)) ? std::min(cy - (r.h / 2U), height - r.h) : 0U;
    r.halo_w = kMvProofHaloW;
    r.halo_h = kMvProofHaloH;
    r.halo_x = (r.x > kMvProofHaloX) ? std::min(r.x - kMvProofHaloX, width - r.halo_w) : 0U;
    r.halo_y = (r.y > kMvProofHaloY) ? std::min(r.y - kMvProofHaloY, height - r.halo_h) : 0U;
    return r;
}

ReadbackAnalysis analyze_mv_proof_readback(const unsigned char* rb_bytes, std::size_t rb_size,
                                           const ReadbackSampleMeta& meta) {
    ReadbackAnalysis out{};
    if (rb_bytes == nullptr || rb_size < kRbTotalBytes || meta.width < kMvProofHaloW || meta.height < kMvProofHaloH) {
        return out;
    }
    GlobalAccum ga{};
    out.near_band = finalize_band(rb_bytes, meta, true, ga);
    out.far_band = finalize_band(rb_bytes + kRbBandBytes, meta, false, ga);
    out.depth_nan = ga.depth_nan;
    out.mv_nan = ga.mv_nan;
    if (ga.depth_n > 0U) {
        sort_f32_prefix(ga.depths.data(), ga.depth_n);
        out.depth_p10 = sorted_percentile(ga.depths.data(), ga.depth_n, 1U, 10U);
        out.depth_p90 = sorted_percentile(ga.depths.data(), ga.depth_n, 9U, 10U);
    }
    if (ga.mv_n > 0U) {
        sort_f32_prefix(ga.mv_mags.data(), ga.mv_n);
        out.mv_p50_px = sorted_percentile(ga.mv_mags.data(), ga.mv_n, 1U, 2U);
        out.mv_p99_px = sorted_percentile(ga.mv_mags.data(), ga.mv_n, 99U, 100U);
        out.mv_max_px = ga.mv_mags[ga.mv_n - 1U];
    }
    const bool both_ok = out.near_band.valid_n >= kMinBandValidPx && out.far_band.valid_n >= kMinBandValidPx;
    float cpu_mag = 0.0F;
    if (both_ok) {
        populate_combined_mv(out, cpu_mag);
    }
    out.trigger = classify_trigger(meta, both_ok, cpu_mag);
    out.warp_status = classify_warp(meta, out.near_band, out.far_band, cpu_mag);
    out.u1_max_raw = ga.u1_max;
    out.u2_max_raw = ga.u2_max;
    out.has_hdr_diff = meta.pre_hdr;
    out.hdr_diff_px = ga.hdr_diff_px;
    out.hdr_diff_u1_px = ga.hdr_diff_u1_px;
    out.u1_status = classify_u1(meta.pre_hdr, ga.hdr_diff_px, ga.hdr_diff_u1_px);
    return out;
}

std::size_t format_mv_proof_event(char* out_buf, std::size_t cap, const ReadbackSampleMeta& meta,
                                  const ReadbackAnalysis& res) {
    if (out_buf == nullptr || cap == 0U) {
        return 0U;
    }
    FormattedOptFields f{};
    populate_opt_fields(meta, res, f);
    const int n = _snprintf(
        out_buf, cap,
        "event=gfx_mv_proof trigger=%s frame=%llu prev_cam_frame=%s prev_hdr_frame=%s epoch=%u burst=%u gap_count=%u "
        "capture_utc_ms=%llu w=%u h=%u depth_fmt=%u hdr_fmt=%u depth_units=norm_linear_01 reset=%u reset_reason=%s "
        "delta_eye_u=%.4f fwd_dot=%.6f view_max_delta=%.6f proj_max_delta=%.6f depth_nan=%u depth_p10=%.5f "
        "depth_p90=%.5f mv_nan=%u mv_p50_px=%.4f mv_p99_px=%.4f mv_max_px=%.4f mv_cpu_x=%s mv_cpu_y=%s mv_gpu_x=%s "
        "mv_gpu_y=%s mv_dot_sign=%s mv_err_px=%s y_sign=%s warp_status=%s near_n=%u far_n=%u near_mv_err_px=%s "
        "far_mv_err_px=%s near_err_base=%s near_err_warp=%s far_err_base=%s far_err_warp=%s near_depth_med=%s "
        "far_depth_med=%s parallax_ratio=%s u1_max_raw=%u u2_max_raw=%u hdr_diff_px=%s hdr_diff_u1_px=%s "
        "u1_status=%s pre_hdr=%u",
        mv_proof_trigger_name(res.trigger), static_cast<unsigned long long>(meta.frame), f.pcam.data(), f.phdr.data(),
        meta.epoch, meta.burst_id, meta.gap_count, static_cast<unsigned long long>(meta.capture_utc_ms), meta.width,
        meta.height, meta.depth_fmt, meta.hdr_fmt, meta.reset ? 1U : 0U, camera_reset_reason_name(meta.reset_reason),
        static_cast<double>(meta.delta_eye_u), static_cast<double>(meta.fwd_dot),
        static_cast<double>(meta.view_max_delta), static_cast<double>(meta.proj_max_delta), res.depth_nan,
        static_cast<double>(res.depth_p10), static_cast<double>(res.depth_p90), res.mv_nan,
        static_cast<double>(res.mv_p50_px), static_cast<double>(res.mv_p99_px), static_cast<double>(res.mv_max_px),
        f.cx.data(), f.cy.data(), f.gx.data(), f.gy.data(), f.dot.data(), f.err.data(), y_sign_status_name(res.y_sign),
        warp_status_name(res.warp_status), res.near_band.valid_n, res.far_band.valid_n, f.nerr.data(), f.ferr.data(),
        f.nbase.data(), f.nwarp.data(), f.fbase.data(), f.fwarp.data(), f.ndep.data(), f.fdep.data(), f.par.data(),
        static_cast<unsigned int>(res.u1_max_raw), static_cast<unsigned int>(res.u2_max_raw), f.hdiff.data(),
        f.hu1.data(), u1_status_name(res.u1_status), meta.pre_hdr ? 1U : 0U);
    return (n > 0 && std::cmp_less(n, cap)) ? static_cast<std::size_t>(n) : 0U;
}

void MvProofController::configure(const MvProofInitConfig& cfg) {
    spec_enabled_ = cfg.spec_enabled;
    cs_blob_ = cfg.cs_blob;
    serializer_ = cfg.serializer;
    log_sink_ = cfg.log_sink;
    proof_active_ = false;
    proof_faulted_ = false;
    gpu_ownership_uncertain_ = false;
    was_active_on_ = false;
    proof_fault_reason_ = spec_enabled_ ? "off" : "spec_disabled";
}

void MvProofController::emit_log(std::string_view line) {
    if (log_sink_.fn != nullptr && !line.empty()) {
        log_sink_.fn(log_sink_.user, line);
    }
}

void MvProofController::emit_state_event(const char* reason) {
    std::array<char, 384> buf{};
    const int n = _snprintf(
        buf.data(), buf.size(),
        "event=gfx_mv_proof_state proof_active=%u mv_proof_spec=%u faulted=%u reason=%s path=h04_h13_h07_h03b "
        "h14_hooked=0 h13_seen=%llu h07_seen=%llu epoch=%u w=%u h=%u depth_fmt=%u hdr_fmt=%u",
        proof_active_ ? 1U : 0U, spec_enabled_ ? 1U : 0U, proof_faulted_ ? 1U : 0U, reason,
        static_cast<unsigned long long>(h13_seen_), static_cast<unsigned long long>(h07_seen_), scene_epoch_, width_,
        height_, depth_fmt_, hdr_fmt_);
    if (n > 0 && std::cmp_less(n, buf.size())) {
        emit_log({buf.data(), static_cast<std::size_t>(n)});
    }
}

void MvProofController::emit_gap_event(MvProofGapReason reason, std::uint64_t frame_id) {
    gap_count_ += 1U;
    std::array<char, 256> buf{};
    const int n =
        _snprintf(buf.data(), buf.size(),
                  "event=gfx_mv_proof_gap reason=%s frame=%llu last_good_frame=%llu epoch=%u gap_count=%u",
                  mv_proof_gap_reason_name(reason), static_cast<unsigned long long>(frame_id),
                  static_cast<unsigned long long>(last_good_frame_), scene_epoch_, gap_count_);
    if (n > 0 && std::cmp_less(n, buf.size())) {
        emit_log({buf.data(), static_cast<std::size_t>(n)});
    }
}

bool MvProofController::defer_or_release_obj(d3d12::ComObject*& obj, std::uint64_t retire_fence) {
    if (obj == nullptr) {
        return true;
    }
    if (retire_fence == 0ULL) {
        static_cast<void>(d3d12::com_release(obj));
        return true;
    }
    if (deferred_count_ >= kDeferredReleaseCap) {
        return false;
    }
    deferred_[deferred_count_++] = {.obj = obj, .retire_fence = retire_fence};
    obj = nullptr;
    return true;
}

void MvProofController::drain_deferred_queue(std::uint64_t completed) {
    std::uint32_t keep = 0U;
    for (std::uint32_t i = 0U; i < deferred_count_; ++i) {
        if (completed >= deferred_[i].retire_fence) {
            static_cast<void>(d3d12::com_release(deferred_[i].obj));
        } else {
            deferred_[keep++] = deferred_[i];
        }
    }
    deferred_count_ = keep;
}

void MvProofController::release_all_immediate() {
    for (std::uint32_t i = 0U; i < deferred_count_; ++i) {
        static_cast<void>(d3d12::com_release(deferred_[i].obj));
    }
    deferred_count_ = 0U;
    for (Slot& s : slots_) {
        if (s.cb_upload != nullptr && s.cb_mapped != nullptr) {
            d3d12::resource_unmap(s.cb_upload, nullptr);
            s.cb_mapped = nullptr;
        }
        static_cast<void>(d3d12::com_release(s.rb_buf));
        static_cast<void>(d3d12::com_release(s.t2_post_hdr));
        static_cast<void>(d3d12::com_release(s.t1_pre_hdr));
        static_cast<void>(d3d12::com_release(s.t0_depth));
        static_cast<void>(d3d12::com_release(s.cb_upload));
        static_cast<void>(d3d12::com_release(s.cmd_alloc));
        s.state = SlotState::kFree;
        s.cpu_consumed = true;
        s.any_copy_recorded = false;
        s.discard_readback = false;
        s.descriptors_dirty = true;
        s.retire_fence_val = 0ULL;
    }
    static_cast<void>(d3d12::com_release(u2_trans_));
    static_cast<void>(d3d12::com_release(u1_reactive_));
    static_cast<void>(d3d12::com_release(u0_mv_));
    static_cast<void>(d3d12::com_release(prev_hdr_copy_));
    static_cast<void>(d3d12::com_release(t4_zero_));
    static_cast<void>(d3d12::com_release(t3_zero_));
    mv_pipeline_.release();
    static_cast<void>(d3d12::com_release(srv_uav_heap_));
    static_cast<void>(d3d12::com_release(cmd_list_));
    static_cast<void>(d3d12::com_release(fence_));
    core_ready_ = false;
    sized_ready_ = false;
    cur_slot_ = kNoSlot;
}

bool MvProofController::all_gpu_work_proven_idle(std::uint64_t completed) const {
    if (gpu_ownership_uncertain_ || completed == d3d12::kFenceValueDeviceLost) {
        return false;
    }
    for (const Slot& s : slots_) {
        if (s.state == SlotState::kOwnershipUncertain || (s.state == SlotState::kRecording && s.any_copy_recorded)) {
            return false;
        }
        if (s.state != SlotState::kFree && completed < s.retire_fence_val) {
            return false;
        }
    }
    for (std::uint32_t i = 0U; i < deferred_count_; ++i) {
        if (completed < deferred_[i].retire_fence) {
            return false;
        }
    }
    return true;
}

void MvProofController::disable_fail_closed(const d3d12::ComObject* device, const char* reason, bool device_lost) {
    const bool already = proof_faulted_;
    proof_active_ = false;
    proof_faulted_ = true;
    was_active_on_ = false;
    if (!already) {
        proof_fault_reason_ = reason;
    }
    camera_tracker_.invalidate();
    break_history();
    cur_slot_ = kNoSlot;
    for (Slot& s : slots_) {
        if (s.state == SlotState::kInFlight) {
            s.discard_readback = true;
        }
    }
    if (!already) {
        emit_state_event(reason);
    }
    const d3d12::ComObject* dev = (device != nullptr) ? device : last_device_;
    const bool removed_corroborated = device_lost && dev != nullptr && d3d12::device_get_removed_reason(dev) != S_OK;
    if (removed_corroborated || (fence_ == nullptr && !gpu_ownership_uncertain_)) {
        release_all_immediate();
        return;
    }
    if (fence_ != nullptr && !gpu_ownership_uncertain_) {
        const std::uint64_t completed = d3d12::fence_get_completed_value(fence_);
        if (all_gpu_work_proven_idle(completed)) {
            release_all_immediate();
        }
    }
}

void MvProofController::poll_deferred_release(const d3d12::ComObject* device) {
    if (fence_ == nullptr) {
        return;
    }
    static_cast<void>(poll_fence_and_retire(device, true));
    if (proof_faulted_ && !gpu_ownership_uncertain_ && fence_ != nullptr) {
        const std::uint64_t completed = d3d12::fence_get_completed_value(fence_);
        if (all_gpu_work_proven_idle(completed)) {
            release_all_immediate();
        }
    }
}

void MvProofController::consume_completed_slot(std::size_t idx, bool suppress_emit) {
    Slot& s = slots_[idx];
    if (!suppress_emit && !s.discard_readback && s.rb_buf != nullptr) {
        void* mapped = nullptr;
        const d3d12::Range read_rng{.begin = 0U, .end = static_cast<std::size_t>(kRbTotalBytes)};
        if (d3d12::hr_ok(d3d12::resource_map(s.rb_buf, &read_rng, &mapped)) && mapped != nullptr) {
            const ReadbackAnalysis res =
                analyze_mv_proof_readback(static_cast<const unsigned char*>(mapped),
                                          static_cast<std::size_t>(kRbTotalBytes), s.pending_meta);
            const d3d12::Range zero_written{.begin = 0U, .end = 0U};
            d3d12::resource_unmap(s.rb_buf, &zero_written);
            if ((res.trigger == MvProofTrigger::kPan || res.trigger == MvProofTrigger::kRecoverPan) &&
                s.pending_meta.epoch == scene_epoch_ && s.pending_meta.burst_id == motion_burst_id_) {
                pan_qualified_in_motion_ = true;
            }
            std::array<char, 1280> line{};
            const std::size_t len = format_mv_proof_event(line.data(), line.size(), s.pending_meta, res);
            if (len > 0U) {
                emit_log({line.data(), len});
                proof_events_emitted_ += 1ULL;
            }
        }
    }
    s.cpu_consumed = true;
    s.discard_readback = false;
    s.any_copy_recorded = false;
    s.state = SlotState::kFree;
}

bool MvProofController::poll_fence_and_retire(const d3d12::ComObject* device, bool suppress_emit) {
    if (fence_ == nullptr) {
        return true;
    }
    const std::uint64_t completed = d3d12::fence_get_completed_value(fence_);
    if (completed == d3d12::kFenceValueDeviceLost) {
        disable_fail_closed(device, "fence_device_lost", true);
        return false;
    }
    drain_deferred_queue(completed);
    for (std::size_t i = 0U; i < kMvProofSlots; ++i) {
        Slot& s = slots_[i];
        if (s.state == SlotState::kCopyQueued || s.state == SlotState::kDispatchQueued) {
            if (completed >= s.retire_fence_val) {
                s.state = SlotState::kFree;
                s.cpu_consumed = true;
                s.any_copy_recorded = false;
                s.discard_readback = false;
            }
        } else if (s.state == SlotState::kInFlight && completed >= s.retire_fence_val) {
            consume_completed_slot(i, suppress_emit);
        }
    }
    return true;
}

void MvProofController::break_history() {
    prev_cam_valid_ = false;
    prev_hdr_valid_ = false;
    in_motion_ = false;
    pan_qualified_in_motion_ = false;
    consec_still_frames_ = 0U;
    last_frame_was_reset_ = false;
}

void MvProofController::handle_on_to_off(const d3d12::ComObject* device) {
    if (was_active_on_) {
        was_active_on_ = false;
        proof_active_ = false;
        camera_tracker_.invalidate();
        scene_epoch_ += 1U;
        break_history();
        cur_slot_ = kNoSlot;
        for (Slot& s : slots_) {
            if (s.state == SlotState::kInFlight) {
                s.discard_readback = true;
            } else if (s.state == SlotState::kRecording) {
                if (s.any_copy_recorded) {
                    s.state = SlotState::kOwnershipUncertain;
                    gpu_ownership_uncertain_ = true;
                    disable_fail_closed(device, "missed_h03b_recording", false);
                    return;
                }
                s.state = SlotState::kFree;
                s.cpu_consumed = true;
            }
        }
        emit_state_event("off");
    }
    if (fence_ != nullptr) {
        static_cast<void>(poll_fence_and_retire(device, true));
    }
}

void MvProofController::check_stuck_recording(const d3d12::ComObject* device, std::uint64_t frame_id) {
    for (Slot& s : slots_) {
        if (s.state != SlotState::kRecording) {
            continue;
        }
        break_history();
        emit_gap_event(MvProofGapReason::kMissedH03b, frame_id);
        if (s.any_copy_recorded) {
            s.state = SlotState::kOwnershipUncertain;
            gpu_ownership_uncertain_ = true;
            disable_fail_closed(device, "missed_h03b_recording", false);
            return;
        }
        s.state = SlotState::kFree;
        s.cpu_consumed = true;
    }
}

void MvProofController::acquire_frame_slot(std::uint64_t frame_id) {
    bool saw_unconsumed = false;
    for (std::size_t i = 0U; i < kMvProofSlots; ++i) {
        if (slots_[i].state == SlotState::kFree && slots_[i].cpu_consumed) {
            cur_slot_ = i;
            slots_[i].state = SlotState::kRecording;
            slots_[i].any_copy_recorded = false;
            slots_[i].discard_readback = false;
            return;
        }
        if (!slots_[i].cpu_consumed) {
            saw_unconsumed = true;
        }
    }
    cur_slot_ = kNoSlot;
    break_history();
    emit_gap_event(saw_unconsumed ? MvProofGapReason::kSlotUnconsumed : MvProofGapReason::kSlotBusy, frame_id);
}

void MvProofController::on_begin_frame(const MvProofFrameInputs& in) {
    last_device_ = in.device;
    last_queue_ = in.queue;
    cur_frame_id_ = in.frame_id;
    cur_slot_ = kNoSlot;
    frame_cam_captured_ = false;
    frame_pre_hdr_copied_ = false;
    frame_post_copied_ = false;
    frame_h07_done_ = false;
    if (!spec_enabled_) {
        return;
    }
    if (proof_faulted_) {
        poll_deferred_release(in.device);
        return;
    }
    if (in.active_look == LookMode::kOff) {
        handle_on_to_off(in.device);
        return;
    }
    if (!poll_fence_and_retire(in.device, false)) {
        return;
    }
    check_stuck_recording(in.device, in.frame_id);
    if (proof_faulted_) {
        return;
    }
    camera_tracker_.begin_frame();
    if (!was_active_on_) {
        was_active_on_ = true;
        proof_active_ = true;
        scene_epoch_ += 1U;
        break_history();
        emit_state_event("ok");
    }
    acquire_frame_slot(in.frame_id);
}

bool MvProofController::on_set_camera(const MvProofCameraRaw& raw) {
    if (!proof_active_ || proof_faulted_ || cur_slot_ == kNoSlot || frame_cam_captured_) {
        return false;
    }
    const Mat4 view = mat4_transpose(raw.perdraw_view);
    const Mat4 proj = mat4_transpose(raw.perdraw_proj);
    const CameraFrameInput in{
        .view = view,
        .proj = proj,
        .eye_pos = raw.eye_pos,
        .forward_dir = extract_rh_forward_from_view(view),
        .near_z = raw.near_z,
        .far_z = raw.far_z,
        .render_w = raw.render_w,
        .render_h = raw.render_h,
        .display_w = raw.render_w,
        .display_h = raw.render_h,
        .mode = UpscaleMode::kOff,
    };
    UpscaleFrameState st{};
    if (!camera_tracker_.begin_scene_camera_for_frame(in, st)) {
        return false;
    }
    frame_cam_state_ = st;
    frame_cam_captured_ = true;
    frame_capture_utc_ms_ = raw.capture_utc_ms;
    return true;
}

bool MvProofController::run_zero_init_upload(const d3d12::ComObject* device, const d3d12::ComObject* queue) {
    d3d12::ComObject* upload = nullptr;
    if (!create_buffer(device, d3d12::kHeapTypeUpload, kZeroUploadBytes, d3d12::kResourceStateGenericRead, upload)) {
        return false;
    }
    void* mapped = nullptr;
    const d3d12::Range no_read{.begin = 0U, .end = 0U};
    if (d3d12::hr_failed(d3d12::resource_map(upload, &no_read, &mapped)) || mapped == nullptr) {
        static_cast<void>(d3d12::com_release(upload));
        return false;
    }
    std::memset(mapped, 0, static_cast<std::size_t>(kZeroUploadBytes));
    const d3d12::Range written{.begin = 0U, .end = static_cast<std::size_t>(kZeroUploadBytes)};
    d3d12::resource_unmap(upload, &written);
    const HRESULT r_hr = d3d12::allocator_reset(slots_[0].cmd_alloc);
    const HRESULT c_hr = d3d12::hr_ok(r_hr) ? d3d12::cmd_reset(cmd_list_, slots_[0].cmd_alloc) : r_hr;
    if (d3d12::hr_failed(c_hr)) {
        static_cast<void>(d3d12::com_release(upload));
        return false;
    }
    const d3d12::PlacedSubresourceFootprint fp3{
        .offset = 0ULL,
        .footprint =
            {
                .format = d3d12::kDxgiFormatR16G16Float,
                .width = 1U,
                .height = 1U,
                .depth = 1U,
                .row_pitch = 256U,
            },
    };
    const d3d12::PlacedSubresourceFootprint fp4{
        .offset = 256ULL,
        .footprint = {.format = d3d12::kDxgiFormatR8Uint, .width = 1U, .height = 1U, .depth = 1U, .row_pitch = 256U},
    };
    const d3d12::TextureCopyLocation dst3 = d3d12::make_copy_loc_subresource(t3_zero_, 0U);
    const d3d12::TextureCopyLocation src3 = d3d12::make_copy_loc_footprint(upload, fp3);
    const d3d12::TextureCopyLocation dst4 = d3d12::make_copy_loc_subresource(t4_zero_, 0U);
    const d3d12::TextureCopyLocation src4 = d3d12::make_copy_loc_footprint(upload, fp4);
    d3d12::cmd_copy_texture_region(cmd_list_, {.dst = &dst3, .src = &src3});
    d3d12::cmd_copy_texture_region(cmd_list_, {.dst = &dst4, .src = &src4});
    const std::array<d3d12::ResourceBarrier, 2U> to_srv = {
        d3d12::make_transition_barrier({.resource = t3_zero_,
                                        .state_before = d3d12::kResourceStateCopyDest,
                                        .state_after = d3d12::kResourceStateNonPixelShaderResource}),
        d3d12::make_transition_barrier({.resource = t4_zero_,
                                        .state_before = d3d12::kResourceStateCopyDest,
                                        .state_after = d3d12::kResourceStateNonPixelShaderResource}),
    };
    d3d12::cmd_resource_barrier(cmd_list_, 2U, to_srv.data());
    if (d3d12::hr_failed(d3d12::cmd_close(cmd_list_))) {
        static_cast<void>(d3d12::com_release(upload));
        return false;
    }
    const d3d12::ComObject* list_ptr = cmd_list_;
    d3d12::queue_execute_command_lists(queue, 1U, &list_ptr);
    const std::uint64_t next_val = fence_val_ + 1ULL;
    if (d3d12::hr_failed(d3d12::queue_signal(queue, fence_, next_val))) {
        slots_[0].state = SlotState::kOwnershipUncertain;
        gpu_ownership_uncertain_ = true;
        disable_fail_closed(device, "signal_failed", false);
        return false;
    }
    fence_val_ = next_val;
    // Fence init cmd_alloc[0] via slot 0 kCopyQueued so frame 1 cannot Reset() it before zero-init retires.
    slots_[0].state = SlotState::kCopyQueued;
    slots_[0].retire_fence_val = next_val;
    slots_[0].cpu_consumed = true;
    slots_[0].any_copy_recorded = false;
    if (!defer_or_release_obj(upload, next_val)) {
        gpu_ownership_uncertain_ = true;
        disable_fail_closed(device, "defer_queue_full", false);
        return false;
    }
    if (cur_slot_ == 0U) {
        cur_slot_ = kNoSlot;
    }
    return true;
}

bool MvProofController::init_core_slot(const d3d12::ComObject* device, Slot& s) {
    if (d3d12::hr_failed(d3d12::device_create_command_allocator(device, d3d12::kCommandListTypeDirect, s.cmd_alloc)) ||
        s.cmd_alloc == nullptr) {
        return false;
    }
    if (!create_buffer(device, d3d12::kHeapTypeUpload, kCbAlignedBytes, d3d12::kResourceStateGenericRead,
                       s.cb_upload)) {
        return false;
    }
    void* mapped = nullptr;
    const d3d12::Range no_read{.begin = 0U, .end = 0U};
    if (d3d12::hr_failed(d3d12::resource_map(s.cb_upload, &no_read, &mapped)) || mapped == nullptr) {
        return false;
    }
    s.cb_mapped = static_cast<unsigned char*>(mapped);
    s.cb_gpu_va = d3d12::resource_get_gpu_va(s.cb_upload);
    return s.cb_gpu_va != 0ULL;
}

bool MvProofController::ensure_core_init(const d3d12::ComObject* device, const d3d12::ComObject* queue) {
    if (core_ready_) {
        return true;
    }
    if (device == nullptr || queue == nullptr || !mv_pipeline_.init(device, cs_blob_, serializer_)) {
        return false;
    }
    if (d3d12::hr_failed(d3d12::device_create_fence(device, 0ULL, 0U, fence_)) || fence_ == nullptr) {
        return false;
    }
    const d3d12::DescriptorHeapDesc heap_desc{
        .type = d3d12::kDescriptorHeapTypeCbvSrvUav,
        .num_descriptors = static_cast<std::uint32_t>(kMvProofSlots * kMvProofDescriptorsPerSlot),
        .flags = d3d12::kDescriptorHeapFlagShaderVisible,
    };
    desc_inc_size_ = d3d12::device_get_desc_inc_size(device, d3d12::kDescriptorHeapTypeCbvSrvUav);
    if (desc_inc_size_ == 0U ||
        d3d12::hr_failed(d3d12::device_create_descriptor_heap(device, &heap_desc, srv_uav_heap_)) ||
        srv_uav_heap_ == nullptr) {
        return false;
    }
    for (Slot& s : slots_) {
        if (!init_core_slot(device, s)) {
            return false;
        }
    }
    if (d3d12::hr_failed(
            d3d12::device_create_command_list(device, d3d12::kCommandListTypeDirect, slots_[0].cmd_alloc, cmd_list_)) ||
        cmd_list_ == nullptr || d3d12::hr_failed(d3d12::cmd_close(cmd_list_))) {
        return false;
    }
    const bool zeros_ok =
        create_default_tex2d(device, make_tex2d_desc(1U, 1U, d3d12::kDxgiFormatR16G16Float, 0U),
                             d3d12::kResourceStateCopyDest, t3_zero_) &&
        create_default_tex2d(device, make_tex2d_desc(1U, 1U, d3d12::kDxgiFormatR8Uint, 0U),
                             d3d12::kResourceStateCopyDest, t4_zero_);
    if (!zeros_ok || !run_zero_init_upload(device, queue)) {
        return false;
    }
    core_ready_ = true;
    return true;
}

bool MvProofController::ensure_size_targets(const d3d12::ComObject* device, const SizeTargetSpec& spec) {
    const std::uint32_t w = spec.width;
    const std::uint32_t h = spec.height;
    if (sized_ready_ && width_ == w && height_ == h && depth_fmt_ == spec.depth_fmt && hdr_fmt_ == spec.hdr_fmt) {
        return true;
    }
    if (w < kMinProofDim || h < kMinProofDim || w > kMaxProofDim || h > kMaxProofDim) {
        return false;
    }
    if (!create_default_tex2d(device, make_tex2d_desc(w, h, spec.hdr_fmt, 0U), d3d12::kResourceStateCopySource,
                              prev_hdr_copy_) ||
        !create_default_tex2d(
            device, make_tex2d_desc(w, h, d3d12::kDxgiFormatR16G16Float, d3d12::kResourceFlagAllowUnorderedAccess),
            d3d12::kResourceStateUnorderedAccess, u0_mv_) ||
        !create_default_tex2d(
            device, make_tex2d_desc(w, h, d3d12::kDxgiFormatR8Unorm, d3d12::kResourceFlagAllowUnorderedAccess),
            d3d12::kResourceStateUnorderedAccess, u1_reactive_) ||
        !create_default_tex2d(
            device, make_tex2d_desc(w, h, d3d12::kDxgiFormatR8Unorm, d3d12::kResourceFlagAllowUnorderedAccess),
            d3d12::kResourceStateUnorderedAccess, u2_trans_)) {
        return false;
    }
    for (Slot& s : slots_) {
        const bool ok =
            create_default_tex2d(device, make_tex2d_desc(w, h, spec.depth_fmt, 0U), d3d12::kResourceStateCopyDest,
                                 s.t0_depth) &&
            create_default_tex2d(device, make_tex2d_desc(w, h, spec.hdr_fmt, 0U), d3d12::kResourceStateCopyDest,
                                 s.t1_pre_hdr) &&
            create_default_tex2d(device, make_tex2d_desc(w, h, spec.hdr_fmt, 0U), d3d12::kResourceStateCopyDest,
                                 s.t2_post_hdr) &&
            create_buffer(device, d3d12::kHeapTypeReadback, kRbTotalBytes, d3d12::kResourceStateCopyDest, s.rb_buf);
        if (!ok) {
            return false;
        }
        s.descriptors_dirty = true;
    }
    width_ = w;
    height_ = h;
    depth_fmt_ = spec.depth_fmt;
    hdr_fmt_ = spec.hdr_fmt;
    sized_ready_ = true;
    return true;
}

void MvProofController::bind_slot_descriptors(std::size_t idx, bool pre_hdr) {
    Slot& s = slots_[idx];
    if (!s.descriptors_dirty && s.bound_pre_hdr == pre_hdr) {
        return;
    }
    const d3d12::CpuDescriptorHandle base = d3d12::heap_cpu_start(srv_uav_heap_);
    const auto slice_off = static_cast<std::size_t>(idx) * kMvProofDescriptorsPerSlot * desc_inc_size_;
    const auto cpu_at = [&](std::uint32_t elem) {
        const std::size_t off = slice_off + (static_cast<std::size_t>(elem) * desc_inc_size_);
        return d3d12::CpuDescriptorHandle{.ptr = base.ptr + off};
    };
    const d3d12::ShaderResourceViewDesc depth_srv{.format = d3d12::kDxgiFormatR32Float};
    const d3d12::ShaderResourceViewDesc hdr_srv{.format = hdr_fmt_};
    const d3d12::ShaderResourceViewDesc vel_srv{.format = d3d12::kDxgiFormatR16G16Float};
    const d3d12::ShaderResourceViewDesc mask_srv{.format = d3d12::kDxgiFormatR8Uint};
    const d3d12::UnorderedAccessViewDesc mv_uav{.format = d3d12::kDxgiFormatR16G16Float};
    const d3d12::UnorderedAccessViewDesc r8_uav{.format = d3d12::kDxgiFormatR8Unorm};
    d3d12::device_create_srv(last_device_, s.t0_depth, &depth_srv, cpu_at(0U));
    d3d12::device_create_srv(last_device_, pre_hdr ? s.t1_pre_hdr : s.t2_post_hdr, &hdr_srv, cpu_at(1U));
    d3d12::device_create_srv(last_device_, s.t2_post_hdr, &hdr_srv, cpu_at(2U));
    d3d12::device_create_srv(last_device_, t3_zero_, &vel_srv, cpu_at(3U));
    d3d12::device_create_srv(last_device_, t4_zero_, &mask_srv, cpu_at(4U));
    d3d12::device_create_uav(last_device_, u0_mv_, &mv_uav, cpu_at(5U));
    d3d12::device_create_uav(last_device_, u1_reactive_, &r8_uav, cpu_at(6U));
    d3d12::device_create_uav(last_device_, u2_trans_, &r8_uav, cpu_at(7U));
    s.descriptors_dirty = false;
    s.bound_pre_hdr = pre_hdr;
}

void MvProofController::on_pre_particles(const d3d12::ComObject* main_cmd, d3d12::ComObject* hdr_res,
                                         std::uint32_t hdr_state) {
    if (!proof_active_ || proof_faulted_) {
        return;
    }
    h13_seen_ += 1ULL;
    if (cur_slot_ == kNoSlot || frame_pre_hdr_copied_ || !sized_ready_ || main_cmd == nullptr || hdr_res == nullptr ||
        !is_valid_rt_state(hdr_state)) {
        return;
    }
    const d3d12::ResourceDesc desc = d3d12::resource_get_desc(hdr_res);
    if (desc.width != width_ || desc.height != height_ || desc.format != hdr_fmt_) {
        hdr_fmt_ = desc.format;
        disable_fail_closed(last_device_, "getdesc_mismatch", false);
        return;
    }
    Slot& s = slots_[cur_slot_];
    s.any_copy_recorded = true;
    copy_rt_with_barrier_guard(main_cmd, {.dst = s.t1_pre_hdr, .src = hdr_res, .cur_state = hdr_state});
    proof_hdr_copies_ += 1ULL;
    frame_pre_hdr_copied_ = true;
}

void MvProofController::on_tonemap_hdr(const MvProofRtCopyArgs& args) {
    if (!proof_active_ || proof_faulted_) {
        return;
    }
    h07_seen_ += 1ULL;
    proof_h07_inspections_ += 1ULL;
    if (cur_slot_ == kNoSlot || frame_h07_done_ || args.main_cmd == nullptr || args.hdr_res == nullptr ||
        args.depth_res == nullptr || !is_valid_rt_state(args.hdr_state) || !is_valid_rt_state(args.depth_state)) {
        return;
    }
    const d3d12::ResourceDesc d_desc = d3d12::resource_get_desc(args.depth_res);
    const d3d12::ResourceDesc h_desc = d3d12::resource_get_desc(args.hdr_res);
    const bool fmt_ok = is_valid_depth_fmt(d_desc.format) && h_desc.format == d3d12::kDxgiFormatR16G16B16A16Float &&
                        d_desc.width == h_desc.width && d_desc.height == h_desc.height &&
                        d_desc.width >= kMinProofDim && d_desc.height >= kMinProofDim && d_desc.width <= kMaxProofDim &&
                        d_desc.height <= kMaxProofDim;
    if (!fmt_ok) {
        depth_fmt_ = d_desc.format;
        hdr_fmt_ = h_desc.format;
        disable_fail_closed(last_device_, "getdesc_mismatch", false);
        return;
    }
    const SizeTargetSpec spec{
        .width = static_cast<std::uint32_t>(d_desc.width),
        .height = d_desc.height,
        .depth_fmt = d_desc.format,
        .hdr_fmt = h_desc.format,
    };
    if ((!core_ready_ && !ensure_core_init(last_device_, last_queue_)) ||
        (!sized_ready_ && !ensure_size_targets(last_device_, spec))) {
        disable_fail_closed(last_device_, "init_failed", false);
        return;
    }
    if (cur_slot_ == kNoSlot) {
        return;
    }
    if (spec.width != width_ || spec.height != height_ || spec.depth_fmt != depth_fmt_ || spec.hdr_fmt != hdr_fmt_) {
        depth_fmt_ = spec.depth_fmt;
        hdr_fmt_ = spec.hdr_fmt;
        disable_fail_closed(last_device_, "getdesc_mismatch", false);
        return;
    }
    Slot& s = slots_[cur_slot_];
    s.any_copy_recorded = true;
    copy_rt_with_barrier_guard(args.main_cmd,
                               {.dst = s.t0_depth, .src = args.depth_res, .cur_state = args.depth_state});
    copy_rt_with_barrier_guard(args.main_cmd,
                               {.dst = s.t2_post_hdr, .src = args.hdr_res, .cur_state = args.hdr_state});
    proof_hdr_copies_ += 1ULL;
    frame_post_copied_ = true;
    frame_h07_done_ = true;
}

void MvProofController::record_band_readback(const d3d12::ComObject* cmd, std::size_t idx, bool is_near) {
    const Slot& s = slots_[idx];
    const RoiRect r = compute_band_roi(width_, height_, is_near);
    const std::uint64_t base = is_near ? 0ULL : kRbBandBytes;
    const d3d12::Box roi_box{.left = r.x, .top = r.y, .front = 0U, .right = r.x + r.w, .bottom = r.y + r.h, .back = 1U};
    const d3d12::Box halo_box{
        .left = r.halo_x,
        .top = r.halo_y,
        .front = 0U,
        .right = r.halo_x + r.halo_w,
        .bottom = r.halo_y + r.halo_h,
        .back = 1U,
    };
    const auto copy_plane = [&](d3d12::ComObject* src_res, std::uint64_t off, std::uint32_t fmt, std::uint32_t pitch,
                                const d3d12::Box& box) {
        const d3d12::PlacedSubresourceFootprint fp{
            .offset = base + off,
            .footprint =
                {
                    .format = fmt,
                    .width = box.right - box.left,
                    .height = box.bottom - box.top,
                    .depth = 1U,
                    .row_pitch = pitch,
                },
        };
        const d3d12::TextureCopyLocation dst = d3d12::make_copy_loc_footprint(s.rb_buf, fp);
        const d3d12::TextureCopyLocation src = d3d12::make_copy_loc_subresource(src_res, 0U);
        d3d12::cmd_copy_texture_region(cmd, {.dst = &dst, .src = &src, .src_box = &box});
    };
    // D3D12 forbids *_TYPELESS in buffer PlacedFootprint; R32_FLOAT is valid for both R32_FLOAT and R32_TYPELESS.
    copy_plane(s.t0_depth, kRbOffDepth, d3d12::kDxgiFormatR32Float, kRbPitch4B, roi_box);
    copy_plane(u0_mv_, kRbOffMv, d3d12::kDxgiFormatR16G16Float, kRbPitch4B, roi_box);
    copy_plane(u1_reactive_, kRbOffU1, d3d12::kDxgiFormatR8Unorm, kRbPitch1B, roi_box);
    copy_plane(u2_trans_, kRbOffU2, d3d12::kDxgiFormatR8Unorm, kRbPitch1B, roi_box);
    if (frame_pre_hdr_copied_) {
        copy_plane(s.t1_pre_hdr, kRbOffPreHdr, hdr_fmt_, kRbPitch8B, roi_box);
    }
    copy_plane(s.t2_post_hdr, kRbOffPostHdr, hdr_fmt_, kRbPitch8B, roi_box);
    copy_plane(prev_hdr_copy_, kRbOffPrevHdr, hdr_fmt_, kRbHaloPitch8B, halo_box);
}

void MvProofController::record_private_readback_pass(std::size_t idx) {
    const Slot& s = slots_[idx];
    std::array<d3d12::ResourceBarrier, 6U> to_rb{};
    std::uint32_t rb_n = 0U;
    to_rb[rb_n++] = d3d12::make_transition_barrier({.resource = u0_mv_,
                                                    .state_before = d3d12::kResourceStateUnorderedAccess,
                                                    .state_after = d3d12::kResourceStateCopySource});
    to_rb[rb_n++] = d3d12::make_transition_barrier({.resource = u1_reactive_,
                                                    .state_before = d3d12::kResourceStateUnorderedAccess,
                                                    .state_after = d3d12::kResourceStateCopySource});
    to_rb[rb_n++] = d3d12::make_transition_barrier({.resource = u2_trans_,
                                                    .state_before = d3d12::kResourceStateUnorderedAccess,
                                                    .state_after = d3d12::kResourceStateCopySource});
    to_rb[rb_n++] = d3d12::make_transition_barrier({.resource = s.t0_depth,
                                                    .state_before = d3d12::kResourceStateNonPixelShaderResource,
                                                    .state_after = d3d12::kResourceStateCopySource});
    to_rb[rb_n++] = d3d12::make_transition_barrier({.resource = s.t2_post_hdr,
                                                    .state_before = d3d12::kResourceStateNonPixelShaderResource,
                                                    .state_after = d3d12::kResourceStateCopySource});
    if (frame_pre_hdr_copied_) {
        to_rb[rb_n++] = d3d12::make_transition_barrier({.resource = s.t1_pre_hdr,
                                                        .state_before = d3d12::kResourceStateNonPixelShaderResource,
                                                        .state_after = d3d12::kResourceStateCopySource});
    }
    d3d12::cmd_resource_barrier(cmd_list_, rb_n, to_rb.data());
    record_band_readback(cmd_list_, idx, true);
    record_band_readback(cmd_list_, idx, false);
    const std::array<d3d12::ResourceBarrier, 3U> uav_back = {
        d3d12::make_transition_barrier({.resource = u0_mv_,
                                        .state_before = d3d12::kResourceStateCopySource,
                                        .state_after = d3d12::kResourceStateUnorderedAccess}),
        d3d12::make_transition_barrier({.resource = u1_reactive_,
                                        .state_before = d3d12::kResourceStateCopySource,
                                        .state_after = d3d12::kResourceStateUnorderedAccess}),
        d3d12::make_transition_barrier({.resource = u2_trans_,
                                        .state_before = d3d12::kResourceStateCopySource,
                                        .state_after = d3d12::kResourceStateUnorderedAccess}),
    };
    d3d12::cmd_resource_barrier(cmd_list_, 3U, uav_back.data());
}

void MvProofController::record_private_restore_barriers(std::size_t idx, bool do_readback) {
    const Slot& s = slots_[idx];
    if (!do_readback) {
        const d3d12::ResourceBarrier t2_src = d3d12::make_transition_barrier({
            .resource = s.t2_post_hdr,
            .state_before = d3d12::kResourceStateNonPixelShaderResource,
            .state_after = d3d12::kResourceStateCopySource,
        });
        d3d12::cmd_resource_barrier(cmd_list_, 1U, &t2_src);
    }
    const d3d12::ResourceBarrier prev_dst = d3d12::make_transition_barrier({
        .resource = prev_hdr_copy_,
        .state_before = d3d12::kResourceStateCopySource,
        .state_after = d3d12::kResourceStateCopyDest,
    });
    d3d12::cmd_resource_barrier(cmd_list_, 1U, &prev_dst);
    d3d12::cmd_copy_resource(cmd_list_, prev_hdr_copy_, s.t2_post_hdr);
    const std::uint32_t t0_cur =
        do_readback ? d3d12::kResourceStateCopySource : d3d12::kResourceStateNonPixelShaderResource;
    std::array<d3d12::ResourceBarrier, 4U> rest_b{};
    std::uint32_t rest_n = 0U;
    rest_b[rest_n++] = d3d12::make_transition_barrier({.resource = prev_hdr_copy_,
                                                       .state_before = d3d12::kResourceStateCopyDest,
                                                       .state_after = d3d12::kResourceStateCopySource});
    rest_b[rest_n++] = d3d12::make_transition_barrier(
        {.resource = s.t0_depth, .state_before = t0_cur, .state_after = d3d12::kResourceStateCopyDest});
    rest_b[rest_n++] = d3d12::make_transition_barrier({.resource = s.t2_post_hdr,
                                                       .state_before = d3d12::kResourceStateCopySource,
                                                       .state_after = d3d12::kResourceStateCopyDest});
    if (frame_pre_hdr_copied_) {
        rest_b[rest_n++] = d3d12::make_transition_barrier(
            {.resource = s.t1_pre_hdr, .state_before = t0_cur, .state_after = d3d12::kResourceStateCopyDest});
    }
    d3d12::cmd_resource_barrier(cmd_list_, rest_n, rest_b.data());
}

bool MvProofController::record_private_dispatch(std::size_t idx, bool do_readback) {
    const Slot& s = slots_[idx];
    if (d3d12::hr_failed(d3d12::allocator_reset(s.cmd_alloc)) ||
        d3d12::hr_failed(d3d12::cmd_reset(cmd_list_, s.cmd_alloc))) {
        return false;
    }
    std::array<d3d12::ResourceBarrier, 3U> pre_b{};
    std::uint32_t pre_n = 0U;
    pre_b[pre_n++] = d3d12::make_transition_barrier({.resource = s.t0_depth,
                                                     .state_before = d3d12::kResourceStateCopyDest,
                                                     .state_after = d3d12::kResourceStateNonPixelShaderResource});
    pre_b[pre_n++] = d3d12::make_transition_barrier({.resource = s.t2_post_hdr,
                                                     .state_before = d3d12::kResourceStateCopyDest,
                                                     .state_after = d3d12::kResourceStateNonPixelShaderResource});
    if (frame_pre_hdr_copied_) {
        pre_b[pre_n++] = d3d12::make_transition_barrier({.resource = s.t1_pre_hdr,
                                                         .state_before = d3d12::kResourceStateCopyDest,
                                                         .state_after = d3d12::kResourceStateNonPixelShaderResource});
    }
    d3d12::cmd_resource_barrier(cmd_list_, pre_n, pre_b.data());
    const d3d12::ComObject* heap_ptr = srv_uav_heap_;
    d3d12::cmd_set_descriptor_heaps(cmd_list_, 1U, &heap_ptr);
    const d3d12::GpuDescriptorHandle gpu_base = d3d12::heap_gpu_start(srv_uav_heap_);
    const std::uint64_t slice_off = static_cast<std::uint64_t>(idx) * kMvProofDescriptorsPerSlot * desc_inc_size_;
    const MotionVectorDispatchInputs din{
        .cmd_list = cmd_list_,
        .cb_gpu_va = s.cb_gpu_va,
        .srv_table_gpu = {.ptr = gpu_base.ptr + slice_off},
        .uav_table_gpu = {.ptr = gpu_base.ptr + slice_off + (5ULL * desc_inc_size_)},
        .mv_uav_res = u0_mv_,
        .reactive_uav_res = u1_reactive_,
        .trans_comp_uav_res = u2_trans_,
        .render_w = width_,
        .render_h = height_,
    };
    if (!mv_pipeline_.dispatch(din)) {
        static_cast<void>(d3d12::cmd_close(cmd_list_));
        return false;
    }
    if (do_readback) {
        record_private_readback_pass(idx);
    }
    record_private_restore_barriers(idx, do_readback);
    return d3d12::hr_ok(d3d12::cmd_close(cmd_list_));
}

void MvProofController::fence_copy_only_slot(const d3d12::ComObject* queue, std::size_t idx) {
    Slot& s = slots_[idx];
    const std::uint64_t next_val = fence_val_ + 1ULL;
    if (queue == nullptr || fence_ == nullptr || d3d12::hr_failed(d3d12::queue_signal(queue, fence_, next_val))) {
        s.state = SlotState::kOwnershipUncertain;
        gpu_ownership_uncertain_ = true;
        disable_fail_closed(last_device_, "signal_failed", false);
        return;
    }
    fence_val_ = next_val;
    s.state = SlotState::kCopyQueued;
    s.retire_fence_val = next_val;
    s.cpu_consumed = true;
}

MvProofCandidate MvProofController::select_candidate(std::uint64_t now_ms, bool& out_adjacent) {
    out_adjacent = prev_cam_valid_ && prev_hdr_valid_ && prev_cam_epoch_ == scene_epoch_ &&
                   prev_hdr_epoch_ == scene_epoch_ && (prev_cam_frame_ + 1ULL == cur_frame_id_) &&
                   (prev_hdr_frame_ + 1ULL == cur_frame_id_);
    if (frame_cam_state_.reset) {
        in_motion_ = false;
        pan_qualified_in_motion_ = false;
        consec_still_frames_ = 0U;
        return MvProofCandidate::kReset;
    }
    const bool cam_moved = frame_cam_state_.view_max_delta > 0.0F || frame_cam_state_.proj_max_delta > 0.0F;
    if (cam_moved && !in_motion_) {
        in_motion_ = true;
        motion_burst_id_ += 1U;
        pan_qualified_in_motion_ = false;
    } else if (!cam_moved) {
        in_motion_ = false;
        pan_qualified_in_motion_ = false;
    }
    if (last_frame_was_reset_) {
        consec_still_frames_ = cam_moved ? 0U : 1U;
        return MvProofCandidate::kRecover;
    }
    if (!cam_moved) {
        consec_still_frames_ += 1U;
        const bool due = last_still_rb_ms_ == 0ULL || (now_ms >= last_still_rb_ms_ + kStillThrottleMs);
        if (out_adjacent && consec_still_frames_ >= kStillFramesRequired && due) {
            last_still_rb_ms_ = now_ms;
            return MvProofCandidate::kStill;
        }
        return MvProofCandidate::kNone;
    }
    consec_still_frames_ = 0U;
    if (!out_adjacent) {
        return MvProofCandidate::kNone;
    }
    if (!pan_qualified_in_motion_ || last_pan_rb_ms_ == 0ULL || (now_ms >= last_pan_rb_ms_ + kPanThrottleMs)) {
        last_pan_rb_ms_ = now_ms;
        return MvProofCandidate::kMove;
    }
    return MvProofCandidate::kNone;
}

ReadbackSampleMeta MvProofController::snapshot_pending_meta(MvProofCandidate cand, bool adjacent) const {
    return {
        .candidate = cand,
        .frame = cur_frame_id_,
        .prev_cam_frame = prev_cam_frame_,
        .prev_hdr_frame = prev_hdr_frame_,
        .has_prev_cam = prev_cam_valid_,
        .has_prev_hdr = prev_hdr_valid_,
        .adjacent_history = adjacent,
        .epoch = scene_epoch_,
        .burst_id = motion_burst_id_,
        .gap_count = gap_count_,
        .capture_utc_ms = frame_capture_utc_ms_,
        .width = width_,
        .height = height_,
        .depth_fmt = depth_fmt_,
        .hdr_fmt = hdr_fmt_,
        .reset = frame_cam_state_.reset,
        .reset_reason = frame_cam_state_.reset_reason,
        .delta_eye_u = frame_cam_state_.delta_eye_u,
        .fwd_dot = frame_cam_state_.fwd_dot,
        .view_max_delta = frame_cam_state_.view_max_delta,
        .proj_max_delta = frame_cam_state_.proj_max_delta,
        .near_z = frame_cam_state_.cb.near_far_params[0],
        .far_z = frame_cam_state_.cb.near_far_params[1],
        .pre_hdr = frame_pre_hdr_copied_,
        .curr_inv_view_proj_d = frame_cam_state_.curr_inv_view_proj_d,
        .prev_view_proj_d = frame_cam_state_.prev_view_proj_d,
    };
}

void MvProofController::on_end_frame(const d3d12::ComObject* queue, std::uint64_t now_ms) {
    if (!proof_active_ || proof_faulted_ || cur_slot_ == kNoSlot) {
        return;
    }
    const std::size_t idx = cur_slot_;
    cur_slot_ = kNoSlot;
    Slot& s = slots_[idx];
    if (!s.any_copy_recorded) {
        s.state = SlotState::kFree;
        s.cpu_consumed = true;
        break_history();
        emit_gap_event(MvProofGapReason::kMissingCopy, cur_frame_id_);
        return;
    }
    if (!frame_post_copied_ || !frame_cam_captured_ || !sized_ready_) {
        const MvProofGapReason r = !frame_post_copied_ ? MvProofGapReason::kMissingCopy : MvProofGapReason::kMissingCam;
        break_history();
        emit_gap_event(r, cur_frame_id_);
        fence_copy_only_slot(queue, idx);
        return;
    }
    bool adjacent = false;
    const MvProofCandidate cand = select_candidate(now_ms, adjacent);
    const bool do_readback = cand != MvProofCandidate::kNone;
    bind_slot_descriptors(idx, frame_pre_hdr_copied_);
    std::memcpy(s.cb_mapped, &frame_cam_state_.cb, sizeof(frame_cam_state_.cb));
    if (!record_private_dispatch(idx, do_readback)) {
        break_history();
        fence_copy_only_slot(queue, idx);
        disable_fail_closed(last_device_, "init_failed", false);
        return;
    }
    const d3d12::ComObject* list_ptr = cmd_list_;
    d3d12::queue_execute_command_lists(queue, 1U, &list_ptr);
    const std::uint64_t next_val = fence_val_ + 1ULL;
    if (d3d12::hr_failed(d3d12::queue_signal(queue, fence_, next_val))) {
        s.state = SlotState::kOwnershipUncertain;
        gpu_ownership_uncertain_ = true;
        disable_fail_closed(last_device_, "signal_failed", false);
        return;
    }
    fence_val_ = next_val;
    s.retire_fence_val = next_val;
    proof_dispatches_ += 1ULL;
    if (do_readback) {
        proof_readbacks_ += 1ULL;
        s.state = SlotState::kInFlight;
        s.cpu_consumed = false;
        s.pending_meta = snapshot_pending_meta(cand, adjacent);
    } else {
        s.state = SlotState::kDispatchQueued;
        s.cpu_consumed = true;
    }
    prev_cam_valid_ = true;
    prev_cam_frame_ = cur_frame_id_;
    prev_cam_epoch_ = scene_epoch_;
    prev_hdr_valid_ = true;
    prev_hdr_frame_ = cur_frame_id_;
    prev_hdr_epoch_ = scene_epoch_;
    last_good_frame_ = cur_frame_id_;
    last_frame_was_reset_ = frame_cam_state_.reset;
}

void MvProofController::retire_old_size_targets(const d3d12::ComObject* device, std::uint64_t retire_fence) {
    bool ok = defer_or_release_obj(prev_hdr_copy_, retire_fence) && defer_or_release_obj(u0_mv_, retire_fence) &&
              defer_or_release_obj(u1_reactive_, retire_fence) && defer_or_release_obj(u2_trans_, retire_fence);
    for (Slot& s : slots_) {
        ok = ok && defer_or_release_obj(s.t0_depth, retire_fence) && defer_or_release_obj(s.t1_pre_hdr, retire_fence) &&
             defer_or_release_obj(s.t2_post_hdr, retire_fence) && defer_or_release_obj(s.rb_buf, retire_fence);
    }
    sized_ready_ = false;
    if (!ok) {
        gpu_ownership_uncertain_ = true;
        disable_fail_closed(device, "defer_queue_full", false);
    }
}

void MvProofController::on_resize(const d3d12::ComObject* device, std::uint32_t width, std::uint32_t height) {
    last_device_ = (device != nullptr) ? device : last_device_;
    if (!spec_enabled_) {
        return;
    }
    if (proof_faulted_) {
        poll_deferred_release(last_device_);
        return;
    }
    if (fence_ != nullptr && !poll_fence_and_retire(last_device_, true)) {
        return;
    }
    camera_tracker_.invalidate();
    scene_epoch_ += 1U;
    break_history();
    if (proof_active_ && !proof_faulted_) {
        emit_gap_event(MvProofGapReason::kResize, cur_frame_id_);
    }
    std::uint64_t max_active_fence = 0ULL;
    for (Slot& s : slots_) {
        if (s.state == SlotState::kRecording) {
            if (s.any_copy_recorded) {
                s.state = SlotState::kOwnershipUncertain;
                gpu_ownership_uncertain_ = true;
                disable_fail_closed(last_device_, "missed_h03b_recording", false);
                return;
            }
            s.state = SlotState::kFree;
            s.cpu_consumed = true;
        } else if (s.state == SlotState::kCopyQueued || s.state == SlotState::kDispatchQueued ||
                   s.state == SlotState::kInFlight) {
            s.discard_readback = true;
            s.descriptors_dirty = true;
            max_active_fence = std::max(max_active_fence, s.retire_fence_val);
        }
    }
    cur_slot_ = kNoSlot;
    retire_old_size_targets(last_device_, max_active_fence);
    width_ = width;
    height_ = height;
}

MvProofCounters MvProofController::counters() const {
    return {
        .proof_active = proof_active_,
        .proof_faulted = proof_faulted_,
        .gpu_ownership_uncertain = gpu_ownership_uncertain_,
        .proof_fault_reason = proof_fault_reason_,
        .proof_dispatches = proof_dispatches_,
        .proof_hdr_copies = proof_hdr_copies_,
        .proof_readbacks = proof_readbacks_,
        .proof_h07_inspections = proof_h07_inspections_,
        .proof_events_emitted = proof_events_emitted_,
        .h13_seen = h13_seen_,
        .h07_seen = h07_seen_,
        .scene_epoch = scene_epoch_,
        .gap_count = gap_count_,
        .deferred_pending = deferred_count_,
        .depth_fmt = depth_fmt_,
        .hdr_fmt = hdr_fmt_,
    };
}

SlotState MvProofController::slot_state(std::size_t idx) const {
    return (idx < kMvProofSlots) ? slots_[idx].state : SlotState::kOwnershipUncertain;
}

bool MvProofController::slot_descriptors_dirty(std::size_t idx) const {
    return (idx < kMvProofSlots) ? slots_[idx].descriptors_dirty : true;
}

bool MvProofController::slot_discard_readback(std::size_t idx) const {
    return (idx < kMvProofSlots) ? slots_[idx].discard_readback : false;
}

std::uint64_t MvProofController::slot_retire_fence(std::size_t idx) const {
    return (idx < kMvProofSlots) ? slots_[idx].retire_fence_val : 0ULL;
}

} // namespace tgwv2::gfx
