#ifndef TGWV2_WORKSHOP_SPEC_PATH_HPP
#define TGWV2_WORKSHOP_SPEC_PATH_HPP

#include <algorithm>
#include <cstddef>
#include <ranges>
#include <string_view>

namespace tgwv2 {

// Shared base-path cap leaving room under MAX_PATH (260) for leaf filenames and .tmp suffixes.
inline constexpr std::size_t kMaxWorkshopSpecPathLen = 200U;

inline bool is_safe_workshop_spec_path(std::string_view val, std::size_t max_len = kMaxWorkshopSpecPathLen) {
    if (val.size() < 3U || val.size() >= max_len || val.find("..") != std::string_view::npos) {
        return false;
    }
    const char drive = val[0];
    const bool is_drive = (drive >= 'A' && drive <= 'Z') || (drive >= 'a' && drive <= 'z');
    if (!is_drive || val[1] != ':' || val[2] != '\\') {
        return false;
    }
    return std::ranges::all_of(val, [](char c) {
        const auto u = static_cast<unsigned char>(c);
        return u >= 0x20U && u < 0x7FU;
    });
}

} // namespace tgwv2

#endif
