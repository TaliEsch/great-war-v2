#include <windows.h>

#include <array>
#include <atomic>
#include <cstdio>
#include <string_view>
#include <utility>

#include "marker.hpp"
#include "spec.hpp"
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
struct Step1Status {
    DWORD path_ok = 0;
    PinStatus pin{};
    DWORD host = 0;
    DWORD host_abi = 0;
    ObserveResult obs{};
    DWORD shutdown = 0;
};
void debug_fail(DWORD step, const char* stage, DWORD error) {
    const DWORD saved = GetLastError();
    std::array<char, 96> line{};
    const int size = _snprintf(line.data(), line.size(), "tgwv2:step%lu pid=%lu fail=%s err=%lu\n", step,
                               GetCurrentProcessId(), stage, error);
    if (size > 0 && static_cast<size_t>(size) < line.size()) {
        OutputDebugStringA(line.data());
    }
    SetLastError(saved);
}
Status inspect_step0(HMODULE host, Status result) {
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
bool record_step0(HANDLE log, const Status& status) {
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
    return size > 0 && static_cast<size_t>(size) < line.size() &&
           write_flushed(log, line.data(), static_cast<DWORD>(size));
}
int format_step1_line1(std::array<char, 256>& line, DWORD path_ok, PinStatus pin) {
    SYSTEMTIME time{};
    GetSystemTime(&time);
    const char* const trigger = attach_trigger().load(std::memory_order_acquire) ? "attach" : "forward";
    return _snprintf(line.data(), line.size(),
                     "utc=%04d-%02d-%02dT%02d:%02d:%02dZ process=InstanceServerG64.exe pid=%lu revision=%s "
                     "build=17044257 step=1 trigger=%s marker=1 path=%lu match=%lu pin_err=%lu\n",
                     time.wYear, time.wMonth, time.wDay, time.wHour, time.wMinute, time.wSecond, GetCurrentProcessId(),
                     kGit, trigger, path_ok, pin.matched, pin.error);
}
bool record_step1_disarmed(HANDLE log, const char* line1, DWORD line1_len, const Step1Status& status) {
    std::array<char, 256> line2{};
    const int size = _snprintf(
        line2.data(), line2.size(),
        "host=%lu host_abi=%lu module=%lu module_abi=%lu spec=%lu spec_err=%s mode=observe hooks=%lu hook_err=%s "
        "armed=0 shutdown=%lu\n",
        status.host, status.host_abi, status.obs.module, status.obs.module_abi, status.obs.spec_ok,
        spec_err_name(status.obs.spec_err), status.obs.hooks, hook_err_name(status.obs.hook_err), status.shutdown);
    return size > 0 && static_cast<size_t>(size) < line2.size() && write_flushed(log, line1, line1_len) &&
           write_flushed(log, line2.data(), static_cast<DWORD>(size));
}
struct SmallFileRead {
    bool opened = false;
    bool ok = false;
    DWORD count = 0;
    DWORD error = 0;
};
SmallFileRead read_small_file(const Path& path, char* buf, std::size_t cap) {
    HANDLE file = CreateFileW(path.data(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return {.opened = false, .ok = false, .count = 0, .error = GetLastError()};
    }
    LARGE_INTEGER size{};
    DWORD count = 0;
    const bool full = GetFileSizeEx(file, &size) != 0 && size.QuadPart > 0 && std::cmp_less(size.QuadPart, cap) &&
                      ReadFile(file, buf, static_cast<DWORD>(cap), &count, nullptr) != 0 &&
                      std::cmp_equal(count, size.QuadPart);
    const DWORD read_err = full ? 0UL : GetLastError();
    if (CloseHandle(file) == 0 || !full) {
        return {.opened = true, .ok = false, .count = 0, .error = read_err != 0 ? read_err : GetLastError()};
    }
    return {.opened = true, .ok = true, .count = count, .error = 0};
}
using Marker = std::array<char, (2U * MAX_PATH) + 64U>;
marker::Config read_marker(const Path& path, Marker& bytes) {
    const SmallFileRead res = read_small_file(path, bytes.data(), bytes.size());
    if (!res.opened) {
        debug_fail(0UL, "marker_open", res.error);
        return {};
    }
    if (!res.ok) {
        debug_fail(0UL, "marker_read", res.error);
        return {};
    }
    const auto cfg = marker::parse_config({bytes.data(), res.count});
    if (cfg.log_dir.empty()) {
        debug_fail(0UL, "marker_parse", 0);
    }
    return cfg;
}
SpecErr read_step1_spec(const Path& path, spec::Step1Spec& out) {
    std::array<char, spec::kMaxSpecBytes> bytes{};
    const SmallFileRead res = read_small_file(path, bytes.data(), bytes.size());
    if (!res.opened) {
        return SpecErr::kOpen;
    }
    if (!res.ok) {
        return SpecErr::kRead;
    }
    return spec::parse({bytes.data(), res.count}, out) ? SpecErr::kNone : SpecErr::kParse;
}
HANDLE open_log(const marker::Config& cfg) {
    std::array<char, MAX_PATH> name{};
    const int size = _snprintf(name.data(), name.size(), "%.*s\\step%lu-%lu.log", static_cast<int>(cfg.log_dir.size()),
                               cfg.log_dir.data(), cfg.step, GetCurrentProcessId());
    if (size <= 0 || static_cast<size_t>(size) >= name.size()) {
        debug_fail(cfg.step, "log_path", 0);
        return INVALID_HANDLE_VALUE;
    }
    HANDLE log = CreateFileA(name.data(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (log == INVALID_HANDLE_VALUE) {
        debug_fail(cfg.step, "log_create", GetLastError());
    }
    return log;
}
Status probe_step0(const Path& exe, HMODULE self) {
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
        debug_fail(0UL, "host_load", GetLastError());
        return status;
    }
    return inspect_step0(host, status);
}
bool arm_step1_host(HMODULE host, Path& path, HANDLE log, std::string_view line1, Step1Status& status) {
    status.host = 1;
    auto* query = reinterpret_cast<HostQuery>(GetProcAddress(host, "tgwv2_host_get_api"));
    const HostApi* api = query == nullptr ? nullptr : query();
    if (api == nullptr || api->abi != kAbi || api->size != sizeof(HostApi) || api->revision == nullptr ||
        kRevision != api->revision || api->observe == nullptr) {
        return false;
    }
    status.host_abi = kAbi;
    spec::Step1Spec layout{};
    // path already points to ...\tgwv2_modules\TGWV2Host.dll.
    const SpecErr spec_err = sibling(path, L"step1.spec") ? read_step1_spec(path, layout) : SpecErr::kOpen;
    if (spec_err != SpecErr::kNone) {
        status.obs.spec_ok = 0;
        status.obs.spec_err = spec_err;
        return false;
    }
    const ObserveArgs args{
        .log = log,
        .line1 = line1.data(),
        .line1_len = static_cast<DWORD>(line1.size()),
        .layout = &layout,
    };
    status.obs = api->observe(&args);
    return status.obs.armed != 0UL;
}
bool try_arm_step1(Path& path, HANDLE log, std::string_view line1, Step1Status& status) {
    HMODULE host = sibling(path, L"tgwv2_modules\\TGWV2Host.dll") ? load_exact(path) : nullptr;
    if (host == nullptr) {
        debug_fail(1UL, "host_load", GetLastError());
        return false;
    }
    if (arm_step1_host(host, path, log, line1, status)) {
        return true;
    }
    const bool host_freed = FreeLibrary(host) != 0;
    const bool mod_clean = status.obs.module == 0UL || status.obs.released != 0UL;
    status.shutdown = (host_freed && mod_clean) ? 1UL : 0UL;
    return false;
}
bool run_step1(const Path& exe, HMODULE self, HANDLE log) {
    Path path = exe;
    Step1Status status{};
    if (sibling(path, L"version.dll") && exact_path(self, path)) {
        status.path_ok = 1;
        status.pin = verify_pin(exe);
    }
    std::array<char, 256> line1{};
    const int line1_len = format_step1_line1(line1, status.path_ok, status.pin);
    if (line1_len <= 0 || static_cast<size_t>(line1_len) >= line1.size()) {
        static_cast<void>(CloseHandle(log));
        return false;
    }
    const std::string_view line1_view(line1.data(), static_cast<size_t>(line1_len));
    if (status.path_ok != 0 && status.pin.matched != 0 && try_arm_step1(path, log, line1_view, status)) {
        return true;
    }
    const bool wrote = record_step1_disarmed(log, line1_view.data(), static_cast<DWORD>(line1_view.size()), status);
    return CloseHandle(log) != 0 && wrote;
}
bool run(HMODULE self) {
    Path exe{};
    if (!module_path(nullptr, exe)) {
        debug_fail(0UL, "exe_path", GetLastError());
        return false;
    }
    Path marker_path = exe;
    if (!sibling(marker_path, L"tgwv2_run.marker")) {
        debug_fail(0UL, "marker_path", 0);
        return false;
    }
    Marker bytes{};
    const auto cfg = read_marker(marker_path, bytes);
    if (cfg.log_dir.empty()) {
        return false;
    }
    HANDLE log = open_log(cfg);
    if (log == INVALID_HANDLE_VALUE) {
        return false;
    }
    if (cfg.step == 1UL) {
        return run_step1(exe, self, log);
    }
    const bool wrote = record_step0(log, probe_step0(exe, self));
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
        debug_fail(0UL, "ref", GetLastError());
        return;
    }
    HANDLE thread = CreateThread(nullptr, 0, worker, owned, 0, nullptr);
    if (thread == nullptr) {
        debug_fail(0UL, "thread", GetLastError());
        static_cast<void>(FreeLibrary(owned));
    } else {
        static_cast<void>(CloseHandle(thread));
    }
}
} // namespace tgwv2
