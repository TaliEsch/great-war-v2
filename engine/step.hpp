#ifndef TGWV2_STEP_HPP
#define TGWV2_STEP_HPP

#include <windows.h>

#include <algorithm>
#include <array>
#include <string_view>

namespace tgwv2 {
using Path = std::array<wchar_t, MAX_PATH>;
inline constexpr DWORD kAbi = 1;
#ifdef TGWV2_GIT_SHA
inline constexpr const char* kGit = TGWV2_GIT_SHA;
#else
// A syntax-only build without a revision can never activate.
inline constexpr const char* kGit = "";
#endif
inline constexpr std::string_view kRevision = kGit;
struct PinStatus {
    DWORD matched = 0;
    DWORD error = 0;
};
struct ModuleResult {
    DWORD loaded = 0;
    DWORD abi = 0;
    DWORD released = 0;
};
struct HostApi {
    DWORD abi;
    DWORD size;
    const char* revision;
    ModuleResult (*probe)();
};
using HostQuery = const HostApi* (*)();
using ModuleQuery = DWORD (*)(DWORD, const char*);

inline bool module_path(HMODULE module, Path& path) {
    const DWORD size = GetModuleFileNameW(module, path.data(), MAX_PATH);
    return size > 3 && size < MAX_PATH && path[1] == L':' && path[2] == L'\\';
}
inline bool sibling(Path& path, std::wstring_view leaf) {
    const std::wstring_view current(path.data());
    const auto offset = current.rfind(L'\\') + 1;
    if (offset == 0 || offset + leaf.size() >= path.size()) {
        return false;
    }
    std::ranges::copy(leaf, path.begin() + static_cast<std::ptrdiff_t>(offset));
    path[offset + leaf.size()] = L'\0';
    return true;
}
// Proton can report the casing in the import table. Only version.dll has
// this exception; directories and our private host/module must match exactly.
constexpr bool version_path(std::wstring_view actual, std::wstring_view wanted) {
    constexpr std::wstring_view kLeaf = L"\\version.dll";
    constexpr std::wstring_view kUpper = L"\\VERSION.DLL";
    if (!wanted.ends_with(kLeaf) || wanted.size() != actual.size()) {
        return false;
    }
    wanted.remove_suffix(kLeaf.size());
    if (!actual.starts_with(wanted)) {
        return false;
    }
    actual.remove_prefix(wanted.size());
    for (std::size_t i = 0; i < kLeaf.size(); ++i) {
        if (actual[i] != kLeaf[i] && actual[i] != kUpper[i]) {
            return false;
        }
    }
    return true;
}
inline bool exact_path(HMODULE image, const Path& wanted) {
    Path actual{};
    if (image == nullptr || !module_path(image, actual)) {
        return false;
    }
    return std::wstring_view(actual.data()) == wanted.data() || version_path(actual.data(), wanted.data());
}
inline HMODULE load_exact(const Path& path) {
    HMODULE image = LoadLibraryExW(path.data(), nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (exact_path(image, path)) {
        return image;
    }
    if (image != nullptr) {
        SetLastError(FreeLibrary(image) == 0 ? ERROR_INVALID_HANDLE : ERROR_INVALID_NAME);
    }
    return nullptr;
}
PinStatus verify_pin(const Path& executable);
void start_probe(HMODULE self, bool from_attach);
namespace proxy {
// Declare the eight-argument exports here so their MinGW symbols retain external linkage for version.def.
template <int Slot, typename... Args> DWORD WINAPI forward_wide_version_export(Args... args);
} // namespace proxy
} // namespace tgwv2
#endif
