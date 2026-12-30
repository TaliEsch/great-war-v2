#ifndef TGWV2_DX12_SHADER_OVERRIDE_HPP
#define TGWV2_DX12_SHADER_OVERRIDE_HPP

#include <array>
#include <cstddef>
#include <cstdint>

#include "graphics/d3d12_abi.hpp"
#include "graphics/dx12_trial_cycle.hpp"
#include "graphics/embedded_shaders.hpp"

namespace tgwv2::gfx {

inline constexpr std::size_t kDxbcDigestLen = 16U;

enum class OverrideSlot : std::uint8_t {
    kNone = 0,
    kToneMapHdr = 1,
    kTempChromaLuma = 2,
    kSsao = 3,
    kShadowMask = 4,
    kCount = 5,
};

struct PsoOffsets {
    unsigned long off_dirty = 0UL;
    unsigned long off_ps = 0UL;
};

struct PsoSwapGuard {
    bool swapped = false;
    bool restored = false;
    bool matched_passive_dir_light = false;
    OverrideSlot slot = OverrideSlot::kNone;
    d3d12::ShaderBytecode saved_ps{};
};

// Matches stock PostFX, SSAO, and shadow-mask pixel shaders by their 16-byte DXBC header checksum inside
// Apply_PSO (H07) and temporarily swaps D3D12_GRAPHICS_PIPELINE_STATE_DESC::PS to
// our static embedded sm_5_0 replacement for the active look (Mode C or Mode B)
// so the engine's own PSO hash cache builds, caches, and binds stock, C, and B
// PSOs with instant lossless switching.
class PsoOverrideTable {
  public:
    void configure(OverrideSlot slot, const std::array<unsigned char, kDxbcDigestLen>& stock_md5,
                   EmbeddedDxbc replacement_c, EmbeddedDxbc replacement_b);
    void configure_passive_dir_light(const std::array<unsigned char, kDxbcDigestLen>& stock_md5);
    [[nodiscard]] bool has_active_override() const;
    [[nodiscard]] OverrideSlot match_ps(const d3d12::ShaderBytecode& ps) const;
    PsoSwapGuard begin_apply_pso(unsigned char* ctx_bytes, const PsoOffsets& offs, LookMode active_look);
    static void end_apply_pso(unsigned char* ctx_bytes, unsigned long off_ps, const PsoSwapGuard& guard);

  private:
    [[nodiscard]] OverrideSlot match_digest(const unsigned char* digest) const;
    struct SlotEntry {
        bool configured = false;
        LookMode last_look = LookMode::kOff;
        std::array<unsigned char, kDxbcDigestLen> stock_md5{};
        EmbeddedDxbc replacement_c{};
        EmbeddedDxbc replacement_b{};
    };
    std::array<SlotEntry, static_cast<std::size_t>(OverrideSlot::kCount)> slots_{};
    bool passive_dir_light_configured_ = false;
    std::array<unsigned char, kDxbcDigestLen> passive_dir_light_md5_{};
};

} // namespace tgwv2::gfx

#endif
