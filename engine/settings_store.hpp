#ifndef TGWV2_SETTINGS_STORE_HPP
#define TGWV2_SETTINGS_STORE_HPP

#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <string_view>

namespace tgwv2 {

inline constexpr std::size_t kMaxStoreJsonBytes = 65536U;
inline constexpr std::size_t kMaxReportLineBytes = 512U;
inline constexpr std::size_t kStorePathCap = MAX_PATH;

using StorePath = std::array<wchar_t, kStorePathCap>;

struct JsonBuffer {
    std::array<char, kMaxStoreJsonBytes> data{};
    std::size_t len = 0;
};

inline std::string_view buf_view(const JsonBuffer& buf) {
    return {buf.data.data(), buf.len};
}

struct SliceSpan {
    std::size_t pos = 0;
    std::size_t count = std::string_view::npos;
};

inline std::string_view sv_slice(std::string_view src, SliceSpan span) {
    if (span.pos >= src.size()) {
        return {};
    }
    const std::size_t avail = src.size() - span.pos;
    const std::size_t take = span.count < avail ? span.count : avail;
    return {src.data() + span.pos, take};
}

enum class StoreFile : std::uint8_t {
    kModSettings = 0,
    kEnabledDlls = 1,
    kBootPending = 2,
    kLoaderReport = 3,
    kClientBootPending = 4,
    kClientDisabled = 5,
    kGraphicsBootPending = 6,
    kGraphicsDisabled = 7,
};

enum class StoreErr : std::uint8_t {
    kOk = 0,
    kNoBaseDir = 1,
    kInvalidJson = 2,
    kTooLarge = 3,
    kNotFound = 4,
    kReparseRefused = 5,
    kIoFailed = 6,
};

enum class ColourLook : std::uint8_t {
    kWarm = 0,
    kNeutralDaylight = 1,
};

enum class SettingLoadSource : std::uint8_t {
    kDefault = 0,
    kStore = 1,
    kFallback = 2,
};

struct ColourLookLoad {
    ColourLook look = ColourLook::kNeutralDaylight;
    SettingLoadSource source = SettingLoadSource::kDefault;
};

struct RemainsSettingLoad {
    bool keep_bodies_and_shell_holes = true;
    SettingLoadSource source = SettingLoadSource::kDefault;
};

// Fixed leaf names under the add-on's own config directory; Lua can never pass paths or file names.
std::wstring_view store_leaf_name(StoreFile file);

// Parse a strict colour look token ("warm" | "neutral_daylight"); returns false on any other value.
bool parse_colour_look_token(std::string_view token, ColourLook& out_look);

// Return the canonical token string ("warm" | "neutral_daylight") for a ColourLook value.
std::string_view colour_look_token(ColourLook look);

// Return the canonical source token ("default" | "store" | "fallback") for a SettingLoadSource value.
std::string_view setting_load_source_token(SettingLoadSource source);

// Validate a bounded JSON object payload ({...}) with no NUL/control bytes and no recursion.
bool is_valid_json_object(std::string_view text);

// Decode a quoted JSON string token ("...") into dst, unescaping standard JSON escapes.
bool json_decode_string(std::string_view raw_quoted, char* dst, std::size_t cap, std::size_t& out_len);

// Find a top-level key in a JSON object without matching nested keys or string values.
bool json_object_find_value(std::string_view obj_json, const char* key, std::string_view& out_value);

// Iterate top-level elements of a JSON array ([...]); pass cursor = 0 on the first call.
bool json_array_next_element(std::string_view arr_json, std::size_t& cursor, std::string_view& out_elem);

// Extract a valid ui.colour_look ("warm" | "neutral_daylight") from a JSON object string.
bool extract_colour_look_from_json(std::string_view json_text, ColourLook& out_look);

// Splice ui.colour_look into a validated existing JSON object, preserving all unrelated keys verbatim.
// Fails closed on malformed JSON, duplicate target keys, non-object "ui", or size overflow.
StoreErr splice_colour_look_json(std::string_view existing_json, ColourLook look, JsonBuffer& out_buf);

// Extract a valid mods.v2_battlefield.keep_bodies_and_shell_holes boolean from a JSON object string.
bool extract_keep_bodies_and_shell_holes_from_json(std::string_view json_text, bool& out_keep);

// Classify mods.v2_battlefield.keep_bodies_and_shell_holes from a JSON object string (default true when absent).
RemainsSettingLoad classify_keep_bodies_and_shell_holes_json(std::string_view json_text);

// Splice mods.v2_battlefield.keep_bodies_and_shell_holes into a validated existing JSON object, preserving all
// unrelated keys verbatim. Fails closed on malformed JSON, duplicate keys, non-object containers, or overflow.
StoreErr splice_keep_bodies_and_shell_holes_json(std::string_view existing_json, bool keep, JsonBuffer& out_buf);

// Read-only lookup of mods.v2_battlefield.keep_bodies_and_shell_holes (never creates or modifies files; default true).
RemainsSettingLoad load_keep_bodies_and_shell_holes_with_source(std::wstring_view base_dir);

// Cross-process serialized read-splice-write of mods.v2_battlefield.keep_bodies_and_shell_holes in mod_settings.json.
StoreErr write_keep_bodies_and_shell_holes(std::wstring_view base_dir, bool keep);

// Read one fixed store file (enforces reparse-point refusal and kMaxStoreJsonBytes).
StoreErr read_store_file(std::wstring_view base_dir, StoreFile file, JsonBuffer& out_buf);

// Atomically write one fixed JSON store file (validated JSON object, flushed tmp + replace).
StoreErr write_store_json(std::wstring_view base_dir, StoreFile file, std::string_view json_text);

// Read-only lookup of ui.colour_look with verified origin (never creates or modifies files; defaults to
// kNeutralDaylight).
ColourLookLoad load_colour_look_with_source(std::wstring_view base_dir);

// Cross-process serialized read-splice-write of ui.colour_look in mod_settings.json.
// Creates {"schema":1,"ui":{"colour_look":"<mode>"},"mods":{}} only on kNotFound; fails closed on corrupt/oversize.
StoreErr write_colour_look(std::wstring_view base_dir, ColourLook look);

// Cross-process serialized Settings_Write for mod_settings.json that preserves any valid on-disk ui.colour_look
// so stale or unrelated Settings_Write calls can never erase or revert a newer Set_Colour_Look choice.
StoreErr write_mod_settings_preserving_colour_look(std::wstring_view base_dir, std::string_view incoming_json);

// Delete one fixed store file if present (used by crash_latch clear).
StoreErr delete_store_file(std::wstring_view base_dir, StoreFile file);

// Check whether a fixed store file exists as a regular non-reparse file.
bool store_file_exists(std::wstring_view base_dir, StoreFile file);

// Append one plain-English line to loader-report.txt (Keel-style human-readable report).
StoreErr append_loader_report(std::wstring_view base_dir, std::string_view line);

} // namespace tgwv2

#endif
