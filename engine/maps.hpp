#ifndef TGWV2_MAPS_HPP
#define TGWV2_MAPS_HPP

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <string_view>
#include <utility>

namespace tgwv2 {

constexpr std::uint32_t ieee_crc32_upper(std::string_view text) {
    std::uint32_t crc = 0xFFFFFFFFU;
    for (const char raw_ch : text) {
        auto ch = static_cast<unsigned char>(raw_ch);
        if (ch >= 'a' && ch <= 'z') {
            ch = static_cast<unsigned char>(ch - 'a' + 'A');
        }
        crc ^= static_cast<std::uint32_t>(ch);
        for (int bit = 0; bit < 8; ++bit) {
            const std::uint32_t mask = 0U - (crc & 1U);
            crc = (crc >> 1U) ^ (0xEDB88320U & mask);
        }
    }
    return ~crc;
}

namespace maps {

inline constexpr std::size_t kMaxMapEntries = 512U;
inline constexpr std::size_t kMaxMapsBytes = 65536U;
inline constexpr std::size_t kMaxMapNameLen = 128U;
inline constexpr std::int32_t kMinRegionId = 1;
inline constexpr std::int32_t kMaxRegionId = 999;
inline constexpr std::int32_t kMinSwapDepth = 1;
inline constexpr std::int32_t kMaxSwapDepth = 16;

struct LeafName {
    std::uint8_t len = 0;
    std::uint32_t crc32 = 0;
    std::array<char, kMaxMapNameLen + 1U> text{};
};

constexpr bool copy_leaf_name(std::string_view tok, LeafName& dst) {
    dst = {};
    if (tok.empty() || tok.size() > kMaxMapNameLen) {
        return false;
    }
    for (std::size_t i = 0; i < tok.size(); ++i) {
        char c = tok[i];
        if (c >= 'a' && c <= 'z') {
            c = static_cast<char>(c - 'a' + 'A');
        }
        const bool ok = (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '-' || c == '.';
        if (!ok) {
            dst = {};
            return false;
        }
        dst.text[i] = c;
    }
    dst.text[tok.size()] = '\0';
    dst.len = static_cast<std::uint8_t>(tok.size());
    dst.crc32 = ieee_crc32_upper({dst.text.data(), tok.size()});
    return true;
}

constexpr bool same_leaf_name(const LeafName& lhs, const LeafName& rhs) {
    if (lhs.len == 0U || lhs.len != rhs.len || lhs.crc32 != rhs.crc32) {
        return false;
    }
    for (std::size_t i = 0; i < lhs.len; ++i) {
        if (lhs.text[i] != rhs.text[i]) {
            return false;
        }
    }
    return true;
}

enum class FactionKey : std::uint8_t {
    kAny = 0,
    kAllied = 1,
    kGerman = 2,
};

enum class TableErr : std::uint8_t {
    kNone = 0,
    kSkipped = 1,
    kOpen = 2,
    kRead = 3,
    kHeader = 4,
    kRow = 5,
    kDepth = 6,
    kDuplicate = 7,
    kEmpty = 8,
    kOverflow = 9,
};

constexpr const char* table_err_name(TableErr err) {
    switch (err) {
    case TableErr::kNone:
        return "none";
    case TableErr::kOpen:
        return "open";
    case TableErr::kRead:
        return "read";
    case TableErr::kHeader:
        return "header";
    case TableErr::kRow:
        return "row";
    case TableErr::kDepth:
        return "depth";
    case TableErr::kDuplicate:
        return "duplicate";
    case TableErr::kEmpty:
        return "empty";
    case TableErr::kOverflow:
        return "overflow";
    case TableErr::kSkipped:
    default:
        return "skipped";
    }
}

struct MapEntry {
    std::uint16_t region = 0;
    std::uint8_t depth = 0;
    FactionKey faction = FactionKey::kAny;
    std::int16_t marker = 0;
    std::uint32_t crc32 = 0;
    std::uint8_t name_len = 0;
    std::array<char, kMaxMapNameLen + 1U> name{};
};

struct MapTable {
    std::uint16_t count = 0;
    std::array<MapEntry, kMaxMapEntries> entries{};
};

struct LookupKey {
    std::int32_t region = 0;
    std::int32_t depth = 0;
    FactionKey faction = FactionKey::kAny;
};

namespace detail {

constexpr bool next_line(std::string_view& text, std::string_view& line) {
    const auto nl = text.find('\n');
    if (nl == std::string_view::npos) {
        return false;
    }
    line = text.substr(0, nl);
    text.remove_prefix(nl + 1U);
    return true;
}

constexpr bool printable_comment(std::string_view line) {
    return std::ranges::all_of(line, [](char c) { return c >= 0x20 && c <= 0x7E; });
}

constexpr bool skip_comments(std::string_view& text, std::string_view& line) {
    while (next_line(text, line)) {
        if (!line.empty() && line.front() == '#') {
            if (!printable_comment(line)) {
                return false;
            }
            continue;
        }
        return true;
    }
    return false;
}

constexpr bool next_col(std::string_view& row, std::string_view& col, bool is_last) {
    const auto comma = row.find(',');
    if (is_last) {
        if (comma != std::string_view::npos || row.empty()) {
            return false;
        }
        col = row;
        row = {};
        return true;
    }
    if (comma == std::string_view::npos || comma == 0U) {
        return false;
    }
    col = row.substr(0, comma);
    row.remove_prefix(comma + 1U);
    return true;
}

constexpr bool parse_pos_int(std::string_view tok, std::int32_t& out) {
    if (tok.empty() || tok.size() > 5U || (tok.size() > 1U && tok.front() == '0')) {
        return false;
    }
    std::int32_t acc = 0;
    for (const char c : tok) {
        if (c < '0' || c > '9') {
            return false;
        }
        acc = (acc * 10) + static_cast<std::int32_t>(c - '0');
    }
    out = acc;
    return true;
}

constexpr bool parse_faction(std::string_view tok, FactionKey& out) {
    if (tok == "ALLIED") {
        out = FactionKey::kAllied;
        return true;
    }
    if (tok == "GERMAN") {
        out = FactionKey::kGerman;
        return true;
    }
    if (tok == "ANY") {
        out = FactionKey::kAny;
        return true;
    }
    return false;
}

constexpr bool parse_marker(std::string_view tok, std::int16_t& out) {
    if (tok == "-1") {
        out = -1;
        return true;
    }
    if (tok == "0") {
        out = 0;
        return true;
    }
    if (tok == "1") {
        out = 1;
        return true;
    }
    return false;
}

constexpr bool copy_upper_name(std::string_view tok, MapEntry& dst) {
    LeafName leaf{};
    if (!copy_leaf_name(tok, leaf)) {
        return false;
    }
    for (std::size_t i = 0; i < leaf.len; ++i) {
        if (leaf.text[i] == '-' || leaf.text[i] == '.') {
            return false;
        }
    }
    dst.name = leaf.text;
    dst.name_len = leaf.len;
    dst.crc32 = leaf.crc32;
    return true;
}

constexpr TableErr parse_row(std::string_view row, MapEntry& out) {
    out = {};
    std::string_view c_reg;
    std::string_view c_dep;
    std::string_view c_fac;
    std::string_view c_map;
    std::string_view c_mrk;
    if (!next_col(row, c_reg, false) || !next_col(row, c_dep, false) || !next_col(row, c_fac, false) ||
        !next_col(row, c_map, false) || !next_col(row, c_mrk, true)) {
        return TableErr::kRow;
    }
    std::int32_t region = 0;
    std::int32_t depth = 0;
    if (!parse_pos_int(c_reg, region) || region < kMinRegionId || region > kMaxRegionId) {
        return TableErr::kRow;
    }
    if (!parse_pos_int(c_dep, depth) || depth < kMinSwapDepth || depth > kMaxSwapDepth) {
        return TableErr::kDepth;
    }
    if (!parse_faction(c_fac, out.faction) || !copy_upper_name(c_map, out) || !parse_marker(c_mrk, out.marker)) {
        return TableErr::kRow;
    }
    out.region = static_cast<std::uint16_t>(region);
    out.depth = static_cast<std::uint8_t>(depth);
    return TableErr::kNone;
}

constexpr bool has_duplicate(const MapTable& table, const MapEntry& cand) {
    for (std::size_t i = 0; i < table.count; ++i) {
        const MapEntry& cur = table.entries[i];
        if (cur.region == cand.region && cur.depth == cand.depth && cur.faction == cand.faction) {
            return true;
        }
    }
    return false;
}

constexpr bool consume_header(std::string_view& text) {
    std::string_view line;
    if (!next_line(text, line) || line != "schema=1") {
        return false;
    }
    if (!skip_comments(text, line)) {
        return false;
    }
    return line == "region,depth,faction,instance_name,marker";
}

constexpr TableErr append_line(std::string_view line, MapTable& out) {
    if (!line.empty() && line.front() == '#') {
        return printable_comment(line) ? TableErr::kNone : TableErr::kRow;
    }
    MapEntry entry{};
    const TableErr row_err = parse_row(line, entry);
    if (row_err != TableErr::kNone) {
        return row_err;
    }
    if (has_duplicate(out, entry)) {
        return TableErr::kDuplicate;
    }
    if (out.count >= kMaxMapEntries) {
        return TableErr::kOverflow;
    }
    out.entries[out.count] = entry;
    ++out.count;
    return TableErr::kNone;
}

} // namespace detail

constexpr TableErr parse(std::string_view text, MapTable& out) {
    out.count = 0U;
    if (text.empty() || text.size() >= kMaxMapsBytes || text.back() != '\n' ||
        text.find('\r') != std::string_view::npos) {
        return TableErr::kHeader;
    }
    if (!detail::consume_header(text)) {
        return TableErr::kHeader;
    }
    std::string_view line;
    while (!text.empty()) {
        if (!detail::next_line(text, line)) {
            out.count = 0U;
            return TableErr::kRow;
        }
        const TableErr err = detail::append_line(line, out);
        if (err != TableErr::kNone) {
            out.count = 0U;
            return err;
        }
    }
    return out.count == 0U ? TableErr::kEmpty : TableErr::kNone;
}

constexpr const MapEntry* lookup(const MapTable& table, LookupKey key) {
    if (key.region < kMinRegionId || key.region > kMaxRegionId || key.depth < kMinSwapDepth ||
        key.depth > kMaxSwapDepth) {
        return nullptr;
    }
    const MapEntry* fallback = nullptr;
    for (std::size_t i = 0; i < table.count; ++i) {
        const MapEntry& cur = table.entries[i];
        if (std::cmp_not_equal(cur.region, key.region) || std::cmp_not_equal(cur.depth, key.depth)) {
            continue;
        }
        if (cur.faction == key.faction && key.faction != FactionKey::kAny) {
            return &cur;
        }
        if (cur.faction == FactionKey::kAny) {
            fallback = &cur;
        }
    }
    return fallback;
}

} // namespace maps
} // namespace tgwv2

#endif
