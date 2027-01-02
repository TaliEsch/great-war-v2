#include <windows.h>

#include <array>
#include <atomic>
#include <cstdio>
#include <string_view>
#include <utility>

#include "ai_hooks_spec.hpp"
#include "bridge_spec.hpp"
#include "carryover_spec.hpp"
#include "client_host_spec.hpp"
#include "maps.hpp"
#include "marker.hpp"
#include "spec.hpp"
#include "step.hpp"
namespace tgwv2 {
namespace {
enum class HostKind : std::uint8_t {
    kServer = 1,
    kClient = 2,
};
bool detect_host_kind(const Path& exe, HostKind& kind) {
    const std::wstring_view view(exe.data());
    if (view.ends_with(L"\\InstanceServerG64.exe")) {
        kind = HostKind::kServer;
        return true;
    }
    if (view.ends_with(L"\\ClientG64.exe")) {
        kind = HostKind::kClient;
        return true;
    }
    return false;
}
const char* host_process_name(HostKind kind) {
    return kind == HostKind::kClient ? "ClientG64.exe" : "InstanceServerG64.exe";
}
bool file_exists_no_reparse(const Path& path) {
    const DWORD attrs = GetFileAttributesW(path.data());
    constexpr DWORD kBad = FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT;
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & kBad) == 0UL;
}
std::atomic<bool>& attach_trigger() {
    static constinit std::atomic<bool> flag{false};
    return flag;
}
// Static storage keeps large Step 2/3/4 buffers off the -nostdlib worker stack.
struct WorkerScratch {
    std::array<char, maps::kMaxMapsBytes> raw_maps{};
    maps::MapTable map_table{};
    std::array<char, bridge_spec::kMaxSpecBytes> raw_bridge_spec{};
    bridge_spec::BridgeSpec bridge_layout{};
    std::array<char, carryover_spec::kMaxSpecBytes> raw_carryover_spec{};
    carryover_spec::CarryoverSpec carryover_layout{};
    std::array<char, ai_hooks_spec::kMaxSpecBytes> raw_ai_hooks_spec{};
    ai_hooks_spec::AiHooksSpec ai_hooks_layout{};
    std::array<char, client_host_spec::kMaxSpecBytes> raw_client_host_spec{};
    client_host_spec::ClientHostSpec client_host_layout{};
    spec::Step1Spec swap_layout{};
    std::array<char, 768> disarmed_diag{};
    DWORD disarmed_diag_len = 0;
};
WorkerScratch& worker_scratch() {
    static WorkerScratch scratch{};
    return scratch;
}
struct Status {
    DWORD path_ok = 0;
    PinStatus pin{};
    DWORD host = 0;
    DWORD abi = 0;
    ModuleResult feature{};
    DWORD closed = 0;
};
struct ArmedStatus {
    DWORD path_ok = 0;
    PinStatus pin{};
    DWORD host = 0;
    DWORD host_abi = 0;
    ObserveResult obs{};
    DWORD table_ok = 0;
    maps::TableErr table_err = maps::TableErr::kSkipped;
    DWORD entries = 0;
    DWORD log_only = 1;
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
int format_step_line1(std::array<char, 256>& line, DWORD step, HostKind kind, DWORD path_ok, PinStatus pin) {
    SYSTEMTIME time{};
    GetSystemTime(&time);
    const char* const trigger = attach_trigger().load(std::memory_order_acquire) ? "attach" : "forward";
    return _snprintf(line.data(), line.size(),
                     "utc=%04d-%02d-%02dT%02d:%02d:%02dZ process=%s pid=%lu revision=%s "
                     "build=17044257 step=%lu trigger=%s marker=1 path=%lu match=%lu pin_err=%lu\n",
                     time.wYear, time.wMonth, time.wDay, time.wHour, time.wMinute, time.wSecond,
                     host_process_name(kind), GetCurrentProcessId(), kGit, step, trigger, path_ok, pin.matched,
                     pin.error);
}
int format_disarmed_line2(std::array<char, 352>& line2, DWORD step, HostKind kind, const ArmedStatus& status) {
    const int head =
        _snprintf(line2.data(), line2.size(), "host=%lu host_abi=%lu module=%lu module_abi=%lu spec=%lu spec_err=%s ",
                  status.host, status.host_abi, status.obs.module, status.obs.module_abi, status.obs.spec_ok,
                  spec_err_name(status.obs.spec_err));
    if (head <= 0 || static_cast<size_t>(head) >= line2.size()) {
        return -1;
    }
    char* const dst = &line2[static_cast<size_t>(head)];
    const size_t rem = line2.size() - static_cast<size_t>(head);
    int tail = -1;
    if (kind == HostKind::kClient) {
        tail = _snprintf(dst, rem, "mode=client_host log_only=%lu hooks=%lu hook_err=%s armed=0 shutdown=%lu\n",
                         status.log_only, status.obs.hooks, hook_err_name(status.obs.hook_err), status.shutdown);
    } else if (step == 4UL) {
        tail = _snprintf(dst, rem,
                         "table=%lu table_err=%s entries=%lu mode=carryover log_only=%lu hooks=%lu hook_err=%s "
                         "armed=0 shutdown=%lu\n",
                         status.table_ok, maps::table_err_name(status.table_err), status.entries, status.log_only,
                         status.obs.hooks, hook_err_name(status.obs.hook_err), status.shutdown);
    } else if (step == 3UL) {
        tail = _snprintf(dst, rem, "mode=bridge log_only=%lu hooks=%lu hook_err=%s armed=0 shutdown=%lu\n",
                         status.log_only, status.obs.hooks, hook_err_name(status.obs.hook_err), status.shutdown);
    } else if (step == 2UL) {
        tail = _snprintf(dst, rem,
                         "table=%lu table_err=%s entries=%lu mode=swap hooks=%lu hook_err=%s armed=0 shutdown=%lu\n",
                         status.table_ok, maps::table_err_name(status.table_err), status.entries, status.obs.hooks,
                         hook_err_name(status.obs.hook_err), status.shutdown);
    } else {
        tail = _snprintf(dst, rem, "mode=observe hooks=%lu hook_err=%s armed=0 shutdown=%lu\n", status.obs.hooks,
                         hook_err_name(status.obs.hook_err), status.shutdown);
    }
    return (tail > 0 && std::cmp_less(tail, rem)) ? (head + tail) : -1;
}
bool record_disarmed(HANDLE log, std::string_view line1, DWORD step, HostKind kind, const ArmedStatus& status) {
    std::array<char, 352> line2{};
    const int size = format_disarmed_line2(line2, step, kind, status);
    return size > 0 && static_cast<size_t>(size) < line2.size() &&
           write_flushed(log, line1.data(), static_cast<DWORD>(line1.size())) &&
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
SpecErr read_layout_spec(const Path& path, DWORD step, spec::Step1Spec& out) {
    std::array<char, spec::kMaxSpecBytes> bytes{};
    const SmallFileRead res = read_small_file(path, bytes.data(), bytes.size());
    if (!res.opened) {
        return SpecErr::kOpen;
    }
    if (!res.ok) {
        return SpecErr::kRead;
    }
    const std::string_view text(bytes.data(), res.count);
    const bool parsed = step == 2UL ? spec::parse_step2(text, out) : spec::parse(text, out);
    return parsed ? SpecErr::kNone : SpecErr::kParse;
}
maps::TableErr read_map_table(const Path& path, WorkerScratch& scratch) {
    const SmallFileRead res = read_small_file(path, scratch.raw_maps.data(), scratch.raw_maps.size());
    if (!res.opened) {
        return maps::TableErr::kOpen;
    }
    if (!res.ok) {
        return maps::TableErr::kRead;
    }
    return maps::parse({scratch.raw_maps.data(), res.count}, scratch.map_table);
}
SpecErr read_bridge_spec(const Path& path, WorkerScratch& scratch) {
    const SmallFileRead res = read_small_file(path, scratch.raw_bridge_spec.data(), scratch.raw_bridge_spec.size());
    if (!res.opened) {
        return SpecErr::kOpen;
    }
    if (!res.ok) {
        return SpecErr::kRead;
    }
    return bridge_spec::parse({scratch.raw_bridge_spec.data(), res.count}, scratch.bridge_layout) ? SpecErr::kNone
                                                                                                  : SpecErr::kParse;
}
SpecErr read_carryover_spec(const Path& path, WorkerScratch& scratch) {
    const SmallFileRead res =
        read_small_file(path, scratch.raw_carryover_spec.data(), scratch.raw_carryover_spec.size());
    if (!res.opened) {
        return SpecErr::kOpen;
    }
    if (!res.ok) {
        return SpecErr::kRead;
    }
    return carryover_spec::parse({scratch.raw_carryover_spec.data(), res.count}, scratch.carryover_layout)
               ? SpecErr::kNone
               : SpecErr::kParse;
}
SpecErr read_ai_hooks_spec(const Path& path, WorkerScratch& scratch) {
    const SmallFileRead res = read_small_file(path, scratch.raw_ai_hooks_spec.data(), scratch.raw_ai_hooks_spec.size());
    if (!res.opened) {
        return SpecErr::kOpen;
    }
    if (!res.ok) {
        return SpecErr::kRead;
    }
    return ai_hooks_spec::parse({scratch.raw_ai_hooks_spec.data(), res.count}, scratch.ai_hooks_layout)
               ? SpecErr::kNone
               : SpecErr::kParse;
}
SpecErr read_client_host_spec(const Path& path, WorkerScratch& scratch) {
    const SmallFileRead res =
        read_small_file(path, scratch.raw_client_host_spec.data(), scratch.raw_client_host_spec.size());
    if (!res.opened) {
        return SpecErr::kOpen;
    }
    if (!res.ok) {
        return SpecErr::kRead;
    }
    return client_host_spec::parse({scratch.raw_client_host_spec.data(), res.count}, scratch.client_host_layout)
               ? SpecErr::kNone
               : SpecErr::kParse;
}
HANDLE open_log(const marker::Config& cfg, HostKind kind) {
    std::array<char, MAX_PATH> name{};
    const char* const prefix = kind == HostKind::kClient ? "client-step" : "step";
    const int size = _snprintf(name.data(), name.size(), "%.*s\\%s%lu-%lu.log", static_cast<int>(cfg.log_dir.size()),
                               cfg.log_dir.data(), prefix, cfg.step, GetCurrentProcessId());
    if (size <= 0 || static_cast<size_t>(size) >= name.size()) {
        debug_fail(cfg.step, "log_path", 0);
        return INVALID_HANDLE_VALUE;
    }
    HANDLE log =
        CreateFileA(name.data(), GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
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
struct ArmContext {
    DWORD step = 1UL;
    HostKind kind = HostKind::kServer;
    HANDLE log = INVALID_HANDLE_VALUE;
    std::string_view line1;
};
bool load_step2_inputs(Path& path, ArmedStatus& status, const maps::MapTable*& table_out) {
    WorkerScratch& scratch = worker_scratch();
    const maps::TableErr err = sibling(path, L"step2.maps") ? read_map_table(path, scratch) : maps::TableErr::kOpen;
    status.table_err = err;
    if (err != maps::TableErr::kNone) {
        status.table_ok = 0;
        status.entries = 0;
        return false;
    }
    status.table_ok = 1;
    status.entries = static_cast<DWORD>(scratch.map_table.count);
    table_out = &scratch.map_table;
    return true;
}
bool arm_bridge_spec_step(const HostApi& api, Path& path, const ArmContext& ctx, ArmedStatus& status,
                          std::wstring_view leaf) {
    WorkerScratch& scratch = worker_scratch();
    const SpecErr spec_err = sibling(path, leaf) ? read_bridge_spec(path, scratch) : SpecErr::kOpen;
    if (spec_err != SpecErr::kNone) {
        status.obs.spec_ok = 0;
        status.obs.spec_err = spec_err;
        return false;
    }
    status.log_only = scratch.bridge_layout.log_only;
    const ObserveArgs args{
        .log = ctx.log,
        .line1 = ctx.line1.data(),
        .line1_len = static_cast<DWORD>(ctx.line1.size()),
        .mode = RunMode::kBridge,
        .bridge_layout = &scratch.bridge_layout,
    };
    status.obs = api.observe(&args);
    return status.obs.armed != 0UL;
}
bool arm_client_host_step(const HostApi& api, const Path& path, const ArmContext& ctx, ArmedStatus& status) {
    WorkerScratch& scratch = worker_scratch();
    const bridge_spec::BridgeSpec* bridge_ptr = nullptr;
    SpecErr bridge_err = SpecErr::kNone;
    if (scratch.client_host_layout.enable_bridge != 0UL) {
        Path bridge_path = path;
        bridge_err =
            sibling(bridge_path, L"client_bridge.spec") ? read_bridge_spec(bridge_path, scratch) : SpecErr::kOpen;
        if (bridge_err == SpecErr::kNone) {
            bridge_ptr = &scratch.bridge_layout;
        }
    }
    scratch.disarmed_diag_len = 0UL;
    const ObserveArgs args{
        .log = ctx.log,
        .line1 = ctx.line1.data(),
        .line1_len = static_cast<DWORD>(ctx.line1.size()),
        .mode = RunMode::kClientHost,
        .bridge_layout = bridge_ptr,
        .client_host_layout = &scratch.client_host_layout,
        .client_bridge_spec_err = bridge_err,
        .disarmed_diag = scratch.disarmed_diag.data(),
        .disarmed_diag_cap = static_cast<DWORD>(scratch.disarmed_diag.size()),
        .disarmed_diag_len = &scratch.disarmed_diag_len,
    };
    status.obs = api.observe(&args);
    return status.obs.armed != 0UL;
}
bool dispatch_observe(const HostApi& api, const ArmContext& ctx, ObserveArgs args, ArmedStatus& status) {
    args.log = ctx.log;
    args.line1 = ctx.line1.data();
    args.line1_len = static_cast<DWORD>(ctx.line1.size());
    status.obs = api.observe(&args);
    return status.obs.armed != 0UL;
}
struct OptionalAiSpecOut {
    bool present = false;
    SpecErr err = SpecErr::kSkipped;
};

const ai_hooks_spec::AiHooksSpec* load_optional_ai_hooks_spec(const Path& base_path, WorkerScratch& scratch,
                                                              OptionalAiSpecOut& out) {
    out = {};
    Path ai_path = base_path;
    if (!sibling(ai_path, L"ai_hooks.spec") || GetFileAttributesW(ai_path.data()) == INVALID_FILE_ATTRIBUTES) {
        return nullptr;
    }
    out.present = true;
    out.err = read_ai_hooks_spec(ai_path, scratch);
    if (out.err == SpecErr::kNone && (scratch.ai_hooks_layout.log_only != scratch.carryover_layout.log_only ||
                                      scratch.ai_hooks_layout.log_only != scratch.bridge_layout.log_only)) {
        out.err = SpecErr::kParse;
    }
    return out.err == SpecErr::kNone ? &scratch.ai_hooks_layout : nullptr;
}

bool arm_carryover_step(const HostApi& api, Path& path, const ArmContext& ctx, ArmedStatus& status) {
    WorkerScratch& scratch = worker_scratch();
    const SpecErr s2 = sibling(path, L"step2.spec") ? read_layout_spec(path, 2UL, scratch.swap_layout) : SpecErr::kOpen;
    if (s2 != SpecErr::kNone) {
        status.obs.spec_ok = 0;
        status.obs.spec_err = s2;
        return false;
    }
    const SpecErr sb = sibling(path, L"bridge.spec") ? read_bridge_spec(path, scratch) : SpecErr::kOpen;
    if (sb != SpecErr::kNone) {
        status.obs.spec_ok = 0;
        status.obs.spec_err = sb;
        return false;
    }
    const SpecErr sc = sibling(path, L"carryover.spec") ? read_carryover_spec(path, scratch) : SpecErr::kOpen;
    if (sc != SpecErr::kNone) {
        status.obs.spec_ok = 0;
        status.obs.spec_err = sc;
        return false;
    }
    status.log_only = scratch.carryover_layout.log_only;
    const maps::MapTable* map_table = nullptr;
    if (!load_step2_inputs(path, status, map_table)) {
        status.obs.spec_ok = 1;
        status.obs.spec_err = SpecErr::kNone;
        return false;
    }
    OptionalAiSpecOut ai_out{};
    const ai_hooks_spec::AiHooksSpec* ai_layout = load_optional_ai_hooks_spec(path, scratch, ai_out);
    return dispatch_observe(api, ctx,
                            {
                                .layout = &scratch.swap_layout,
                                .mode = RunMode::kCarryover,
                                .map_table = map_table,
                                .bridge_layout = &scratch.bridge_layout,
                                .carryover_layout = &scratch.carryover_layout,
                                .ai_hooks_layout = ai_layout,
                                .ai_hooks_spec_present = ai_out.present,
                                .ai_hooks_spec_err = ai_out.err,
                            },
                            status);
}
bool arm_host_step(HMODULE host, Path& path, const ArmContext& ctx, ArmedStatus& status) {
    status.host = 1;
    auto* query = reinterpret_cast<HostQuery>(GetProcAddress(host, "tgwv2_host_get_api"));
    const HostApi* api = query == nullptr ? nullptr : query();
    if (api == nullptr || api->abi != kAbi || api->size != sizeof(HostApi) || api->revision == nullptr ||
        kRevision != api->revision || api->observe == nullptr) {
        return false;
    }
    status.host_abi = kAbi;
    if (ctx.kind == HostKind::kClient) {
        return arm_client_host_step(*api, path, ctx, status);
    }
    if (ctx.step == 4UL) {
        return arm_carryover_step(*api, path, ctx, status);
    }
    if (ctx.step == 3UL) {
        return arm_bridge_spec_step(*api, path, ctx, status, L"bridge.spec");
    }
    spec::Step1Spec layout{};
    const std::wstring_view spec_leaf = ctx.step == 2UL ? L"step2.spec" : L"step1.spec";
    // path already points to ...\tgwv2_modules\TGWV2Host.dll.
    const SpecErr spec_err = sibling(path, spec_leaf) ? read_layout_spec(path, ctx.step, layout) : SpecErr::kOpen;
    if (spec_err != SpecErr::kNone) {
        status.obs.spec_ok = 0;
        status.obs.spec_err = spec_err;
        return false;
    }
    const maps::MapTable* map_table = nullptr;
    if (ctx.step == 2UL && !load_step2_inputs(path, status, map_table)) {
        status.obs.spec_ok = 1;
        status.obs.spec_err = SpecErr::kNone;
        return false;
    }
    return dispatch_observe(*api, ctx,
                            {
                                .layout = &layout,
                                .mode = ctx.step == 2UL ? RunMode::kSwap : RunMode::kObserve,
                                .map_table = map_table,
                            },
                            status);
}
bool try_arm_step(Path& path, const ArmContext& ctx, ArmedStatus& status) {
    HMODULE host = sibling(path, L"tgwv2_modules\\TGWV2Host.dll") ? load_exact(path) : nullptr;
    if (host == nullptr) {
        debug_fail(ctx.step, "host_load", GetLastError());
        return false;
    }
    if (arm_host_step(host, path, ctx, status)) {
        return true;
    }
    if (status.obs.hooks != 0UL) {
        status.shutdown = 0UL;
        return false;
    }
    const bool host_freed = FreeLibrary(host) != 0;
    const bool mod_clean = status.obs.module == 0UL || status.obs.released != 0UL;
    status.shutdown = (host_freed && mod_clean) ? 1UL : 0UL;
    return false;
}
bool verify_armed_pin(const Path& exe, HostKind kind, ArmedStatus& status) {
    if (kind != HostKind::kClient) {
        status.pin = verify_pin(exe);
        return true;
    }
    Path host_spec_path = exe;
    WorkerScratch& scratch = worker_scratch();
    const SpecErr host_err = sibling(host_spec_path, L"tgwv2_modules\\client_host.spec")
                                 ? read_client_host_spec(host_spec_path, scratch)
                                 : SpecErr::kOpen;
    if (host_err != SpecErr::kNone) {
        status.obs.spec_ok = 0;
        status.obs.spec_err = host_err;
        return false;
    }
    status.obs.spec_ok = 1;
    status.obs.spec_err = SpecErr::kNone;
    status.log_only = scratch.client_host_layout.log_only;
    status.pin = verify_client_pin(exe, scratch.client_host_layout.file_size,
                                   client_host_spec::sha256_view(scratch.client_host_layout));
    return true;
}
bool run_armed_step(const Path& exe, HMODULE self, HANDLE log, DWORD step, HostKind kind) {
    Path path = exe;
    ArmedStatus status{};
    bool spec_ready = true;
    if (sibling(path, L"version.dll") && exact_path(self, path)) {
        status.path_ok = 1;
        spec_ready = verify_armed_pin(exe, kind, status);
    }
    std::array<char, 256> line1{};
    const int line1_len = format_step_line1(line1, step, kind, status.path_ok, status.pin);
    if (line1_len <= 0 || static_cast<size_t>(line1_len) >= line1.size()) {
        static_cast<void>(CloseHandle(log));
        return false;
    }
    worker_scratch().disarmed_diag_len = 0UL;
    const std::string_view line1_view(line1.data(), static_cast<size_t>(line1_len));
    const ArmContext ctx{.step = step, .kind = kind, .log = log, .line1 = line1_view};
    if (status.path_ok != 0 && spec_ready && status.pin.matched != 0 && try_arm_step(path, ctx, status)) {
        return true;
    }
    bool wrote = record_disarmed(log, line1_view, step, kind, status);
    const WorkerScratch& scratch = worker_scratch();
    if (wrote && kind == HostKind::kClient && scratch.disarmed_diag_len != 0UL &&
        scratch.disarmed_diag_len <= scratch.disarmed_diag.size()) {
        wrote = write_flushed(log, scratch.disarmed_diag.data(), scratch.disarmed_diag_len);
    }
    return CloseHandle(log) != 0 && wrote;
}
bool run_client_bridge(const Path& exe, HMODULE self) {
    // Client add-on is strictly opt-in: absent client_host.spec means no client add-on activity
    // (0 logs, 0 DLL loads, 0 hooks); this worker thread returns and ClientG64.exe continues into stock play.
    Path spec_path = exe;
    if (!sibling(spec_path, L"tgwv2_modules\\client_host.spec") || !file_exists_no_reparse(spec_path)) {
        return true;
    }
    Path marker_path = exe;
    if (!sibling(marker_path, L"tgwv2_run.marker")) {
        return false;
    }
    Marker bytes{};
    const auto cfg = read_marker(marker_path, bytes);
    if (cfg.log_dir.empty()) {
        return false;
    }
    if (cfg.step != 3UL && cfg.step != 4UL) {
        return true;
    }
    HANDLE log = open_log(cfg, HostKind::kClient);
    if (log == INVALID_HANDLE_VALUE) {
        return false;
    }
    return run_armed_step(exe, self, log, cfg.step, HostKind::kClient);
}
bool run(HMODULE self) {
    Path exe{};
    HostKind kind = HostKind::kServer;
    if (!module_path(nullptr, exe) || !detect_host_kind(exe, kind)) {
        debug_fail(0UL, "exe_path", GetLastError());
        return false;
    }
    if (kind == HostKind::kClient) {
        return run_client_bridge(exe, self);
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
    HANDLE log = open_log(cfg, HostKind::kServer);
    if (log == INVALID_HANDLE_VALUE) {
        return false;
    }
    if (cfg.step >= 1UL && cfg.step <= 4UL) {
        return run_armed_step(exe, self, log, cfg.step, HostKind::kServer);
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
    HostKind kind = HostKind::kServer;
    if (!module_path(nullptr, exe) || !detect_host_kind(exe, kind)) {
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
