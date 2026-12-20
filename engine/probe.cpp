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
std::atomic<bool>& attach_trigger() {
    static constinit std::atomic<bool> flag{false};
    return flag;
}
struct Status {
    DWORD path_ok = 0;
    PinStatus pin{};
    DWORD host = 0;
    DWORD abi = 0;
    ModuleResult feature{};
    DWORD closed = 0;
};
void debug_fail(const char* stage, DWORD error) {
    const DWORD saved = GetLastError();
    std::array<char, 96> line{};
    const int size = _snprintf(line.data(), line.size(), "tgwv2:step0 pid=%lu fail=%s err=%lu\n", GetCurrentProcessId(),
                               stage, error);
    if (size > 0 && static_cast<size_t>(size) < line.size()) {
        OutputDebugStringA(line.data());
    }
    SetLastError(saved);
}
Status inspect(HMODULE host, Status result) {
    auto* query = reinterpret_cast<HostQuery>(GetProcAddress(host, "tgwv2_host_get_api"));
    const HostApi* api = query == nullptr ? nullptr : query();
    result.host = 1;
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
    const char* const trigger = attach_trigger().load(std::memory_order_acquire) ? "attach" : "forward";
    std::array<char, 384> line{};
    const int size =
        _snprintf(line.data(), line.size(),
                  "utc=%04d-%02d-%02dT%02d:%02d:%02dZ process=InstanceServerG64.exe pid=%lu revision=%s build=17044257 "
                  "trigger=%s marker=1 path=%lu match=%lu pin_err=%lu\n"
                  "host=%lu host_abi=%lu module=%lu module_abi=%lu hooks=0 shutdown=%lu\n",
                  time.wYear, time.wMonth, time.wDay, time.wHour, time.wMinute, time.wSecond, GetCurrentProcessId(),
                  kGit, trigger, status.path_ok, status.pin.matched, status.pin.error, status.host, status.abi,
                  status.feature.loaded, status.feature.abi, status.closed);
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
        debug_fail("marker_open", GetLastError());
        return {};
    }
    LARGE_INTEGER size{};
    DWORD count = 0;
    const bool full = GetFileSizeEx(file, &size) != 0 && size.QuadPart > 0 &&
                      std::cmp_less(size.QuadPart, bytes.size()) &&
                      ReadFile(file, bytes.data(), static_cast<DWORD>(bytes.size()), &count, nullptr) != 0 &&
                      std::cmp_equal(count, size.QuadPart);
    const DWORD read_err = full ? 0UL : GetLastError();
    if (CloseHandle(file) == 0 || !full) {
        debug_fail("marker_read", read_err != 0 ? read_err : GetLastError());
        return {};
    }
    const auto dir = marker::parse({bytes.data(), count});
    if (dir.empty()) {
        debug_fail("marker_parse", 0);
    }
    return dir;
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
        debug_fail("log_path", 0);
        return INVALID_HANDLE_VALUE;
    }
    HANDLE log = CreateFileA(name.data(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (log == INVALID_HANDLE_VALUE) {
        debug_fail("log_create", GetLastError());
    }
    return log;
}
Status probe_host(const Path& exe, HMODULE self) {
    Path path = exe;
    Status status{};
    if (!sibling(path, L"version.dll") || !exact_path(self, path)) {
        return status;
    }
    status.path_ok = 1;
    status.pin = verify_pin(exe);
    if (status.pin.matched == 0) {
        return status;
    }
    HMODULE host = sibling(path, L"tgwv2_modules\\TGWV2Host.dll") ? load_exact(path) : nullptr;
    if (host == nullptr) {
        debug_fail("host_load", GetLastError());
        return status;
    }
    return inspect(host, status);
}
bool run(HMODULE self) {
    Path exe{};
    if (!module_path(nullptr, exe)) {
        debug_fail("exe_path", GetLastError());
        return false;
    }
    Path path = exe;
    if (!sibling(path, L"tgwv2_run.marker")) {
        debug_fail("marker_path", 0);
        return false;
    }
    HANDLE log = open_log(path);
    if (log == INVALID_HANDLE_VALUE) {
        return false;
    }
    const bool wrote = record(log, probe_host(exe, self));
    return CloseHandle(log) != 0 && wrote;
}
DWORD WINAPI worker(LPVOID context) {
    auto* self = static_cast<HMODULE>(context);
    const bool done = run(self);
    FreeLibraryAndExitThread(self, done ? 0 : 1);
}
} // namespace
void start_probe(HMODULE self, bool from_attach) {
    static constinit std::atomic_flag attempted;
    if (attempted.test_and_set() || kRevision.size() != 40) {
        return;
    }
    Path exe{};
    if (!module_path(nullptr, exe) || !std::wstring_view(exe.data()).ends_with(L"\\InstanceServerG64.exe")) {
        return;
    }
    attach_trigger().store(from_attach, std::memory_order_release);
    HMODULE owned = nullptr;
    if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(self), &owned) == 0) {
        debug_fail("ref", GetLastError());
        return;
    }
    HANDLE thread = CreateThread(nullptr, 0, worker, owned, 0, nullptr);
    if (thread == nullptr) {
        debug_fail("thread", GetLastError());
        static_cast<void>(FreeLibrary(owned));
    } else {
        static_cast<void>(CloseHandle(thread));
    }
}
} // namespace tgwv2
