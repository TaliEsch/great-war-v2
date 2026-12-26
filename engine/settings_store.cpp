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

} // namespace

std::wstring_view store_leaf_name(StoreFile file) {
    switch (file) {
    case StoreFile::kModSettings:
        return L"mod_settings.json";
    case StoreFile::kEnabledDlls:
        return L"enabled_dlls.json";
    case StoreFile::kBootPending:
        return L"boot_pending.json";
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
    while (stack.size > 0U) {
        const FrameKind top = stack.items[stack.size - 1U];
        const bool is_obj = (top == FrameKind::kObjectFirst || top == FrameKind::kObjectNext);
        const bool ok = is_obj ? step_object_frame(cur, stack) : step_array_frame(cur, stack);
        if (!ok) {
            return false;
        }
    }
    skip_ws(cur);
    return cur.pos == cur.src.size();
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
    HANDLE h = CreateFileW(path.data(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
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
