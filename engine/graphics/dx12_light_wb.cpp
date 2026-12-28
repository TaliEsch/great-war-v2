#include "graphics/dx12_light_wb.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace tgwv2::gfx {
namespace {

constexpr float kLumaR = 0.2126F;
constexpr float kLumaG = 0.7152F;
constexpr float kLumaB = 0.0722F;
constexpr float kMinLuma = 1e-5F;
constexpr float kMinChannel = 1e-4F;
constexpr float kOrangeBiasRatio = 1.12F;
constexpr float kMaxChannelGain = 2.25F;
constexpr std::array<float, 3> kDaylightTarget = {1.00F, 0.99F, 0.98F};

float clamp01(float v) {
    return std::clamp(v, 0.0F, 1.0F);
}

float smoothstep01(float edge0, float edge1, float x) {
    if (edge1 <= edge0) {
        return x >= edge1 ? 1.0F : 0.0F;
    }
    const float t = clamp01((x - edge0) / (edge1 - edge0));
    return t * t * (3.0F - 2.0F * t);
}

bool read_vec4(const unsigned char* base, unsigned long off, std::array<float, 4>& out) {
    if (base == nullptr || off > kPerFrameCbSize || sizeof(out) > kPerFrameCbSize - off) {
        return false;
    }
    std::memcpy(out.data(), base + off, sizeof(out));
    return std::isfinite(out[0]) && std::isfinite(out[1]) && std::isfinite(out[2]) && std::isfinite(out[3]);
}

void write_vec4(unsigned char* base, unsigned long off, const std::array<float, 4>& val) {
    if (base == nullptr || off > kPerFrameCbSize || sizeof(val) > kPerFrameCbSize - off) {
        return;
    }
    std::memcpy(base + off, val.data(), sizeof(val));
}

bool compute_wb_gain(const std::array<float, 4>& rgb, float mix_strength, std::array<float, 3>& out_gain) {
    out_gain = {1.0F, 1.0F, 1.0F};
    if (mix_strength <= 0.0F) {
        return false;
    }
    const float r = std::max(rgb[0], 0.0F);
    const float g = std::max(rgb[1], 0.0F);
    const float b = std::max(rgb[2], 0.0F);
    const float luma = kLumaR * r + kLumaG * g + kLumaB * b;
    // Only pull back warm orange bias (R > B); never wash out cool night/winter blue tints.
    if (luma <= kMinLuma || r <= b * kOrangeBiasRatio) {
        return false;
    }
    const float target_luma = kLumaR * kDaylightTarget[0] + kLumaG * kDaylightTarget[1] + kLumaB * kDaylightTarget[2];
    const float scale = luma / target_luma;
    const float nr = r + (kDaylightTarget[0] * scale - r) * mix_strength;
    const float ng = g + (kDaylightTarget[1] * scale - g) * mix_strength;
    const float nb = b + (kDaylightTarget[2] * scale - b) * mix_strength;
    out_gain[0] = r > kMinChannel ? std::clamp(nr / r, 0.35F, kMaxChannelGain) : 1.0F;
    out_gain[1] = g > kMinChannel ? std::clamp(ng / g, 0.35F, kMaxChannelGain) : 1.0F;
    out_gain[2] = b > kMinChannel ? std::clamp(nb / b, 0.35F, kMaxChannelGain) : 1.0F;
    return true;
}

void apply_gain_vec4(unsigned char* cb_bytes, unsigned long off, const std::array<float, 3>& gain) {
    std::array<float, 4> v{};
    if (!read_vec4(cb_bytes, off, v)) {
        return;
    }
    v[0] *= gain[0];
    v[1] *= gain[1];
    v[2] *= gain[2];
    write_vec4(cb_bytes, off, v);
}

bool neutralize_sh_probe(unsigned char* cb_bytes, unsigned long base_off, float mix_strength,
                         const std::array<float, 3>& fallback_gain, bool has_fallback) {
    std::array<float, 4> dc{};
    std::array<float, 3> gain{1.0F, 1.0F, 1.0F};
    const bool dc_ok = read_vec4(cb_bytes, base_off, dc) && compute_wb_gain(dc, mix_strength, gain);
    if (!dc_ok) {
        if (!has_fallback) {
            return false;
        }
        gain = fallback_gain;
    }
    // Scale all 9 SH bands linearly by the DC white-balance factor so negative directional lobes stay exact.
    for (std::size_t i = 0; i < kSphBands; ++i) {
        apply_gain_vec4(cb_bytes, base_off + static_cast<unsigned long>(i) * 16UL, gain);
    }
    return true;
}

float compute_mood_strength(const std::array<float, 4>& day_night, const std::array<float, 4>& wet) {
    const float day_weight = smoothstep01(0.25F, 0.75F, day_night[0]);
    const int wet_mode = static_cast<int>(std::lround(wet[0]));
    const float weather_weight = (wet_mode == 1 || wet_mode == 2) ? 0.35F : 1.0F;
    return day_weight * weather_weight;
}

} // namespace

bool prepare_perframe_light_wb(unsigned char* cb_bytes, const LightWbOffsets& offs, const LightWbConfig& cfg,
                               LightWbBackup& backup) {
    backup = {};
    if (cb_bytes == nullptr || offs.cb_ambient + kLightSliceBytes > kPerFrameCbSize ||
        offs.cb_wet_params + 16UL > kPerFrameCbSize) {
        return false;
    }
    if (cfg.force_dirty && offs.cb_dirty >= kPerFrameCbSize && offs.cb_dirty < kPerFrameCbGuardSize) {
        cb_bytes[offs.cb_dirty] = 1U;
    }
    if (!cfg.enabled && cfg.wet_override == 0U) {
        return false;
    }
    std::memcpy(backup.light_slice.data(), cb_bytes + offs.cb_ambient, kLightSliceBytes);
    std::memcpy(backup.wet_slice.data(), cb_bytes + offs.cb_wet_params, 16U);
    backup.valid = true;

    std::array<float, 4> day_night{1.0F, 0.0F, 0.0F, 0.0F};
    std::array<float, 4> wet{0.0F, 0.0F, 0.0F, 0.0F};
    static_cast<void>(read_vec4(cb_bytes, offs.cb_day_night, day_night));
    const bool has_wet = read_vec4(cb_bytes, offs.cb_wet_params, wet);

    if (cfg.enabled) {
        const float strength = compute_mood_strength(day_night, wet);
        std::array<float, 4> sun{};
        std::array<float, 3> sun_gain{1.0F, 1.0F, 1.0F};
        const bool has_sun =
            read_vec4(cb_bytes, offs.cb_light0_diff, sun) && compute_wb_gain(sun, strength * 0.85F, sun_gain);
        if (has_sun) {
            apply_gain_vec4(cb_bytes, offs.cb_light0_diff, sun_gain);
            backup.mutated = true;
        }
        std::array<float, 4> amb{};
        std::array<float, 3> amb_gain{1.0F, 1.0F, 1.0F};
        if (read_vec4(cb_bytes, offs.cb_ambient, amb) && compute_wb_gain(amb, strength * 0.65F, amb_gain)) {
            apply_gain_vec4(cb_bytes, offs.cb_ambient, amb_gain);
            backup.mutated = true;
        }
        if (neutralize_sh_probe(cb_bytes, offs.cb_sph_all, strength * 0.90F, sun_gain, has_sun)) {
            backup.mutated = true;
        }
        if (neutralize_sh_probe(cb_bytes, offs.cb_sph_fill, strength * 0.90F, sun_gain, has_sun)) {
            backup.mutated = true;
        }
    }

    if (has_wet && cfg.wet_override >= 1U && cfg.wet_override <= 3U) {
        wet[0] = static_cast<float>(cfg.wet_override);
        if (wet[1] < 0.5F) {
            wet[1] = 0.75F;
        }
        write_vec4(cb_bytes, offs.cb_wet_params, wet);
        backup.mutated = true;
    }
    if (offs.cb_dirty >= kPerFrameCbSize && offs.cb_dirty < kPerFrameCbGuardSize) {
        cb_bytes[offs.cb_dirty] = 1U;
    }
    return true;
}

void restore_perframe_light_wb(unsigned char* cb_bytes, const LightWbOffsets& offs, const LightWbBackup& backup) {
    if (!backup.valid || cb_bytes == nullptr) {
        return;
    }
    std::memcpy(cb_bytes + offs.cb_ambient, backup.light_slice.data(), kLightSliceBytes);
    std::memcpy(cb_bytes + offs.cb_wet_params, backup.wet_slice.data(), 16U);
}

} // namespace tgwv2::gfx
