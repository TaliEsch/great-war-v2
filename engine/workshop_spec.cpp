#include "workshop_spec.hpp"

#include <array>
#include <utility>

#include "workshop_spec_path.hpp"

namespace tgwv2 {
namespace {

constexpr std::size_t kMaxWorkshopSpecBytes = 2048U;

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
    bool steam_restart = false;
};

bool assign_spec_path(std::string_view val, bool& seen_flag, StorePath& dst, std::size_t& dst_len) {
    if (seen_flag || !is_safe_workshop_spec_path(val)) {
        return false;
    }
    copy_ascii_to_wide(val, dst, dst_len);
    seen_flag = true;
    return true;
}

bool assign_spec_bool(bool& seen_flag, std::string_view val, bool& dst) {
    if (seen_flag || (val != "0" && val != "1")) {
        return false;
    }
    dst = (val == "1");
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
        bool ignored = false;
        return val == "1" && assign_spec_bool(seen.schema, "1", ignored);
    }
    if (key == "store_dir") {
        return assign_spec_path(val, seen.store, out.store_dir, out.store_dir_len);
    }
    if (key == "workshop_root") {
        return assign_spec_path(val, seen.root, out.workshop_root, out.workshop_root_len);
    }
    if (key == "allow_steam_restart") {
        return assign_spec_bool(seen.steam_restart, val, out.allow_steam_restart);
    }
    return false;
}

DWORD strip_last_component(const StorePath& path, DWORD end) {
    DWORD slash = end;
    while (slash > 0UL && path[slash - 1UL] != L'\\' && path[slash - 1UL] != L'/') {
        --slash;
    }
    return slash;
}

bool build_relative_module_path(HMODULE module_handle, bool parent_dir, std::wstring_view leaf, StorePath& out) {
    StorePath mod_path{};
    const DWORD len = GetModuleFileNameW(module_handle, mod_path.data(), static_cast<DWORD>(mod_path.size()));
    if (len == 0UL || len >= mod_path.size()) {
        return false;
    }
    DWORD slash = strip_last_component(mod_path, len);
    if (parent_dir && slash > 1UL) {
        slash = strip_last_component(mod_path, slash - 1UL);
    }
    if (slash == 0UL || static_cast<std::size_t>(slash) + leaf.size() >= out.size()) {
        return false;
    }
    for (DWORD i = 0; i < slash; ++i) {
        out[i] = mod_path[i];
    }
    for (std::size_t i = 0; i < leaf.size(); ++i) {
        out[static_cast<std::size_t>(slash) + i] = leaf[i];
    }
    out[static_cast<std::size_t>(slash) + leaf.size()] = L'\0';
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
    if (!build_relative_module_path(module_handle, false, L"workshop.spec", path)) {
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

bool has_sibling_run_marker(HMODULE module_handle) {
    StorePath same_dir{};
    if (build_relative_module_path(module_handle, false, L"tgwv2_run.marker", same_dir) &&
        GetFileAttributesW(same_dir.data()) != INVALID_FILE_ATTRIBUTES) {
        return true;
    }
    StorePath parent_dir{};
    return build_relative_module_path(module_handle, true, L"tgwv2_run.marker", parent_dir) &&
           GetFileAttributesW(parent_dir.data()) != INVALID_FILE_ATTRIBUTES;
}

} // namespace tgwv2
