#include "crash_latch.hpp"

#include <algorithm>
#include <array>
#include <cstring>
#include <ranges>

namespace tgwv2 {
namespace {

bool is_safe_token(std::string_view s) {
    if (s.empty() || s.size() > kLatchTokenCap) {
        return false;
    }
    return std::ranges::all_of(s, [](char c) {
        const bool alnum = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
        return alnum || c == '_' || c == '.' || c == '-';
    });
}

void assign_token(LatchToken& dst, std::string_view src) {
    dst.len = src.size() <= kLatchTokenCap ? src.size() : kLatchTokenCap;
    for (std::size_t i = 0; i < dst.len; ++i) {
        dst.data[i] = src[i];
    }
    dst.data[dst.len] = '\0';
}

bool append_str(char* buf, std::size_t cap, std::size_t& pos, std::string_view src) {
    if (pos + src.size() > cap) {
        return false;
    }
    for (const char c : src) {
        buf[pos++] = c;
    }
    return true;
}

bool extract_json_string_field(std::string_view json, const char* key, LatchToken& out) {
    out = {};
    std::string_view raw_val{};
    if (!json_object_find_value(json, key, raw_val)) {
        return false;
    }
    std::size_t decoded_len = 0;
    if (!json_decode_string(raw_val, out.data.data(), kLatchTokenCap, decoded_len)) {
        out = {};
        return false;
    }
    out.len = decoded_len;
    out.data[out.len] = '\0';
    return true;
}

} // namespace

bool parse_boot_pending_json(std::string_view json_text, PendingBoot& out) {
    out = {};
    if (!is_valid_json_object(json_text)) {
        return false;
    }
    LatchToken mod_id{};
    LatchToken wid{};
    if (!extract_json_string_field(json_text, "mod_id", mod_id) || !is_safe_token(token_view(mod_id))) {
        return false;
    }
    if (extract_json_string_field(json_text, "workshop_id", wid) && wid.len > 0U && !is_safe_token(token_view(wid))) {
        return false;
    }
    out.mod_id = mod_id;
    out.workshop_id = wid;
    return true;
}

bool peek_stale_boot_latch(std::wstring_view base_dir, PendingBoot& out) {
    out = {};
    if (!store_file_exists(base_dir, StoreFile::kBootPending)) {
        return false;
    }
    static JsonBuffer buf{};
    const StoreErr err = read_store_file(base_dir, StoreFile::kBootPending, buf);
    if (err != StoreErr::kOk || !parse_boot_pending_json(buf_view(buf), out)) {
        assign_token(out.mod_id, "unknown");
        assign_token(out.workshop_id, "0");
    }
    return true;
}

bool recover_stale_boot_latch(std::wstring_view base_dir, PendingBoot& out) {
    if (!peek_stale_boot_latch(base_dir, out)) {
        return false;
    }
    static_cast<void>(delete_store_file(base_dir, StoreFile::kBootPending));
    std::array<char, kMaxReportLineBytes> line{};
    std::size_t pos = 0;
    static_cast<void>(append_str(line.data(), line.size(), pos, "[TGWV2] CRASH_RECOVERY auto-disabled mod="));
    static_cast<void>(append_str(line.data(), line.size(), pos, token_view(out.mod_id)));
    if (out.workshop_id.len > 0U) {
        static_cast<void>(append_str(line.data(), line.size(), pos, " workshop_id="));
        static_cast<void>(append_str(line.data(), line.size(), pos, token_view(out.workshop_id)));
    }
    static_cast<void>(append_str(line.data(), line.size(), pos, " reason=startup_crash_boot_pending"));
    static_cast<void>(append_loader_report(base_dir, std::string_view(line.data(), pos)));
    return true;
}

StoreErr arm_boot_latch(std::wstring_view base_dir, std::string_view mod_id, std::string_view workshop_id) {
    if (!is_safe_token(mod_id) || (!workshop_id.empty() && !is_safe_token(workshop_id))) {
        return StoreErr::kInvalidJson;
    }
    std::array<char, 256> json{};
    std::size_t pos = 0;
    const bool ok = append_str(json.data(), json.size(), pos, R"({"mod_id":")") &&
                    append_str(json.data(), json.size(), pos, mod_id) &&
                    append_str(json.data(), json.size(), pos, R"(","workshop_id":")") &&
                    append_str(json.data(), json.size(), pos, workshop_id) &&
                    append_str(json.data(), json.size(), pos, R"("})");
    if (!ok) {
        return StoreErr::kTooLarge;
    }
    return write_store_json(base_dir, StoreFile::kBootPending, std::string_view(json.data(), pos));
}

StoreErr clear_boot_latch(std::wstring_view base_dir) {
    return delete_store_file(base_dir, StoreFile::kBootPending);
}

} // namespace tgwv2
