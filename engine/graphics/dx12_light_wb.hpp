#ifndef TGWV2_DX12_LIGHT_WB_HPP
#define TGWV2_DX12_LIGHT_WB_HPP

#include <array>
#include <cstdint>

namespace tgwv2::gfx {

inline constexpr unsigned long kPerFrameCbSize = 0x390UL;
// Covers +0x390 GPU VA, +0x398 enable byte, and +0x3A0..+0x3A7 last-upload frame stamp inside the 0x3B0 struct.
inline constexpr unsigned long kPerFrameCbGuardSize = 0x3A8UL;
inline constexpr std::size_t kSphChannels = 3U;
inline constexpr std::size_t kSphMatrixFloats = 16U;
inline constexpr unsigned long kSphMatrixBytes = static_cast<unsigned long>(kSphMatrixFloats * sizeof(float));
inline constexpr unsigned long kSphTotalBytes = static_cast<unsigned long>(kSphChannels) * kSphMatrixBytes;
// Covers +0x20..+0x1DF (ambient, light0 vec/diff/spec, g_SphLightAll float4x4[3], g_SphLightFill float4x4[3]).
inline constexpr std::size_t kLightSliceBytes = 0x1C0U;

struct LightWbOffsets {
    unsigned long cb_ambient = 0;
    unsigned long cb_light0_diff = 0;
    unsigned long cb_sph_all = 0;
    unsigned long cb_sph_fill = 0;
    unsigned long cb_day_night = 0;
    unsigned long cb_wet_params = 0;
    unsigned long cb_dirty = 0;
};

struct LightWbBackup {
    bool valid = false;
    bool mutated = false;
    std::array<unsigned char, kLightSliceBytes> light_slice{};
    std::array<unsigned char, 16> wet_slice{};
};

struct LightWbConfig {
    bool enabled = false;
    bool force_dirty = false;
    std::uint32_t wet_override = 0; // 0 = stock, 1 = rain, 2 = snow, 3 = fBm mud
};

// Sets the CB enable byte (+0x398) and clears the adjacent 8-byte upload frame stamp (+0x3A0)
// so the DX12 driver uploads fresh per-frame CB bytes on the next draw even on a paused frame.
void mark_perframe_cb_dirty(unsigned char* cb_bytes, unsigned long off_dirty);

// Saves stock light slices into `backup`, applies mood-preserving Northern France
// daylight white balance (with per-channel float4x4[3] SH scaling) in-place before upload.
bool prepare_perframe_light_wb(unsigned char* cb_bytes, const LightWbOffsets& offs, const LightWbConfig& cfg,
                               LightWbBackup& backup);

// Restores the pristine stock CPU shadow buffer immediately after GPU upload so
// OFF<->C<->B toggles remain 100% lossless even on a frozen paused frame.
void restore_perframe_light_wb(unsigned char* cb_bytes, const LightWbOffsets& offs, const LightWbBackup& backup);

} // namespace tgwv2::gfx

#endif
