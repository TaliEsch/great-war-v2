#include "settings_store.hpp"

#include <array>
#include <cstdint>
#include <cstring>
#include <utility>

namespace tgwv2 {
namespace {

constexpr std::size_t kMaxJsonDepth = 32U;

struct JsonCursor {
    std::string_view src;
    std::size_t pos = 0;
};

enum class FrameKind : std::uint8_t {
    kObjectFirst = 0,
    kObjectNext = 1,
    kArrayFirst = 2,
    kArrayNext = 3,
};

struct FrameStack {
    std::array<FrameKind, kMaxJsonDepth> items{};
    std::size_t size = 0;
};

void skip_ws(JsonCursor& cur) {
    while (cur.pos < cur.src.size()) {
        const char c = cur.src[cur.pos];
        if (c != ' ' && c != '\t' && c != '\r' && c != '\n') {
            break;
        }
        ++cur.pos;
    }
}

char peek_ch(const JsonCursor& cur) {
    return cur.pos < cur.src.size() ? cur.src[cur.pos] : '\0';
}

bool is_hex_digit(char c) {
    return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
}

bool parse_json_escape(JsonCursor& cur) {
    if (cur.pos >= cur.src.size()) {
        return false;
    }
    const char esc = cur.src[cur.pos++];
    if (esc == '"' || esc == '\\' || esc == '/' || esc == 'b' || esc == 'f' || esc == 'n' || esc == 'r' || esc == 't') {
        return true;
    }
    if (esc != 'u' || cur.pos + 4U > cur.src.size()) {
        return false;
    }
    for (std::size_t i = 0; i < 4U; ++i) {
        if (!is_hex_digit(cur.src[cur.pos++])) {
            return false;
        }
    }
    return true;
}

bool parse_json_string(JsonCursor& cur) {
    if (peek_ch(cur) != '"') {
        return false;
    }
    ++cur.pos;
    while (cur.pos < cur.src.size()) {
        const auto ch = static_cast<unsigned char>(cur.src[cur.pos++]);
        if (ch < 0x20U) {
            return false;
        }
        if (ch == '"') {
            return true;
        }
        if (ch == '\\' && !parse_json_escape(cur)) {
            return false;
        }
    }
    return false;
}

bool parse_json_digits(JsonCursor& cur) {
    const std::size_t start = cur.pos;
    while (cur.pos < cur.src.size() && cur.src[cur.pos] >= '0' && cur.src[cur.pos] <= '9') {
        ++cur.pos;
    }
    return cur.pos > start;
}

bool parse_json_exponent(JsonCursor& cur) {
    const char c = peek_ch(cur);
    if (c != 'e' && c != 'E') {
        return true;
    }
    ++cur.pos;
    if (peek_ch(cur) == '+' || peek_ch(cur) == '-') {
        ++cur.pos;
    }
    return parse_json_digits(cur);
}

bool parse_json_number(JsonCursor& cur) {
    if (peek_ch(cur) == '-') {
        ++cur.pos;
    }
    if (peek_ch(cur) == '0') {
        ++cur.pos;
    } else if (!parse_json_digits(cur)) {
        return false;
    }
    if (peek_ch(cur) == '.') {
        ++cur.pos;
        if (!parse_json_digits(cur)) {
            return false;
        }
    }
    return parse_json_exponent(cur);
}

bool parse_json_literal(JsonCursor& cur, std::string_view lit) {
    if (sv_slice(cur.src, {.pos = cur.pos, .count = lit.size()}) != lit) {
        return false;
    }
    cur.pos += lit.size();
    return true;
}

bool parse_scalar_or_push(JsonCursor& cur, FrameStack& stack) {
    skip_ws(cur);
    const char c = peek_ch(cur);
    if (c == '{' || c == '[') {
        if (stack.size >= kMaxJsonDepth) {
            return false;
        }
        ++cur.pos;
        stack.items[stack.size++] = (c == '{' ? FrameKind::kObjectFirst : FrameKind::kArrayFirst);
        return true;
    }
    if (c == '"') {
        return parse_json_string(cur);
    }
    if (c == 't') {
        return parse_json_literal(cur, "true");
    }
    if (c == 'f') {
        return parse_json_literal(cur, "false");
    }
    if (c == 'n') {
        return parse_json_literal(cur, "null");
    }
    return parse_json_number(cur);
}

bool step_object_frame(JsonCursor& cur, FrameStack& stack) {
    const FrameKind kind = stack.items[stack.size - 1U];
    skip_ws(cur);
    if (peek_ch(cur) == '}') {
        ++cur.pos;
        stack.size -= 1U;
        return true;
    }
    if (kind == FrameKind::kObjectNext) {
        if (peek_ch(cur) != ',') {
            return false;
        }
        ++cur.pos;
        skip_ws(cur);
    }
    if (!parse_json_string(cur)) {
        return false;
    }
    skip_ws(cur);
    if (peek_ch(cur) != ':') {
        return false;
    }
    ++cur.pos;
    stack.items[stack.size - 1U] = FrameKind::kObjectNext;
    return parse_scalar_or_push(cur, stack);
}

bool step_array_frame(JsonCursor& cur, FrameStack& stack) {
    const FrameKind kind = stack.items[stack.size - 1U];
    skip_ws(cur);
    if (peek_ch(cur) == ']') {
        ++cur.pos;
        stack.size -= 1U;
        return true;
    }
    if (kind == FrameKind::kArrayNext) {
        if (peek_ch(cur) != ',') {
            return false;
        }
        ++cur.pos;
    }
    stack.items[stack.size - 1U] = FrameKind::kArrayNext;
    return parse_scalar_or_push(cur, stack);
}

bool drain_json_frames(JsonCursor& cur, FrameStack& stack) {
    while (stack.size > 0U) {
        const FrameKind top = stack.items[stack.size - 1U];
        const bool is_obj = (top == FrameKind::kObjectFirst || top == FrameKind::kObjectNext);
        const bool ok = is_obj ? step_object_frame(cur, stack) : step_array_frame(cur, stack);
        if (!ok) {
            return false;
        }
    }
    return true;
}

bool skip_json_value(JsonCursor& cur) {
    FrameStack stack{};
    return parse_scalar_or_push(cur, stack) && drain_json_frames(cur, stack);
}

int hex_nibble(char c) {
    const char lo = (c >= 'A' && c <= 'F') ? static_cast<char>(c - 'A' + 'a') : c;
    const std::size_t pos = std::string_view("0123456789abcdef").find(lo);
    return pos == std::string_view::npos ? -1 : static_cast<int>(pos);
}

bool decode_u_escape(JsonCursor& cur, char& out) {
    if (cur.pos + 4U > cur.src.size()) {
        return false;
    }
    const int h0 = hex_nibble(cur.src[cur.pos]);
    const int h1 = hex_nibble(cur.src[cur.pos + 1U]);
    const int h2 = hex_nibble(cur.src[cur.pos + 2U]);
    const int h3 = hex_nibble(cur.src[cur.pos + 3U]);
    if (h0 != 0 || h1 != 0 || h2 < 0 || h3 < 0) {
        return false;
    }
    const unsigned val = (static_cast<unsigned>(h2) << 4U) | static_cast<unsigned>(h3);
    if (val < 0x20U || val >= 0x7FU) {
        return false;
    }
    out = static_cast<char>(val);
    cur.pos += 4U;
    return true;
}

bool decode_escape_char(JsonCursor& cur, char& out) {
    if (cur.pos >= cur.src.size()) {
        return false;
    }
    const char esc = cur.src[cur.pos++];
    switch (esc) {
    case '"':
    case '\\':
    case '/':
        out = esc;
        return true;
    case 'b':
        out = '\b';
        return true;
    case 'f':
        out = '\f';
        return true;
    case 'n':
        out = '\n';
        return true;
    case 'r':
        out = '\r';
        return true;
    case 't':
        out = '\t';
        return true;
    case 'u':
        return decode_u_escape(cur, out);
    default:
        return false;
    }
}

struct JsonMember {
    std::string_view raw_key;
    std::string_view raw_val;
    std::size_t val_start = 0;
    std::size_t val_end = 0;
};

bool read_next_object_member(JsonCursor& cur, bool first, JsonMember& out) {
    skip_ws(cur);
    if (!first) {
        if (peek_ch(cur) != ',') {
            return false;
        }
        ++cur.pos;
        skip_ws(cur);
    }
    const std::size_t kstart = cur.pos;
    if (!parse_json_string(cur)) {
        return false;
    }
    out.raw_key = sv_slice(cur.src, {.pos = kstart, .count = cur.pos - kstart});
    skip_ws(cur);
    if (peek_ch(cur) != ':') {
        return false;
    }
    ++cur.pos;
    skip_ws(cur);
    const std::size_t vstart = cur.pos;
    if (!skip_json_value(cur)) {
        return false;
    }
    out.val_start = vstart;
    out.val_end = cur.pos;
    out.raw_val = sv_slice(cur.src, {.pos = vstart, .count = cur.pos - vstart});
    return true;
}

enum class MemberFindStatus : std::uint8_t {
    kMissing = 0,
    kFound = 1,
    kDuplicate = 2,
    kParseError = 3,
};

struct ObjectScanResult {
    MemberFindStatus status = MemberFindStatus::kParseError;
    std::size_t val_start = 0;
    std::size_t val_end = 0;
    std::size_t close_brace_pos = 0;
    bool empty_object = false;
};

struct MemberQuery {
    std::string_view obj_json;
    std::string_view key;
};

bool member_key_equals(const MemberQuery& query, std::string_view raw_key) {
    std::array<char, 64> decoded{};
    std::size_t dlen = 0;
    return json_decode_string(raw_key, decoded.data(), decoded.size(), dlen) &&
           std::string_view(decoded.data(), dlen) == query.key;
}

MemberFindStatus classify_match_count(std::size_t matches) {
    if (matches == 0U) {
        return MemberFindStatus::kMissing;
    }
    return matches == 1U ? MemberFindStatus::kFound : MemberFindStatus::kDuplicate;
}

ObjectScanResult scan_object_member(MemberQuery query) {
    ObjectScanResult res{};
    JsonCursor cur{.src = query.obj_json, .pos = 0};
    skip_ws(cur);
    if (peek_ch(cur) != '{') {
        return res;
    }
    ++cur.pos;
    skip_ws(cur);
    if (peek_ch(cur) == '}') {
        res.status = MemberFindStatus::kMissing;
        res.close_brace_pos = cur.pos;
        res.empty_object = true;
        return res;
    }
    bool first = true;
    std::size_t matches = 0;
    for (;;) {
        skip_ws(cur);
        if (peek_ch(cur) == '}') {
            res.close_brace_pos = cur.pos;
            res.status = classify_match_count(matches);
            return res;
        }
        JsonMember member{};
        if (!read_next_object_member(cur, first, member)) {
            return res;
        }
        first = false;
        if (member_key_equals(query, member.raw_key)) {
            ++matches;
            res.val_start = member.val_start;
            res.val_end = member.val_end;
        }
    }
}

bool append_slice(JsonBuffer& out, std::string_view part) {
    if (part.size() > kMaxStoreJsonBytes - out.len) {
        return false;
    }
    if (!part.empty()) {
        std::memcpy(out.data.data() + out.len, part.data(), part.size());
        out.len += part.size();
    }
    return true;
}

StoreErr assemble_validated_json(const std::array<std::string_view, 5>& parts, JsonBuffer& out_buf) {
    out_buf.len = 0;
    for (const std::string_view part : parts) {
        if (!append_slice(out_buf, part)) {
            out_buf.len = 0;
            return StoreErr::kTooLarge;
        }
    }
    if (!is_valid_json_object(buf_view(out_buf))) {
        out_buf.len = 0;
        return StoreErr::kInvalidJson;
    }
    return StoreErr::kOk;
}

StoreErr splice_inside_ui_object(std::string_view existing_json, const ObjectScanResult& ui_scan, ColourLook look,
                                 JsonBuffer& out_buf) {
    const std::string_view ui_sv =
        sv_slice(existing_json, {.pos = ui_scan.val_start, .count = ui_scan.val_end - ui_scan.val_start});
    if (ui_sv.size() < 2U || ui_sv.front() != '{' || ui_sv.back() != '}') {
        return StoreErr::kInvalidJson;
    }
    const ObjectScanResult cl_scan = scan_object_member({.obj_json = ui_sv, .key = "colour_look"});
    if (cl_scan.status == MemberFindStatus::kParseError || cl_scan.status == MemberFindStatus::kDuplicate) {
        return StoreErr::kInvalidJson;
    }
    const std::string_view tok = colour_look_token(look);
    if (cl_scan.status == MemberFindStatus::kFound) {
        const std::size_t abs_start = ui_scan.val_start + cl_scan.val_start;
        const std::size_t abs_end = ui_scan.val_start + cl_scan.val_end;
        const std::array<std::string_view, 5> parts{
            sv_slice(existing_json, {.pos = 0U, .count = abs_start}),
            "\"",
            tok,
            "\"",
            sv_slice(existing_json, {.pos = abs_end}),
        };
        return assemble_validated_json(parts, out_buf);
    }
    const std::size_t insert_pos = ui_scan.val_start + cl_scan.close_brace_pos;
    const std::string_view prefix = cl_scan.empty_object ? R"("colour_look":")" : R"(,"colour_look":")";
    const std::array<std::string_view, 5> parts{
        sv_slice(existing_json, {.pos = 0U, .count = insert_pos}),
        prefix,
        tok,
        "\"",
        sv_slice(existing_json, {.pos = insert_pos}),
    };
    return assemble_validated_json(parts, out_buf);
}

StoreErr build_default_colour_look_json(ColourLook look, JsonBuffer& out_buf) {
    return assemble_validated_json(
        {R"({"schema":1,"ui":{"colour_look":")", colour_look_token(look), R"("},"mods":{}})", "", ""}, out_buf);
}

std::string_view bool_json_token(bool val) {
    return val ? "true" : "false";
}

bool is_json_object_slice(std::string_view sv) {
    return sv.size() >= 2U && sv.front() == '{' && sv.back() == '}';
}

StoreErr splice_inside_battlefield_object(std::string_view existing_json, std::size_t bf_abs_start,
                                          std::string_view bf_sv, bool keep, JsonBuffer& out_buf) {
    const ObjectScanResult key_scan = scan_object_member({.obj_json = bf_sv, .key = "keep_bodies_and_shell_holes"});
    if (key_scan.status == MemberFindStatus::kParseError || key_scan.status == MemberFindStatus::kDuplicate) {
        return StoreErr::kInvalidJson;
    }
    const std::string_view tok = bool_json_token(keep);
    if (key_scan.status == MemberFindStatus::kFound) {
        const std::size_t abs_start = bf_abs_start + key_scan.val_start;
        const std::size_t abs_end = bf_abs_start + key_scan.val_end;
        return assemble_validated_json(
            {
                sv_slice(existing_json, {.pos = 0U, .count = abs_start}),
                tok,
                sv_slice(existing_json, {.pos = abs_end}),
                "",
                "",
            },
            out_buf);
    }
    const std::size_t insert_pos = bf_abs_start + key_scan.close_brace_pos;
    const std::string_view prefix =
        key_scan.empty_object ? R"("keep_bodies_and_shell_holes":)" : R"(,"keep_bodies_and_shell_holes":)";
    return assemble_validated_json(
        {
            sv_slice(existing_json, {.pos = 0U, .count = insert_pos}),
            prefix,
            tok,
            sv_slice(existing_json, {.pos = insert_pos}),
            "",
        },
        out_buf);
}

StoreErr splice_inside_mods_object(std::string_view existing_json, const ObjectScanResult& mods_scan, bool keep,
                                   JsonBuffer& out_buf) {
    const std::string_view mods_sv =
        sv_slice(existing_json, {.pos = mods_scan.val_start, .count = mods_scan.val_end - mods_scan.val_start});
    if (!is_json_object_slice(mods_sv)) {
        return StoreErr::kInvalidJson;
    }
    const ObjectScanResult bf_scan = scan_object_member({.obj_json = mods_sv, .key = "v2_battlefield"});
    if (bf_scan.status == MemberFindStatus::kParseError || bf_scan.status == MemberFindStatus::kDuplicate) {
        return StoreErr::kInvalidJson;
    }
    if (bf_scan.status == MemberFindStatus::kFound) {
        const std::string_view bf_sv =
            sv_slice(mods_sv, {.pos = bf_scan.val_start, .count = bf_scan.val_end - bf_scan.val_start});
        if (!is_json_object_slice(bf_sv)) {
            return StoreErr::kInvalidJson;
        }
        return splice_inside_battlefield_object(existing_json, mods_scan.val_start + bf_scan.val_start, bf_sv, keep,
                                                out_buf);
    }
    const std::size_t insert_pos = mods_scan.val_start + bf_scan.close_brace_pos;
    const std::string_view prefix = bf_scan.empty_object ? R"("v2_battlefield":{"keep_bodies_and_shell_holes":)"
                                                         : R"(,"v2_battlefield":{"keep_bodies_and_shell_holes":)";
    return assemble_validated_json(
        {
            sv_slice(existing_json, {.pos = 0U, .count = insert_pos}),
            prefix,
            bool_json_token(keep),
            "}",
            sv_slice(existing_json, {.pos = insert_pos}),
        },
        out_buf);
}

StoreErr build_default_remains_json(bool keep, JsonBuffer& out_buf) {
    const std::array<std::string_view, 5> parts{
        R"({"schema":1,"mods":{"v2_battlefield":{"keep_bodies_and_shell_holes":)", bool_json_token(keep), "}}}", "", "",
    };
    return assemble_validated_json(parts, out_buf);
}

constexpr DWORD kStoreMutexTimeoutMs = 2000UL;

std::uint64_t hash_store_dir(std::wstring_view base_dir) {
    std::uint64_t h = 14695981039346656037ULL;
    for (wchar_t c : base_dir) {
        if (c == L'/') {
            c = L'\\';
        } else if (c >= L'A' && c <= L'Z') {
            c = static_cast<wchar_t>(c - L'A' + L'a');
        }
        h ^= static_cast<std::uint64_t>(static_cast<std::uint16_t>(c));
        h *= 1099511628211ULL;
    }
    return h;
}

class StoreDirMutexGuard {
  public:
    StoreDirMutexGuard() = default;
    StoreDirMutexGuard(const StoreDirMutexGuard&) = delete;
    StoreDirMutexGuard& operator=(const StoreDirMutexGuard&) = delete;
    StoreDirMutexGuard(StoreDirMutexGuard&&) = delete;
    StoreDirMutexGuard& operator=(StoreDirMutexGuard&&) = delete;
    ~StoreDirMutexGuard() noexcept {
        if (locked_ && handle_ != nullptr) {
            static_cast<void>(ReleaseMutex(handle_));
        }
        if (handle_ != nullptr) {
            static_cast<void>(CloseHandle(handle_));
        }
    }

    bool acquire(std::wstring_view base_dir) {
        if (base_dir.empty()) {
            return false;
        }
        std::array<wchar_t, 64> name{};
        constexpr std::wstring_view kPrefix = L"Local\\TGWV2_Store_";
        constexpr std::wstring_view kHex = L"0123456789abcdef";
        std::size_t pos = 0;
        for (const wchar_t c : kPrefix) {
            name[pos++] = c;
        }
        const std::uint64_t digest = hash_store_dir(base_dir);
        for (int shift = 60; shift >= 0; shift -= 4) {
            name[pos++] = kHex[(digest >> static_cast<unsigned>(shift)) & 0xFULL];
        }
        name[pos] = L'\0';
        handle_ = CreateMutexW(nullptr, FALSE, name.data());
        if (handle_ == nullptr) {
            return false;
        }
        const DWORD wait = WaitForSingleObject(handle_, kStoreMutexTimeoutMs);
        if (wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED) {
            locked_ = true;
            return true;
        }
        static_cast<void>(CloseHandle(handle_));
        handle_ = nullptr;
        return false;
    }

  private:
    HANDLE handle_ = nullptr;
    bool locked_ = false;
};

struct ModSettingsScratch {
    SRWLOCK lock = SRWLOCK_INIT;
    JsonBuffer read_buf{};
    JsonBuffer write_buf{};
};

ModSettingsScratch& mod_settings_scratch() {
    static ModSettingsScratch scratch{};
    return scratch;
}

bool join_store_path(std::wstring_view base_dir, std::wstring_view leaf, StorePath& out) {
    if (base_dir.empty() || leaf.empty()) {
        return false;
    }
    const bool need_sep = base_dir.back() != L'\\' && base_dir.back() != L'/';
    const std::size_t total = base_dir.size() + (need_sep ? 1U : 0U) + leaf.size();
    if (total >= out.size()) {
        return false;
    }
    std::size_t pos = 0;
    for (const wchar_t c : base_dir) {
        out[pos++] = c;
    }
    if (need_sep) {
        out[pos++] = L'\\';
    }
    for (const wchar_t c : leaf) {
        out[pos++] = c;
    }
    out[pos] = L'\0';
    return true;
}

bool append_tmp_suffix(const StorePath& src, StorePath& out) {
    std::size_t len = 0;
    while (len < src.size() && src[len] != L'\0') {
        ++len;
    }
    constexpr std::wstring_view kTmp = L".tmp";
    if (len + kTmp.size() >= out.size()) {
        return false;
    }
    for (std::size_t i = 0; i < len; ++i) {
        out[i] = src[i];
    }
    for (std::size_t i = 0; i < kTmp.size(); ++i) {
        out[len + i] = kTmp[i];
    }
    out[len + kTmp.size()] = L'\0';
    return true;
}

bool copy_dir_nul(std::wstring_view dir, StorePath& out) {
    if (dir.empty() || dir.size() >= out.size()) {
        return false;
    }
    for (std::size_t i = 0; i < dir.size(); ++i) {
        out[i] = dir[i];
    }
    out[dir.size()] = L'\0';
    return true;
}

bool is_reparse_point(const wchar_t* path) {
    const DWORD attrs = GetFileAttributesW(path);
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_REPARSE_POINT) != 0UL;
}

bool ensure_directory_no_reparse(std::wstring_view dir) {
    StorePath nul{};
    if (!copy_dir_nul(dir, nul)) {
        return false;
    }
    const DWORD attrs = GetFileAttributesW(nul.data());
    if (attrs != INVALID_FILE_ATTRIBUTES) {
        return (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0UL && (attrs & FILE_ATTRIBUTE_REPARSE_POINT) == 0UL;
    }
    return CreateDirectoryW(nul.data(), nullptr) != 0 || GetLastError() == ERROR_ALREADY_EXISTS;
}

bool write_all_flushed(HANDLE handle, std::string_view data) {
    std::size_t offset = 0;
    while (offset < data.size()) {
        const std::size_t rem = data.size() - offset;
        const auto chunk = static_cast<DWORD>(rem > 16384U ? 16384U : rem);
        DWORD written = 0;
        if (WriteFile(handle, data.data() + offset, chunk, &written, nullptr) == 0 || written != chunk) {
            return false;
        }
        offset += written;
    }
    return FlushFileBuffers(handle) != 0;
}

bool handle_is_reparse(HANDLE handle) {
    BY_HANDLE_FILE_INFORMATION info{};
    return GetFileInformationByHandle(handle, &info) == 0 ||
           (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0UL;
}

StoreErr read_handle_bounded(HANDLE handle, JsonBuffer& out_buf) {
    if (handle_is_reparse(handle)) {
        return StoreErr::kReparseRefused;
    }
    LARGE_INTEGER sz{};
    if (GetFileSizeEx(handle, &sz) == 0 || sz.QuadPart < 0 || std::cmp_greater(sz.QuadPart, kMaxStoreJsonBytes)) {
        return StoreErr::kTooLarge;
    }
    const auto want = static_cast<DWORD>(sz.QuadPart);
    if (want == 0UL) {
        out_buf.len = 0;
        return StoreErr::kOk;
    }
    DWORD got = 0;
    if (ReadFile(handle, out_buf.data.data(), want, &got, nullptr) == 0 || got != want) {
        out_buf.len = 0;
        return StoreErr::kIoFailed;
    }
    out_buf.len = got;
    return StoreErr::kOk;
}

template <typename Fn> StoreErr with_mod_settings_lock(std::wstring_view base_dir, const Fn& fn) {
    StoreDirMutexGuard dir_guard{};
    if (!dir_guard.acquire(base_dir)) {
        return base_dir.empty() ? StoreErr::kNoBaseDir : StoreErr::kIoFailed;
    }
    ModSettingsScratch& scratch = mod_settings_scratch();
    AcquireSRWLockExclusive(&scratch.lock);
    const StoreErr res = fn(scratch);
    ReleaseSRWLockExclusive(&scratch.lock);
    return res;
}

} // namespace

std::wstring_view store_leaf_name(StoreFile file) {
    switch (file) {
    case StoreFile::kModSettings:
        return L"mod_settings.json";
    case StoreFile::kEnabledDlls:
        return L"enabled_dlls.json";
    case StoreFile::kBootPending:
        return L"boot_pending.json";
    case StoreFile::kClientBootPending:
        return L"boot_pending_client.json";
    case StoreFile::kClientDisabled:
        return L"client_disabled.json";
    case StoreFile::kGraphicsBootPending:
        return L"boot_pending_graphics.json";
    case StoreFile::kGraphicsDisabled:
        return L"graphics_disabled.json";
    case StoreFile::kLoaderReport:
    default:
        return L"loader-report.txt";
    }
}

bool is_valid_json_object(std::string_view text) {
    if (text.empty() || text.size() > kMaxStoreJsonBytes) {
        return false;
    }
    JsonCursor cur{.src = text, .pos = 0};
    skip_ws(cur);
    if (peek_ch(cur) != '{') {
        return false;
    }
    ++cur.pos;
    FrameStack stack{};
    stack.items[stack.size++] = FrameKind::kObjectFirst;
    if (!drain_json_frames(cur, stack)) {
        return false;
    }
    skip_ws(cur);
    return cur.pos == cur.src.size();
}

bool json_decode_string(std::string_view raw_quoted, char* dst, std::size_t cap, std::size_t& out_len) {
    out_len = 0;
    if (raw_quoted.size() < 2U || raw_quoted.front() != '"' || raw_quoted.back() != '"') {
        return false;
    }
    JsonCursor cur{.src = sv_slice(raw_quoted, {.pos = 0, .count = raw_quoted.size() - 1U}), .pos = 1U};
    while (cur.pos < cur.src.size()) {
        char ch = cur.src[cur.pos++];
        if (static_cast<unsigned char>(ch) < 0x20U) {
            return false;
        }
        if (ch == '\\' && !decode_escape_char(cur, ch)) {
            return false;
        }
        if (out_len >= cap) {
            return false;
        }
        dst[out_len++] = ch;
    }
    return true;
}

bool json_object_find_value(std::string_view obj_json, const char* key, std::string_view& out_value) {
    out_value = {};
    if (key == nullptr) {
        return false;
    }
    const std::string_view wanted(key);
    JsonCursor cur{.src = obj_json, .pos = 0};
    skip_ws(cur);
    if (peek_ch(cur) != '{') {
        return false;
    }
    ++cur.pos;
    bool first = true;
    for (;;) {
        skip_ws(cur);
        if (peek_ch(cur) == '}') {
            return false;
        }
        JsonMember member{};
        if (!read_next_object_member(cur, first, member)) {
            return false;
        }
        first = false;
        std::array<char, 64> decoded{};
        std::size_t dlen = 0;
        if (json_decode_string(member.raw_key, decoded.data(), decoded.size(), dlen) &&
            std::string_view(decoded.data(), dlen) == wanted) {
            out_value = member.raw_val;
            return true;
        }
    }
}

bool json_array_next_element(std::string_view arr_json, std::size_t& cursor, std::string_view& out_elem) {
    out_elem = {};
    JsonCursor cur{.src = arr_json, .pos = cursor};
    if (cursor == 0U) {
        skip_ws(cur);
        if (peek_ch(cur) != '[') {
            return false;
        }
        ++cur.pos;
    }
    skip_ws(cur);
    if (peek_ch(cur) == ']') {
        cursor = cur.pos + 1U;
        return false;
    }
    if (cursor > 0U) {
        if (peek_ch(cur) != ',') {
            return false;
        }
        ++cur.pos;
        skip_ws(cur);
    }
    const std::size_t estart = cur.pos;
    if (!skip_json_value(cur)) {
        return false;
    }
    out_elem = sv_slice(arr_json, {.pos = estart, .count = cur.pos - estart});
    cursor = cur.pos;
    return true;
}

StoreErr read_store_file(std::wstring_view base_dir, StoreFile file, JsonBuffer& out_buf) {
    out_buf.len = 0;
    StorePath path{};
    if (!join_store_path(base_dir, store_leaf_name(file), path)) {
        return StoreErr::kNoBaseDir;
    }
    if (is_reparse_point(path.data())) {
        return StoreErr::kReparseRefused;
    }
    HANDLE h = CreateFileW(path.data(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING,
                           FILE_FLAG_SEQUENTIAL_SCAN | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        const DWORD err = GetLastError();
        return (err == ERROR_FILE_NOT_FOUND || err == ERROR_PATH_NOT_FOUND) ? StoreErr::kNotFound : StoreErr::kIoFailed;
    }
    const StoreErr res = read_handle_bounded(h, out_buf);
    static_cast<void>(CloseHandle(h));
    return res;
}

StoreErr write_store_json(std::wstring_view base_dir, StoreFile file, std::string_view json_text) {
    StorePath target{};
    StorePath tmp{};
    if (!join_store_path(base_dir, store_leaf_name(file), target) || !append_tmp_suffix(target, tmp)) {
        return StoreErr::kNoBaseDir;
    }
    if (json_text.size() > kMaxStoreJsonBytes) {
        return StoreErr::kTooLarge;
    }
    if (!is_valid_json_object(json_text)) {
        return StoreErr::kInvalidJson;
    }
    if (!ensure_directory_no_reparse(base_dir)) {
        return StoreErr::kIoFailed;
    }
    if (is_reparse_point(target.data()) || is_reparse_point(tmp.data())) {
        return StoreErr::kReparseRefused;
    }
    HANDLE h = CreateFileW(tmp.data(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                           FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        return StoreErr::kIoFailed;
    }
    if (handle_is_reparse(h)) {
        static_cast<void>(CloseHandle(h));
        return StoreErr::kReparseRefused;
    }
    const bool wrote = write_all_flushed(h, json_text);
    const bool closed = CloseHandle(h) != 0;
    if (!wrote || !closed) {
        static_cast<void>(DeleteFileW(tmp.data()));
        return StoreErr::kIoFailed;
    }
    if (MoveFileExW(tmp.data(), target.data(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) == 0) {
        static_cast<void>(DeleteFileW(tmp.data()));
        return StoreErr::kIoFailed;
    }
    return StoreErr::kOk;
}

StoreErr delete_store_file(std::wstring_view base_dir, StoreFile file) {
    StorePath target{};
    if (!join_store_path(base_dir, store_leaf_name(file), target)) {
        return StoreErr::kNoBaseDir;
    }
    if (DeleteFileW(target.data()) != 0) {
        return StoreErr::kOk;
    }
    const DWORD err = GetLastError();
    return (err == ERROR_FILE_NOT_FOUND || err == ERROR_PATH_NOT_FOUND) ? StoreErr::kOk : StoreErr::kIoFailed;
}

bool store_file_exists(std::wstring_view base_dir, StoreFile file) {
    StorePath target{};
    if (!join_store_path(base_dir, store_leaf_name(file), target)) {
        return false;
    }
    const DWORD attrs = GetFileAttributesW(target.data());
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY) == 0UL &&
           (attrs & FILE_ATTRIBUTE_REPARSE_POINT) == 0UL;
}

bool parse_colour_look_token(std::string_view token, ColourLook& out_look) {
    if (token == "warm") {
        out_look = ColourLook::kWarm;
        return true;
    }
    if (token == "neutral_daylight") {
        out_look = ColourLook::kNeutralDaylight;
        return true;
    }
    return false;
}

std::string_view colour_look_token(ColourLook look) {
    return look == ColourLook::kNeutralDaylight ? "neutral_daylight" : "warm";
}

std::string_view setting_load_source_token(SettingLoadSource source) {
    if (source == SettingLoadSource::kStore) {
        return "store";
    }
    return source == SettingLoadSource::kFallback ? "fallback" : "default";
}

namespace {

ColourLookLoad classify_colour_look_json(std::string_view json_text) {
    if (!is_valid_json_object(json_text)) {
        return {.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kFallback};
    }
    const ObjectScanResult ui_scan = scan_object_member({.obj_json = json_text, .key = "ui"});
    if (ui_scan.status == MemberFindStatus::kMissing) {
        return {.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kDefault};
    }
    if (ui_scan.status != MemberFindStatus::kFound) {
        return {.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kFallback};
    }
    const std::string_view ui_sv =
        sv_slice(json_text, {.pos = ui_scan.val_start, .count = ui_scan.val_end - ui_scan.val_start});
    if (ui_sv.size() < 2U || ui_sv.front() != '{' || ui_sv.back() != '}') {
        return {.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kFallback};
    }
    const ObjectScanResult cl_scan = scan_object_member({.obj_json = ui_sv, .key = "colour_look"});
    if (cl_scan.status == MemberFindStatus::kMissing) {
        return {.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kDefault};
    }
    if (cl_scan.status != MemberFindStatus::kFound) {
        return {.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kFallback};
    }
    const std::string_view raw_look =
        sv_slice(ui_sv, {.pos = cl_scan.val_start, .count = cl_scan.val_end - cl_scan.val_start});
    std::array<char, 32> decoded{};
    std::size_t dlen = 0;
    ColourLook parsed = ColourLook::kNeutralDaylight;
    if (json_decode_string(raw_look, decoded.data(), decoded.size(), dlen) &&
        parse_colour_look_token({decoded.data(), dlen}, parsed)) {
        return {.look = parsed, .source = SettingLoadSource::kStore};
    }
    return {.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kFallback};
}

} // namespace

bool extract_colour_look_from_json(std::string_view json_text, ColourLook& out_look) {
    const ColourLookLoad res = classify_colour_look_json(json_text);
    if (res.source != SettingLoadSource::kStore) {
        return false;
    }
    out_look = res.look;
    return true;
}

StoreErr splice_colour_look_json(std::string_view existing_json, ColourLook look, JsonBuffer& out_buf) {
    out_buf.len = 0;
    if (existing_json.empty() || !is_valid_json_object(existing_json)) {
        return StoreErr::kInvalidJson;
    }
    const ObjectScanResult ui_scan = scan_object_member({.obj_json = existing_json, .key = "ui"});
    if (ui_scan.status == MemberFindStatus::kParseError || ui_scan.status == MemberFindStatus::kDuplicate) {
        return StoreErr::kInvalidJson;
    }
    if (ui_scan.status == MemberFindStatus::kFound) {
        return splice_inside_ui_object(existing_json, ui_scan, look, out_buf);
    }
    const std::string_view prefix = ui_scan.empty_object ? R"("ui":{"colour_look":")" : R"(,"ui":{"colour_look":")";
    const std::array<std::string_view, 5> parts{
        sv_slice(existing_json, {.pos = 0U, .count = ui_scan.close_brace_pos}),
        prefix,
        colour_look_token(look),
        R"("})",
        sv_slice(existing_json, {.pos = ui_scan.close_brace_pos}),
    };
    return assemble_validated_json(parts, out_buf);
}

ColourLookLoad load_colour_look_with_source(std::wstring_view base_dir) {
    ModSettingsScratch& scratch = mod_settings_scratch();
    AcquireSRWLockExclusive(&scratch.lock);
    ColourLookLoad result{.look = ColourLook::kNeutralDaylight, .source = SettingLoadSource::kDefault};
    const StoreErr err = read_store_file(base_dir, StoreFile::kModSettings, scratch.read_buf);
    if (err == StoreErr::kOk) {
        result = classify_colour_look_json(buf_view(scratch.read_buf));
    } else if (err != StoreErr::kNotFound) {
        result.source = SettingLoadSource::kFallback;
    }
    ReleaseSRWLockExclusive(&scratch.lock);
    return result;
}

StoreErr write_colour_look(std::wstring_view base_dir, ColourLook look) {
    return with_mod_settings_lock(base_dir, [&](ModSettingsScratch& scratch) {
        StoreErr res = read_store_file(base_dir, StoreFile::kModSettings, scratch.read_buf);
        if (res == StoreErr::kNotFound) {
            res = build_default_colour_look_json(look, scratch.write_buf);
        } else if (res == StoreErr::kOk) {
            res = splice_colour_look_json(buf_view(scratch.read_buf), look, scratch.write_buf);
        }
        return res == StoreErr::kOk ? write_store_json(base_dir, StoreFile::kModSettings, buf_view(scratch.write_buf))
                                    : res;
    });
}

namespace {

struct SubObjectLookup {
    SettingLoadSource status = SettingLoadSource::kDefault;
    std::string_view slice;
};

SubObjectLookup lookup_sub_object(MemberQuery query) {
    const ObjectScanResult scan = scan_object_member(query);
    if (scan.status == MemberFindStatus::kMissing) {
        return {.status = SettingLoadSource::kDefault, .slice = {}};
    }
    if (scan.status != MemberFindStatus::kFound) {
        return {.status = SettingLoadSource::kFallback, .slice = {}};
    }
    const std::string_view sub =
        sv_slice(query.obj_json, {.pos = scan.val_start, .count = scan.val_end - scan.val_start});
    if (!is_json_object_slice(sub)) {
        return {.status = SettingLoadSource::kFallback, .slice = {}};
    }
    return {.status = SettingLoadSource::kStore, .slice = sub};
}

} // namespace

RemainsSettingLoad classify_keep_bodies_and_shell_holes_json(std::string_view json_text) {
    if (!is_valid_json_object(json_text)) {
        return {.keep_bodies_and_shell_holes = true, .source = SettingLoadSource::kFallback};
    }
    const SubObjectLookup mods = lookup_sub_object({.obj_json = json_text, .key = "mods"});
    if (mods.status != SettingLoadSource::kStore) {
        return {.keep_bodies_and_shell_holes = true, .source = mods.status};
    }
    const SubObjectLookup bf = lookup_sub_object({.obj_json = mods.slice, .key = "v2_battlefield"});
    if (bf.status != SettingLoadSource::kStore) {
        return {.keep_bodies_and_shell_holes = true, .source = bf.status};
    }
    const ObjectScanResult key_scan = scan_object_member({.obj_json = bf.slice, .key = "keep_bodies_and_shell_holes"});
    if (key_scan.status == MemberFindStatus::kMissing) {
        return {.keep_bodies_and_shell_holes = true, .source = SettingLoadSource::kDefault};
    }
    if (key_scan.status != MemberFindStatus::kFound) {
        return {.keep_bodies_and_shell_holes = true, .source = SettingLoadSource::kFallback};
    }
    const std::string_view raw_val =
        sv_slice(bf.slice, {.pos = key_scan.val_start, .count = key_scan.val_end - key_scan.val_start});
    if (raw_val == "true" || raw_val == "false") {
        return {.keep_bodies_and_shell_holes = raw_val == "true", .source = SettingLoadSource::kStore};
    }
    return {.keep_bodies_and_shell_holes = true, .source = SettingLoadSource::kFallback};
}

bool extract_keep_bodies_and_shell_holes_from_json(std::string_view json_text, bool& out_keep) {
    const RemainsSettingLoad res = classify_keep_bodies_and_shell_holes_json(json_text);
    if (res.source != SettingLoadSource::kStore) {
        return false;
    }
    out_keep = res.keep_bodies_and_shell_holes;
    return true;
}

StoreErr splice_keep_bodies_and_shell_holes_json(std::string_view existing_json, bool keep, JsonBuffer& out_buf) {
    out_buf.len = 0;
    if (existing_json.empty() || !is_valid_json_object(existing_json)) {
        return StoreErr::kInvalidJson;
    }
    const ObjectScanResult mods_scan = scan_object_member({.obj_json = existing_json, .key = "mods"});
    if (mods_scan.status == MemberFindStatus::kParseError || mods_scan.status == MemberFindStatus::kDuplicate) {
        return StoreErr::kInvalidJson;
    }
    if (mods_scan.status == MemberFindStatus::kFound) {
        return splice_inside_mods_object(existing_json, mods_scan, keep, out_buf);
    }
    const std::string_view prefix = mods_scan.empty_object
                                        ? R"("mods":{"v2_battlefield":{"keep_bodies_and_shell_holes":)"
                                        : R"(,"mods":{"v2_battlefield":{"keep_bodies_and_shell_holes":)";
    return assemble_validated_json(
        {
            sv_slice(existing_json, {.pos = 0U, .count = mods_scan.close_brace_pos}),
            prefix,
            bool_json_token(keep),
            "}}",
            sv_slice(existing_json, {.pos = mods_scan.close_brace_pos}),
        },
        out_buf);
}

RemainsSettingLoad load_keep_bodies_and_shell_holes_with_source(std::wstring_view base_dir) {
    RemainsSettingLoad result{.keep_bodies_and_shell_holes = true, .source = SettingLoadSource::kDefault};
    const StoreErr lock_err = with_mod_settings_lock(base_dir, [&](ModSettingsScratch& scratch) {
        const StoreErr err = read_store_file(base_dir, StoreFile::kModSettings, scratch.read_buf);
        if (err == StoreErr::kOk) {
            result = classify_keep_bodies_and_shell_holes_json(buf_view(scratch.read_buf));
        } else if (err != StoreErr::kNotFound) {
            result.source = SettingLoadSource::kFallback;
        }
        return StoreErr::kOk;
    });
    if (lock_err != StoreErr::kOk) {
        result.source = SettingLoadSource::kFallback;
    }
    return result;
}

StoreErr write_keep_bodies_and_shell_holes(std::wstring_view base_dir, bool keep) {
    return with_mod_settings_lock(base_dir, [&](ModSettingsScratch& scratch) {
        StoreErr res = read_store_file(base_dir, StoreFile::kModSettings, scratch.read_buf);
        if (res == StoreErr::kNotFound) {
            res = build_default_remains_json(keep, scratch.write_buf);
        } else if (res == StoreErr::kOk) {
            res = splice_keep_bodies_and_shell_holes_json(buf_view(scratch.read_buf), keep, scratch.write_buf);
        }
        return res == StoreErr::kOk ? write_store_json(base_dir, StoreFile::kModSettings, buf_view(scratch.write_buf))
                                    : res;
    });
}

StoreErr write_mod_settings_preserving_colour_look(std::wstring_view base_dir, std::string_view incoming_json) {
    if (incoming_json.size() > kMaxStoreJsonBytes) {
        return StoreErr::kTooLarge;
    }
    if (!is_valid_json_object(incoming_json)) {
        return StoreErr::kInvalidJson;
    }
    return with_mod_settings_lock(base_dir, [&](ModSettingsScratch& scratch) {
        StoreErr res = StoreErr::kOk;
        std::string_view to_write = incoming_json;
        const StoreErr read_res = read_store_file(base_dir, StoreFile::kModSettings, scratch.read_buf);
        if (read_res != StoreErr::kOk && read_res != StoreErr::kNotFound) {
            res = read_res;
        } else if (read_res == StoreErr::kOk) {
            const std::string_view disk_sv = buf_view(scratch.read_buf);
            ColourLook disk_look = ColourLook::kNeutralDaylight;
            if (!is_valid_json_object(disk_sv)) {
                res = StoreErr::kInvalidJson;
            } else if (extract_colour_look_from_json(disk_sv, disk_look)) {
                res = splice_colour_look_json(incoming_json, disk_look, scratch.write_buf);
                to_write = buf_view(scratch.write_buf);
            }
        }
        return res == StoreErr::kOk ? write_store_json(base_dir, StoreFile::kModSettings, to_write) : res;
    });
}

StoreErr append_loader_report(std::wstring_view base_dir, std::string_view line) {
    StorePath target{};
    if (!join_store_path(base_dir, store_leaf_name(StoreFile::kLoaderReport), target)) {
        return StoreErr::kNoBaseDir;
    }
    if (line.size() > kMaxReportLineBytes) {
        return StoreErr::kTooLarge;
    }
    if (!ensure_directory_no_reparse(base_dir)) {
        return StoreErr::kIoFailed;
    }
    if (is_reparse_point(target.data())) {
        return StoreErr::kReparseRefused;
    }
    HANDLE h = CreateFileW(target.data(), FILE_APPEND_DATA, FILE_SHARE_READ, nullptr, OPEN_ALWAYS,
                           FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        return StoreErr::kIoFailed;
    }
    if (handle_is_reparse(h)) {
        static_cast<void>(CloseHandle(h));
        return StoreErr::kReparseRefused;
    }
    std::array<char, kMaxReportLineBytes + 1U> rec{};
    std::size_t n = line.size();
    if (n > 0U) {
        std::memcpy(rec.data(), line.data(), n);
    }
    if (n == 0U || rec[n - 1U] != '\n') {
        rec[n++] = '\n';
    }
    const bool wrote = write_all_flushed(h, std::string_view(rec.data(), n));
    const bool closed = CloseHandle(h) != 0;
    return (wrote && closed) ? StoreErr::kOk : StoreErr::kIoFailed;
}

} // namespace tgwv2
