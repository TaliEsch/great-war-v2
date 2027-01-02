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

inline constexpr std::size_t kMaxMapEntries = 640U;
inline constexpr std::size_t kMaxMapsBytes = 65536U;
inline constexpr std::size_t kMaxMapNameLen = 128U;
inline constexpr std::int32_t kMinRegionId = 1;
inline constexpr std::int32_t kMaxRegionId = 999;
inline constexpr std::int32_t kMinSwapDepth = 1;
inline constexpr std::int32_t kMaxSwapDepth = 16;
inline constexpr std::int32_t kMaxScore = 2147483647;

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
    bool bounded = false;
    std::int16_t marker = 0;
    std::int32_t weight = 0;
    std::int32_t min_score = 0;
    std::int32_t max_score = 0;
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
    std::int32_t front_age = -1;
    std::int32_t battle_count = -1;
};

namespace detail {

constexpr bool next_line(std::string_view& text, std::string_view& line) {
    const auto nl = text.find('\n');
    if (nl == std::string_view::npos) {
        return false;
    }
    line = text;
    line.remove_suffix(text.size() - nl);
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
    col = row;
    col.remove_suffix(row.size() - comma);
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

constexpr bool parse_nonneg_i32(std::string_view tok, std::int32_t& out) {
    if (tok.empty() || tok.size() > 10U || (tok.size() > 1U && tok.front() == '0')) {
        return false;
    }
    std::int64_t acc = 0;
    for (const char c : tok) {
        if (c < '0' || c > '9') {
            return false;
        }
        acc = (acc * 10) + static_cast<std::int64_t>(c - '0');
        if (acc > kMaxScore) {
            return false;
        }
    }
    out = static_cast<std::int32_t>(acc);
    return true;
}

constexpr TableErr parse_score_cols(std::string_view row, MapEntry& out) {
    std::string_view c_wt;
    std::string_view c_min;
    std::string_view c_max;
    std::int32_t wt = 0;
    std::int32_t min_s = 0;
    std::int32_t max_s = 0;
    if (!next_col(row, c_wt, false) || !next_col(row, c_min, false) || !next_col(row, c_max, true) ||
        !parse_nonneg_i32(c_wt, wt) || !parse_nonneg_i32(c_min, min_s) || !parse_nonneg_i32(c_max, max_s)) {
        return TableErr::kRow;
    }
    if (wt == 0 && min_s == 0 && max_s == 0) {
        out.bounded = false;
        return TableErr::kNone;
    }
    if (wt < 1 || min_s > max_s) {
        return TableErr::kRow;
    }
    out.bounded = true;
    out.weight = wt;
    out.min_score = min_s;
    out.max_score = max_s;
    return TableErr::kNone;
}

constexpr TableErr parse_row(std::string_view row, std::uint8_t schema, MapEntry& out) {
    out = {};
    std::string_view c_reg;
    std::string_view c_dep;
    std::string_view c_fac;
    std::string_view c_map;
    std::string_view c_mrk;
    if (!next_col(row, c_reg, false) || !next_col(row, c_dep, false) || !next_col(row, c_fac, false) ||
        !next_col(row, c_map, false) || !next_col(row, c_mrk, schema == 1U)) {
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
    return schema == 2U ? parse_score_cols(row, out) : TableErr::kNone;
}

constexpr TableErr check_entry_conflict(const MapTable& table, const MapEntry& cand) {
    for (std::size_t i = 0; i < table.count; ++i) {
        const MapEntry& cur = table.entries[i];
        if (cur.region != cand.region || cur.depth != cand.depth || cur.faction != cand.faction) {
            continue;
        }
        if (!cur.bounded || !cand.bounded) {
            return TableErr::kDuplicate;
        }
        if (cur.weight != cand.weight) {
            return TableErr::kRow;
        }
        if (cand.min_score <= cur.max_score && cur.min_score <= cand.max_score) {
            return TableErr::kDuplicate;
        }
    }
    return TableErr::kNone;
}

constexpr bool consume_header(std::string_view& text, std::uint8_t& schema) {
    std::string_view line;
    if (!next_line(text, line)) {
        return false;
    }
    if (line == "schema=1") {
        schema = 1U;
    } else if (line == "schema=2") {
        schema = 2U;
    } else {
        return false;
    }
    if (!skip_comments(text, line)) {
        return false;
    }
    return schema == 1U ? (line == "region,depth,faction,instance_name,marker")
                        : (line == "region,depth,faction,instance_name,marker,weight,min_score,max_score");
}

constexpr TableErr append_line(std::string_view line, std::uint8_t schema, MapTable& out) {
    if (!line.empty() && line.front() == '#') {
        return printable_comment(line) ? TableErr::kNone : TableErr::kRow;
    }
    MapEntry entry{};
    const TableErr row_err = parse_row(line, schema, entry);
    if (row_err != TableErr::kNone) {
        return row_err;
    }
    if (const TableErr conf = check_entry_conflict(out, entry); conf != TableErr::kNone) {
        return conf;
    }
    if (out.count >= kMaxMapEntries) {
        return TableErr::kOverflow;
    }
    out.entries[out.count] = entry;
    ++out.count;
    return TableErr::kNone;
}

constexpr const MapEntry* lookup_faction_bucket(const MapTable& table, LookupKey key, FactionKey target_faction,
                                                bool& found_key) {
    found_key = false;
    const bool score_ok = key.front_age >= 0 && key.battle_count >= 0;
    for (std::size_t i = 0; i < table.count; ++i) {
        const MapEntry& cur = table.entries[i];
        if (std::cmp_not_equal(cur.region, key.region) || std::cmp_not_equal(cur.depth, key.depth) ||
            cur.faction != target_faction) {
            continue;
        }
        found_key = true;
        if (!cur.bounded) {
            return &cur;
        }
        if (!score_ok) {
            return nullptr;
        }
        const std::int64_t score =
            static_cast<std::int64_t>(key.front_age) +
            (static_cast<std::int64_t>(cur.weight) * static_cast<std::int64_t>(key.battle_count));
        if (score >= cur.min_score && score <= cur.max_score) {
            return &cur;
        }
    }
    return nullptr;
}

} // namespace detail

constexpr TableErr parse(std::string_view text, MapTable& out) {
    out.count = 0U;
    if (text.empty() || text.size() >= kMaxMapsBytes || text.back() != '\n' ||
        text.find('\r') != std::string_view::npos) {
        return TableErr::kHeader;
    }
    std::uint8_t schema = 0U;
    if (!detail::consume_header(text, schema)) {
        return TableErr::kHeader;
    }
    std::string_view line;
    while (!text.empty()) {
        if (!detail::next_line(text, line)) {
            out.count = 0U;
            return TableErr::kRow;
        }
        const TableErr err = detail::append_line(line, schema, out);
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
    if (key.faction != FactionKey::kAny) {
        bool found_exact = false;
        const MapEntry* exact = detail::lookup_faction_bucket(table, key, key.faction, found_exact);
        if (found_exact) {
            return exact;
        }
    }
    bool found_any = false;
    return detail::lookup_faction_bucket(table, key, FactionKey::kAny, found_any);
}

} // namespace maps
} // namespace tgwv2

#endif
