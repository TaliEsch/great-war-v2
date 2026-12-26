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

bool append_chars(char* dst, std::size_t cap, std::size_t& pos, std::string_view src) {
    if (pos + src.size() > cap) {
        return false;
    }
    for (const char c : src) {
        dst[pos++] = c;
    }
    return true;
}

bool append_escaped_chars(char* dst, std::size_t cap, std::size_t& pos, std::string_view src) {
    if (pos + src.size() > cap) {
        return false;
    }
    for (const char c : src) {
        const auto u = static_cast<unsigned char>(c);
        dst[pos++] = (u < 0x20U || c == '"' || c == '\\') ? '_' : c;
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

std::size_t find_key_value_pos(std::string_view obj, const char* key) {
    std::array<char, 40> needle{};
    std::size_t nlen = 0;
    if (!append_chars(needle.data(), needle.size(), nlen, "\"") ||
        !append_chars(needle.data(), needle.size(), nlen, key) ||
        !append_chars(needle.data(), needle.size(), nlen, "\"")) {
        return std::string_view::npos;
    }
    std::size_t pos = obj.find(std::string_view(needle.data(), nlen));
    if (pos == std::string_view::npos) {
        return std::string_view::npos;
    }
    pos += nlen;
    while (pos < obj.size() && (obj[pos] == ' ' || obj[pos] == '\t' || obj[pos] == '\r' || obj[pos] == '\n')) {
        ++pos;
    }
    if (pos >= obj.size() || obj[pos] != ':') {
        return std::string_view::npos;
    }
    ++pos;
    while (pos < obj.size() && (obj[pos] == ' ' || obj[pos] == '\t' || obj[pos] == '\r' || obj[pos] == '\n')) {
        ++pos;
    }
    return pos;
}

template <std::size_t Cap> bool read_json_str(std::string_view obj, const char* key, FixedStr<Cap>& out) {
    out = {};
    std::size_t pos = find_key_value_pos(obj, key);
    if (pos == std::string_view::npos || pos >= obj.size() || obj[pos] != '"') {
        return false;
    }
    ++pos;
    const std::size_t end = obj.find('"', pos);
    if (end == std::string_view::npos || end - pos > Cap) {
        return false;
    }
    str_assign(out, sv_slice(obj, {.pos = pos, .count = end - pos}));
    return true;
}

bool read_json_u32(std::string_view obj, const char* key, DWORD& out) {
    out = 0;
    std::size_t pos = find_key_value_pos(obj, key);
    if (pos == std::string_view::npos || pos >= obj.size() || obj[pos] < '0' || obj[pos] > '9') {
        return false;
    }
    std::uint64_t val = 0;
    while (pos < obj.size() && obj[pos] >= '0' && obj[pos] <= '9') {
        val = (val * 10U) + static_cast<std::uint64_t>(obj[pos++] - '0');
        if (val > 0xFFFFFFFFULL) {
            return false;
        }
    }
    out = static_cast<DWORD>(val);
    return true;
}

bool read_json_bool(std::string_view obj, const char* key, bool& out) {
    out = false;
    const std::size_t pos = find_key_value_pos(obj, key);
    if (pos == std::string_view::npos) {
        return false;
    }
    if (sv_slice(obj, {.pos = pos, .count = 4U}) == "true") {
        out = true;
        return true;
    }
    if (sv_slice(obj, {.pos = pos, .count = 5U}) == "false") {
        out = false;
        return true;
    }
    return false;
}

bool read_requires_array(std::string_view obj, WorkshopManifest& out) {
    out.requires_count = 0;
    const std::size_t pos = find_key_value_pos(obj, "requires");
    if (pos == std::string_view::npos) {
        return true;
    }
    if (pos >= obj.size() || obj[pos] != '[') {
        return false;
    }
    const std::size_t close = obj.find(']', pos + 1U);
    if (close == std::string_view::npos) {
        return false;
    }
    const std::string_view inner = sv_slice(obj, {.pos = pos + 1U, .count = close - pos - 1U});
    std::size_t cur = 0;
    while (cur < inner.size()) {
        const std::size_t q1 = inner.find('"', cur);
        if (q1 == std::string_view::npos) {
            break;
        }
        const std::size_t q2 = inner.find('"', q1 + 1U);
        if (q2 == std::string_view::npos || out.requires_count >= kMaxWorkshopDeps) {
            return false;
        }
        const std::string_view tok = sv_slice(inner, {.pos = q1 + 1U, .count = q2 - q1 - 1U});
        if (!is_id_token(tok)) {
            return false;
        }
        str_assign(out.requires_ids[out.requires_count++], tok);
        cur = q2 + 1U;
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

void log_mod_event(std::wstring_view store_dir, const ModLogEvent& ev) {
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
    static_cast<void>(append_loader_report(store_dir, std::string_view(line.data(), pos)));
}

int find_manifest_idx(const WorkshopManifestList& list, std::string_view mod_id) {
    for (std::size_t i = 0; i < list.count; ++i) {
        if (str_view(list.items[i].mod_id) == mod_id) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_entry_idx(const EnabledDllList& list, std::string_view mod_id) {
    for (std::size_t i = 0; i < list.count; ++i) {
        if (str_view(list.items[i].mod_id) == mod_id) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

bool verify_enabled_candidate(const WorkshopConfig& cfg, const WorkshopManifest& man, EnabledDllEntry& entry) {
    if (man.target_build != cfg.game_build || man.abi != cfg.loader_abi) {
        str_assign(entry.status, "incompatible_build");
        log_mod_event(
            cfg.store_dir,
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
            cfg.store_dir,
            {.mod_id = str_view(entry.mod_id), .status = str_view(entry.status), .detail = "dll_missing_or_reparse"});
        return false;
    }
    if (!is_hex64(str_view(entry.sha256)) || str_view(live_sha) != str_view(entry.sha256)) {
        str_assign(entry.status, "paused_updated_reconfirm");
        log_mod_event(cfg.store_dir, {
                                         .mod_id = str_view(entry.mod_id),
                                         .status = str_view(entry.status),
                                         .detail = "sha256_changed_reconfirm_required",
                                     });
        return false;
    }
    return true;
}

bool load_one_workshop_dll(const WorkshopConfig& cfg, const WorkshopManifest& man, EnabledDllEntry& entry) {
    if (cfg.dry_run) {
        str_assign(entry.status, "loaded");
        log_mod_event(cfg.store_dir, {.mod_id = str_view(man.mod_id), .status = "loaded", .detail = "dry_run"});
        return true;
    }
    if (arm_boot_latch(cfg.store_dir, str_view(man.mod_id), str_view(man.workshop_id)) != StoreErr::kOk) {
        str_assign(entry.status, "latch_error");
        log_mod_event(cfg.store_dir, {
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
            cfg.store_dir,
            {.mod_id = str_view(man.mod_id), .status = str_view(entry.status), .detail = "LoadLibraryExW_failed"});
        return false;
    }
    auto* init_fn = reinterpret_cast<WorkshopInitFn>(GetProcAddress(mod, "tgwv2_workshop_init"));
    if (init_fn != nullptr && init_fn(cfg.loader_abi, man.mod_id.data.data()) == 0UL) {
        static_cast<void>(FreeLibrary(mod));
        str_assign(entry.status, "init_failed");
        log_mod_event(cfg.store_dir, {
                                         .mod_id = str_view(man.mod_id),
                                         .status = str_view(entry.status),
                                         .detail = "tgwv2_workshop_init_returned_0",
                                     });
        return false;
    }
    str_assign(entry.status, "loaded");
    log_mod_event(cfg.store_dir, {.mod_id = str_view(man.mod_id), .status = "loaded", .detail = str_view(man.version)});
    return true;
}

void apply_crash_recovery(std::wstring_view store_dir, EnabledDllList& entries, WorkshopSummary& out, bool& dirty) {
    PendingBoot crashed{};
    if (!recover_stale_boot_latch(store_dir, crashed)) {
        return;
    }
    out.crash_recovered = true;
    str_assign(out.recovered_mod_id, token_view(crashed.mod_id));
    for (std::size_t i = 0; i < entries.count; ++i) {
        if (str_view(entries.items[i].mod_id) == token_view(crashed.mod_id)) {
            entries.items[i].enabled = false;
            str_assign(entries.items[i].status, "crashed_auto_disabled");
            dirty = true;
        }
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

bool extract_array_bounds(std::string_view json_text, const char* key, std::size_t& start, std::size_t& end) {
    const std::size_t arr_pos = find_key_value_pos(json_text, key);
    if (arr_pos == std::string_view::npos || arr_pos >= json_text.size() || json_text[arr_pos] != '[') {
        return false;
    }
    const std::size_t arr_end = json_text.find(']', arr_pos + 1U);
    if (arr_end == std::string_view::npos) {
        return false;
    }
    start = arr_pos + 1U;
    end = arr_end;
    return true;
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
        const int idx = find_manifest_idx(input, str_view(man.requires_ids[d]));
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

void collect_verified_candidates(const WorkshopConfig& cfg, const WorkshopManifestList& discovered,
                                 EnabledDllList& entries, WorkshopManifestList& verified, WorkshopSummary& summary) {
    for (std::size_t i = 0; i < entries.count; ++i) {
        auto& e = entries.items[i];
        if (!e.enabled) {
            continue;
        }
        summary.enabled += 1UL;
        const int idx = find_manifest_idx(discovered, str_view(e.mod_id));
        if (idx < 0) {
            e.enabled = false;
            str_assign(e.status, "removed_auto_disabled");
            summary.skipped += 1UL;
            log_mod_event(cfg.store_dir,
                          {.mod_id = str_view(e.mod_id), .status = str_view(e.status), .detail = "manifest_removed"});
        } else if (verify_enabled_candidate(cfg, discovered.items[static_cast<std::size_t>(idx)], e)) {
            verified.items[verified.count++] = discovered.items[static_cast<std::size_t>(idx)];
        } else {
            summary.skipped += 1UL;
        }
    }
}

void execute_ordered_loads(const WorkshopConfig& cfg, const WorkshopManifestList& ordered, EnabledDllList& entries,
                           WorkshopSummary& summary) {
    for (std::size_t i = 0; i < ordered.count; ++i) {
        const int idx = find_entry_idx(entries, str_view(ordered.items[i].mod_id));
        if (idx < 0) {
            continue;
        }
        if (load_one_workshop_dll(cfg, ordered.items[i], entries.items[static_cast<std::size_t>(idx)])) {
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
           append_escaped_chars(d, cap, out_buf.len, str_view(e.mod_id)) &&
           append_chars(d, cap, out_buf.len, R"(","workshop_id":")") &&
           append_escaped_chars(d, cap, out_buf.len, str_view(e.workshop_id)) &&
           append_chars(d, cap, out_buf.len, R"(","enabled":)") &&
           append_chars(d, cap, out_buf.len, e.enabled ? "true" : "false") &&
           append_chars(d, cap, out_buf.len, R"(,"sha256":")") &&
           append_escaped_chars(d, cap, out_buf.len, str_view(e.sha256)) &&
           append_chars(d, cap, out_buf.len, R"(","status":")") &&
           append_escaped_chars(d, cap, out_buf.len, str_view(e.status)) && append_chars(d, cap, out_buf.len, R"("})");
}

} // namespace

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

bool parse_enabled_dlls_json(std::string_view json_text, EnabledDllList& out) {
    out.count = 0;
    std::size_t pos = 0;
    std::size_t arr_end = 0;
    if (!is_valid_json_object(json_text) || !extract_array_bounds(json_text, "mods", pos, arr_end)) {
        return false;
    }
    while (pos < arr_end && out.count < kMaxWorkshopMods) {
        const std::size_t open = json_text.find('{', pos);
        if (open == std::string_view::npos || open >= arr_end) {
            break;
        }
        const std::size_t close = json_text.find('}', open + 1U);
        if (close == std::string_view::npos || close >= arr_end) {
            return false;
        }
        EnabledDllEntry entry{};
        if (parse_one_enabled_object(sv_slice(json_text, {.pos = open, .count = close - open + 1U}), entry)) {
            out.items[out.count++] = entry;
        }
        pos = close + 1U;
    }
    return true;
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
    std::sort(
        out.items.begin(), out.items.begin() + static_cast<std::ptrdiff_t>(out.count),
        [](const WorkshopManifest& a, const WorkshopManifest& b) { return str_view(a.mod_id) < str_view(b.mod_id); });
}

void sort_workshop_manifests(const WorkshopManifestList& input, WorkshopManifestList& out_ordered,
                             DepFailureList& out_failed) {
    out_ordered.count = 0;
    out_failed.count = 0;
    std::array<std::uint8_t, kMaxWorkshopMods> state{};
    for (std::size_t i = 0; i < input.count; ++i) {
        const auto& man = input.items[i];
        bool missing = false;
        for (std::size_t d = 0; d < man.requires_count; ++d) {
            if (find_manifest_idx(input, str_view(man.requires_ids[d])) < 0) {
                missing = true;
                break;
            }
        }
        if (missing) {
            state[i] = 1U;
            auto& f = out_failed.items[out_failed.count++];
            f.mod_id = man.mod_id;
            str_assign(f.reason, "missing_dependency");
        }
    }
    while (run_dep_pass(input, state, out_ordered)) {
    }
    for (std::size_t i = 0; i < input.count; ++i) {
        if (state[i] == 0U) {
            auto& f = out_failed.items[out_failed.count++];
            f.mod_id = input.items[i].mod_id;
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
    apply_crash_recovery(cfg.store_dir, entries, summary, dirty);

    static WorkshopManifestList discovered{};
    scan_workshop_manifests(cfg.workshop_root, discovered);
    summary.discovered = static_cast<DWORD>(discovered.count);

    static WorkshopManifestList verified{};
    verified.count = 0;
    collect_verified_candidates(cfg, discovered, entries, verified, summary);

    static WorkshopManifestList ordered{};
    static DepFailureList dep_failed{};
    sort_workshop_manifests(verified, ordered, dep_failed);
    for (std::size_t i = 0; i < dep_failed.count; ++i) {
        const auto& fail = dep_failed.items[i];
        const int idx = find_entry_idx(entries, str_view(fail.mod_id));
        if (idx >= 0) {
            entries.items[static_cast<std::size_t>(idx)].status = fail.reason;
        }
        summary.skipped += 1UL;
        log_mod_event(cfg.store_dir,
                      {.mod_id = str_view(fail.mod_id), .status = str_view(fail.reason), .detail = "dependency_order"});
    }
    execute_ordered_loads(cfg, ordered, entries, summary);
    static_cast<void>(clear_boot_latch(cfg.store_dir));
    if ((dirty || summary.enabled > 0UL) && serialize_enabled_dlls_json(entries, raw_cfg)) {
        static_cast<void>(write_store_json(cfg.store_dir, StoreFile::kEnabledDlls, buf_view(raw_cfg)));
    }
    return summary;
}

} // namespace tgwv2
