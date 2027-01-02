#ifndef TGWV2_WORKSHOP_LOADER_HPP
#define TGWV2_WORKSHOP_LOADER_HPP

#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <string_view>

#include "settings_store.hpp"

namespace tgwv2 {

inline constexpr std::size_t kMaxWorkshopMods = 64U;
inline constexpr std::size_t kMaxWorkshopDeps = 8U;
inline constexpr std::size_t kMaxWorkshopLuaHooks = 16U;
inline constexpr std::size_t kMaxHooksPerWorkshopMod = 4U;
inline constexpr std::size_t kMaxWorkshopLogMsgBytes = 256U;
inline constexpr std::size_t kMaxWorkshopHookArgBytes = 256U;
inline constexpr std::size_t kMaxWorkshopHookOutBytes = 512U;
inline constexpr DWORD kWorkshopLoaderAbi = 1UL;

using WorkshopInitFn = DWORD(__stdcall*)(DWORD abi, const char* mod_id);
// Bounded string-in / string-out callback registered by a Workshop DLL (never receives lua_State*).
// Note: Workshop DLLs are native code and are NOT sandboxed.
using WorkshopLuaHookFn = DWORD(__stdcall*)(const char* arg, char* out_buf, DWORD out_cap);

struct WorkshopHostApi {
    DWORD abi = 0;
    DWORD size = 0;
    bool(__stdcall* write_log)(const char* mod_id, const char* msg) = nullptr;
    bool(__stdcall* register_lua_hook)(const char* mod_id, const char* hook_name, WorkshopLuaHookFn fn) = nullptr;
};

using WorkshopInitHostFn = DWORD(__stdcall*)(const WorkshopHostApi* host, const char* mod_id);

template <std::size_t Cap> struct FixedStr {
    std::array<char, Cap + 1U> data{};
    std::size_t len = 0;
};

template <std::size_t Cap> inline std::string_view str_view(const FixedStr<Cap>& s) {
    return {s.data.data(), s.len};
}

template <std::size_t Cap> inline void str_assign(FixedStr<Cap>& dst, std::string_view src) {
    dst.len = src.size() <= Cap ? src.size() : Cap;
    for (std::size_t i = 0; i < dst.len; ++i) {
        dst.data[i] = src[i];
    }
    dst.data[dst.len] = '\0';
}

struct WorkshopManifest {
    FixedStr<24> workshop_id{};
    FixedStr<64> mod_id{};
    FixedStr<128> name{};
    FixedStr<32> version{};
    FixedStr<64> dll_leaf{};
    DWORD target_build = 0;
    DWORD abi = 0;
    std::array<FixedStr<64>, kMaxWorkshopDeps> requires_ids{};
    std::size_t requires_count = 0;
};

struct WorkshopManifestList {
    std::array<WorkshopManifest, kMaxWorkshopMods> items{};
    std::size_t count = 0;
};

struct EnabledDllEntry {
    FixedStr<64> mod_id{};
    FixedStr<24> workshop_id{};
    bool enabled = false;
    FixedStr<64> sha256{};
    FixedStr<32> status{};
};

struct EnabledDllList {
    std::array<EnabledDllEntry, kMaxWorkshopMods> items{};
    std::size_t count = 0;
};

struct DepFailure {
    FixedStr<64> mod_id{};
    FixedStr<24> workshop_id{};
    FixedStr<32> reason{};
};

struct DepFailureList {
    std::array<DepFailure, kMaxWorkshopMods> items{};
    std::size_t count = 0;
};

struct WorkshopConfig {
    std::wstring_view store_dir;
    std::wstring_view workshop_root;
    DWORD game_build = 0;
    DWORD loader_abi = kWorkshopLoaderAbi;
    bool dry_run = false;
};

struct WorkshopSummary {
    DWORD discovered = 0;
    DWORD enabled = 0;
    DWORD loaded = 0;
    DWORD skipped = 0;
    bool crash_recovered = false;
    FixedStr<64> recovered_mod_id{};
};

// Parse one Workshop item's tgwv2_dll.json manifest (strict schema and leaf checks).
bool parse_workshop_manifest(std::string_view json_text, std::string_view workshop_id, WorkshopManifest& out);

// Parse and serialize enabled_dlls.json.
bool parse_enabled_dlls_json(std::string_view json_text, EnabledDllList& out);
bool serialize_enabled_dlls_json(const EnabledDllList& entries, JsonBuffer& out_buf);

// Compute lowercase hex SHA-256 of a regular non-reparse file.
bool compute_file_sha256_hex(const wchar_t* path, FixedStr<64>& out_hex);

// Scan <workshop_root>\<numeric_id>\tgwv2_dll.json for Workshop DLL mods.
void scan_workshop_manifests(std::wstring_view workshop_root, WorkshopManifestList& out);

// Topologically order verified enabled manifests; mods with missing deps or cycles go to out_failed.
void sort_workshop_manifests(const WorkshopManifestList& input, WorkshopManifestList& out_ordered,
                             DepFailureList& out_failed);

// Build a read-only JSON snapshot combining discovered Workshop DLLs and persisted enabled_dlls.json.
bool build_dll_state_json(const WorkshopConfig& cfg, bool is_test_kit, bool core_loaded, JsonBuffer& out_buf,
                          bool core_crash_stopped = false);

// Great War V2's own built-in core starts enabled and cannot be turned off by third-party lists.
bool is_core_dll_enabled(std::wstring_view store_dir);

struct WorkshopHookQuery {
    std::string_view mod_id;
    std::string_view hook_name;
    std::string_view arg;
};

// Invoke a bounded string-in / string-out hook registered by a loaded Workshop DLL on the server.
bool invoke_workshop_lua_hook(const WorkshopHookQuery& query, char* out_buf, DWORD out_cap, DWORD& out_len);

// Clear all registered Workshop Lua hooks (used by unit tests).
void reset_workshop_lua_hooks();

// Validate enabled_dlls JSON against the Workshop schema and atomically persist it to enabled_dlls.json.
StoreErr write_validated_enabled_dlls(std::wstring_view store_dir, std::string_view json_text);

// Load one verified Workshop DLL behind a scoped boot_pending.json crash latch.
bool load_one_workshop_dll(const WorkshopConfig& cfg, const WorkshopManifest& man, EnabledDllEntry& entry);

// Run the full startup sequence: crash recovery, discovery, verification, dep sort, guarded load, and report.
WorkshopSummary run_workshop_loader(const WorkshopConfig& cfg);

} // namespace tgwv2

#endif
