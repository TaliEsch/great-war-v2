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
inline constexpr EmbeddedDxbc kEmbeddedToneMapPs{
    .data = tgwv2::shaders::kTonemapPsDxbc.data(),
    .size = tgwv2::shaders::kTonemapPsDxbc.size(),
};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaPs{
    .data = tgwv2::shaders::kTempchromalumaPsDxbc.data(),
    .size = tgwv2::shaders::kTempchromalumaPsDxbc.size(),
};
#else
inline constexpr EmbeddedDxbc kEmbeddedToneMapPs{};
inline constexpr EmbeddedDxbc kEmbeddedTempChromaLumaPs{};
#endif

} // namespace tgwv2::gfx

#endif
