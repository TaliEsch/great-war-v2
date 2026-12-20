#include <windows.h>

#include <array>
#include <string_view>

#include "marker.hpp"
#include "step.hpp"

namespace {
using tgwv2::marker::parse;
constexpr auto kVersion = LR"(Z:\app\version.dll)";
static_assert(tgwv2::version_path(LR"(Z:\app\VERSION.dll)", kVersion));
static_assert(tgwv2::version_path(LR"(Z:\app\VERSION.DLL)", kVersion));
static_assert(!tgwv2::version_path(LR"(Z:\APP\VERSION.DLL)", kVersion));
static_assert(!tgwv2::version_path(LR"(Z:\app\VERSI~1.DLL)", kVersion));
static_assert(!tgwv2::version_path(LR"(Z:\app\VERSION.DLL.)", kVersion));
constexpr std::string_view kGood = "enable=1\nstep=0\nrun_id=P104a\nlog_dir=Z:\\a.b_1-\\play-evidence\\P104a\\loader\n";
static_assert(!parse(kGood).empty());
static_assert(parse(kGood.substr(1)).empty());
static_assert(parse(kGood.substr(0, kGood.size() - 1)).empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\loader\n").empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\x\\play-evidence\\P104a\\loader\n").empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\..\\play-evidence\\P104\\loader\n").empty());
static_assert(parse("enable=1\nstep=0\nrun_id=P104\nlog_dir=Z:\\x\\play-evidence\\P104\\loader\nhooks=1\n").empty());
constexpr bool negatives() {
    constexpr std::array kNames = {
        ".", "..", "a.", "con.in", "COM1", "nUL", "c:", "a/b", "x y", "", "a\\b", "a:b", "a\t", "\x81",
    };
    constexpr std::array kIds = {"P", "p1", "P0", "P01", "P1a2", "P1A", "P1aa", "Pa", "P12-"};
    return std::ranges::none_of(kNames, tgwv2::marker::component) &&
           std::ranges::none_of(kIds, tgwv2::marker::valid_id);
}
static_assert(negatives());
constexpr bool length_check() {
    constexpr std::string_view kEnd = R"(\play-evidence\P1\loader)";
    std::array<char, MAX_PATH> text{};
    text.fill('x');
    std::ranges::copy(std::string_view("Z:\\"), text.begin());
    for (const std::size_t length : {238U, 239U}) {
        std::ranges::copy(kEnd, text.begin() + static_cast<std::ptrdiff_t>(length - kEnd.size()));
        if (tgwv2::marker::route({text.data(), length}, "P1") != (length == 238U)) {
            return false;
        }
    }
    return true;
}
static_assert(length_check());

template <typename Fn> Fn get(HMODULE dll, const char* name) {
    auto* proc = reinterpret_cast<Fn>(GetProcAddress(dll, name));
    if (proc == nullptr) {
        ExitProcess(2);
    }
    return proc;
}
bool resource_a(HMODULE dll) {
    const auto size = get<decltype(&GetFileVersionInfoSizeA)>(dll, "GetFileVersionInfoSizeA");
    const auto extended = get<decltype(&GetFileVersionInfoSizeExA)>(dll, "GetFileVersionInfoSizeExA");
    std::array<char, MAX_PATH> file{};
    DWORD handle = 0;
    if (GetModuleFileNameA(nullptr, file.data(), MAX_PATH) == 0) {
        return false;
    }
    std::array<BYTE, 4096> data{};
    const DWORD len = size(file.data(), &handle);
    if (len == 0 || len > data.size() || extended(FILE_VER_GET_LOCALISED, file.data(), &handle) != len) {
        return false;
    }
    const auto read = get<decltype(&GetFileVersionInfoA)>(dll, "GetFileVersionInfoA");
    const auto read_ex = get<decltype(&GetFileVersionInfoExA)>(dll, "GetFileVersionInfoExA");
    const auto query = get<decltype(&VerQueryValueA)>(dll, "VerQueryValueA");
    LPVOID value = nullptr;
    UINT count = 0;
    return read(file.data(), handle, len, data.data()) != 0 &&
           read_ex(FILE_VER_GET_LOCALISED, file.data(), handle, len, data.data()) != 0 &&
           query(data.data(), "\\", &value, &count) != 0 && count == sizeof(VS_FIXEDFILEINFO) &&
           static_cast<VS_FIXEDFILEINFO*>(value)->dwFileVersionMS == 0x00010002;
}
bool resource_w(HMODULE dll) {
    auto size = get<decltype(&GetFileVersionInfoSizeW)>(dll, "GetFileVersionInfoSizeW");
    auto ex = get<decltype(&GetFileVersionInfoSizeExW)>(dll, "GetFileVersionInfoSizeExW");
    tgwv2::Path file{};
    if (!tgwv2::module_path(nullptr, file)) {
        return false;
    }
    DWORD id = 0;
    const DWORD length = ex(FILE_VER_GET_NEUTRAL, file.data(), &id);
    std::array<BYTE, 4096> data{};
    if (length == 0 || length > data.size() || size(file.data(), &id) != length) {
        return false;
    }
    const auto read = get<decltype(&GetFileVersionInfoW)>(dll, "GetFileVersionInfoW");
    const auto read_ex = get<decltype(&GetFileVersionInfoExW)>(dll, "GetFileVersionInfoExW");
    const auto query = get<decltype(&VerQueryValueW)>(dll, "VerQueryValueW");
    LPVOID info = nullptr;
    UINT bytes = 0;
    return read(file.data(), id, length, data.data()) != 0 &&
           read_ex(FILE_VER_GET_NEUTRAL, file.data(), id, length, data.data()) != 0 &&
           query(data.data(), L"\\", &info, &bytes) != 0 && bytes == sizeof(VS_FIXEDFILEINFO) &&
           static_cast<VS_FIXEDFILEINFO*>(info)->dwFileVersionLS == 0x00030004;
}

template <typename Char, typename Find, typename Install, typename Lang>
bool utilities(Find find, Install install, Lang lang, Char* kernel, std::array<Char, 13>& missing) {
    std::array<Char, MAX_PATH> current{};
    std::array<Char, MAX_PATH> dest{};
    UINT n = MAX_PATH;
    UINT m = MAX_PATH;
    if ((find(0, kernel, nullptr, nullptr, current.data(), &n, dest.data(), &m) & VFF_BUFFTOOSMALL) != 0 || m == 0) {
        return false;
    }
    n = MAX_PATH;
    std::array<Char, 2> dot = {'.', '\0'};
    return install(0, missing.data(), missing.data(), dot.data(), dot.data(), dot.data(), current.data(), &n) != 0 &&
           lang(0x409, dest.data(), MAX_PATH) != 0;
}
bool other_exports(HMODULE dll) {
    auto ka = std::to_array("kernel32.dll");
    auto kw = std::to_array(L"kernel32.dll");
    auto ma = std::to_array("absent.step0");
    auto mw = std::to_array(L"absent.step0");
    if (!utilities(get<decltype(&VerFindFileA)>(dll, "VerFindFileA"),
                   get<decltype(&VerInstallFileA)>(dll, "VerInstallFileA"),
                   get<decltype(&VerLanguageNameA)>(dll, "VerLanguageNameA"), ka.data(), ma)) {
        return false;
    }
    return utilities(get<decltype(&VerFindFileW)>(dll, "VerFindFileW"),
                     get<decltype(&VerInstallFileW)>(dll, "VerInstallFileW"),
                     get<decltype(&VerLanguageNameW)>(dll, "VerLanguageNameW"), kw.data(), mw);
}
bool optional_export(HMODULE dll) {
    const auto by_handle = get<int(WINAPI*)(DWORD, HANDLE, LPVOID*, PDWORD)>(dll, "GetFileVersionInfoByHandle");
    DWORD length = 0;
    LPVOID data = nullptr;
    SetLastError(ERROR_SUCCESS);
    return by_handle(0, nullptr, &data, &length) == 0 && GetLastError() == ERROR_CALL_NOT_IMPLEMENTED;
}
// Do not infer silence from a worker that has not finished yet.
bool released(const tgwv2::Path& requested) {
    for (int attempt = 0; attempt < 200; ++attempt) {
        if (GetModuleHandleW(requested.data()) == nullptr) {
            return GetModuleHandleW(L"TGWV2Host.dll") == nullptr && GetModuleHandleW(L"TGWV2_DeepFront.dll") == nullptr;
        }
        Sleep(10);
    }
    return false;
}
int check_exports(HMODULE dll) {
    if (!resource_a(dll)) {
        return 4;
    }
    if (!resource_w(dll)) {
        return 5;
    }
    if (!other_exports(dll)) {
        return 6;
    }
    if (!optional_export(dll)) {
        return 7;
    }
    return 0;
}
int exercise(std::string_view mode) {
    const bool upper = mode == "uppercase";
    const auto* const leaf = mode == "elsewhere" ? L"other\\version.dll" : L"version.dll";
    tgwv2::Path path{};
    if (!tgwv2::module_path(nullptr, path) || !tgwv2::sibling(path, leaf)) {
        return 1;
    }
    auto requested = path;
    if (upper && !tgwv2::sibling(requested, L"VERSION.DLL")) {
        return 10;
    }
    HMODULE dll = LoadLibraryExW(requested.data(), nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!tgwv2::exact_path(dll, path)) {
        return 3;
    }
    if (mode != "nocall") {
        const int failed = check_exports(dll);
        if (failed != 0) {
            return failed;
        }
    }
    if (FreeLibrary(dll) == 0) {
        return 8;
    }
    if (!released(requested)) {
        return 9;
    }
    return 0;
}
} // namespace
int main(int argc, const char* const* argv) {
    return exercise(argc > 1 ? argv[1] : "");
}
