#include "workshop_loader.hpp"

#include <wincrypt.h>

#include <algorithm>
#include <array>
#include <cstdint>
#include <ranges>
#include <utility>

#include "crash_latch.hpp"
#include "settings_store.hpp"

namespace tgwv2 {
namespace {

constexpr std::size_t kMaxManifestBytes = 8192U;
constexpr std::size_t kSha256HexLen = 64U;

struct ModLogEvent {
    std::string_view mod_id;
    std::string_view status;
    std::string_view detail;
};

struct WorkshopHookSlot {
    bool active = false;
    FixedStr<64> mod_id{};
    FixedStr<64> hook_name{};
    WorkshopLuaHookFn fn = nullptr;
};

struct HookRegistry {
    SRWLOCK lock = SRWLOCK_INIT;
    std::array<WorkshopHookSlot, kMaxWorkshopLuaHooks> slots{};
    FixedStr<64> active_mod_id{};
    StorePath active_store_dir{};
    std::size_t active_store_len = 0;
};

HookRegistry& hook_registry() {
    static HookRegistry reg{};
    return reg;
}

void clear_mod_hooks_locked(HookRegistry& reg, std::string_view mod_id) {
    for (auto& slot : reg.slots) {
        if (slot.active && str_view(slot.mod_id) == mod_id) {
            slot = {};
        }
    }
}

std::size_t count_mod_hooks_locked(const HookRegistry& reg, std::string_view mod_id) {
    std::size_t count = 0;
    for (const auto& slot : reg.slots) {
        if (slot.active && str_view(slot.mod_id) == mod_id) {
            ++count;
        }
    }
    return count;
}

bool append_sanitized_msg(char* dst, std::size_t cap, std::size_t& pos, std::string_view msg) {
    const std::size_t limit = msg.size() <= kMaxWorkshopLogMsgBytes ? msg.size() : kMaxWorkshopLogMsgBytes;
    if (pos + limit > cap) {
        return false;
    }
    for (std::size_t i = 0; i < limit; ++i) {
        const auto u = static_cast<unsigned char>(msg[i]);
        dst[pos++] = (u < 0x20U || u == 0x7FU) ? ' ' : msg[i];
    }
    return true;
}

bool is_id_token(std::string_view s) {
    if (s.empty() || s.size() > 64U) {
        return false;
    }
    return std::ranges::all_of(
        s, [](char c) { return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '.' || c == '-'; });
}

bool is_digits_only(std::string_view s) {
    if (s.empty() || s.size() > 24U) {
        return false;
    }
    return std::ranges::all_of(s, [](char c) { return c >= '0' && c <= '9'; });
}

bool is_hex64(std::string_view s) {
    if (s.size() != kSha256HexLen) {
        return false;
    }
    return std::ranges::all_of(s, [](char c) { return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'); });
}

bool is_safe_dll_leaf(std::string_view leaf) {
    if (leaf.size() < 5U || leaf.size() > 64U || leaf.find("..") != std::string_view::npos) {
        return false;
    }
    const std::string_view tail = sv_slice(leaf, {.pos = leaf.size() - 4U});
    if (tail != ".dll" && tail != ".DLL") {
        return false;
    }
    return std::ranges::all_of(leaf, [](char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '.' ||
               c == '-';
    });
}

bool append_chars(char* dst, std::size_t cap, std::size_t& pos, std::string_view src, bool escape = false) {
    if (pos + src.size() > cap) {
        return false;
    }
    for (const char c : src) {
        const auto u = static_cast<unsigned char>(c);
        dst[pos++] = (escape && (u < 0x20U || c == '"' || c == '\\')) ? '_' : c;
    }
    return true;
}

bool narrow_ascii_to(std::wstring_view src, FixedStr<24>& out) {
    out = {};
    if (src.empty() || src.size() > 24U) {
        return false;
    }
    for (std::size_t i = 0; i < src.size(); ++i) {
        if (src[i] > 0x7F) {
            return false;
        }
        out.data[i] = static_cast<char>(src[i]);
    }
    out.len = src.size();
    out.data[out.len] = '\0';
    return true;
}

bool append_wstr(wchar_t* dst, std::size_t cap, std::size_t& pos, std::wstring_view src) {
    if (pos + src.size() >= cap) {
        return false;
    }
    for (const wchar_t c : src) {
        dst[pos++] = c;
    }
    dst[pos] = L'\0';
    return true;
}

bool append_wascii(wchar_t* dst, std::size_t cap, std::size_t& pos, std::string_view src) {
    if (pos + src.size() >= cap) {
        return false;
    }
    for (const char c : src) {
        dst[pos++] = static_cast<wchar_t>(static_cast<unsigned char>(c));
    }
    dst[pos] = L'\0';
    return true;
}

template <std::size_t Cap> bool read_json_str(std::string_view obj, const char* key, FixedStr<Cap>& out) {
    out = {};
    std::string_view raw_val{};
    if (!json_object_find_value(obj, key, raw_val)) {
        return false;
    }
    std::size_t decoded_len = 0;
    if (!json_decode_string(raw_val, out.data.data(), Cap, decoded_len)) {
        out = {};
        return false;
    }
    out.len = decoded_len;
    out.data[out.len] = '\0';
    return true;
}

bool read_json_u32(std::string_view obj, const char* key, DWORD& out) {
    out = 0;
    std::string_view raw_val{};
    if (!json_object_find_value(obj, key, raw_val) || raw_val.empty()) {
        return false;
    }
    std::uint64_t val = 0;
    for (const char c : raw_val) {
        if (c < '0' || c > '9') {
            return false;
        }
        val = (val * 10U) + static_cast<std::uint64_t>(c - '0');
        if (val > 0xFFFFFFFFULL) {
            return false;
        }
    }
    out = static_cast<DWORD>(val);
    return true;
}

bool read_json_bool(std::string_view obj, const char* key, bool& out) {
    out = false;
    std::string_view raw_val{};
    if (!json_object_find_value(obj, key, raw_val)) {
        return false;
    }
    if (raw_val == "true") {
        out = true;
        return true;
    }
    if (raw_val == "false") {
        out = false;
        return true;
    }
    return false;
}

bool read_requires_array(std::string_view obj, WorkshopManifest& out) {
    out.requires_count = 0;
    std::string_view raw_arr{};
    if (!json_object_find_value(obj, "requires", raw_arr)) {
        return true;
    }
    if (raw_arr.empty() || raw_arr.front() != '[') {
        return false;
    }
    std::size_t cursor = 0;
    std::string_view elem{};
    while (json_array_next_element(raw_arr, cursor, elem)) {
        if (out.requires_count >= kMaxWorkshopDeps) {
            return false;
        }
        FixedStr<64> dep{};
        std::size_t dlen = 0;
        if (!json_decode_string(elem, dep.data.data(), 64U, dlen)) {
            return false;
        }
        dep.len = dlen;
        dep.data[dep.len] = '\0';
        if (!is_id_token(str_view(dep))) {
            return false;
        }
        out.requires_ids[out.requires_count++] = dep;
    }
    return true;
}

bool read_manifest_file(const wchar_t* path, std::array<char, kMaxManifestBytes>& buf, std::size_t& out_len) {
    out_len = 0;
    HANDLE h = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                           FILE_FLAG_SEQUENTIAL_SCAN | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        return false;
    }
    BY_HANDLE_FILE_INFORMATION info{};
    LARGE_INTEGER sz{};
    const bool valid = GetFileInformationByHandle(h, &info) != 0 &&
                       (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) == 0UL && GetFileSizeEx(h, &sz) != 0 &&
                       sz.QuadPart > 0 && std::cmp_less_equal(sz.QuadPart, kMaxManifestBytes);
    if (!valid) {
        static_cast<void>(CloseHandle(h));
        return false;
    }
    DWORD got = 0;
    const auto want = static_cast<DWORD>(sz.QuadPart);
    const bool ok = ReadFile(h, buf.data(), want, &got, nullptr) != 0 && got == want;
    static_cast<void>(CloseHandle(h));
    if (ok) {
        out_len = got;
    }
    return ok;
}

bool hash_handle_sha256(HANDLE file, HCRYPTHASH hash, FixedStr<64>& out_hex) {
    std::array<BYTE, 2048> buf{};
    DWORD got = 0;
    for (;;) {
        if (ReadFile(file, buf.data(), static_cast<DWORD>(buf.size()), &got, nullptr) == 0) {
            return false;
        }
        if (got == 0UL) {
            break;
        }
        if (CryptHashData(hash, buf.data(), got, 0) == 0) {
            return false;
        }
    }
    std::array<BYTE, 32> digest{};
    auto len = static_cast<DWORD>(digest.size());
    if (CryptGetHashParam(hash, HP_HASHVAL, digest.data(), &len, 0) == 0 || len != digest.size()) {
        return false;
    }
    constexpr std::string_view kHex = "0123456789abcdef";
    for (std::size_t i = 0; i < digest.size(); ++i) {
        out_hex.data[2U * i] = kHex[digest[i] >> 4U];
        out_hex.data[(2U * i) + 1U] = kHex[digest[i] & 15U];
    }
    out_hex.len = kSha256HexLen;
    out_hex.data[kSha256HexLen] = '\0';
    return true;
}

bool build_workshop_file_path(std::wstring_view workshop_root, std::string_view wid, std::string_view leaf,
                              StorePath& out) {
    std::size_t pos = 0;
    if (workshop_root.empty() || !append_wstr(out.data(), out.size(), pos, workshop_root)) {
        return false;
    }
    if (workshop_root.back() != L'\\' && workshop_root.back() != L'/' &&
        !append_wstr(out.data(), out.size(), pos, L"\\")) {
        return false;
    }
    return append_wascii(out.data(), out.size(), pos, wid) && append_wstr(out.data(), out.size(), pos, L"\\") &&
           append_wascii(out.data(), out.size(), pos, leaf);
}

void log_mod_event(const WorkshopConfig& cfg, const ModLogEvent& ev) {
    if (cfg.dry_run) {
        return;
    }
    std::array<char, kMaxReportLineBytes> line{};
    std::size_t pos = 0;
    static_cast<void>(append_chars(line.data(), line.size(), pos, "[TGWV2] mod="));
    static_cast<void>(append_chars(line.data(), line.size(), pos, ev.mod_id));
    static_cast<void>(append_chars(line.data(), line.size(), pos, " status="));
    static_cast<void>(append_chars(line.data(), line.size(), pos, ev.status));
    if (!ev.detail.empty()) {
        static_cast<void>(append_chars(line.data(), line.size(), pos, " detail="));
        static_cast<void>(append_chars(line.data(), line.size(), pos, ev.detail));
    }
    static_cast<void>(append_loader_report(cfg.store_dir, std::string_view(line.data(), pos)));
}

constexpr std::string_view kCoreModId = "tgwv2_core";

bool is_core_entry(const EnabledDllEntry& entry) {
    const std::string_view wid = str_view(entry.workshop_id);
    return str_view(entry.mod_id) == kCoreModId && (wid.empty() || wid == "0");
}

template <typename List> int find_mod_id_idx(const List& list, std::string_view mod_id) {
    for (std::size_t i = 0; i < list.count; ++i) {
        if (str_view(list.items[i].mod_id) == mod_id) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_exact_entry_idx(const EnabledDllList& list, std::string_view mod_id, std::string_view workshop_id) {
    for (std::size_t i = 0; i < list.count; ++i) {
        if (str_view(list.items[i].mod_id) == mod_id && str_view(list.items[i].workshop_id) == workshop_id) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_enabled_entry_idx(const EnabledDllList& list, std::string_view mod_id, std::string_view workshop_id) {
    const int exact = find_exact_entry_idx(list, mod_id, workshop_id);
    if (exact >= 0 || workshop_id.empty()) {
        return exact;
    }
    for (std::size_t i = 0; i < list.count; ++i) {
        if (str_view(list.items[i].mod_id) == mod_id && list.items[i].workshop_id.len == 0U) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

bool verify_enabled_candidate(const WorkshopConfig& cfg, const WorkshopManifest& man, EnabledDllEntry& entry) {
    if (man.target_build != cfg.game_build || man.abi != cfg.loader_abi) {
        str_assign(entry.status, "incompatible_build");
        log_mod_event(
            cfg,
            {.mod_id = str_view(entry.mod_id), .status = str_view(entry.status), .detail = "build_or_abi_mismatch"});
        return false;
    }
    StorePath dll_path{};
    FixedStr<64> live_sha{};
    if (!build_workshop_file_path(cfg.workshop_root, str_view(man.workshop_id), str_view(man.dll_leaf), dll_path) ||
        !compute_file_sha256_hex(dll_path.data(), live_sha)) {
        str_assign(entry.status, "removed_auto_disabled");
        entry.enabled = false;
        log_mod_event(
            cfg,
            {.mod_id = str_view(entry.mod_id), .status = str_view(entry.status), .detail = "dll_missing_or_reparse"});
        return false;
    }
    if (!is_hex64(str_view(entry.sha256)) || str_view(live_sha) != str_view(entry.sha256)) {
        str_assign(entry.status, "paused_updated_reconfirm");
        log_mod_event(cfg, {
                               .mod_id = str_view(entry.mod_id),
                               .status = str_view(entry.status),
                               .detail = "sha256_changed_reconfirm_required",
                           });
        return false;
    }
    return true;
}

bool __stdcall workshop_api_write_log(const char* mod_id, const char* msg) {
    if (mod_id == nullptr || msg == nullptr) {
        return false;
    }
    const std::string_view mid(mod_id);
    if (!is_id_token(mid)) {
        return false;
    }
    HookRegistry& reg = hook_registry();
    AcquireSRWLockShared(&reg.lock);
    const bool ok_ctx = reg.active_store_len > 0U && str_view(reg.active_mod_id) == mid;
    StorePath store_copy{};
    const std::size_t slen = reg.active_store_len;
    if (ok_ctx) {
        std::memcpy(store_copy.data(), reg.active_store_dir.data(), (slen + 1U) * sizeof(wchar_t));
    }
    ReleaseSRWLockShared(&reg.lock);
    if (!ok_ctx) {
        return false;
    }
    std::array<char, kMaxReportLineBytes> line{};
    std::size_t pos = 0;
    const bool built = append_chars(line.data(), line.size(), pos, "[TGWV2] mod_log mod=") &&
                       append_chars(line.data(), line.size(), pos, mid) &&
                       append_chars(line.data(), line.size(), pos, " msg=") &&
                       append_sanitized_msg(line.data(), line.size(), pos, msg);
    if (!built) {
        return false;
    }
    return append_loader_report(std::wstring_view(store_copy.data(), slen), std::string_view(line.data(), pos)) ==
           StoreErr::kOk;
}

int find_free_hook_slot_locked(const HookRegistry& reg, std::string_view mid, std::string_view hname) {
    int free_idx = -1;
    for (std::size_t i = 0; i < reg.slots.size(); ++i) {
        if (reg.slots[i].active) {
            if (str_view(reg.slots[i].mod_id) == mid && str_view(reg.slots[i].hook_name) == hname) {
                return -1;
            }
        } else if (free_idx < 0) {
            free_idx = static_cast<int>(i);
        }
    }
    return free_idx;
}

bool __stdcall workshop_api_register_lua_hook(const char* mod_id, const char* hook_name, WorkshopLuaHookFn fn) {
    if (mod_id == nullptr || hook_name == nullptr || fn == nullptr) {
        return false;
    }
    const std::string_view mid(mod_id);
    const std::string_view hname(hook_name);
    if (!is_id_token(mid) || !is_id_token(hname)) {
        return false;
    }
    HookRegistry& reg = hook_registry();
    AcquireSRWLockExclusive(&reg.lock);
    bool added = false;
    if (str_view(reg.active_mod_id) == mid && count_mod_hooks_locked(reg, mid) < kMaxHooksPerWorkshopMod) {
        const int free_idx = find_free_hook_slot_locked(reg, mid, hname);
        if (free_idx >= 0) {
            auto& dst = reg.slots[static_cast<std::size_t>(free_idx)];
            dst.active = true;
            str_assign(dst.mod_id, mid);
            str_assign(dst.hook_name, hname);
            dst.fn = fn;
            added = true;
        }
    }
    ReleaseSRWLockExclusive(&reg.lock);
    return added;
}

class ActiveInitScope {
  public:
    ActiveInitScope(std::string_view mod_id, std::wstring_view store_dir) {
        HookRegistry& reg = hook_registry();
        AcquireSRWLockExclusive(&reg.lock);
        str_assign(reg.active_mod_id, mod_id);
        reg.active_store_len = 0;
        if (!store_dir.empty() && store_dir.size() < reg.active_store_dir.size()) {
            std::memcpy(reg.active_store_dir.data(), store_dir.data(), store_dir.size() * sizeof(wchar_t));
            reg.active_store_dir[store_dir.size()] = L'\0';
            reg.active_store_len = store_dir.size();
        }
        ReleaseSRWLockExclusive(&reg.lock);
    }
    ~ActiveInitScope() {
        HookRegistry& reg = hook_registry();
        AcquireSRWLockExclusive(&reg.lock);
        reg.active_mod_id = {};
        reg.active_store_len = 0;
        reg.active_store_dir[0] = L'\0';
        ReleaseSRWLockExclusive(&reg.lock);
    }
    ActiveInitScope(const ActiveInitScope&) = delete;
    ActiveInitScope& operator=(const ActiveInitScope&) = delete;
    ActiveInitScope(ActiveInitScope&&) = delete;
    ActiveInitScope& operator=(ActiveInitScope&&) = delete;
};

bool invoke_workshop_dll_init(HMODULE mod, const WorkshopConfig& cfg, const WorkshopManifest& man) {
    static constexpr WorkshopHostApi kHostApi{
        .abi = kWorkshopLoaderAbi,
        .size = sizeof(WorkshopHostApi),
        .write_log = &workshop_api_write_log,
        .register_lua_hook = &workshop_api_register_lua_hook,
    };
    auto* host_init = reinterpret_cast<WorkshopInitHostFn>(GetProcAddress(mod, "tgwv2_workshop_init_host"));
    if (host_init != nullptr) {
        const ActiveInitScope scope(str_view(man.mod_id), cfg.store_dir);
        return host_init(&kHostApi, man.mod_id.data.data()) != 0UL;
    }
    auto* init_fn = reinterpret_cast<WorkshopInitFn>(GetProcAddress(mod, "tgwv2_workshop_init"));
    return init_fn == nullptr || init_fn(cfg.loader_abi, man.mod_id.data.data()) != 0UL;
}

class WorkshopLatchGuard {
  public:
    explicit WorkshopLatchGuard(std::wstring_view store_dir) : store_dir_(store_dir) {
    }
    ~WorkshopLatchGuard() {
        if (armed_) {
            static_cast<void>(clear_boot_latch(store_dir_));
        }
    }
    WorkshopLatchGuard(const WorkshopLatchGuard&) = delete;
    WorkshopLatchGuard& operator=(const WorkshopLatchGuard&) = delete;
    WorkshopLatchGuard(WorkshopLatchGuard&&) = delete;
    WorkshopLatchGuard& operator=(WorkshopLatchGuard&&) = delete;

    bool arm(const WorkshopManifest& man) {
        if (arm_boot_latch(store_dir_, str_view(man.mod_id), str_view(man.workshop_id)) != StoreErr::kOk) {
            return false;
        }
        armed_ = true;
        return true;
    }

  private:
    std::wstring_view store_dir_;
    bool armed_ = false;
};

void pause_all_other_mods(const WorkshopConfig& cfg, EnabledDllList& entries, std::string_view crash_mod, bool& dirty) {
    for (std::size_t i = 0; i < entries.count; ++i) {
        if (!is_core_entry(entries.items[i]) && entries.items[i].enabled) {
            entries.items[i].enabled = false;
            str_assign(entries.items[i].status, "other_mods_crash_paused");
            dirty = true;
        }
    }
    log_mod_event(cfg, {
                           .mod_id = crash_mod.empty() ? "unknown" : crash_mod,
                           .status = "other_mods_crash_paused",
                           .detail = "unknown_culprit_all_other_mods_disabled",
                       });
}

bool matches_crashed_entry(const EnabledDllEntry& entry, const PendingBoot& crashed) {
    const std::string_view crash_mod = token_view(crashed.mod_id);
    if (is_core_entry(entry) || str_view(entry.mod_id) != crash_mod) {
        return false;
    }
    const std::string_view crash_wid = token_view(crashed.workshop_id);
    const std::string_view entry_wid = str_view(entry.workshop_id);
    return crash_wid.empty() || entry_wid.empty() || entry_wid == crash_wid;
}

void apply_crash_recovery(const WorkshopConfig& cfg, EnabledDllList& entries, WorkshopSummary& out, bool& dirty) {
    PendingBoot crashed{};
    const bool found =
        cfg.dry_run ? peek_stale_boot_latch(cfg.store_dir, crashed) : recover_stale_boot_latch(cfg.store_dir, crashed);
    if (!found) {
        return;
    }
    out.crash_recovered = true;
    const std::string_view crash_mod = token_view(crashed.mod_id);
    const std::string_view crash_wid = token_view(crashed.workshop_id);
    str_assign(out.recovered_mod_id, crash_mod);
    // Third-party crash recovery never disables Great War V2's own built-in core.
    if (crash_mod == kCoreModId && (crash_wid.empty() || crash_wid == "0")) {
        return;
    }
    bool matched = false;
    for (std::size_t i = 0; i < entries.count; ++i) {
        if (matches_crashed_entry(entries.items[i], crashed)) {
            entries.items[i].enabled = false;
            str_assign(entries.items[i].status, "crashed_auto_disabled");
            dirty = true;
            matched = true;
        }
    }
    if (!matched) {
        pause_all_other_mods(cfg, entries, crash_mod, dirty);
    }
}

bool parse_one_enabled_object(std::string_view obj, EnabledDllEntry& out) {
    out = {};
    if (!read_json_str(obj, "mod_id", out.mod_id) || !is_id_token(str_view(out.mod_id))) {
        return false;
    }
    static_cast<void>(read_json_str(obj, "workshop_id", out.workshop_id));
    static_cast<void>(read_json_bool(obj, "enabled", out.enabled));
    static_cast<void>(read_json_str(obj, "sha256", out.sha256));
    static_cast<void>(read_json_str(obj, "status", out.status));
    return true;
}

bool parse_manifest_identity(std::string_view json_text, WorkshopManifest& tmp) {
    if (!read_json_str(json_text, "mod_id", tmp.mod_id) || !is_id_token(str_view(tmp.mod_id))) {
        return false;
    }
    if (!read_json_str(json_text, "name", tmp.name) || tmp.name.len == 0U) {
        return false;
    }
    return read_json_str(json_text, "version", tmp.version) && tmp.version.len > 0U;
}

bool parse_manifest_binary(std::string_view json_text, WorkshopManifest& tmp) {
    if (!read_json_str(json_text, "dll", tmp.dll_leaf) || !is_safe_dll_leaf(str_view(tmp.dll_leaf))) {
        return false;
    }
    if (!read_json_u32(json_text, "target_build", tmp.target_build) || tmp.target_build == 0UL) {
        return false;
    }
    if (!read_json_u32(json_text, "abi", tmp.abi) || tmp.abi == 0UL) {
        return false;
    }
    return read_requires_array(json_text, tmp);
}

void try_collect_workshop_item(std::wstring_view workshop_root, const WIN32_FIND_DATAW& fd, WorkshopManifestList& out) {
    const bool is_dir = (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0UL;
    const bool is_link = (fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0UL;
    if (!is_dir || is_link || out.count >= kMaxWorkshopMods) {
        return;
    }
    FixedStr<24> wid{};
    if (!narrow_ascii_to(fd.cFileName, wid) || !is_digits_only(str_view(wid))) {
        return;
    }
    StorePath man_path{};
    if (!build_workshop_file_path(workshop_root, str_view(wid), "tgwv2_dll.json", man_path)) {
        return;
    }
    static std::array<char, kMaxManifestBytes> raw{};
    std::size_t raw_len = 0;
    WorkshopManifest man{};
    if (read_manifest_file(man_path.data(), raw, raw_len) &&
        parse_workshop_manifest(std::string_view(raw.data(), raw_len), str_view(wid), man)) {
        out.items[out.count++] = man;
    }
}

bool deps_satisfied(const WorkshopManifest& man, const WorkshopManifestList& input,
                    const std::array<std::uint8_t, kMaxWorkshopMods>& state) {
    for (std::size_t d = 0; d < man.requires_count; ++d) {
        const int idx = find_mod_id_idx(input, str_view(man.requires_ids[d]));
        if (idx < 0 || state[static_cast<std::size_t>(idx)] != 2U) {
            return false;
        }
    }
    return true;
}

bool run_dep_pass(const WorkshopManifestList& input, std::array<std::uint8_t, kMaxWorkshopMods>& state,
                  WorkshopManifestList& out_ordered) {
    bool progressed = false;
    for (std::size_t i = 0; i < input.count; ++i) {
        if (state[i] != 0U) {
            continue;
        }
        if (deps_satisfied(input.items[i], input, state)) {
            state[i] = 2U;
            out_ordered.items[out_ordered.count++] = input.items[i];
            progressed = true;
        }
    }
    return progressed;
}

int find_discovered_match(const WorkshopManifestList& discovered, const EnabledDllEntry& e) {
    bool saw_mod_id = false;
    for (std::size_t i = 0; i < discovered.count; ++i) {
        const auto& man = discovered.items[i];
        if (str_view(man.mod_id) != str_view(e.mod_id)) {
            continue;
        }
        saw_mod_id = true;
        if (e.workshop_id.len == 0U || str_view(man.workshop_id) == str_view(e.workshop_id)) {
            return static_cast<int>(i);
        }
    }
    return saw_mod_id ? -2 : -1;
}

void verify_one_workshop_entry(const WorkshopConfig& cfg, const WorkshopManifestList& discovered, EnabledDllEntry& e,
                               WorkshopManifestList& verified, WorkshopSummary& summary) {
    summary.enabled += 1UL;
    const int idx = find_discovered_match(discovered, e);
    if (idx < 0) {
        e.enabled = false;
        str_assign(e.status, "removed_auto_disabled");
        summary.skipped += 1UL;
        const std::string_view detail = idx == -2 ? "workshop_id_mismatch" : "manifest_removed";
        log_mod_event(cfg, {.mod_id = str_view(e.mod_id), .status = str_view(e.status), .detail = detail});
        return;
    }
    const auto& man = discovered.items[static_cast<std::size_t>(idx)];
    if (verify_enabled_candidate(cfg, man, e) && find_mod_id_idx(verified, str_view(man.mod_id)) < 0) {
        verified.items[verified.count++] = man;
    } else {
        summary.skipped += 1UL;
    }
}

bool collect_verified_candidates(const WorkshopConfig& cfg, const WorkshopManifestList& discovered,
                                 EnabledDllList& entries, WorkshopManifestList& verified, WorkshopSummary& summary) {
    bool core_dirty = false;
    for (std::size_t i = 0; i < entries.count; ++i) {
        auto& e = entries.items[i];
        if (is_core_entry(e)) {
            if (!e.enabled || str_view(e.status) != "loaded") {
                e.enabled = true;
                str_assign(e.status, "loaded");
                core_dirty = true;
            }
        } else if (e.enabled) {
            verify_one_workshop_entry(cfg, discovered, e, verified, summary);
        }
    }
    return core_dirty;
}

bool required_deps_loaded(const WorkshopManifest& man, const WorkshopManifestList& ordered,
                          const std::array<bool, kMaxWorkshopMods>& loaded_ok) {
    for (std::size_t d = 0; d < man.requires_count; ++d) {
        const int dep_idx = find_mod_id_idx(ordered, str_view(man.requires_ids[d]));
        if (dep_idx < 0 || !loaded_ok[static_cast<std::size_t>(dep_idx)]) {
            return false;
        }
    }
    return true;
}

void execute_ordered_loads(const WorkshopConfig& cfg, const WorkshopManifestList& ordered, EnabledDllList& entries,
                           WorkshopSummary& summary) {
    std::array<bool, kMaxWorkshopMods> loaded_ok{};
    for (std::size_t i = 0; i < ordered.count; ++i) {
        const int idx =
            find_enabled_entry_idx(entries, str_view(ordered.items[i].mod_id), str_view(ordered.items[i].workshop_id));
        if (idx < 0) {
            continue;
        }
        auto& entry = entries.items[static_cast<std::size_t>(idx)];
        if (!required_deps_loaded(ordered.items[i], ordered, loaded_ok)) {
            str_assign(entry.status, "missing_dependency");
            summary.skipped += 1UL;
            log_mod_event(cfg, {
                                   .mod_id = str_view(entry.mod_id),
                                   .status = str_view(entry.status),
                                   .detail = "dependency_load_failed",
                               });
            continue;
        }
        if (load_one_workshop_dll(cfg, ordered.items[i], entry)) {
            loaded_ok[i] = true;
            summary.loaded += 1UL;
        } else {
            summary.skipped += 1UL;
        }
    }
}

bool serialize_one_entry(const EnabledDllEntry& e, JsonBuffer& out_buf) {
    auto* d = out_buf.data.data();
    const std::size_t cap = out_buf.data.size();
    return append_chars(d, cap, out_buf.len, R"({"mod_id":")") &&
           append_chars(d, cap, out_buf.len, str_view(e.mod_id), true) &&
           append_chars(d, cap, out_buf.len, R"(","workshop_id":")") &&
           append_chars(d, cap, out_buf.len, str_view(e.workshop_id), true) &&
           append_chars(d, cap, out_buf.len, R"(","enabled":)") &&
           append_chars(d, cap, out_buf.len, e.enabled ? "true" : "false") &&
           append_chars(d, cap, out_buf.len, R"(,"sha256":")") &&
           append_chars(d, cap, out_buf.len, str_view(e.sha256), true) &&
           append_chars(d, cap, out_buf.len, R"(","status":")") &&
           append_chars(d, cap, out_buf.len, str_view(e.status), true) && append_chars(d, cap, out_buf.len, R"("})");
}

void sort_and_dedup_manifests(WorkshopManifestList& out) {
    std::sort(out.items.begin(), out.items.begin() + static_cast<std::ptrdiff_t>(out.count),
              [](const WorkshopManifest& a, const WorkshopManifest& b) {
                  const std::string_view ma = str_view(a.mod_id);
                  const std::string_view mb = str_view(b.mod_id);
                  return ma != mb ? ma < mb : str_view(a.workshop_id) < str_view(b.workshop_id);
              });
    std::size_t unique_count = 0;
    for (std::size_t i = 0; i < out.count; ++i) {
        const bool is_dup = unique_count > 0U &&
                            str_view(out.items[i].mod_id) == str_view(out.items[unique_count - 1U].mod_id) &&
                            str_view(out.items[i].workshop_id) == str_view(out.items[unique_count - 1U].workshop_id);
        if (!is_dup) {
            if (unique_count != i) {
                out.items[unique_count] = out.items[i];
            }
            ++unique_count;
        }
    }
    out.count = unique_count;
}

bool mark_missing_dep_pass(const WorkshopManifestList& input, std::array<std::uint8_t, kMaxWorkshopMods>& state,
                           DepFailureList& out_failed) {
    bool changed = false;
    for (std::size_t i = 0; i < input.count; ++i) {
        if (state[i] != 0U) {
            continue;
        }
        const auto& man = input.items[i];
        for (std::size_t d = 0; d < man.requires_count; ++d) {
            const int dep_idx = find_mod_id_idx(input, str_view(man.requires_ids[d]));
            if (dep_idx < 0 || state[static_cast<std::size_t>(dep_idx)] == 1U) {
                state[i] = 1U;
                auto& f = out_failed.items[out_failed.count++];
                f.mod_id = man.mod_id;
                f.workshop_id = man.workshop_id;
                str_assign(f.reason, "missing_dependency");
                changed = true;
                break;
            }
        }
    }
    return changed;
}

bool append_discovered_item_json(const WorkshopConfig& cfg, const WorkshopManifest& man, JsonBuffer& out_buf) {
    FixedStr<64> live_sha{};
    StorePath dll_path{};
    const bool has_dll =
        build_workshop_file_path(cfg.workshop_root, str_view(man.workshop_id), str_view(man.dll_leaf), dll_path) &&
        compute_file_sha256_hex(dll_path.data(), live_sha);
    std::string_view status{};
    if (man.target_build != cfg.game_build || man.abi != cfg.loader_abi) {
        status = "incompatible_build";
    } else if (!has_dll) {
        status = "load_failed";
    }
    auto* d = out_buf.data.data();
    const std::size_t cap = out_buf.data.size();
    bool ok = append_chars(d, cap, out_buf.len, R"({"mod_id":")") &&
              append_chars(d, cap, out_buf.len, str_view(man.mod_id), true) &&
              append_chars(d, cap, out_buf.len, R"(","workshop_id":")") &&
              append_chars(d, cap, out_buf.len, str_view(man.workshop_id), true) &&
              append_chars(d, cap, out_buf.len, R"(","name":")") &&
              append_chars(d, cap, out_buf.len, str_view(man.name), true) &&
              append_chars(d, cap, out_buf.len, R"(","version":")") &&
              append_chars(d, cap, out_buf.len, str_view(man.version), true) &&
              append_chars(d, cap, out_buf.len, R"(","sha256":")") &&
              append_chars(d, cap, out_buf.len, str_view(live_sha), true);
    if (ok && !status.empty()) {
        ok = append_chars(d, cap, out_buf.len, R"(","status":")") && append_chars(d, cap, out_buf.len, status, true);
    }
    return ok && append_chars(d, cap, out_buf.len, R"("})");
}

bool append_discovered_array(const WorkshopConfig& cfg, const WorkshopManifestList& discovered, JsonBuffer& out_buf) {
    auto* d = out_buf.data.data();
    const std::size_t cap = out_buf.data.size();
    for (std::size_t i = 0; i < discovered.count; ++i) {
        if (i > 0U && !append_chars(d, cap, out_buf.len, ",")) {
            return false;
        }
        if (!append_discovered_item_json(cfg, discovered.items[i], out_buf)) {
            return false;
        }
    }
    return true;
}

enum class EnabledParseErr : std::uint8_t {
    kOk = 0,
    kInvalid = 1,
    kTooMany = 2,
};

EnabledParseErr append_one_enabled_elem(std::string_view elem, EnabledDllList& out, bool strict) {
    EnabledDllEntry entry{};
    if (!parse_one_enabled_object(elem, entry)) {
        return strict ? EnabledParseErr::kInvalid : EnabledParseErr::kOk;
    }
    if (find_exact_entry_idx(out, str_view(entry.mod_id), str_view(entry.workshop_id)) >= 0) {
        return EnabledParseErr::kOk;
    }
    if (out.count >= kMaxWorkshopMods) {
        return EnabledParseErr::kTooMany;
    }
    out.items[out.count++] = entry;
    return EnabledParseErr::kOk;
}

EnabledParseErr parse_enabled_dlls_impl(std::string_view json_text, EnabledDllList& out, bool strict) {
    out.count = 0;
    std::string_view raw_mods{};
    if (!is_valid_json_object(json_text) || !json_object_find_value(json_text, "mods", raw_mods) || raw_mods.empty() ||
        raw_mods.front() != '[') {
        return EnabledParseErr::kInvalid;
    }
    std::size_t cursor = 0;
    std::string_view elem{};
    while (json_array_next_element(raw_mods, cursor, elem)) {
        const EnabledParseErr err = append_one_enabled_elem(elem, out, strict);
        if (err == EnabledParseErr::kTooMany) {
            return strict ? EnabledParseErr::kTooMany : EnabledParseErr::kOk;
        }
        if (err != EnabledParseErr::kOk) {
            return err;
        }
    }
    return EnabledParseErr::kOk;
}

} // namespace

bool load_one_workshop_dll(const WorkshopConfig& cfg, const WorkshopManifest& man, EnabledDllEntry& entry) {
    if (cfg.dry_run) {
        return true;
    }
    WorkshopLatchGuard latch(cfg.store_dir);
    if (!latch.arm(man)) {
        str_assign(entry.status, "latch_error");
        log_mod_event(cfg, {
                               .mod_id = str_view(man.mod_id),
                               .status = str_view(entry.status),
                               .detail = "failed_to_write_boot_pending",
                           });
        return false;
    }
    StorePath dll_path{};
    if (!build_workshop_file_path(cfg.workshop_root, str_view(man.workshop_id), str_view(man.dll_leaf), dll_path)) {
        str_assign(entry.status, "load_failed");
        return false;
    }
    HMODULE mod = LoadLibraryExW(dll_path.data(), nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (mod == nullptr) {
        str_assign(entry.status, "load_failed");
        log_mod_event(
            cfg, {.mod_id = str_view(man.mod_id), .status = str_view(entry.status), .detail = "LoadLibraryExW_failed"});
        return false;
    }
    if (!invoke_workshop_dll_init(mod, cfg, man)) {
        HookRegistry& reg = hook_registry();
        AcquireSRWLockExclusive(&reg.lock);
        clear_mod_hooks_locked(reg, str_view(man.mod_id));
        ReleaseSRWLockExclusive(&reg.lock);
        static_cast<void>(FreeLibrary(mod));
        entry.enabled = false;
        str_assign(entry.status, "init_failed");
        log_mod_event(cfg, {
                               .mod_id = str_view(man.mod_id),
                               .status = str_view(entry.status),
                               .detail = "tgwv2_workshop_init_returned_0",
                           });
        return false;
    }
    str_assign(entry.status, "loaded");
    log_mod_event(cfg, {.mod_id = str_view(man.mod_id), .status = "loaded", .detail = str_view(man.version)});
    return true;
}

bool build_dll_state_json(const WorkshopConfig& cfg, bool is_test_kit, bool core_loaded, JsonBuffer& out_buf,
                          bool core_crash_stopped) {
    out_buf.len = 0;
    static WorkshopManifestList discovered{};
    scan_workshop_manifests(cfg.workshop_root, discovered);
    static JsonBuffer persisted{};
    static EnabledDllList parsed_persisted{};
    static JsonBuffer compact_persisted{};
    persisted.len = 0;
    std::string_view pers_view = R"({"mods":[]})";
    if (read_store_file(cfg.store_dir, StoreFile::kEnabledDlls, persisted) == StoreErr::kOk &&
        is_valid_json_object(buf_view(persisted))) {
        if (parse_enabled_dlls_json(buf_view(persisted), parsed_persisted) &&
            serialize_enabled_dlls_json(parsed_persisted, compact_persisted)) {
            pers_view = buf_view(compact_persisted);
        } else {
            pers_view = buf_view(persisted);
        }
    }
    auto* d = out_buf.data.data();
    const std::size_t cap = out_buf.data.size();
    const std::string_view test_part = is_test_kit ? R"({"is_test_kit":true,)" : R"({"is_test_kit":false,)";
    const std::string_view core_part = core_loaded ? R"("core_loaded":true,)" : R"("core_loaded":false,)";
    const std::string_view stop_part = core_crash_stopped ? R"("core_crash_stopped":true,"discovered":[)"
                                                          : R"("core_crash_stopped":false,"discovered":[)";
    return append_chars(d, cap, out_buf.len, test_part) && append_chars(d, cap, out_buf.len, core_part) &&
           append_chars(d, cap, out_buf.len, stop_part) && append_discovered_array(cfg, discovered, out_buf) &&
           append_chars(d, cap, out_buf.len, R"(],"persisted":)") && append_chars(d, cap, out_buf.len, pers_view) &&
           append_chars(d, cap, out_buf.len, "}");
}

StoreErr write_validated_enabled_dlls(std::wstring_view store_dir, std::string_view json_text) {
    if (json_text.size() > kMaxStoreJsonBytes) {
        return StoreErr::kTooLarge;
    }
    static EnabledDllList parsed{};
    const EnabledParseErr perr = parse_enabled_dlls_impl(json_text, parsed, true);
    if (perr == EnabledParseErr::kTooMany) {
        return StoreErr::kTooLarge;
    }
    if (perr != EnabledParseErr::kOk) {
        return StoreErr::kInvalidJson;
    }
    // Third-party list writes can never disable Great War V2's own built-in core.
    for (std::size_t i = 0; i < parsed.count; ++i) {
        if (is_core_entry(parsed.items[i])) {
            parsed.items[i].enabled = true;
            str_assign(parsed.items[i].status, "loaded");
        }
    }
    static JsonBuffer clean_buf{};
    if (!serialize_enabled_dlls_json(parsed, clean_buf)) {
        return StoreErr::kTooLarge;
    }
    return write_store_json(store_dir, StoreFile::kEnabledDlls, buf_view(clean_buf));
}

bool parse_workshop_manifest(std::string_view json_text, std::string_view workshop_id, WorkshopManifest& out) {
    out = {};
    if (json_text.size() > kMaxManifestBytes || !is_digits_only(workshop_id) || !is_valid_json_object(json_text)) {
        return false;
    }
    WorkshopManifest tmp{};
    str_assign(tmp.workshop_id, workshop_id);
    if (!parse_manifest_identity(json_text, tmp) || !parse_manifest_binary(json_text, tmp)) {
        return false;
    }
    out = tmp;
    return true;
}

bool is_core_dll_enabled(std::wstring_view store_dir) {
    static_cast<void>(store_dir);
    return true;
}

bool invoke_workshop_lua_hook(const WorkshopHookQuery& query, char* out_buf, DWORD out_cap, DWORD& out_len) {
    out_len = 0;
    if (out_buf == nullptr || out_cap == 0UL || !is_id_token(query.mod_id) || !is_id_token(query.hook_name) ||
        query.arg.size() > kMaxWorkshopHookArgBytes) {
        return false;
    }
    WorkshopLuaHookFn fn = nullptr;
    HookRegistry& reg = hook_registry();
    AcquireSRWLockShared(&reg.lock);
    for (const auto& slot : reg.slots) {
        if (slot.active && str_view(slot.mod_id) == query.mod_id && str_view(slot.hook_name) == query.hook_name) {
            fn = slot.fn;
            break;
        }
    }
    ReleaseSRWLockShared(&reg.lock);
    if (fn == nullptr) {
        return false;
    }
    std::array<char, kMaxWorkshopHookArgBytes + 1U> arg_nul{};
    if (!query.arg.empty()) {
        std::memcpy(arg_nul.data(), query.arg.data(), query.arg.size());
    }
    arg_nul[query.arg.size()] = '\0';
    const DWORD cap = out_cap <= kMaxWorkshopHookOutBytes ? out_cap : static_cast<DWORD>(kMaxWorkshopHookOutBytes);
    const DWORD written = fn(arg_nul.data(), out_buf, cap);
    if (written >= cap) {
        return false;
    }
    out_buf[written] = '\0';
    out_len = written;
    return true;
}

void reset_workshop_lua_hooks() {
    HookRegistry& reg = hook_registry();
    AcquireSRWLockExclusive(&reg.lock);
    for (auto& slot : reg.slots) {
        slot = {};
    }
    reg.active_mod_id = {};
    reg.active_store_len = 0;
    reg.active_store_dir[0] = L'\0';
    ReleaseSRWLockExclusive(&reg.lock);
}

bool parse_enabled_dlls_json(std::string_view json_text, EnabledDllList& out) {
    return parse_enabled_dlls_impl(json_text, out, false) == EnabledParseErr::kOk;
}

bool serialize_enabled_dlls_json(const EnabledDllList& entries, JsonBuffer& out_buf) {
    out_buf.len = 0;
    auto* d = out_buf.data.data();
    const std::size_t cap = out_buf.data.size();
    if (!append_chars(d, cap, out_buf.len, R"({"mods":[)")) {
        return false;
    }
    for (std::size_t i = 0; i < entries.count; ++i) {
        if (i > 0U && !append_chars(d, cap, out_buf.len, ",")) {
            return false;
        }
        if (!serialize_one_entry(entries.items[i], out_buf)) {
            return false;
        }
    }
    return append_chars(d, cap, out_buf.len, "]}");
}

bool compute_file_sha256_hex(const wchar_t* path, FixedStr<64>& out_hex) {
    out_hex = {};
    if (path == nullptr) {
        return false;
    }
    HANDLE file = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_SEQUENTIAL_SCAN | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return false;
    }
    BY_HANDLE_FILE_INFORMATION info{};
    if (GetFileInformationByHandle(file, &info) == 0 || (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0UL) {
        static_cast<void>(CloseHandle(file));
        return false;
    }
    HCRYPTPROV provider = 0;
    if (CryptAcquireContextW(&provider, nullptr, MS_ENH_RSA_AES_PROV_W, PROV_RSA_AES,
                             CRYPT_VERIFYCONTEXT | CRYPT_SILENT) == 0) {
        static_cast<void>(CloseHandle(file));
        return false;
    }
    HCRYPTHASH hash = 0;
    bool ok = false;
    if (CryptCreateHash(provider, CALG_SHA_256, 0, 0, &hash) != 0) {
        ok = hash_handle_sha256(file, hash, out_hex);
        static_cast<void>(CryptDestroyHash(hash));
    }
    static_cast<void>(CryptReleaseContext(provider, 0));
    static_cast<void>(CloseHandle(file));
    return ok;
}

void scan_workshop_manifests(std::wstring_view workshop_root, WorkshopManifestList& out) {
    out.count = 0;
    StorePath pattern{};
    std::size_t pos = 0;
    if (workshop_root.empty() || !append_wstr(pattern.data(), pattern.size(), pos, workshop_root)) {
        return;
    }
    if (workshop_root.back() != L'\\' && workshop_root.back() != L'/' &&
        !append_wstr(pattern.data(), pattern.size(), pos, L"\\")) {
        return;
    }
    if (!append_wstr(pattern.data(), pattern.size(), pos, L"*")) {
        return;
    }
    WIN32_FIND_DATAW fd{};
    HANDLE find = FindFirstFileW(pattern.data(), &fd);
    if (find == INVALID_HANDLE_VALUE) {
        return;
    }
    bool more = true;
    while (more && out.count < kMaxWorkshopMods) {
        try_collect_workshop_item(workshop_root, fd, out);
        more = (FindNextFileW(find, &fd) != 0);
    }
    static_cast<void>(FindClose(find));
    sort_and_dedup_manifests(out);
}

void sort_workshop_manifests(const WorkshopManifestList& input, WorkshopManifestList& out_ordered,
                             DepFailureList& out_failed) {
    out_ordered.count = 0;
    out_failed.count = 0;
    std::array<std::uint8_t, kMaxWorkshopMods> state{};
    while (mark_missing_dep_pass(input, state, out_failed)) {
    }
    while (run_dep_pass(input, state, out_ordered)) {
    }
    for (std::size_t i = 0; i < input.count; ++i) {
        if (state[i] == 0U) {
            auto& f = out_failed.items[out_failed.count++];
            f.mod_id = input.items[i].mod_id;
            f.workshop_id = input.items[i].workshop_id;
            str_assign(f.reason, "dependency_cycle");
        }
    }
}

WorkshopSummary run_workshop_loader(const WorkshopConfig& cfg) {
    WorkshopSummary summary{};
    static EnabledDllList entries{};
    static JsonBuffer raw_cfg{};
    entries.count = 0;
    if (read_store_file(cfg.store_dir, StoreFile::kEnabledDlls, raw_cfg) == StoreErr::kOk) {
        static_cast<void>(parse_enabled_dlls_json(buf_view(raw_cfg), entries));
    }
    bool dirty = false;
    apply_crash_recovery(cfg, entries, summary, dirty);
    if (!cfg.dry_run && dirty && serialize_enabled_dlls_json(entries, raw_cfg)) {
        static_cast<void>(write_store_json(cfg.store_dir, StoreFile::kEnabledDlls, buf_view(raw_cfg)));
    }

    static WorkshopManifestList discovered{};
    scan_workshop_manifests(cfg.workshop_root, discovered);
    summary.discovered = static_cast<DWORD>(discovered.count);

    static WorkshopManifestList verified{};
    verified.count = 0;
    const bool core_dirty = collect_verified_candidates(cfg, discovered, entries, verified, summary);

    static WorkshopManifestList ordered{};
    static DepFailureList dep_failed{};
    sort_workshop_manifests(verified, ordered, dep_failed);
    for (std::size_t i = 0; i < dep_failed.count; ++i) {
        const auto& fail = dep_failed.items[i];
        const int idx = find_enabled_entry_idx(entries, str_view(fail.mod_id), str_view(fail.workshop_id));
        if (idx >= 0) {
            entries.items[static_cast<std::size_t>(idx)].status = fail.reason;
        }
        summary.skipped += 1UL;
        log_mod_event(cfg,
                      {.mod_id = str_view(fail.mod_id), .status = str_view(fail.reason), .detail = "dependency_order"});
    }
    execute_ordered_loads(cfg, ordered, entries, summary);
    if (!cfg.dry_run) {
        static_cast<void>(clear_boot_latch(cfg.store_dir));
        if ((dirty || core_dirty || summary.enabled > 0UL) && serialize_enabled_dlls_json(entries, raw_cfg)) {
            static_cast<void>(write_store_json(cfg.store_dir, StoreFile::kEnabledDlls, buf_view(raw_cfg)));
        }
    }
    return summary;
}

} // namespace tgwv2
