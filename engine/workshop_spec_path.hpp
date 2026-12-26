#ifndef TGWV2_WORKSHOP_SPEC_PATH_HPP
#define TGWV2_WORKSHOP_SPEC_PATH_HPP

#include <algorithm>
#include <cstddef>
#include <ranges>
#include <string_view>

namespace tgwv2 {

inline bool is_safe_workshop_spec_path(std::string_view val, std::size_t max_len) {
    if (val.size() < 3U || val.size() >= max_len || val.find("..") != std::string_view::npos) {
        return false;
    }
    return std::ranges::all_of(val, [](char c) {
        const auto u = static_cast<unsigned char>(c);
        return u >= 0x20U && u < 0x7FU;
    });
}

} // namespace tgwv2

#endif
