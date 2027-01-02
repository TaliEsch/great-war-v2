#include <windows.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <bit>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <ranges>
#include <string_view>
#include <utility>

#include "crash_latch.hpp"
#include "step.hpp"
#include "workshop_loader.hpp"
#include "workshop_spec.hpp"

namespace tgwv2 {
namespace {

constexpr DWORD kMaxHooks = 48UL;
constexpr std::size_t kMaxPluginSpecBytes = 16384U;

struct HostState {
    SRWLOCK lock = SRWLOCK_INIT;
    SRWLOCK spec_read_lock = SRWLOCK_INIT;
    SRWLOCK store_lock = SRWLOCK_INIT;
    HANDLE log = INVALID_HANDLE_VALUE;
    const unsigned char* image_base = nullptr;
    DWORD image_size = 0;
    DWORD hook_count = 0;
    CarryoverOps carryover_ops{};
    AiHooksOps ai_hooks_ops{};
    bool ai_hooks_armed = false;
    DWORD ai_hooks_count = 0;
    DWORD ai_hooks_partial = 0;
    HookErr ai_hooks_err = HookErr::kSkipped;
    WorkshopSpec workshop_spec{};
    bool workshop_spec_ok = false;
    bool workshop_dry_run = true;
    bool workshop_has_marker = true;
    bool core_loaded_at_boot = true;
    bool core_crash_stopped = false;
    bool graphics_crash_stopped = false;
    bool graphics_latch_armed = false;
    std::atomic<bool> graphics_latch_cleared{true};
    std::atomic<bool> graphics_live_switch_allowed{false};
    std::atomic<bool> scars_live_switch_allowed{false};
    GraphicsBridgeAtomicBlock graphics_bridge{};
    ScarsBridgeAtomicBlock scars_bridge{};
    bool is_client_host = false;
    bool client_arming_active = false;
};

struct KvSlot {
    bool used = false;
    DWORD key_len = 0;
    DWORD val_len = 0;
    std::array<char, kKvMaxKeyBytes> key{};
    std::array<char, kKvMaxValBytes> val{};
};

struct KvStore {
    SRWLOCK lock = SRWLOCK_INIT;
    std::array<KvSlot, kKvMaxEntries> slots{};
};

HostState& host_state() {
    static HostState state{};
    return state;
}

KvStore& kv_store() {
    static KvStore store{};
    return store;
}

int find_kv_slot(const KvStore& store, KvView key) {
    for (std::size_t i = 0; i < store.slots.size(); ++i) {
        const KvSlot& slot = store.slots[i];
        if (slot.used && slot.key_len == key.length && std::memcmp(slot.key.data(), key.data, key.length) == 0) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_free_kv_slot(const KvStore& store) {
    for (std::size_t i = 0; i < store.slots.size(); ++i) {
        if (!store.slots[i].used) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

bool host_kv_set(KvView key, KvView value) {
    if (!valid_kv_key(key) || value.length > kKvMaxValBytes || (value.length != 0UL && value.data == nullptr)) {
        return false;
    }
    KvStore& store = kv_store();
    AcquireSRWLockExclusive(&store.lock);
    int idx = find_kv_slot(store, key);
    if (idx < 0) {
        idx = find_free_kv_slot(store);
    }
    bool ok = false;
    if (idx >= 0) {
        KvSlot& slot = store.slots[static_cast<std::size_t>(idx)];
        slot.used = true;
        slot.key_len = key.length;
        slot.val_len = value.length;
        std::memcpy(slot.key.data(), key.data, key.length);
        if (value.length != 0UL) {
            std::memcpy(slot.val.data(), value.data, value.length);
        }
        ok = true;
    }
    ReleaseSRWLockExclusive(&store.lock);
    return ok;
}

bool host_kv_get(KvView key, KvOut* out) {
    if (!valid_kv_key(key) || out == nullptr) {
        return false;
    }
    out->found = false;
    out->length = 0;
    KvStore& store = kv_store();
    AcquireSRWLockShared(&store.lock);
    const int idx = find_kv_slot(store, key);
    bool ok = true;
    if (idx >= 0) {
        const KvSlot& slot = store.slots[static_cast<std::size_t>(idx)];
        out->found = true;
        out->length = slot.val_len;
        if (slot.val_len > out->cap || (slot.val_len != 0UL && out->data == nullptr)) {
            ok = false;
        } else if (slot.val_len != 0UL) {
            std::memcpy(out->data, slot.val.data(), slot.val_len);
        }
    }
    ReleaseSRWLockShared(&store.lock);
    return ok;
}

bool host_kv_del(KvView key) {
    if (!valid_kv_key(key)) {
        return false;
    }
    KvStore& store = kv_store();
    AcquireSRWLockExclusive(&store.lock);
    const int idx = find_kv_slot(store, key);
    bool removed = false;
    if (idx >= 0) {
        KvSlot& slot = store.slots[static_cast<std::size_t>(idx)];
        slot.used = false;
        slot.key_len = 0;
        slot.val_len = 0;
        removed = true;
    }
    ReleaseSRWLockExclusive(&store.lock);
    return removed;
}

void host_kv_clear() {
    KvStore& store = kv_store();
    AcquireSRWLockExclusive(&store.lock);
    for (auto& slot : store.slots) {
        slot.used = false;
        slot.key_len = 0;
        slot.val_len = 0;
    }
    ReleaseSRWLockExclusive(&store.lock);
}

bool host_write_log(const char* text, DWORD length) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.lock);
    const bool ok = write_flushed(state.log, text, length);
    ReleaseSRWLockExclusive(&state.lock);
    return ok;
}

bool write_log_locked(const char* text, DWORD length) {
    return write_flushed(host_state().log, text, length);
}

bool host_verify_prologue(unsigned long rva, const unsigned char* expected, unsigned long len) {
    const HostState& state = host_state();
    return verify_code_prologue(state.image_base, state.image_size, rva, expected, len);
}

bool valid_client_spec_name(std::string_view name) {
    constexpr std::string_view kSuffix = ".spec";
    if (name.size() <= kSuffix.size() || name.size() > 48U || !name.ends_with(kSuffix)) {
        return false;
    }
    const std::string_view stem = sv_slice(name, {.pos = 0U, .count = name.size() - kSuffix.size()});
    return std::ranges::all_of(stem,
                               [](char c) { return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_'; });
}

bool host_sibling_path(std::wstring_view leaf, Path& out) {
    HMODULE host = nullptr;
    constexpr DWORD kOwn = GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
    return GetModuleHandleExW(kOwn, reinterpret_cast<LPCWSTR>(&host_sibling_path), &host) != 0 &&
           module_path(host, out) && sibling(out, leaf);
}

bool sibling_spec_exists(std::wstring_view leaf) {
    Path path{};
    if (!host_sibling_path(leaf, path)) {
        return false;
    }
    const DWORD attrs = GetFileAttributesW(path.data());
    constexpr DWORD kBad = FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT;
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & kBad) == 0UL;
}

struct SpecLookup {
    std::string_view text;
    std::string_view key;
};

bool find_spec_value(SpecLookup query, std::string_view& val_out) {
    std::string_view text = query.text;
    while (!text.empty()) {
        const auto nl = text.find('\n');
        const std::string_view line = nl == std::string_view::npos ? text : sv_slice(text, {.pos = 0U, .count = nl});
        text = nl == std::string_view::npos ? std::string_view{} : sv_slice(text, {.pos = nl + 1U});
        if (line.size() > query.key.size() + 1U && line.starts_with(query.key) && line[query.key.size()] == '=') {
            val_out = sv_slice(line, {.pos = query.key.size() + 1U});
            return true;
        }
    }
    return false;
}

bool read_sibling_spec_bytes(std::string_view name_sv, std::array<char, kMaxPluginSpecBytes>& buf, DWORD& read_n) {
    read_n = 0UL;
    std::array<wchar_t, 56> wide_name{};
    for (std::size_t i = 0; i < name_sv.size(); ++i) {
        wide_name[i] = static_cast<wchar_t>(static_cast<unsigned char>(name_sv[i]));
    }
    Path path{};
    if (!host_sibling_path({wide_name.data(), name_sv.size()}, path)) {
        return false;
    }
    constexpr DWORD kBad = FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT;
    const DWORD attrs = GetFileAttributesW(path.data());
    if (attrs == INVALID_FILE_ATTRIBUTES || (attrs & kBad) != 0UL) {
        return false;
    }
    HANDLE file = CreateFileW(path.data(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return false;
    }
    LARGE_INTEGER sz{};
    const bool ok = GetFileSizeEx(file, &sz) != 0 && sz.QuadPart > 0 && std::cmp_less(sz.QuadPart, buf.size()) &&
                    ReadFile(file, buf.data(), static_cast<DWORD>(buf.size()), &read_n, nullptr) != 0 &&
                    std::cmp_equal(read_n, sz.QuadPart);
    static_cast<void>(CloseHandle(file));
    return ok;
}

void copy_spec_value_out(std::string_view val, char* out, DWORD* out_len) {
    if (!val.empty()) {
        std::memcpy(out, val.data(), val.size());
    }
    out[val.size()] = '\0';
    if (out_len != nullptr) {
        *out_len = static_cast<DWORD>(val.size());
    }
}

bool host_read_spec_key(const char* spec_name, const char* key, char* out, DWORD cap, DWORD* out_len) {
    if (out_len != nullptr) {
        *out_len = 0UL;
    }
    if (spec_name == nullptr || key == nullptr || out == nullptr || cap == 0UL) {
        return false;
    }
    const std::string_view name_sv(spec_name);
    const std::string_view key_sv(key);
    if (!valid_client_spec_name(name_sv) || key_sv.empty() || key_sv.size() > 64U) {
        return false;
    }
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.spec_read_lock);
    if (!state.client_arming_active) {
        ReleaseSRWLockExclusive(&state.spec_read_lock);
        return false;
    }
    static std::array<char, kMaxPluginSpecBytes> buf{};
    DWORD read_n = 0UL;
    std::string_view val{};
    const bool ok = read_sibling_spec_bytes(name_sv, buf, read_n) &&
                    find_spec_value({.text = {buf.data(), read_n}, .key = key_sv}, val) && val.size() < cap;
    if (ok) {
        copy_spec_value_out(val, out, out_len);
    }
    ReleaseSRWLockExclusive(&state.spec_read_lock);
    return ok;
}

HookInstallResult host_install_hook(const HookRequest* request) {
    HostState& state = host_state();
    if (request == nullptr || state.hook_count >= kMaxHooks || state.image_base == nullptr || state.image_size == 0UL) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kBounds};
    }
    const HookInstallResult result = install_x64_hook(state.image_base, state.image_size, *request);
    if (result.ok != 0UL) {
        state.hook_count += 1UL;
    }
    return result;
}

HMODULE load_feature_module(std::wstring_view leaf) {
    Path path{};
    if (!host_sibling_path(leaf, path)) {
        return nullptr;
    }
    return load_exact(path);
}

ModuleResult probe() {
    HMODULE feature = load_feature_module(L"TGWV2_DeepFront.dll");
    if (feature == nullptr) {
        return {};
    }
    auto* query = reinterpret_cast<ModuleQuery>(GetProcAddress(feature, "tgwv2_module_get_info"));
    const DWORD abi = query == nullptr ? 0UL : query(kAbi, kGit);
    return {.loaded = 1, .abi = abi == kAbi ? kAbi : 0UL, .released = FreeLibrary(feature) != 0 ? 1UL : 0UL};
}

ObserveResult fail_observe(HMODULE feature, ObserveResult result) {
    if (feature != nullptr) {
        result.released = FreeLibrary(feature) != 0 ? 1UL : 0UL;
    }
    return result;
}

DWORD invoke_module_arm(HMODULE feature, const ObserveHost& iface, const ObserveArgs& args, HookErr& hook_err) {
    if (args.mode == RunMode::kBridge) {
        if (args.bridge_layout == nullptr) {
            return 0UL;
        }
        auto* bridge_fn = reinterpret_cast<ModuleBridge>(GetProcAddress(feature, "tgwv2_module_bridge"));
        return bridge_fn != nullptr ? bridge_fn(&iface, args.bridge_layout, &hook_err) : 0UL;
    }
    if (args.mode == RunMode::kSwap) {
        if (args.map_table == nullptr || args.map_table->count == 0U) {
            return 0UL;
        }
        auto* swap_fn = reinterpret_cast<ModuleSwap>(GetProcAddress(feature, "tgwv2_module_swap"));
        return swap_fn != nullptr ? swap_fn(&iface, args.layout, args.map_table, &hook_err) : 0UL;
    }
    auto* obs_fn = reinterpret_cast<ModuleObserve>(GetProcAddress(feature, "tgwv2_module_observe"));
    return obs_fn != nullptr ? obs_fn(&iface, args.layout, &hook_err) : 0UL;
}

int format_armed_line2(std::array<char, 288>& line2, const ObserveArgs& args, DWORD hooks) {
    const unsigned long entries = args.map_table != nullptr ? static_cast<unsigned long>(args.map_table->count) : 0;
    if (args.mode == RunMode::kCarryover) {
        const unsigned long log_only = args.carryover_layout != nullptr ? args.carryover_layout->log_only : 1UL;
        return _snprintf(line2.data(), line2.size(),
                         "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none table=1 table_err=none "
                         "entries=%lu mode=carryover log_only=%lu hooks=%lu hook_err=none armed=1 shutdown=0\n",
                         entries, log_only, hooks);
    }
    if (args.mode == RunMode::kClientHost) {
        const unsigned long log_only = args.client_host_layout != nullptr ? args.client_host_layout->log_only : 1UL;
        return _snprintf(line2.data(), line2.size(),
                         "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=client_host log_only=%lu "
                         "hooks=%lu hook_err=none armed=1 shutdown=0\n",
                         log_only, hooks);
    }
    if (args.mode == RunMode::kBridge) {
        const unsigned long log_only = args.bridge_layout != nullptr ? args.bridge_layout->log_only : 1UL;
        return _snprintf(line2.data(), line2.size(),
                         "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=bridge log_only=%lu "
                         "hooks=%lu hook_err=none armed=1 shutdown=0\n",
                         log_only, hooks);
    }
    if (args.mode == RunMode::kSwap) {
        return _snprintf(line2.data(), line2.size(),
                         "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none table=1 table_err=none "
                         "entries=%lu mode=swap hooks=%lu hook_err=none armed=1 shutdown=0\n",
                         entries, hooks);
    }
    return _snprintf(line2.data(), line2.size(),
                     "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=observe hooks=%lu "
                     "hook_err=none armed=1 shutdown=0\n",
                     hooks);
}

void write_armed_header(const ObserveArgs& args, DWORD hooks) {
    static_cast<void>(write_flushed(args.log, args.line1, args.line1_len));
    std::array<char, 288> line2{};
    const int size = format_armed_line2(line2, args, hooks);
    if (size > 0 && static_cast<std::size_t>(size) < line2.size()) {
        static_cast<void>(write_flushed(args.log, line2.data(), static_cast<DWORD>(size)));
    }
}

StoreBridgeErr map_store_err(StoreErr err) {
    switch (err) {
    case StoreErr::kOk:
        return StoreBridgeErr::kOk;
    case StoreErr::kNotFound:
        return StoreBridgeErr::kNotFound;
    case StoreErr::kTooLarge:
        return StoreBridgeErr::kTooLarge;
    case StoreErr::kInvalidJson:
        return StoreBridgeErr::kInvalidJson;
    case StoreErr::kNoBaseDir:
    case StoreErr::kReparseRefused:
    case StoreErr::kIoFailed:
        return StoreBridgeErr::kIoError;
    }
    return StoreBridgeErr::kIoError;
}

constexpr unsigned long kWorkshopGameBuild = 17044257UL;

WorkshopConfig make_workshop_cfg(const WorkshopSpec& spec, bool dry_run) {
    return WorkshopConfig{
        .store_dir = spec_store_dir(spec),
        .workshop_root = spec_workshop_root(spec),
        .game_build = kWorkshopGameBuild,
        .loader_abi = kAbi,
        .dry_run = dry_run,
    };
}

StoreBridgeErr copy_buf_to_out(const JsonBuffer& buf, StoreOut* out) {
    if (out == nullptr || out->data == nullptr || buf.len > out->cap) {
        return StoreBridgeErr::kTooLarge;
    }
    if (buf.len > 0U) {
        std::memcpy(out->data, buf.data.data(), buf.len);
    }
    out->length = static_cast<DWORD>(buf.len);
    return StoreBridgeErr::kOk;
}

bool is_test_kit_mode(const HostState& state) {
    return !state.workshop_spec.allow_steam_restart || state.workshop_dry_run || state.workshop_has_marker;
}

template <typename ReadFn> StoreBridgeErr with_store_read(StoreOut* out, const ReadFn& read_fn) {
    if (out == nullptr) {
        return StoreBridgeErr::kUnavailable;
    }
    out->length = 0;
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    StoreBridgeErr res = StoreBridgeErr::kUnavailable;
    if (state.workshop_spec_ok) {
        static JsonBuffer buf{};
        res = read_fn(state, buf);
        if (res == StoreBridgeErr::kOk) {
            res = copy_buf_to_out(buf, out);
        }
    }
    ReleaseSRWLockExclusive(&state.store_lock);
    return res;
}

template <typename WriteFn> StoreBridgeErr with_store_write(const char* json, DWORD length, const WriteFn& write_fn) {
    if (json == nullptr && length != 0UL) {
        return StoreBridgeErr::kInvalidJson;
    }
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    StoreBridgeErr res = StoreBridgeErr::kUnavailable;
    if (state.workshop_spec_ok && !state.workshop_dry_run) {
        res = map_store_err(write_fn(state.workshop_spec, std::string_view(json, length)));
    }
    ReleaseSRWLockExclusive(&state.store_lock);
    return res;
}

StoreBridgeErr host_settings_read(StoreOut* out) {
    return with_store_read(out, [](const HostState& st, JsonBuffer& buf) {
        return map_store_err(read_store_file(spec_store_dir(st.workshop_spec), StoreFile::kModSettings, buf));
    });
}

void store_remains_to_bridge(ScarsBridgeAtomicBlock& block, RemainsConfig cfg) {
    block.shell_fade_bits.store(std::bit_cast<std::uint32_t>(cfg.shell_fade_sec), std::memory_order_release);
    block.body_life_bits.store(std::bit_cast<std::uint32_t>(cfg.body_life_sec), std::memory_order_release);
    block.override_active.store(cfg.active ? 1U : 0U, std::memory_order_release);
}

void sync_scars_active_from_settings_locked(HostState& state, std::string_view view) {
    if (!state.is_client_host || !state.scars_live_switch_allowed.load(std::memory_order_acquire) ||
        state.scars_bridge.armed.load(std::memory_order_acquire) == 0U) {
        return;
    }
    const RemainsSettingLoad parsed = classify_keep_bodies_and_shell_holes_json(view);
    if (parsed.source != SettingLoadSource::kFallback) {
        state.scars_bridge.override_active.store(parsed.keep_bodies_and_shell_holes ? 1U : 0U,
                                                 std::memory_order_release);
    }
}

StoreBridgeErr host_settings_write(const char* json, DWORD length) {
    return with_store_write(json, length, [](const WorkshopSpec& spec, std::string_view view) {
        const StoreErr err = write_mod_settings_preserving_colour_look(spec_store_dir(spec), view);
        if (err == StoreErr::kOk) {
            sync_scars_active_from_settings_locked(host_state(), view);
        }
        return err;
    });
}

StoreBridgeErr host_dll_state_read(StoreOut* out) {
    return with_store_read(out, [](const HostState& st, JsonBuffer& buf) {
        return build_dll_state_json(make_workshop_cfg(st.workshop_spec, true), is_test_kit_mode(st),
                                    st.core_loaded_at_boot, buf, st.core_crash_stopped)
                   ? StoreBridgeErr::kOk
                   : StoreBridgeErr::kTooLarge;
    });
}

StoreBridgeErr host_dll_list_write(const char* json, DWORD length) {
    return with_store_write(json, length, [](const WorkshopSpec& spec, std::string_view view) {
        return write_validated_enabled_dlls(spec_store_dir(spec), view);
    });
}

StoreBridgeErr host_invoke_mod_hook(const ModHookReq* req, StoreOut* out) {
    if (req == nullptr || out == nullptr || out->data == nullptr || out->cap == 0UL || req->mod_id == nullptr ||
        req->hook_name == nullptr) {
        return StoreBridgeErr::kInvalidJson;
    }
    out->length = 0;
    HostState& state = host_state();
    AcquireSRWLockShared(&state.store_lock);
    const bool allow = state.workshop_spec_ok && !state.is_client_host;
    ReleaseSRWLockShared(&state.store_lock);
    if (!allow) {
        return StoreBridgeErr::kUnavailable;
    }
    const WorkshopHookQuery query{
        .mod_id = {req->mod_id, req->mod_len},
        .hook_name = {req->hook_name, req->hook_len},
        .arg = (req->arg != nullptr && req->arg_len > 0UL) ? std::string_view(req->arg, req->arg_len) : "",
    };
    DWORD written = 0;
    if (!invoke_workshop_lua_hook(query, out->data, out->cap, written)) {
        return StoreBridgeErr::kNotFound;
    }
    out->length = written;
    return StoreBridgeErr::kOk;
}

struct FindWindowCtx {
    DWORD pid = 0;
    HWND found = nullptr;
    BOOL(WINAPI* is_visible)(HWND) = nullptr;
    DWORD(WINAPI* get_pid)(HWND, LPDWORD) = nullptr;
};

BOOL CALLBACK find_process_window_cb(HWND hwnd, LPARAM lparam) {
    FindWindowCtx* ctx = nullptr;
    static_assert(sizeof(std::uintptr_t) == sizeof(lparam));
    std::memcpy(static_cast<void*>(&ctx), &lparam, sizeof(std::uintptr_t));
    if (ctx == nullptr || ctx->get_pid == nullptr) {
        return FALSE;
    }
    DWORD win_pid = 0;
    static_cast<void>(ctx->get_pid(hwnd, &win_pid));
    if (win_pid != ctx->pid) {
        return TRUE;
    }
    if (ctx->is_visible != nullptr && ctx->is_visible(hwnd) == 0) {
        return TRUE;
    }
    ctx->found = hwnd;
    return FALSE;
}

HWND find_current_process_window(HMODULE user) {
    using EnumFn = BOOL(WINAPI*)(WNDENUMPROC, LPARAM);
    using IsVisFn = BOOL(WINAPI*)(HWND);
    using GetPidFn = DWORD(WINAPI*)(HWND, LPDWORD);
    auto* enum_win = reinterpret_cast<EnumFn>(GetProcAddress(user, "EnumWindows"));
    auto* is_vis = reinterpret_cast<IsVisFn>(GetProcAddress(user, "IsWindowVisible"));
    auto* get_pid = reinterpret_cast<GetPidFn>(GetProcAddress(user, "GetWindowThreadProcessId"));
    if (enum_win == nullptr || get_pid == nullptr) {
        return nullptr;
    }
    FindWindowCtx ctx{.pid = GetCurrentProcessId(), .found = nullptr, .is_visible = is_vis, .get_pid = get_pid};
    static_cast<void>(enum_win(&find_process_window_cb, reinterpret_cast<LPARAM>(&ctx)));
    return ctx.found;
}

bool launch_steam_rungameid() {
    HMODULE shell = LoadLibraryExW(L"shell32.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (shell == nullptr) {
        return false;
    }
    using ShellExecFn = HINSTANCE(WINAPI*)(HWND, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR, INT);
    auto* exec_fn = reinterpret_cast<ShellExecFn>(GetProcAddress(shell, "ShellExecuteW"));
    bool launched = false;
    if (exec_fn != nullptr) {
        HINSTANCE ret = exec_fn(nullptr, L"open", L"steam://rungameid/2109370", nullptr, nullptr, SW_SHOWNORMAL);
        launched = reinterpret_cast<std::uintptr_t>(ret) > 32U;
    }
    static_cast<void>(FreeLibrary(shell));
    return launched;
}

bool host_request_restart() {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    const bool allow = state.workshop_spec_ok && !is_test_kit_mode(state);
    ReleaseSRWLockExclusive(&state.store_lock);
    if (!allow) {
        return false;
    }
    // Load user32.dll/shell32.dll dynamically so static PE imports stay strictly KERNEL32/NTDLL/ADVAPI32.
    HMODULE user = LoadLibraryExW(L"user32.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (user == nullptr) {
        return false;
    }
    using PostMsgFn = BOOL(WINAPI*)(HWND, UINT, WPARAM, LPARAM);
    auto* post_msg = reinterpret_cast<PostMsgFn>(GetProcAddress(user, "PostMessageW"));
    HWND target = find_current_process_window(user);
    bool ok = false;
    if (target != nullptr && post_msg != nullptr && launch_steam_rungameid()) {
        ok = post_msg(target, WM_CLOSE, 0, 0) != 0;
    }
    static_cast<void>(FreeLibrary(user));
    return ok;
}

bool clear_disabled_store(StoreFile disabled_file, bool& stopped_flag, bool clear_gfx_latch) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    bool ok = false;
    if (state.workshop_spec_ok && !state.workshop_dry_run) {
        const std::wstring_view store_dir = spec_store_dir(state.workshop_spec);
        ok = write_store_json(store_dir, disabled_file, "{}") == StoreErr::kOk;
        if (ok) {
            // Never disarm a live deferred graphics latch while graphics is actively armed on this boot.
            if (clear_gfx_latch && !state.graphics_latch_armed) {
                static_cast<void>(clear_boot_latch(store_dir, StoreFile::kGraphicsBootPending));
            }
            stopped_flag = false;
        }
    }
    ReleaseSRWLockExclusive(&state.store_lock);
    return ok;
}

bool host_reset_core_crash_stop() {
    // Keep core_loaded_at_boot unchanged so UI shows pending_on until the next launch.
    return clear_disabled_store(StoreFile::kClientDisabled, host_state().core_crash_stopped, false);
}

bool host_graphics_crash_stopped() {
    HostState& state = host_state();
    AcquireSRWLockShared(&state.store_lock);
    const bool stopped = state.graphics_crash_stopped;
    ReleaseSRWLockShared(&state.store_lock);
    return stopped;
}

bool host_reset_graphics_crash_stop() {
    return clear_disabled_store(StoreFile::kGraphicsDisabled, host_state().graphics_crash_stopped, true);
}

void host_clear_graphics_latch() {
    HostState& state = host_state();
    if (state.graphics_latch_cleared.exchange(true, std::memory_order_acq_rel)) {
        return;
    }
    AcquireSRWLockExclusive(&state.store_lock);
    if (state.workshop_spec_ok && !state.workshop_dry_run && state.graphics_latch_armed) {
        static_cast<void>(clear_boot_latch(spec_store_dir(state.workshop_spec), StoreFile::kGraphicsBootPending));
        state.graphics_latch_armed = false;
    }
    ReleaseSRWLockExclusive(&state.store_lock);
}

void store_colour_look_to_bridge(GraphicsBridgeAtomicBlock& block, ColourLook look) {
    const std::uint32_t neutral = (look == ColourLook::kNeutralDaylight) ? 1U : 0U;
    block.neutral_tonemap.store(neutral, std::memory_order_release);
    block.light_wb.store(neutral, std::memory_order_release);
    block.af16.store(1U, std::memory_order_release);
    block.master_enabled.store(1U, std::memory_order_release);
}

bool graphics_spec_allows_live_look() {
    static std::array<char, kMaxPluginSpecBytes> buf{};
    DWORD read_n = 0UL;
    if (!read_sibling_spec_bytes("client_graphics.spec", buf, read_n)) {
        return false;
    }
    const std::string_view text{buf.data(), read_n};
    std::string_view log_sv{};
    std::string_view vk_sv{};
    std::string_view cycle_sv{};
    unsigned long log_only = 1UL;
    unsigned long trial_vk = 1UL;
    unsigned long trial_cycle_ms = 1UL;
    if (!find_spec_value({.text = text, .key = "log_only"}, log_sv) ||
        !find_spec_value({.text = text, .key = "trial_toggle_vk"}, vk_sv) ||
        !find_spec_value({.text = text, .key = "trial_cycle_ms"}, cycle_sv)) {
        return false;
    }
    return spec::detail::parse_dec(log_sv, log_only) && spec::detail::parse_hex32(vk_sv, trial_vk) &&
           spec::detail::parse_dec(cycle_sv, trial_cycle_ms) && log_only == 0UL && trial_vk == 0UL &&
           trial_cycle_ms == 0UL;
}

bool host_graphics_live_switch_allowed() {
    return host_state().graphics_live_switch_allowed.load(std::memory_order_acquire);
}

bool dx12_live_non_faulted(const GraphicsBridgeAtomicBlock& blk) {
    return blk.dx12_active.load(std::memory_order_acquire) != 0U && blk.faulted.load(std::memory_order_acquire) == 0U;
}

void emit_host_utc_fmt(bool locked, const char* body, int n, std::size_t cap) {
    if (n > 0 && std::cmp_less(n, cap)) {
        const ObserveHost log_host{.write_log = locked ? &write_log_locked : &host_write_log};
        emit_utc_log_line(log_host, {body, static_cast<std::size_t>(n)});
    }
}

void emit_colour_look_set_event(std::string_view mode_tok, bool ok) {
    std::array<char, 96> body{};
    const int n = _snprintf(body.data(), body.size(), "event=gfx_look_set mode=%.*s ok=%u",
                            static_cast<int>(mode_tok.size()), mode_tok.data(), ok ? 1U : 0U);
    emit_host_utc_fmt(false, body.data(), n, body.size());
}

bool host_set_colour_look(const char* mode, DWORD length) {
    if (mode == nullptr || length == 0UL) {
        return false;
    }
    ColourLook look = ColourLook::kWarm;
    if (!parse_colour_look_token({mode, length}, look)) {
        return false;
    }
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    const bool pre_ok = state.is_client_host && state.workshop_spec_ok && !state.workshop_dry_run &&
                        !state.graphics_crash_stopped &&
                        state.graphics_live_switch_allowed.load(std::memory_order_acquire) &&
                        dx12_live_non_faulted(state.graphics_bridge);
    const bool log_attempt = state.is_client_host && state.graphics_live_switch_allowed.load(std::memory_order_acquire);
    bool ok = false;
    if (pre_ok && write_colour_look(spec_store_dir(state.workshop_spec), look) == StoreErr::kOk &&
        dx12_live_non_faulted(state.graphics_bridge)) {
        store_colour_look_to_bridge(state.graphics_bridge, look);
        ok = true;
    }
    ReleaseSRWLockExclusive(&state.store_lock);
    if (log_attempt) {
        emit_colour_look_set_event(colour_look_token(look), ok);
    }
    return ok;
}

bool host_remains_live_switch_allowed() {
    const HostState& state = host_state();
    return state.is_client_host && state.scars_live_switch_allowed.load(std::memory_order_acquire) &&
           state.scars_bridge.armed.load(std::memory_order_acquire) != 0U;
}

void emit_remains_set_event(bool keep, bool ok) {
    std::array<char, 96> body{};
    const int n =
        _snprintf(body.data(), body.size(), "event=scars_remains_set keep=%u ok=%u", keep ? 1U : 0U, ok ? 1U : 0U);
    emit_host_utc_fmt(false, body.data(), n, body.size());
}

bool host_set_keep_bodies_and_shell_holes(bool keep) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    const bool pre_ok = state.is_client_host && state.workshop_spec_ok && !state.workshop_dry_run &&
                        state.scars_live_switch_allowed.load(std::memory_order_acquire) &&
                        state.scars_bridge.armed.load(std::memory_order_acquire) != 0U;
    const bool log_attempt = state.is_client_host && state.scars_live_switch_allowed.load(std::memory_order_acquire);
    bool ok = false;
    if (pre_ok && write_keep_bodies_and_shell_holes(spec_store_dir(state.workshop_spec), keep) == StoreErr::kOk) {
        state.scars_bridge.override_active.store(keep ? 1U : 0U, std::memory_order_release);
        ok = true;
    }
    ReleaseSRWLockExclusive(&state.store_lock);
    if (log_attempt) {
        emit_remains_set_event(keep, ok);
    }
    return ok;
}

bool host_set_remains_lifetime(RemainsConfig cfg) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    bool ok = false;
    if (state.is_client_host && state.scars_live_switch_allowed.load(std::memory_order_acquire) &&
        state.scars_bridge.armed.load(std::memory_order_acquire) != 0U) {
        if (cfg.active) {
            if (std::isfinite(cfg.shell_fade_sec) && cfg.shell_fade_sec >= 0.0F &&
                cfg.shell_fade_sec <= kMaxRemainsLifetimeSec && std::isfinite(cfg.body_life_sec) &&
                cfg.body_life_sec >= kMinBodyLifetimeSec && cfg.body_life_sec <= kMaxRemainsLifetimeSec) {
                store_remains_to_bridge(state.scars_bridge, cfg);
                ok = true;
            }
        } else {
            state.scars_bridge.override_active.store(0U, std::memory_order_release);
            ok = true;
        }
    }
    ReleaseSRWLockExclusive(&state.store_lock);
    return ok;
}

bool host_read_keep_bodies_and_shell_holes() {
    HostState& state = host_state();
    AcquireSRWLockShared(&state.store_lock);
    bool keep = false;
    if (state.workshop_spec_ok && !state.workshop_dry_run) {
        keep = load_keep_bodies_and_shell_holes_with_source(spec_store_dir(state.workshop_spec))
                   .keep_bodies_and_shell_holes;
    }
    ReleaseSRWLockShared(&state.store_lock);
    return keep;
}

const WorkshopBridgeOps* workshop_bridge_ops() {
    static constexpr WorkshopBridgeOps kOps{
        .abi = kAbi,
        .size = sizeof(WorkshopBridgeOps),
        .settings_read = &host_settings_read,
        .settings_write = &host_settings_write,
        .dll_state_read = &host_dll_state_read,
        .dll_list_write = &host_dll_list_write,
        .request_restart = &host_request_restart,
        .reset_core_crash_stop = &host_reset_core_crash_stop,
        .invoke_mod_hook = &host_invoke_mod_hook,
        .graphics_crash_stopped = &host_graphics_crash_stopped,
        .reset_graphics_crash_stop = &host_reset_graphics_crash_stop,
        .graphics_live_switch_allowed = &host_graphics_live_switch_allowed,
        .set_colour_look = &host_set_colour_look,
        .remains_live_switch_allowed = &host_remains_live_switch_allowed,
        .set_keep_bodies_and_shell_holes = &host_set_keep_bodies_and_shell_holes,
        .set_remains_lifetime = &host_set_remains_lifetime,
        .read_keep_bodies_and_shell_holes = &host_read_keep_bodies_and_shell_holes,
    };
    return &kOps;
}

struct ObserveClientFlags {
    bool client_only = false;
    bool with_graphics_bridge = false;
    bool with_scars_bridge = false;
};

ObserveHost build_observe_host(const unsigned char* base, DWORD image_size, const CarryoverOps* ext,
                               ObserveClientFlags flags = {}, const AiHooksOps* ai_ext = nullptr) {
    HostState& state = host_state();
    return {
        .abi = kAbi,
        .size = sizeof(ObserveHost),
        .revision = kGit,
        .image_base = base,
        .image_size = image_size,
        .install_hook = &host_install_hook,
        .write_log = &host_write_log,
        .kv_set = &host_kv_set,
        .kv_get = &host_kv_get,
        .kv_del = &host_kv_del,
        .kv_clear = &host_kv_clear,
        .ext = flags.client_only ? nullptr : ext,
        .workshop_ext = state.workshop_spec_ok ? workshop_bridge_ops() : nullptr,
        .client_only = flags.client_only,
        .graphics_bridge = (flags.client_only && flags.with_graphics_bridge) ? &state.graphics_bridge : nullptr,
        .scars_bridge = (flags.client_only && flags.with_scars_bridge) ? &state.scars_bridge : nullptr,
        .ai_ext = flags.client_only ? nullptr : ai_ext,
    };
}

bool module_abi_ok(HMODULE mod) {
    auto* query = reinterpret_cast<ModuleQuery>(GetProcAddress(mod, "tgwv2_module_get_info"));
    return query != nullptr && query(kAbi, kGit) == kAbi;
}

ObserveResult fail_pair(HMODULE df, HMODULE br, ObserveResult result) {
    const bool br_ok = br == nullptr || FreeLibrary(br) != 0;
    const bool df_ok = df == nullptr || FreeLibrary(df) != 0;
    result.released = (br_ok && df_ok) ? 1UL : 0UL;
    return result;
}

bool preflight_api_list(const unsigned char* base, DWORD image_size, const bridge_spec::ApiSpec* list,
                        std::size_t count) {
    for (std::size_t i = 0; i < count; ++i) {
        if (!verify_code_prologue(base, image_size, list[i].rva, list[i].prologue.data(), list[i].prologue_len)) {
            return false;
        }
    }
    return true;
}

bool preflight_hook_spec(const unsigned char* base, DWORD image_size, const bridge_spec::HookSpec& h) {
    return verify_code_prologue(base, image_size, h.rva, h.prologue.data(), h.prologue_len);
}

bool preflight_carryover_specs(const unsigned char* base, DWORD image_size, const ObserveArgs& args,
                               HookErr& hook_err) {
    if (args.layout == nullptr || args.bridge_layout == nullptr || args.carryover_layout == nullptr ||
        args.map_table == nullptr || args.map_table->count == 0U) {
        hook_err = HookErr::kBounds;
        return false;
    }
    const auto& cs = *args.carryover_layout;
    const auto& s2 = *args.layout;
    const auto& bs = *args.bridge_layout;
    if (!preflight_api_list(base, image_size, cs.helpers.data(), cs.helpers.size()) ||
        !preflight_api_list(base, image_size, bs.apis.data(), bs.apis.size())) {
        hook_err = HookErr::kApiPrologue;
        return false;
    }
    if (!verify_code_prologue(base, image_size, s2.find_inst_rva, s2.find_inst_prologue.data(),
                              s2.find_inst_prologue_len)) {
        hook_err = HookErr::kFindFnPrologue;
        return false;
    }
    const bool hooks_ok =
        preflight_hook_spec(base, image_size, cs.recreate_state) &&
        preflight_hook_spec(base, image_size, cs.cache_data) && preflight_hook_spec(base, image_size, cs.load_save) &&
        preflight_hook_spec(base, image_size, cs.sell_structure) &&
        preflight_hook_spec(base, image_size, cs.upgrade_structure) &&
        preflight_hook_spec(base, image_size, cs.validate_place) &&
        (!cs.has_remains_lifetime || preflight_hook_spec(base, image_size, cs.remains_lifetime)) &&
        verify_code_prologue(base, image_size, s2.hook_rva, s2.prologue.data(), s2.prologue_len) &&
        preflight_hook_spec(base, image_size, bs.call_global) && preflight_hook_spec(base, image_size, bs.lua_close);
    if (!hooks_ok) {
        hook_err = HookErr::kPrologueMismatch;
        return false;
    }
    return true;
}

DWORD arm_optional_ai_hooks(HMODULE df, const ObserveHost& base_iface, HostState& state, const ObserveArgs& args) {
    if (args.ai_hooks_layout == nullptr) {
        return 0UL;
    }
    auto* ai_fn = reinterpret_cast<ModuleAiHooks>(GetProcAddress(df, "tgwv2_module_ai_hooks"));
    if (ai_fn == nullptr) {
        state.ai_hooks_err = HookErr::kBounds;
        return 0UL;
    }
    const DWORD hooks_before_ai = state.hook_count;
    HookErr ai_err = HookErr::kSkipped;
    const DWORD h_ai = ai_fn(&base_iface, args.ai_hooks_layout, &state.ai_hooks_ops, &ai_err);
    const DWORD ai_installed = state.hook_count - hooks_before_ai;
    state.ai_hooks_err = ai_err;
    if (h_ai != 0UL) {
        state.ai_hooks_armed = true;
        state.ai_hooks_count = h_ai;
        return h_ai;
    }
    state.ai_hooks_partial = ai_installed;
    return ai_installed;
}

void log_optional_ai_hooks_status(const HostState& state, const ObserveArgs& args) {
    if (args.mode != RunMode::kCarryover) {
        return;
    }
    if (state.ai_hooks_armed && args.ai_hooks_layout != nullptr) {
        std::array<char, 128> body{};
        const int n = _snprintf(body.data(), body.size(), "event=ai_hooks_armed hooks=%lu log_only=%lu",
                                state.ai_hooks_count, args.ai_hooks_layout->log_only);
        emit_host_utc_fmt(true, body.data(), n, body.size());
        return;
    }
    if (!args.ai_hooks_spec_present) {
        return;
    }
    std::array<char, 160> body{};
    const bool is_spec_err = args.ai_hooks_spec_err != SpecErr::kNone;
    const char* kind = is_spec_err ? "spec" : "hook";
    const char* reason = is_spec_err ? spec_err_name(args.ai_hooks_spec_err) : hook_err_name(state.ai_hooks_err);
    const int n = _snprintf(body.data(), body.size(), "event=ai_hooks_disarmed reason=%s_%s hooks=%lu", kind, reason,
                            state.ai_hooks_partial);
    emit_host_utc_fmt(true, body.data(), n, body.size());
}

DWORD arm_carryover_chain(HMODULE df, HMODULE br, HostState& state, const ObserveArgs& args, HookErr& hook_err) {
    if (!preflight_carryover_specs(state.image_base, state.image_size, args, hook_err)) {
        return 0UL;
    }
    const ObserveHost base_iface = build_observe_host(state.image_base, state.image_size, nullptr);
    auto* swap_fn = reinterpret_cast<ModuleSwap>(GetProcAddress(df, "tgwv2_module_swap"));
    auto* carry_fn = reinterpret_cast<ModuleCarryover>(GetProcAddress(df, "tgwv2_module_carryover"));
    auto* bridge_fn = reinterpret_cast<ModuleBridge>(GetProcAddress(br, "tgwv2_module_bridge"));
    if (swap_fn == nullptr || carry_fn == nullptr || bridge_fn == nullptr) {
        hook_err = HookErr::kBounds;
        return 0UL;
    }
    state.carryover_ops = {};
    state.ai_hooks_ops = {};
    state.ai_hooks_armed = false;
    state.ai_hooks_count = 0UL;
    state.ai_hooks_partial = 0UL;
    state.ai_hooks_err = HookErr::kSkipped;
    const DWORD h_carry = carry_fn(&base_iface, args.carryover_layout, &state.carryover_ops, &hook_err);
    if (h_carry == 0UL) {
        return 0UL;
    }
    const DWORD h_swap = swap_fn(&base_iface, args.layout, args.map_table, &hook_err);
    if (h_swap == 0UL) {
        return 0UL;
    }
    const DWORD h_ai = arm_optional_ai_hooks(df, base_iface, state, args);
    const ObserveHost ext_iface = build_observe_host(state.image_base, state.image_size, &state.carryover_ops, {},
                                                     state.ai_hooks_armed ? &state.ai_hooks_ops : nullptr);
    const DWORD h_bridge = bridge_fn(&ext_iface, args.bridge_layout, &hook_err);
    if (h_bridge == 0UL) {
        return 0UL;
    }
    return h_carry + h_swap + h_ai + h_bridge;
}

ObserveResult run_arm_locked(HMODULE primary, HMODULE secondary, const ObserveArgs& args, const unsigned char* base,
                             DWORD image_size) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.lock);
    state.log = args.log;
    state.image_base = base;
    state.image_size = image_size;
    const DWORD hooks_before = state.hook_count;
    HookErr hook_err = HookErr::kSkipped;
    DWORD hooked = 0UL;
    if (args.mode == RunMode::kCarryover) {
        hooked = arm_carryover_chain(primary, secondary, state, args, hook_err);
    } else {
        const ObserveHost iface = build_observe_host(base, image_size, nullptr);
        hooked = invoke_module_arm(primary, iface, args, hook_err);
    }
    if (hooked == 0UL) {
        const DWORD installed = state.hook_count - hooks_before;
        state.log = INVALID_HANDLE_VALUE;
        ReleaseSRWLockExclusive(&state.lock);
        const ObserveResult err_res{
            .module = 1,
            .module_abi = kAbi,
            .spec_ok = 1,
            .spec_err = SpecErr::kNone,
            .hooks = installed,
            .hook_err = hook_err,
        };
        return installed != 0UL ? err_res : fail_pair(primary, secondary, err_res);
    }
    write_armed_header(args, hooked);
    log_optional_ai_hooks_status(state, args);
    ReleaseSRWLockExclusive(&state.lock);
    return {
        .module = 1,
        .module_abi = kAbi,
        .spec_ok = 1,
        .spec_err = SpecErr::kNone,
        .hooks = hooked,
        .hook_err = HookErr::kNone,
        .armed = 1,
        .released = 0,
    };
}

ObserveResult arm_carryover_modules(const ObserveArgs& args, const unsigned char* base, DWORD image_size) {
    HMODULE df = load_feature_module(L"TGWV2_DeepFront.dll");
    if (df == nullptr) {
        return {.module = 0, .module_abi = 0, .spec_ok = 1, .spec_err = SpecErr::kNone};
    }
    HMODULE br = load_feature_module(L"TGWV2_LuaBridge.dll");
    if (br == nullptr) {
        return fail_pair(df, nullptr, {.module = 0, .module_abi = 0, .spec_ok = 1, .spec_err = SpecErr::kNone});
    }
    if (!module_abi_ok(df) || !module_abi_ok(br)) {
        return fail_pair(df, br, {.module = 1, .module_abi = 0, .spec_ok = 1, .spec_err = SpecErr::kNone});
    }
    return run_arm_locked(df, br, args, base, image_size);
}

ObserveResult arm_loaded_module(HMODULE feature, const ObserveArgs& args, const unsigned char* base, DWORD image_size) {
    if (!module_abi_ok(feature)) {
        return fail_observe(feature, {.module = 1, .module_abi = 0, .spec_ok = 1, .spec_err = SpecErr::kNone});
    }
    return run_arm_locked(feature, nullptr, args, base, image_size);
}

struct ClientSlotRecord {
    const char* name = "";
    unsigned long enabled = 0;
    unsigned long armed = 0;
    DWORD hooks = 0;
    const char* reason = "disabled";
    HMODULE module = nullptr;
};

struct ClientPluginDesc {
    const char* name = "";
    std::wstring_view dll_leaf;
    std::wstring_view spec_leaf;
    bool enabled = false;
};

struct ClientDisabledSet {
    bool bridge = false;
    bool held_ground = false;
    bool scars = false;
};

struct ClientArmContext {
    HostState* state = nullptr;
    const ObserveArgs* args = nullptr;
    ClientDisabledSet disabled{};
    bool graphics_disabled = false;
    bool use_latch = false;
};

class ClientLatchGuard {
  public:
    ClientLatchGuard() = default;
    ClientLatchGuard(const ClientLatchGuard&) = delete;
    ClientLatchGuard& operator=(const ClientLatchGuard&) = delete;
    ClientLatchGuard(ClientLatchGuard&&) = delete;
    ClientLatchGuard& operator=(ClientLatchGuard&&) = delete;
    ~ClientLatchGuard() noexcept {
        if (active_) {
            static_cast<void>(clear_boot_latch(store_dir_, StoreFile::kClientBootPending));
        }
    }

    bool engage(const ClientArmContext& ctx, std::string_view slot_name) {
        if (!ctx.use_latch) {
            return true;
        }
        store_dir_ = spec_store_dir(ctx.state->workshop_spec);
        if (arm_boot_latch(store_dir_, slot_name, "client", StoreFile::kClientBootPending) != StoreErr::kOk) {
            return false;
        }
        active_ = true;
        return true;
    }

  private:
    std::wstring_view store_dir_;
    bool active_ = false;
};

void mark_client_disabled(ClientDisabledSet& set, std::string_view name) {
    if (name == "bridge") {
        set.bridge = true;
    } else if (name == "held_ground") {
        set.held_ground = true;
    } else if (name == "scars") {
        set.scars = true;
    } else {
        set.bridge = true;
        set.held_ground = true;
        set.scars = true;
    }
}

bool is_client_slot_disabled(const ClientDisabledSet& set, std::string_view name) {
    if (name == "bridge") {
        return set.bridge;
    }
    if (name == "held_ground") {
        return set.held_ground;
    }
    if (name == "scars") {
        return set.scars;
    }
    return true;
}

ClientDisabledSet read_client_disabled_set(std::wstring_view store_dir) {
    ClientDisabledSet out{};
    static JsonBuffer buf{};
    const StoreErr err = read_store_file(store_dir, StoreFile::kClientDisabled, buf);
    if (err == StoreErr::kNotFound) {
        return out;
    }
    const std::string_view text = buf_view(buf);
    if (err != StoreErr::kOk || !is_valid_json_object(text)) {
        return {.bridge = true, .held_ground = true, .scars = true};
    }
    std::string_view val{};
    out.bridge = json_object_find_value(text, "bridge", val) && val == "true";
    out.held_ground = json_object_find_value(text, "held_ground", val) && val == "true";
    out.scars = json_object_find_value(text, "scars", val) && val == "true";
    return out;
}

void persist_client_disabled_set(std::wstring_view store_dir, const ClientDisabledSet& set) {
    std::array<char, 128> json{};
    const int n =
        _snprintf(json.data(), json.size(), R"({"bridge":%s,"held_ground":%s,"scars":%s})",
                  set.bridge ? "true" : "false", set.held_ground ? "true" : "false", set.scars ? "true" : "false");
    if (n > 0 && std::cmp_less(n, json.size())) {
        static_cast<void>(
            write_store_json(store_dir, StoreFile::kClientDisabled, {json.data(), static_cast<std::size_t>(n)}));
    }
}

ClientDisabledSet load_and_recover_client_disabled(const HostState& state, bool use_latch) {
    if (!state.workshop_spec_ok) {
        return {};
    }
    const std::wstring_view store_dir = spec_store_dir(state.workshop_spec);
    ClientDisabledSet disabled = read_client_disabled_set(store_dir);
    PendingBoot stale{};
    if (use_latch) {
        if (recover_stale_boot_latch(store_dir, stale, StoreFile::kClientBootPending)) {
            mark_client_disabled(disabled, token_view(stale.mod_id));
            persist_client_disabled_set(store_dir, disabled);
        }
    } else if (peek_stale_boot_latch(store_dir, stale, StoreFile::kClientBootPending)) {
        mark_client_disabled(disabled, token_view(stale.mod_id));
    }
    return disabled;
}

bool read_graphics_disabled_flag(std::wstring_view store_dir) {
    static JsonBuffer buf{};
    const StoreErr err = read_store_file(store_dir, StoreFile::kGraphicsDisabled, buf);
    if (err == StoreErr::kNotFound) {
        return false;
    }
    const std::string_view text = buf_view(buf);
    if (err != StoreErr::kOk || !is_valid_json_object(text)) {
        return true;
    }
    std::string_view val{};
    return json_object_find_value(text, "graphics", val) && val == "true";
}

bool load_and_recover_graphics_disabled(const HostState& state, bool use_latch) {
    if (!state.workshop_spec_ok) {
        return false;
    }
    const std::wstring_view store_dir = spec_store_dir(state.workshop_spec);
    bool disabled = read_graphics_disabled_flag(store_dir);
    PendingBoot stale{};
    if (use_latch) {
        if (recover_stale_boot_latch(store_dir, stale, StoreFile::kGraphicsBootPending)) {
            disabled = true;
            static_cast<void>(write_store_json(store_dir, StoreFile::kGraphicsDisabled, R"({"graphics":true})"));
        }
    } else if (peek_stale_boot_latch(store_dir, stale, StoreFile::kGraphicsBootPending)) {
        disabled = true;
    }
    return disabled;
}

enum class ClientSlotKind : std::uint8_t {
    kGeneric = 0,
    kScars = 1,
    kGraphics = 2,
};

ClientHostApi build_client_host_api(HostState& state, bool dry_run, ClientSlotKind slot = ClientSlotKind::kGeneric) {
    const bool for_graphics = (slot == ClientSlotKind::kGraphics);
    const bool for_scars = (slot == ClientSlotKind::kScars);
    return {
        .abi = kClientHostAbi,
        .size = sizeof(ClientHostApi),
        .revision = kGit,
        .image_base = state.image_base,
        .image_size = state.image_size,
        .is_dry_run = dry_run,
        .write_log = &host_write_log,
        .install_hook = &host_install_hook,
        .verify_prologue = &host_verify_prologue,
        .read_spec_key = &host_read_spec_key,
        .workshop_ext = nullptr,
        .graphics_bridge = for_graphics ? &state.graphics_bridge : nullptr,
        .clear_graphics_latch = for_graphics ? &host_clear_graphics_latch : nullptr,
        .scars_bridge = for_scars ? &state.scars_bridge : nullptr,
    };
}

struct ClientSlotArmOutcome {
    HMODULE mod = nullptr;
    DWORD hooks_before = 0;
    DWORD hooks = 0;
    HookErr mod_err = HookErr::kSkipped;
    bool map_skipped_to_abi = false;
};

void finalize_client_slot_arm(const HostState& state, const ClientSlotArmOutcome& out, ClientSlotRecord& rec,
                              HookErr& last_err) {
    if (out.hooks == 0UL) {
        if (state.hook_count == out.hooks_before) {
            static_cast<void>(FreeLibrary(out.mod));
        }
        rec.reason =
            (out.map_skipped_to_abi && out.mod_err == HookErr::kSkipped) ? "abi_mismatch" : hook_err_name(out.mod_err);
        last_err = out.mod_err;
        return;
    }
    rec.armed = 1UL;
    rec.hooks = out.hooks;
    rec.reason = "ok";
    rec.module = out.mod;
}

bool preflight_client_bridge_slot(const ClientArmContext& ctx, ClientSlotRecord& rec) {
    rec.name = "bridge";
    const auto& ch = *ctx.args->client_host_layout;
    rec.enabled = ch.enable_bridge;
    if (ch.enable_bridge == 0UL) {
        rec.reason = "disabled";
        return false;
    }
    if (ctx.disabled.bridge) {
        rec.reason = "crashed_auto_disabled";
        return false;
    }
    if (ctx.args->bridge_layout == nullptr) {
        rec.reason = ctx.args->client_bridge_spec_err == SpecErr::kOpen
                         ? "spec_absent"
                         : spec_err_name(ctx.args->client_bridge_spec_err);
        return false;
    }
    if (ctx.args->bridge_layout->image_size != ctx.state->image_size ||
        ctx.args->bridge_layout->log_only != ch.log_only) {
        rec.reason = "spec_mismatch";
        return false;
    }
    return true;
}

void arm_client_bridge_slot(const ClientArmContext& ctx, ClientSlotRecord& rec, HookErr& last_err) {
    if (!preflight_client_bridge_slot(ctx, rec)) {
        return;
    }
    ClientLatchGuard latch{};
    if (!latch.engage(ctx, "bridge")) {
        rec.reason = "latch_error";
        return;
    }
    HMODULE br = load_feature_module(L"TGWV2_LuaBridge.dll");
    if (br == nullptr) {
        rec.reason = "module_missing";
        return;
    }
    auto* bridge_fn = reinterpret_cast<ModuleBridge>(GetProcAddress(br, "tgwv2_module_bridge"));
    if (!module_abi_ok(br) || bridge_fn == nullptr) {
        static_cast<void>(FreeLibrary(br));
        rec.reason = "abi_mismatch";
        return;
    }
    const DWORD hooks_before = ctx.state->hook_count;
    const ObserveClientFlags flags{
        .client_only = true,
        .with_graphics_bridge = ctx.args->client_host_layout->enable_graphics != 0UL,
        .with_scars_bridge = ctx.args->client_host_layout->enable_scars != 0UL,
    };
    const ObserveHost iface = build_observe_host(ctx.state->image_base, ctx.state->image_size, nullptr, flags);
    HookErr mod_err = HookErr::kSkipped;
    const DWORD hooks = bridge_fn(&iface, ctx.args->bridge_layout, &mod_err);
    finalize_client_slot_arm(*ctx.state,
                             {
                                 .mod = br,
                                 .hooks_before = hooks_before,
                                 .hooks = hooks,
                                 .mod_err = mod_err,
                                 .map_skipped_to_abi = true,
                             },
                             rec, last_err);
}

bool preflight_client_plugin_slot(const ClientArmContext& ctx, const ClientPluginDesc& desc, ClientSlotRecord& rec) {
    rec.name = desc.name;
    rec.enabled = desc.enabled ? 1UL : 0UL;
    if (!desc.enabled) {
        rec.reason = "disabled";
        return false;
    }
    if (is_client_slot_disabled(ctx.disabled, desc.name)) {
        rec.reason = "crashed_auto_disabled";
        return false;
    }
    if (!sibling_spec_exists(desc.spec_leaf)) {
        rec.reason = "spec_absent";
        return false;
    }
    return true;
}

struct ClientPluginInvoke {
    HMODULE mod = nullptr;
    ClientSlotKind slot = ClientSlotKind::kGeneric;
};

void invoke_client_plugin_module(const ClientArmContext& ctx, ClientPluginInvoke req, ClientSlotRecord& rec,
                                 HookErr& last_err) {
    auto* info_fn = reinterpret_cast<ClientModuleInfo>(GetProcAddress(req.mod, "tgwv2_client_module_info"));
    auto* arm_fn = reinterpret_cast<ClientModuleArm>(GetProcAddress(req.mod, "tgwv2_client_module_arm"));
    if (info_fn == nullptr || arm_fn == nullptr || info_fn(kClientHostAbi, kGit) != kClientHostAbi) {
        static_cast<void>(FreeLibrary(req.mod));
        rec.reason = "abi_mismatch";
        return;
    }
    const DWORD hooks_before = ctx.state->hook_count;
    const ClientHostApi api =
        build_client_host_api(*ctx.state, ctx.args->client_host_layout->log_only != 0UL, req.slot);
    HookErr mod_err = HookErr::kSkipped;
    const DWORD hooks = arm_fn(&api, &mod_err);
    finalize_client_slot_arm(*ctx.state,
                             {
                                 .mod = req.mod,
                                 .hooks_before = hooks_before,
                                 .hooks = hooks,
                                 .mod_err = mod_err,
                                 .map_skipped_to_abi = false,
                             },
                             rec, last_err);
}

void arm_client_plugin_slot(const ClientArmContext& ctx, const ClientPluginDesc& desc, ClientSlotRecord& rec,
                            HookErr& last_err) {
    if (!preflight_client_plugin_slot(ctx, desc, rec)) {
        return;
    }
    ClientLatchGuard latch{};
    if (!latch.engage(ctx, desc.name)) {
        rec.reason = "latch_error";
        return;
    }
    HMODULE mod = load_feature_module(desc.dll_leaf);
    if (mod == nullptr) {
        rec.reason = "module_missing";
        return;
    }
    const ClientSlotKind slot =
        std::string_view(desc.name) == "scars" ? ClientSlotKind::kScars : ClientSlotKind::kGeneric;
    invoke_client_plugin_module(ctx, {.mod = mod, .slot = slot}, rec, last_err);
}

bool can_enable_live_colour_look(const ClientArmContext& ctx) {
    const bool host_live = ctx.args->client_host_layout->log_only == 0UL && ctx.state->workshop_spec_ok &&
                           !ctx.state->workshop_dry_run && !ctx.graphics_disabled;
    return host_live && graphics_spec_allows_live_look();
}

struct SeedRecord {
    bool seeded = false;
    ColourLookLoad info{};
};

ColourLookLoad seed_live_colour_look_from_store(HostState& state) {
    AcquireSRWLockExclusive(&state.store_lock);
    const ColourLookLoad loaded = load_colour_look_with_source(spec_store_dir(state.workshop_spec));
    store_colour_look_to_bridge(state.graphics_bridge, loaded.look);
    state.graphics_live_switch_allowed.store(true, std::memory_order_release);
    ReleaseSRWLockExclusive(&state.store_lock);
    return loaded;
}

void emit_colour_look_seed_locked(const SeedRecord& seed) {
    if (!seed.seeded) {
        return;
    }
    const std::string_view src = setting_load_source_token(seed.info.source);
    const std::string_view tok = colour_look_token(seed.info.look);
    std::array<char, 128> body{};
    const int n = _snprintf(body.data(), body.size(), "event=gfx_look_seed source=%.*s look=%.*s",
                            static_cast<int>(src.size()), src.data(), static_cast<int>(tok.size()), tok.data());
    emit_host_utc_fmt(true, body.data(), n, body.size());
}

struct RemainsSeedRecord {
    bool seeded = false;
    RemainsSettingLoad info{};
};

RemainsSeedRecord seed_scars_remains_before_arm(const ClientArmContext& ctx) {
    RemainsSeedRecord out{};
    if (ctx.args->client_host_layout->log_only != 0UL) {
        return out;
    }
    HostState& state = *ctx.state;
    AcquireSRWLockExclusive(&state.store_lock);
    if (state.workshop_spec_ok && !state.workshop_dry_run) {
        out.info = load_keep_bodies_and_shell_holes_with_source(spec_store_dir(state.workshop_spec));
        store_remains_to_bridge(state.scars_bridge, {.active = out.info.keep_bodies_and_shell_holes});
        out.seeded = true;
    } else {
        store_remains_to_bridge(state.scars_bridge, {.active = true});
    }
    ReleaseSRWLockExclusive(&state.store_lock);
    return out;
}

void emit_remains_seed_locked(const RemainsSeedRecord& seed) {
    if (!seed.seeded) {
        return;
    }
    const std::string_view src = setting_load_source_token(seed.info.source);
    std::array<char, 128> body{};
    const int n = _snprintf(body.data(), body.size(), "event=scars_remains_seed source=%.*s keep=%u",
                            static_cast<int>(src.size()), src.data(), seed.info.keep_bodies_and_shell_holes ? 1U : 0U);
    emit_host_utc_fmt(true, body.data(), n, body.size());
}

void arm_client_graphics_slot(const ClientArmContext& ctx, ClientSlotRecord& rec, HookErr& last_err,
                              SeedRecord& seed_out) {
    rec.name = "graphics";
    rec.enabled = 1UL;
    if (ctx.graphics_disabled) {
        rec.reason = "crashed_auto_disabled";
        return;
    }
    if (!sibling_spec_exists(L"client_graphics.spec")) {
        rec.reason = "spec_absent";
        return;
    }
    if (ctx.use_latch) {
        AcquireSRWLockExclusive(&ctx.state->store_lock);
        const std::wstring_view store_dir = spec_store_dir(ctx.state->workshop_spec);
        const bool latch_ok =
            arm_boot_latch(store_dir, "graphics", "client", StoreFile::kGraphicsBootPending) == StoreErr::kOk;
        if (latch_ok) {
            ctx.state->graphics_latch_armed = true;
            ctx.state->graphics_latch_cleared.store(false, std::memory_order_release);
        }
        ReleaseSRWLockExclusive(&ctx.state->store_lock);
        if (!latch_ok) {
            rec.reason = "latch_error";
            return;
        }
    }
    const DWORD hooks_before = ctx.state->hook_count;
    HMODULE mod = load_feature_module(L"TGWV2_ClientGraphics.dll");
    if (mod == nullptr) {
        host_clear_graphics_latch();
        rec.reason = "module_missing";
        return;
    }
    const bool can_live_look = can_enable_live_colour_look(ctx);
    invoke_client_plugin_module(ctx, {.mod = mod, .slot = ClientSlotKind::kGraphics}, rec, last_err);
    if (rec.armed == 1UL && can_live_look) {
        seed_out = {.seeded = true, .info = seed_live_colour_look_from_store(*ctx.state)};
    }
    // Clear the deferred graphics latch only on a clean arm refusal with zero partial hooks installed.
    if (rec.armed == 0UL && ctx.state->hook_count == hooks_before) {
        host_clear_graphics_latch();
    }
}

int format_client_slot_body(std::array<char, 192>& body, const ClientSlotRecord& rec) {
    return _snprintf(body.data(), body.size(), "event=client_module name=%s enabled=%lu armed=%lu hooks=%lu reason=%s",
                     rec.name, rec.enabled, rec.armed, rec.hooks, rec.reason);
}

void emit_client_module_records_locked(const std::array<ClientSlotRecord, 4>& slots, std::size_t count) {
    const ObserveHost log_host{.write_log = &write_log_locked};
    for (std::size_t i = 0; i < count; ++i) {
        std::array<char, 192> body{};
        const int n = format_client_slot_body(body, slots[i]);
        if (n > 0 && std::cmp_less(n, body.size())) {
            emit_utc_log_line(log_host, {body.data(), static_cast<std::size_t>(n)});
        }
    }
}

void capture_disarmed_client_records(const ObserveArgs& args, const std::array<ClientSlotRecord, 4>& slots,
                                     std::size_t count) {
    if (args.disarmed_diag == nullptr || args.disarmed_diag_len == nullptr || args.disarmed_diag_cap == 0UL) {
        return;
    }
    DWORD pos = 0UL;
    for (std::size_t i = 0; i < count; ++i) {
        std::array<char, 192> body{};
        const int n = format_client_slot_body(body, slots[i]);
        if (n <= 0 || !std::cmp_less(n, body.size())) {
            continue;
        }
        std::array<char, 768> line{};
        const std::size_t len = format_utc_log_line(line, {body.data(), static_cast<std::size_t>(n)});
        if (len == 0U || len > args.disarmed_diag_cap - pos) {
            break;
        }
        std::memcpy(args.disarmed_diag + pos, line.data(), len);
        pos += static_cast<DWORD>(len);
    }
    *args.disarmed_diag_len = pos;
}

void set_client_arming_active(HostState& state, bool active) {
    AcquireSRWLockExclusive(&state.spec_read_lock);
    state.client_arming_active = active;
    ReleaseSRWLockExclusive(&state.spec_read_lock);
}

ObserveResult build_disarmed_client_result(const ObserveArgs& args, DWORD installed, HookErr last_err) {
    const bool bridge_spec_bad =
        args.client_host_layout->enable_bridge != 0UL && args.client_bridge_spec_err != SpecErr::kNone;
    return {
        .module = 0,
        .module_abi = 0,
        .spec_ok = bridge_spec_bad ? 0UL : 1UL,
        .spec_err = bridge_spec_bad ? args.client_bridge_spec_err : SpecErr::kNone,
        .hooks = installed,
        .hook_err = last_err,
        .armed = 0,
        .released = installed == 0UL ? 1UL : 0UL,
    };
}

void arm_client_scars_slot(const ClientArmContext& ctx, ClientSlotRecord& rec, HookErr& last_err,
                           RemainsSeedRecord& seed_out) {
    const ClientPluginDesc scars_desc{
        .name = "scars",
        .dll_leaf = L"TGWV2_ClientScars.dll",
        .spec_leaf = L"client_scars.spec",
        .enabled = ctx.args->client_host_layout->enable_scars != 0UL,
    };
    if (scars_desc.enabled && !ctx.disabled.scars) {
        seed_out = seed_scars_remains_before_arm(ctx);
    }
    arm_client_plugin_slot(ctx, scars_desc, rec, last_err);
    if (rec.armed == 1UL && ctx.args->client_host_layout->log_only == 0UL) {
        ctx.state->scars_live_switch_allowed.store(true, std::memory_order_release);
    } else {
        seed_out = {};
        ctx.state->scars_bridge.override_active.store(0U, std::memory_order_release);
    }
}

ObserveResult arm_client_host(const ObserveArgs& args, const unsigned char* base, DWORD image_size) {
    if (args.client_host_layout == nullptr) {
        return {.spec_ok = 0, .spec_err = SpecErr::kParse};
    }
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.lock);
    state.log = args.log;
    state.image_base = base;
    state.image_size = image_size;
    const DWORD hooks_before = state.hook_count;
    const bool use_latch = state.workshop_spec_ok && !state.workshop_dry_run;
    const bool gfx_enabled = args.client_host_layout->enable_graphics != 0UL;
    const ClientArmContext ctx{
        .state = &state,
        .args = &args,
        .disabled = load_and_recover_client_disabled(state, use_latch),
        .graphics_disabled = gfx_enabled && load_and_recover_graphics_disabled(state, use_latch),
        .use_latch = use_latch,
    };
    AcquireSRWLockExclusive(&state.store_lock);
    state.core_crash_stopped = ctx.disabled.bridge || ctx.disabled.held_ground || ctx.disabled.scars;
    state.core_loaded_at_boot = !state.core_crash_stopped;
    state.graphics_crash_stopped = ctx.graphics_disabled;
    ReleaseSRWLockExclusive(&state.store_lock);
    std::array<ClientSlotRecord, 4> slots{};
    HookErr last_err = HookErr::kSkipped;
    arm_client_bridge_slot(ctx, slots[0], last_err);
    const ClientPluginDesc hg_desc{
        .name = "held_ground",
        .dll_leaf = L"TGWV2_ClientHeldGround.dll",
        .spec_leaf = L"client_held_ground.spec",
        .enabled = args.client_host_layout->enable_held_ground != 0UL,
    };
    SeedRecord gfx_seed{};
    RemainsSeedRecord scars_seed{};
    set_client_arming_active(state, true);
    arm_client_plugin_slot(ctx, hg_desc, slots[1], last_err);
    arm_client_scars_slot(ctx, slots[2], last_err, scars_seed);
    if (gfx_enabled) {
        arm_client_graphics_slot(ctx, slots[3], last_err, gfx_seed);
    }
    set_client_arming_active(state, false);
    const std::size_t slot_count = gfx_enabled ? 4U : 3U;
    const DWORD total_hooks = slots[0].hooks + slots[1].hooks + slots[2].hooks + slots[3].hooks;
    if (total_hooks == 0UL) {
        const DWORD installed = state.hook_count - hooks_before;
        capture_disarmed_client_records(args, slots, slot_count);
        state.log = INVALID_HANDLE_VALUE;
        ReleaseSRWLockExclusive(&state.lock);
        return build_disarmed_client_result(args, installed, last_err);
    }
    write_armed_header(args, total_hooks);
    emit_client_module_records_locked(slots, slot_count);
    emit_remains_seed_locked(scars_seed);
    emit_colour_look_seed_locked(gfx_seed);
    ReleaseSRWLockExclusive(&state.lock);
    return {
        .module = 1,
        .module_abi = kAbi,
        .spec_ok = 1,
        .spec_err = SpecErr::kNone,
        .hooks = total_hooks,
        .hook_err = HookErr::kNone,
        .armed = 1,
        .released = 0,
    };
}

DWORD expected_image_size(const ObserveArgs& args) {
    if (args.mode == RunMode::kClientHost) {
        return args.client_host_layout != nullptr ? args.client_host_layout->image_size : 0UL;
    }
    if (args.mode == RunMode::kCarryover) {
        if (args.layout == nullptr || args.bridge_layout == nullptr || args.carryover_layout == nullptr ||
            args.map_table == nullptr || args.map_table->count == 0U ||
            args.layout->image_size != args.bridge_layout->image_size ||
            args.layout->image_size != args.carryover_layout->image_size ||
            args.bridge_layout->log_only != args.carryover_layout->log_only) {
            return 0UL;
        }
        return args.layout->image_size;
    }
    if (args.mode == RunMode::kBridge) {
        return args.bridge_layout != nullptr ? args.bridge_layout->image_size : 0UL;
    }
    return args.layout != nullptr ? args.layout->image_size : 0UL;
}

bool is_workshop_dry_run(const ObserveArgs& args) {
    if (args.mode == RunMode::kObserve) {
        return true;
    }
    if (args.mode == RunMode::kClientHost) {
        return args.client_host_layout == nullptr || args.client_host_layout->log_only != 0UL;
    }
    if (args.mode == RunMode::kBridge) {
        return args.bridge_layout == nullptr || args.bridge_layout->log_only != 0UL;
    }
    if (args.mode == RunMode::kCarryover) {
        return args.carryover_layout == nullptr || args.carryover_layout->log_only != 0UL;
    }
    return false;
}

void reset_graphics_bridge(GraphicsBridgeAtomicBlock& block) {
    block.master_enabled.store(0U, std::memory_order_relaxed);
    block.light_wb.store(0U, std::memory_order_relaxed);
    block.neutral_tonemap.store(0U, std::memory_order_relaxed);
    block.af16.store(0U, std::memory_order_relaxed);
    block.ao_mode.store(0U, std::memory_order_relaxed);
    block.contact_sss.store(0U, std::memory_order_relaxed);
    block.wet_override.store(0U, std::memory_order_relaxed);
    block.quality_tier.store(0U, std::memory_order_relaxed);
    block.dx12_active.store(0U, std::memory_order_relaxed);
    block.dxr_tier11.store(0U, std::memory_order_relaxed);
    block.af_active.store(1U, std::memory_order_relaxed);
    block.faulted.store(0U, std::memory_order_relaxed);
    block.gpu_frame_us.store(0U, std::memory_order_relaxed);
    block.normal_rt_format.store(0U, std::memory_order_relaxed);
    block.hdr_rt_format.store(0U, std::memory_order_relaxed);
    block.battle_frames_ok.store(0U, std::memory_order_relaxed);
}

void reset_scars_bridge(ScarsBridgeAtomicBlock& block) {
    block.armed.store(0U, std::memory_order_relaxed);
    block.override_active.store(0U, std::memory_order_relaxed);
    block.shell_fade_bits.store(std::bit_cast<std::uint32_t>(kDefaultPersistShellFadeSec), std::memory_order_relaxed);
    block.body_life_bits.store(std::bit_cast<std::uint32_t>(kDefaultPersistBodyLifetimeSec), std::memory_order_relaxed);
}

void init_workshop_state(const ObserveArgs& args) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    state.workshop_spec = {};
    state.workshop_spec_ok = false;
    state.workshop_dry_run = is_workshop_dry_run(args);
    state.workshop_has_marker = true;
    state.core_loaded_at_boot = true;
    state.core_crash_stopped = false;
    state.graphics_crash_stopped = false;
    state.graphics_latch_armed = false;
    state.graphics_latch_cleared.store(true, std::memory_order_release);
    state.graphics_live_switch_allowed.store(false, std::memory_order_release);
    state.scars_live_switch_allowed.store(false, std::memory_order_release);
    reset_graphics_bridge(state.graphics_bridge);
    reset_scars_bridge(state.scars_bridge);
    state.is_client_host = (args.mode == RunMode::kClientHost);
    HMODULE host = nullptr;
    constexpr DWORD kOwn = GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
    if (GetModuleHandleExW(kOwn, reinterpret_cast<LPCWSTR>(&init_workshop_state), &host) != 0) {
        state.workshop_has_marker = has_sibling_run_marker(host);
        if (load_sibling_workshop_spec(host, state.workshop_spec)) {
            state.workshop_spec_ok = true;
        }
    }
    ReleaseSRWLockExclusive(&state.store_lock);
}

void maybe_run_workshop_loader(const ObserveArgs& args) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.store_lock);
    if (!state.workshop_spec_ok) {
        ReleaseSRWLockExclusive(&state.store_lock);
        return;
    }
    const bool dry_run = is_workshop_dry_run(args);
    const WorkshopSummary sum = run_workshop_loader(make_workshop_cfg(state.workshop_spec, dry_run));
    ReleaseSRWLockExclusive(&state.store_lock);
    std::array<char, 224> body{};
    const int n = _snprintf(
        body.data(), body.size(),
        "event=workshop_loader dry_run=%u discovered=%lu enabled=%lu loaded=%lu skipped=%lu crash_recovered=%u",
        dry_run ? 1U : 0U, sum.discovered, sum.enabled, sum.loaded, sum.skipped, sum.crash_recovered ? 1U : 0U);
    if (n > 0 && static_cast<std::size_t>(n) < body.size()) {
        const ObserveHost log_host{.write_log = &host_write_log};
        emit_utc_log_line(log_host, {body.data(), static_cast<std::size_t>(n)});
    }
}

ObserveResult arm_requested_mode(const ObserveArgs& args, const unsigned char* base, DWORD image_size) {
    if (args.mode == RunMode::kClientHost) {
        return arm_client_host(args, base, image_size);
    }
    if (args.mode == RunMode::kCarryover) {
        return arm_carryover_modules(args, base, image_size);
    }
    const std::wstring_view leaf = args.mode == RunMode::kBridge ? L"TGWV2_LuaBridge.dll" : L"TGWV2_DeepFront.dll";
    HMODULE feature = load_feature_module(leaf);
    if (feature == nullptr) {
        return {.module = 0, .module_abi = 0, .spec_ok = 1, .spec_err = SpecErr::kNone};
    }
    return arm_loaded_module(feature, args, base, image_size);
}

ObserveResult observe(const ObserveArgs* args) {
    if (args == nullptr || args->log == INVALID_HANDLE_VALUE || args->line1 == nullptr || args->line1_len == 0UL) {
        return {};
    }
    const DWORD expected_size = expected_image_size(*args);
    if (expected_size == 0UL) {
        return {.spec_ok = 0, .spec_err = SpecErr::kParse};
    }
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    const DWORD image_size = pe_image_size(base);
    if (image_size == 0UL || image_size != expected_size) {
        return {.spec_ok = 0, .spec_err = SpecErr::kImageSize};
    }
    init_workshop_state(*args);
    const ObserveResult res = arm_requested_mode(*args, base, image_size);
    // Workshop DLLs load exclusively on InstanceServerG64.exe; ClientG64.exe never runs the Workshop DLL loader.
    if (res.armed == 1UL && args->mode != RunMode::kClientHost) {
        maybe_run_workshop_loader(*args);
    }
    return res;
}

} // namespace
} // namespace tgwv2

extern "C" __declspec(dllexport) const tgwv2::HostApi* tgwv2_host_get_api() {
    static constexpr tgwv2::HostApi kApi{
        .abi = tgwv2::kAbi,
        .size = sizeof(tgwv2::HostApi),
        .revision = tgwv2::kGit,
        .probe = tgwv2::probe,
        .observe = tgwv2::observe,
    };
    return &kApi;
}
