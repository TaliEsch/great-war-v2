#ifndef TGWV2_DX12_LIGHT_WB_HPP
#define TGWV2_DX12_LIGHT_WB_HPP

#include <array>
#include <cstdint>

namespace tgwv2::gfx {

inline constexpr unsigned long kPerFrameCbSize = 0x390UL;
inline constexpr unsigned long kPerFrameCbGuardSize = 0x3A0UL;
inline constexpr std::size_t kSphBands = 9U;
inline constexpr std::size_t kLightSliceBytes = 0x160U; // covers +0x20..+0x17F (ambient, sun, sph_all, sph_fill)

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

// Saves stock light slices into `backup`, applies mood-preserving Northern France
// daylight white balance (with linear DC-scaled 9-band SH) in-place before upload.
bool prepare_perframe_light_wb(unsigned char* cb_bytes, const LightWbOffsets& offs, const LightWbConfig& cfg,
                               LightWbBackup& backup);

// Restores the pristine stock CPU shadow buffer immediately after GPU upload so
// OFF<->ON toggles remain 100% lossless even on a frozen paused frame.
void restore_perframe_light_wb(unsigned char* cb_bytes, const LightWbOffsets& offs, const LightWbBackup& backup);

} // namespace tgwv2::gfx

#endif
