#include <windows.h>

#include <array>
#include <atomic>
#include <cstdio>
#include <string_view>
#include <utility>

#include "marker.hpp"
#include "step.hpp"
namespace tgwv2 {
namespace {
struct Status {
    DWORD host = 0;
    DWORD abi = 0;
    ModuleResult feature{};
    DWORD closed = 0;
};
Status inspect(HMODULE host) {
    auto* query = reinterpret_cast<HostQuery>(GetProcAddress(host, "tgwv2_host_get_api"));
    const HostApi* api = query == nullptr ? nullptr : query();
    Status result{.host = 1};
    if (api != nullptr && api->abi == kAbi && api->size == sizeof(HostApi) && api->revision != nullptr &&
        kRevision == api->revision && api->probe != nullptr) {
        result.abi = kAbi;
        result.feature = api->probe();
    }
    if (FreeLibrary(host) != 0 && result.feature.released != 0 && result.feature.abi == kAbi) {
        result.closed = 1;
    }
    return result;
}
bool record(HANDLE log, const Status& status) {
    SYSTEMTIME time{};
    GetSystemTime(&time);
    std::array<char, 320> line{};
    const int size = _snprintf(
        line.data(), line.size(),
        "utc=%04d-%02d-%02dT%02d:%02d:%02dZ process=InstanceServerG64.exe pid=%lu revision=%s build=17044257 match=1\n"
        "host=%lu host_abi=%lu module=%lu module_abi=%lu hooks=0 shutdown=%lu\n",
        time.wYear, time.wMonth, time.wDay, time.wHour, time.wMinute, time.wSecond, GetCurrentProcessId(), kGit,
        status.host, status.abi, status.feature.loaded, status.feature.abi, status.closed);
    DWORD count = 0;
    return size > 0 && static_cast<size_t>(size) < line.size() &&
           WriteFile(log, line.data(), static_cast<DWORD>(size), &count, nullptr) != 0 && std::cmp_equal(count, size) &&
           FlushFileBuffers(log) != 0;
}
using Marker = std::array<char, (2U * MAX_PATH) + 64U>;
std::string_view read_marker(const Path& path, Marker& bytes) {
    HANDLE file = CreateFileW(path.data(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return {};
    }
    LARGE_INTEGER size{};
    DWORD count = 0;
    const bool full = GetFileSizeEx(file, &size) != 0 && size.QuadPart > 0 &&
                      std::cmp_less(size.QuadPart, bytes.size()) &&
                      ReadFile(file, bytes.data(), static_cast<DWORD>(bytes.size()), &count, nullptr) != 0 &&
                      std::cmp_equal(count, size.QuadPart);
    if (CloseHandle(file) == 0 || !full) {
        return {};
    }
    return marker::parse({bytes.data(), count});
}
HANDLE open_log(const Path& marker_path) {
    Marker bytes{};
    const auto dir = read_marker(marker_path, bytes);
    if (dir.empty()) {
        return INVALID_HANDLE_VALUE;
    }
    std::array<char, MAX_PATH> name{};
    const int size = _snprintf(name.data(), name.size(), "%.*s\\step0-%lu.log", static_cast<int>(dir.size()),
                               dir.data(), GetCurrentProcessId());
    if (size <= 0 || static_cast<size_t>(size) >= name.size()) {
        return INVALID_HANDLE_VALUE;
    }
    return CreateFileA(name.data(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
}
bool run(HMODULE self) {
    Path path{};
    if (!module_path(nullptr, path) || !verified(path) || !sibling(path, L"version.dll") || !exact_path(self, path)) {
        return false;
    }
    if (!sibling(path, L"tgwv2_run.marker")) {
        return false;
    }
    HANDLE log = open_log(path);
    if (log == INVALID_HANDLE_VALUE) {
        return false;
    }
    HMODULE host = sibling(path, L"tgwv2_modules\\TGWV2Host.dll") ? load_exact(path) : nullptr;
    const bool wrote = record(log, host == nullptr ? Status{} : inspect(host));
    return CloseHandle(log) != 0 && wrote;
}
DWORD WINAPI worker(LPVOID context) {
    auto* self = static_cast<HMODULE>(context);
    const bool done = run(self);
    FreeLibraryAndExitThread(self, done ? 0 : 1);
}
} // namespace
void start_probe(HMODULE self) {
    static constinit std::atomic_flag attempted;
    if (attempted.test_and_set() || kRevision.size() != 40) {
        return;
    }
    Path exe{};
    if (!module_path(nullptr, exe) || !std::wstring_view(exe.data()).ends_with(L"\\InstanceServerG64.exe")) {
        return;
    }
    HMODULE owned = nullptr;
    if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(self), &owned) == 0) {
        return;
    }
    HANDLE thread = CreateThread(nullptr, 0, worker, owned, 0, nullptr);
    if (thread == nullptr) {
        if (FreeLibrary(owned) == 0) {
            SetLastError(ERROR_INVALID_HANDLE);
        }
    } else if (CloseHandle(thread) == 0) {
        SetLastError(ERROR_INVALID_HANDLE);
    }
}
} // namespace tgwv2
