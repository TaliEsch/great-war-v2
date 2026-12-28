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
#else
inline constexpr EmbeddedDxbc kEmbeddedToneMapCPs{};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaCPs{};
inline constexpr EmbeddedDxbc kEmbeddedToneMapBPs{};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaBPs{};
#endif

} // namespace tgwv2::gfx

#endif
