#include "workshop_spec.hpp"

#include <algorithm>
#include <array>
#include <ranges>
#include <utility>

namespace tgwv2 {
namespace {

constexpr std::size_t kMaxWorkshopSpecBytes = 2048U;

bool is_safe_spec_path(std::string_view val) {
    if (val.size() < 3U || val.size() >= kStorePathCap || val.find("..") != std::string_view::npos) {
        return false;
    }
    return std::ranges::all_of(val, [](char c) {
        const auto u = static_cast<unsigned char>(c);
        return u >= 0x20U && u < 0x7FU;
    });
}

void copy_ascii_to_wide(std::string_view src, StorePath& dst, std::size_t& out_len) {
    out_len = 0;
    for (const char c : src) {
        dst[out_len++] = static_cast<wchar_t>(static_cast<unsigned char>(c));
    }
    dst[out_len] = L'\0';
}

struct SpecSeen {
    bool schema = false;
    bool store = false;
    bool root = false;
};

bool assign_spec_path(std::string_view val, bool& seen_flag, StorePath& dst, std::size_t& dst_len) {
    if (seen_flag || !is_safe_spec_path(val)) {
        return false;
    }
    copy_ascii_to_wide(val, dst, dst_len);
    seen_flag = true;
    return true;
}

bool parse_spec_line(std::string_view line, SpecSeen& seen, WorkshopSpec& out) {
    const std::size_t eq = line.find('=');
    if (line.empty() || eq == std::string_view::npos || eq == 0U) {
        return false;
    }
    const std::string_view key = sv_slice(line, {.pos = 0U, .count = eq});
    const std::string_view val = sv_slice(line, {.pos = eq + 1U});
    if (key == "schema") {
        if (seen.schema || val != "1") {
            return false;
        }
        seen.schema = true;
        return true;
    }
    if (key == "store_dir") {
        return assign_spec_path(val, seen.store, out.store_dir, out.store_dir_len);
    }
    if (key == "workshop_root") {
        return assign_spec_path(val, seen.root, out.workshop_root, out.workshop_root_len);
    }
    return false;
}

bool build_sibling_spec_path(HMODULE module_handle, StorePath& out) {
    StorePath mod_path{};
    const DWORD len = GetModuleFileNameW(module_handle, mod_path.data(), static_cast<DWORD>(mod_path.size()));
    if (len == 0UL || len >= mod_path.size()) {
        return false;
    }
    DWORD slash = len;
    while (slash > 0UL && mod_path[slash - 1UL] != L'\\' && mod_path[slash - 1UL] != L'/') {
        --slash;
    }
    constexpr std::wstring_view kLeaf = L"workshop.spec";
    if (slash == 0UL || static_cast<std::size_t>(slash) + kLeaf.size() >= out.size()) {
        return false;
    }
    for (DWORD i = 0; i < slash; ++i) {
        out[i] = mod_path[i];
    }
    for (std::size_t i = 0; i < kLeaf.size(); ++i) {
        out[static_cast<std::size_t>(slash) + i] = kLeaf[i];
    }
    out[static_cast<std::size_t>(slash) + kLeaf.size()] = L'\0';
    return true;
}

} // namespace

bool parse_workshop_spec(std::string_view text, WorkshopSpec& out) {
    out = {};
    if (text.empty() || text.size() > kMaxWorkshopSpecBytes || text.back() != '\n') {
        return false;
    }
    SpecSeen seen{};
    std::size_t pos = 0;
    while (pos < text.size()) {
        const std::size_t nl = text.find('\n', pos);
        if (nl == std::string_view::npos) {
            return false;
        }
        std::string_view line = sv_slice(text, {.pos = pos, .count = nl - pos});
        if (!line.empty() && line.back() == '\r') {
            line = sv_slice(line, {.pos = 0U, .count = line.size() - 1U});
        }
        if (!parse_spec_line(line, seen, out)) {
            out = {};
            return false;
        }
        pos = nl + 1U;
    }
    if (!seen.schema || !seen.store || !seen.root) {
        out = {};
        return false;
    }
    return true;
}

bool load_sibling_workshop_spec(HMODULE module_handle, WorkshopSpec& out) {
    out = {};
    StorePath path{};
    if (!build_sibling_spec_path(module_handle, path)) {
        return false;
    }
    HANDLE file = CreateFileW(path.data(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_SEQUENTIAL_SCAN | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return false;
    }
    BY_HANDLE_FILE_INFORMATION info{};
    LARGE_INTEGER sz{};
    const bool ok_meta =
        GetFileInformationByHandle(file, &info) != 0 && (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) == 0UL &&
        GetFileSizeEx(file, &sz) != 0 && sz.QuadPart > 0 && std::cmp_less_equal(sz.QuadPart, kMaxWorkshopSpecBytes);
    if (!ok_meta) {
        static_cast<void>(CloseHandle(file));
        return false;
    }
    std::array<char, kMaxWorkshopSpecBytes> raw{};
    DWORD got = 0;
    const auto want = static_cast<DWORD>(sz.QuadPart);
    const bool read_ok = ReadFile(file, raw.data(), want, &got, nullptr) != 0 && got == want;
    static_cast<void>(CloseHandle(file));
    return read_ok && parse_workshop_spec(std::string_view(raw.data(), got), out);
}

} // namespace tgwv2
