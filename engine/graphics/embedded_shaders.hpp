#ifndef TGWV2_EMBEDDED_SHADERS_HPP
#define TGWV2_EMBEDDED_SHADERS_HPP

#include <cstddef>

#ifdef TGWV2_EMBEDDED_SHADERS_HEADER
#include TGWV2_EMBEDDED_SHADERS_HEADER
#endif

namespace tgwv2::gfx {

struct EmbeddedDxbc {
    const unsigned char* data = nullptr;
    std::size_t size = 0;
};

#ifdef TGWV2_EMBEDDED_SHADERS_HEADER
inline constexpr EmbeddedDxbc kEmbeddedToneMapCPs{
    .data = tgwv2::shaders::kTonemapCPsDxbc.data(),
    .size = tgwv2::shaders::kTonemapCPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaCPs{
    .data = tgwv2::shaders::kTempchromalumaCPsDxbc.data(),
    .size = tgwv2::shaders::kTempchromalumaCPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedToneMapBPs{
    .data = tgwv2::shaders::kTonemapBPsDxbc.data(),
    .size = tgwv2::shaders::kTonemapBPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaBPs{
    .data = tgwv2::shaders::kTempchromalumaBPsDxbc.data(),
    .size = tgwv2::shaders::kTempchromalumaBPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedXegtaoPs{
    .data = tgwv2::shaders::kXegtaoPsDxbc.data(),
    .size = tgwv2::shaders::kXegtaoPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedShadowMaskPs{
    .data = tgwv2::shaders::kShadowMaskPsDxbc.data(),
    .size = tgwv2::shaders::kShadowMaskPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedMotionVectorsCs{
    .data = tgwv2::shaders::kMotionVectorsCsDxbc.data(),
    .size = tgwv2::shaders::kMotionVectorsCsDxbc.size(),
};
#else
inline constexpr EmbeddedDxbc kEmbeddedToneMapCPs{};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaCPs{};
inline constexpr EmbeddedDxbc kEmbeddedToneMapBPs{};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaBPs{};
inline constexpr EmbeddedDxbc kEmbeddedXegtaoPs{};
inline constexpr EmbeddedDxbc kEmbeddedShadowMaskPs{};
inline constexpr EmbeddedDxbc kEmbeddedMotionVectorsCs{};
#endif

#ifdef TGWV2_CONTACT_TRIAL
inline constexpr EmbeddedDxbc kEmbeddedContactAPs{
    .data = tgwv2::shaders::kContactAPsDxbc.data(),
    .size = tgwv2::shaders::kContactAPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedContactBPs{
    .data = tgwv2::shaders::kContactBPsDxbc.data(),
    .size = tgwv2::shaders::kContactBPsDxbc.size(),
};
#else
inline constexpr EmbeddedDxbc kEmbeddedContactAPs{};
inline constexpr EmbeddedDxbc kEmbeddedContactBPs{};
#endif

} // namespace tgwv2::gfx

#endif
