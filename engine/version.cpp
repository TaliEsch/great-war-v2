#include <windows.h>

#include <array>
#include <string_view>

#include "step.hpp"
namespace {
HMODULE system_version() {
    tgwv2::Path path{};
    const UINT count = GetSystemDirectoryW(path.data(), MAX_PATH);
    constexpr std::wstring_view kLeaf = L"\\version.dll";
    if (count == 0 || count >= path.size() - kLeaf.size()) {
        return nullptr;
    }
    std::ranges::copy(kLeaf, path.begin() + count);
    return tgwv2::load_exact(path);
}
HMODULE owner(LPCWSTR address) {
    HMODULE image = nullptr;
    constexpr DWORD kBorrow = GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
    if (GetModuleHandleExW(kBorrow, address, &image) == 0) {
        return nullptr;
    }
    return image;
}
// No once-lock across loader calls. Each invocation owns one reference to the
// system image, including during concurrent calls and explicit proxy unload.
template <typename Fn, typename... Args> auto forward(const char* name, Args... args) {
    const DWORD before = GetLastError();
    HMODULE self = owner(reinterpret_cast<LPCWSTR>(&system_version));
    HMODULE real = system_version();
    FARPROC proc = real == nullptr || self == real ? nullptr : GetProcAddress(real, name);
    using Result = decltype(reinterpret_cast<Fn>(proc)(args...));
    Result result{};
    DWORD error =
        std::string_view(name) == "GetFileVersionInfoByHandle" ? ERROR_CALL_NOT_IMPLEMENTED : ERROR_PROC_NOT_FOUND;
    HMODULE target = proc == nullptr ? nullptr : owner(reinterpret_cast<LPCWSTR>(proc));
    if (self != nullptr && target != nullptr && target != self) {
        SetLastError(before);
        result = reinterpret_cast<Fn>(proc)(args...);
        error = GetLastError();
        tgwv2::start_probe(self, false);
    }
    if (real != nullptr) {
        static_cast<void>(FreeLibrary(real));
    }
    SetLastError(error);
    return result;
}
} // namespace
extern "C" BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID /*reserved*/) {
    if (reason == DLL_PROCESS_ATTACH) {
        static_cast<void>(DisableThreadLibraryCalls(instance));
        tgwv2::start_probe(instance, true);
    }
    return TRUE;
}
namespace tgwv2::proxy {
// A pack preserves the eight Win32 arguments within the five-parameter lint limit; version.def names each instance.
template <int Slot, typename... Args> DWORD WINAPI forward_wide_version_export(Args... args) {
    constexpr std::array kNames = {"VerFindFileA", "VerFindFileW", "VerInstallFileA", "VerInstallFileW"};
    return forward<DWORD(WINAPI*)(Args...)>(kNames[Slot], args...);
}
template DWORD WINAPI forward_wide_version_export<0, DWORD, LPSTR, LPSTR, LPSTR, LPSTR, PUINT, LPSTR, PUINT>(
    DWORD, LPSTR, LPSTR, LPSTR, LPSTR, PUINT, LPSTR, PUINT);
template DWORD WINAPI forward_wide_version_export<1, DWORD, LPWSTR, LPWSTR, LPWSTR, LPWSTR, PUINT, LPWSTR, PUINT>(
    DWORD, LPWSTR, LPWSTR, LPWSTR, LPWSTR, PUINT, LPWSTR, PUINT);
template DWORD WINAPI forward_wide_version_export<2, DWORD, LPSTR, LPSTR, LPSTR, LPSTR, LPSTR, LPSTR, PUINT>(
    DWORD, LPSTR, LPSTR, LPSTR, LPSTR, LPSTR, LPSTR, PUINT);
template DWORD WINAPI forward_wide_version_export<3, DWORD, LPWSTR, LPWSTR, LPWSTR, LPWSTR, LPWSTR, LPWSTR, PUINT>(
    DWORD, LPWSTR, LPWSTR, LPWSTR, LPWSTR, LPWSTR, LPWSTR, PUINT);

} // namespace tgwv2::proxy
extern "C" BOOL WINAPI proxy_get_file_version_info_a(LPCSTR filename, DWORD handle, DWORD len, LPVOID data) {
    return forward<decltype(&GetFileVersionInfoA)>("GetFileVersionInfoA", filename, handle, len, data);
}
extern "C" int WINAPI proxy_get_file_version_info_by_handle(DWORD flags, HANDLE file, LPVOID* out_data,
                                                            PDWORD out_len) {
    return forward<int(WINAPI*)(DWORD, HANDLE, LPVOID*, PDWORD)>("GetFileVersionInfoByHandle", flags, file, out_data,
                                                                 out_len);
}
extern "C" BOOL WINAPI proxy_get_file_version_info_ex_a(DWORD flags, LPCSTR filename, DWORD handle, DWORD len,
                                                        LPVOID data) {
    return forward<decltype(&GetFileVersionInfoExA)>("GetFileVersionInfoExA", flags, filename, handle, len, data);
}
extern "C" BOOL WINAPI proxy_get_file_version_info_ex_w(DWORD flags, LPCWSTR filename, DWORD handle, DWORD len,
                                                        LPVOID data) {
    return forward<decltype(&GetFileVersionInfoExW)>("GetFileVersionInfoExW", flags, filename, handle, len, data);
}
extern "C" DWORD WINAPI proxy_get_file_version_info_size_a(LPCSTR filename, LPDWORD handle) {
    return forward<decltype(&GetFileVersionInfoSizeA)>("GetFileVersionInfoSizeA", filename, handle);
}
extern "C" DWORD WINAPI proxy_get_file_version_info_size_ex_a(DWORD flags, LPCSTR filename, LPDWORD handle) {
    return forward<decltype(&GetFileVersionInfoSizeExA)>("GetFileVersionInfoSizeExA", flags, filename, handle);
}
extern "C" DWORD WINAPI proxy_get_file_version_info_size_ex_w(DWORD flags, LPCWSTR filename, LPDWORD handle) {
    return forward<decltype(&GetFileVersionInfoSizeExW)>("GetFileVersionInfoSizeExW", flags, filename, handle);
}
extern "C" DWORD WINAPI proxy_get_file_version_info_size_w(LPCWSTR filename, LPDWORD handle) {
    return forward<decltype(&GetFileVersionInfoSizeW)>("GetFileVersionInfoSizeW", filename, handle);
}
extern "C" BOOL WINAPI proxy_get_file_version_info_w(LPCWSTR filename, DWORD handle, DWORD len, LPVOID data) {
    return forward<decltype(&GetFileVersionInfoW)>("GetFileVersionInfoW", filename, handle, len, data);
}
extern "C" DWORD WINAPI proxy_ver_language_name_a(DWORD lang, LPSTR out_lang, DWORD out_len) {
    return forward<decltype(&VerLanguageNameA)>("VerLanguageNameA", lang, out_lang, out_len);
}
extern "C" DWORD WINAPI proxy_ver_language_name_w(DWORD lang, LPWSTR out_lang, DWORD out_len) {
    return forward<decltype(&VerLanguageNameW)>("VerLanguageNameW", lang, out_lang, out_len);
}
extern "C" BOOL WINAPI proxy_ver_query_value_a(LPCVOID block, LPCSTR sub_block, LPVOID* buffer, PUINT len) {
    return forward<decltype(&VerQueryValueA)>("VerQueryValueA", block, sub_block, buffer, len);
}
extern "C" BOOL WINAPI proxy_ver_query_value_w(LPCVOID block, LPCWSTR sub_block, LPVOID* buffer, PUINT len) {
    return forward<decltype(&VerQueryValueW)>("VerQueryValueW", block, sub_block, buffer, len);
}
