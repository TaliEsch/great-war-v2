#ifndef TGWV2_MARKER_HPP
#define TGWV2_MARKER_HPP
#include <algorithm>
#include <array>
#include <string_view>
namespace tgwv2::marker {
struct Config {
    unsigned long step = 0;
    std::string_view log_dir;
};
constexpr bool digit(char c) {
    return c >= '0' && c <= '9';
}
constexpr bool lower(char c) {
    return c >= 'a' && c <= 'z';
}
constexpr bool valid_id(std::string_view id) {
    if (id.size() < 2 || id.front() != 'P' || id[1] == '0') {
        return false;
    }
    id.remove_prefix(1);
    if (lower(id.back())) {
        id.remove_suffix(1);
    }
    return !id.empty() && std::ranges::all_of(id, digit);
}
constexpr bool simple(char c) {
    return lower(c) || (c >= 'A' && c <= 'Z') || digit(c) || c == '-' || c == '_' || c == '.';
}
constexpr bool reserved(std::string_view name) {
    std::array<char, 4> stem{};
    const auto until = name.find('.');
    const auto count = until == std::string_view::npos ? name.size() : until;
    if (count < 3 || count > 4) {
        return false;
    }
    for (std::size_t i = 0; i < count; ++i) {
        stem[i] = lower(name[i]) ? static_cast<char>(name[i] - 'a' + 'A') : name[i];
    }
    const std::string_view base(stem.data(), 3);
    if (count == 3) {
        return base == "CON" || base == "PRN" || base == "AUX" || base == "NUL";
    }
    return (base == "COM" || base == "LPT") && digit(stem[3]);
}
constexpr bool component(std::string_view name) {
    return !name.empty() && name.back() != '.' && std::ranges::all_of(name, simple) && !reserved(name);
}
constexpr bool route(std::string_view path, std::string_view run) {
    constexpr std::string_view kTail = "\\step1-4294967295.log";
    if (path.size() < 10 || !path.starts_with("Z:\\") || path.size() + kTail.size() >= 260 ||
        !path.ends_with("\\loader")) {
        return false;
    }
    path.remove_prefix(3);
    path.remove_suffix(7);
    if (!path.ends_with(run)) {
        return false;
    }
    path.remove_suffix(run.size());
    if (!path.ends_with("\\play-evidence\\")) {
        return false;
    }
    while (!path.empty()) {
        const auto stop = path.find('\\');
        if (!component(path.substr(0, stop))) {
            return false;
        }
        path.remove_prefix(stop + 1);
    }
    return true;
}
constexpr Config parse_config(std::string_view text) {
    constexpr std::string_view kHead = "enable=1\nstep=";
    constexpr std::string_view kRun = "\nrun_id=";
    constexpr std::string_view kLog = "\nlog_dir=";
    if (!text.starts_with(kHead) || !text.ends_with('\n') || text.size() <= kHead.size() + 1U) {
        return {};
    }
    text.remove_prefix(kHead.size());
    const char step_char = text.front();
    if (step_char != '0' && step_char != '1' && step_char != '2' && step_char != '3') {
        return {};
    }
    text.remove_prefix(1);
    if (!text.starts_with(kRun)) {
        return {};
    }
    text.remove_prefix(kRun.size());
    text.remove_suffix(1);
    const auto stop = text.find(kLog);
    if (stop == std::string_view::npos) {
        return {};
    }
    const auto run = text.substr(0, stop);
    text.remove_prefix(stop + kLog.size());
    if (!valid_id(run) || !route(text, run)) {
        return {};
    }
    return {.step = static_cast<unsigned long>(step_char - '0'), .log_dir = text};
}
constexpr std::string_view parse(std::string_view text) {
    const auto cfg = parse_config(text);
    return cfg.step == 0UL ? cfg.log_dir : std::string_view{};
}
} // namespace tgwv2::marker
#endif
