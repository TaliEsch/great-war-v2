#ifndef TGWV2_SPEC_HPP
#define TGWV2_SPEC_HPP

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <string_view>

namespace tgwv2::spec {

inline constexpr unsigned long kBuildId = 17044257UL;
inline constexpr std::size_t kMinApiPrologueBytes = 8U;
inline constexpr std::size_t kMinPrologueBytes = 16U;
inline constexpr std::size_t kMaxPrologueBytes = 32U;
inline constexpr std::size_t kMaxSpecBytes = 2048U;

// Binary layout specification loaded at runtime from step2.spec (engine/specs/ per 22 Dec OWNER-DECISIONS.md).
// C++ source carries no build-specific RVAs, byte patterns or struct offsets.
struct Step1Spec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long hook_rva = 0;
    unsigned long patch_len = 0;
    unsigned long prologue_len = 0;
    std::array<unsigned char, kMaxPrologueBytes> prologue{};
    unsigned long find_inst_prologue_len = 0;
    std::array<unsigned char, kMaxPrologueBytes> find_inst_prologue{};
    unsigned long call_preview_rva = 0;
    unsigned long call_bind_rva = 0;
    unsigned long call_reverse_rva = 0;
    unsigned long call_launch_rva = 0;
    unsigned long call_autoresolve_rva = 0;
    unsigned long obj_mgr_ptr_rva = 0;
    unsigned long obj_mgr_find_slot = 0;
    unsigned long comp_id_ptr_rva = 0;
    unsigned long region_map_rva = 0;
    unsigned long region_vt_rva = 0;
    unsigned long region_vt2_rva = 0;
    unsigned long inst_vt_rva = 0;
    unsigned long inst_base_vt_rva = 0;
    unsigned long off_go_type = 0;
    unsigned long off_go_comps = 0;
    unsigned long off_type_slots = 0;
    unsigned long off_reg_size = 0;
    unsigned long off_reg_type = 0;
    unsigned long off_reg_owner = 0;
    unsigned long off_reg_stars = 0;
    unsigned long off_reg_max_stars = 0;
    unsigned long off_reg_front_ages = 0;
    unsigned long off_reg_battle_counts = 0;
    unsigned long off_reg_vt2 = 0;
    unsigned long off_rtype_id = 0;
    unsigned long off_rtype_fronts = 0;
    unsigned long off_front_stride = 0;
    unsigned long off_map_is_nil = 0;
    unsigned long off_map_key = 0;
    unsigned long off_map_val = 0;
    unsigned long off_inst_size = 0;
    unsigned long off_inst_name = 0;
    unsigned long off_inst_crc = 0;
    unsigned long off_inst_strategic = 0;
    unsigned long find_inst_rva = 0;
    unsigned long inst_mgr_rva = 0;
    unsigned long inst_mgr_vt_rva = 0;
    unsigned long off_mgr_size = 0;
    unsigned long off_mgr_head = 0;
    unsigned long off_mgr_count = 0;
};

namespace detail {

constexpr int hex_nibble(char c) {
    if (c >= '0' && c <= '9') {
        return c - '0';
    }
    if (c >= 'a' && c <= 'f') {
        return 10 + (c - 'a');
    }
    return -1;
}

constexpr bool take_line(std::string_view& text, std::string_view key, std::string_view& value) {
    const auto nl = text.find('\n');
    if (nl == std::string_view::npos) {
        return false;
    }
    const auto line = text.substr(0, nl);
    text.remove_prefix(nl + 1U);
    if (!line.starts_with(key) || line.size() <= key.size() + 1U || line[key.size()] != '=') {
        return false;
    }
    value = line.substr(key.size() + 1U);
    return true;
}

constexpr bool parse_dec(std::string_view text, unsigned long& out) {
    if (text.empty() || text.size() > 10U) {
        return false;
    }
    unsigned long long acc = 0;
    for (const char c : text) {
        if (c < '0' || c > '9') {
            return false;
        }
        acc = (acc * 10ULL) + static_cast<unsigned long long>(c - '0');
        if (acc > 0xFFFFFFFFULL) {
            return false;
        }
    }
    out = static_cast<unsigned long>(acc);
    return true;
}

constexpr bool parse_hex32(std::string_view text, unsigned long& out) {
    if (!text.starts_with("0x") || text.size() < 3U || text.size() > 10U) {
        return false;
    }
    text.remove_prefix(2U);
    unsigned long acc = 0;
    for (const char c : text) {
        const int nib = hex_nibble(c);
        if (nib < 0) {
            return false;
        }
        acc = (acc << 4U) | static_cast<unsigned long>(nib);
    }
    out = acc;
    return true;
}

constexpr bool parse_hex_bytes_min(std::string_view text, std::array<unsigned char, kMaxPrologueBytes>& dst,
                                   unsigned long& len_out, std::size_t min_bytes) {
    if ((text.size() % 2U) != 0U) {
        return false;
    }
    const std::size_t count = text.size() / 2U;
    if (count < min_bytes || count > kMaxPrologueBytes) {
        return false;
    }
    for (std::size_t i = 0; i < count; ++i) {
        const int hi = hex_nibble(text[2U * i]);
        const int lo = hex_nibble(text[(2U * i) + 1U]);
        if (hi < 0 || lo < 0) {
            return false;
        }
        dst[i] = static_cast<unsigned char>((static_cast<unsigned int>(hi) << 4U) | static_cast<unsigned int>(lo));
    }
    len_out = static_cast<unsigned long>(count);
    return true;
}

constexpr bool parse_hex_bytes(std::string_view text, std::array<unsigned char, kMaxPrologueBytes>& dst,
                               unsigned long& len_out) {
    return parse_hex_bytes_min(text, dst, len_out, kMinPrologueBytes);
}

struct HexField {
    std::string_view key;
    unsigned long Step1Spec::* member;
};

inline constexpr std::array<HexField, 36> kHexFields = {
    {
        {.key = "image_size", .member = &Step1Spec::image_size},
        {.key = "hook_rva", .member = &Step1Spec::hook_rva},
        {.key = "call_preview_rva", .member = &Step1Spec::call_preview_rva},
        {.key = "call_bind_rva", .member = &Step1Spec::call_bind_rva},
        {.key = "call_reverse_rva", .member = &Step1Spec::call_reverse_rva},
        {.key = "call_launch_rva", .member = &Step1Spec::call_launch_rva},
        {.key = "call_autoresolve_rva", .member = &Step1Spec::call_autoresolve_rva},
        {.key = "obj_mgr_ptr_rva", .member = &Step1Spec::obj_mgr_ptr_rva},
        {.key = "obj_mgr_find_slot", .member = &Step1Spec::obj_mgr_find_slot},
        {.key = "comp_id_ptr_rva", .member = &Step1Spec::comp_id_ptr_rva},
        {.key = "region_map_rva", .member = &Step1Spec::region_map_rva},
        {.key = "region_vt_rva", .member = &Step1Spec::region_vt_rva},
        {.key = "region_vt2_rva", .member = &Step1Spec::region_vt2_rva},
        {.key = "inst_vt_rva", .member = &Step1Spec::inst_vt_rva},
        {.key = "inst_base_vt_rva", .member = &Step1Spec::inst_base_vt_rva},
        {.key = "off_go_type", .member = &Step1Spec::off_go_type},
        {.key = "off_go_comps", .member = &Step1Spec::off_go_comps},
        {.key = "off_type_slots", .member = &Step1Spec::off_type_slots},
        {.key = "off_reg_size", .member = &Step1Spec::off_reg_size},
        {.key = "off_reg_type", .member = &Step1Spec::off_reg_type},
        {.key = "off_reg_owner", .member = &Step1Spec::off_reg_owner},
        {.key = "off_reg_stars", .member = &Step1Spec::off_reg_stars},
        {.key = "off_reg_max_stars", .member = &Step1Spec::off_reg_max_stars},
        {.key = "off_reg_front_ages", .member = &Step1Spec::off_reg_front_ages},
        {.key = "off_reg_battle_counts", .member = &Step1Spec::off_reg_battle_counts},
        {.key = "off_reg_vt2", .member = &Step1Spec::off_reg_vt2},
        {.key = "off_rtype_id", .member = &Step1Spec::off_rtype_id},
        {.key = "off_rtype_fronts", .member = &Step1Spec::off_rtype_fronts},
        {.key = "off_front_stride", .member = &Step1Spec::off_front_stride},
        {.key = "off_map_is_nil", .member = &Step1Spec::off_map_is_nil},
        {.key = "off_map_key", .member = &Step1Spec::off_map_key},
        {.key = "off_map_val", .member = &Step1Spec::off_map_val},
        {.key = "off_inst_size", .member = &Step1Spec::off_inst_size},
        {.key = "off_inst_name", .member = &Step1Spec::off_inst_name},
        {.key = "off_inst_crc", .member = &Step1Spec::off_inst_crc},
        {.key = "off_inst_strategic", .member = &Step1Spec::off_inst_strategic},
    },
};

inline constexpr std::array<HexField, 6> kStep2HexFields = {
    {
        {.key = "find_inst_rva", .member = &Step1Spec::find_inst_rva},
        {.key = "inst_mgr_rva", .member = &Step1Spec::inst_mgr_rva},
        {.key = "inst_mgr_vt_rva", .member = &Step1Spec::inst_mgr_vt_rva},
        {.key = "off_mgr_size", .member = &Step1Spec::off_mgr_size},
        {.key = "off_mgr_head", .member = &Step1Spec::off_mgr_head},
        {.key = "off_mgr_count", .member = &Step1Spec::off_mgr_count},
    },
};

constexpr bool within_struct(unsigned long offset, unsigned long field_size, unsigned long struct_size) {
    return offset < struct_size && field_size <= struct_size - offset;
}

constexpr bool valid_rvas(const Step1Spec& s) {
    if (s.image_size < 0x1000UL || s.hook_rva >= s.image_size || s.prologue_len > s.image_size - s.hook_rva) {
        return false;
    }
    const std::array<unsigned long, 7> required = {
        s.obj_mgr_ptr_rva, s.comp_id_ptr_rva, s.region_map_rva,   s.region_vt_rva,
        s.region_vt2_rva,  s.inst_vt_rva,     s.inst_base_vt_rva,
    };
    const auto req_ok = [limit = s.image_size](unsigned long rva) { return rva != 0UL && rva < limit; };
    const std::array<unsigned long, 5> optional_callers = {
        s.call_preview_rva, s.call_bind_rva, s.call_reverse_rva, s.call_launch_rva, s.call_autoresolve_rva,
    };
    const auto opt_ok = [limit = s.image_size](unsigned long rva) { return rva < limit; };
    return std::ranges::all_of(required, req_ok) && std::ranges::all_of(optional_callers, opt_ok);
}

constexpr bool valid_step2_fields(const Step1Spec& s) {
    const bool rva_ok = s.find_inst_rva != 0UL && s.find_inst_rva < s.image_size &&
                        s.find_inst_prologue_len <= s.image_size - s.find_inst_rva && s.inst_mgr_rva != 0UL &&
                        s.inst_mgr_rva < s.image_size && s.off_mgr_size <= s.image_size - s.inst_mgr_rva &&
                        s.inst_mgr_vt_rva != 0UL && s.inst_mgr_vt_rva < s.image_size;
    const bool mgr_ok = s.off_mgr_size >= 0x20UL && s.off_mgr_size <= 0x1000UL &&
                        within_struct(s.off_mgr_head, 8UL, s.off_mgr_size) &&
                        within_struct(s.off_mgr_count, 8UL, s.off_mgr_size);
    return rva_ok && mgr_ok;
}

constexpr bool valid_offsets(const Step1Spec& s) {
    const bool patch_ok = s.patch_len >= 5UL && s.patch_len <= 8UL;
    const bool reg_ok =
        s.off_reg_size >= 0x40UL && s.off_reg_size <= 0x1000UL && within_struct(s.off_reg_type, 8UL, s.off_reg_size) &&
        within_struct(s.off_reg_owner, 4UL, s.off_reg_size) && within_struct(s.off_reg_stars, 4UL, s.off_reg_size) &&
        within_struct(s.off_reg_max_stars, 4UL, s.off_reg_size) &&
        within_struct(s.off_reg_front_ages, 24UL, s.off_reg_size) &&
        within_struct(s.off_reg_battle_counts, 24UL, s.off_reg_size) &&
        within_struct(s.off_reg_vt2, 8UL, s.off_reg_size);
    const bool inst_ok = s.off_inst_size >= 0x40UL && s.off_inst_size <= 0x4000UL &&
                         within_struct(s.off_inst_name, 32UL, s.off_inst_size) &&
                         within_struct(s.off_inst_crc, 4UL, s.off_inst_size) &&
                         within_struct(s.off_inst_strategic, 8UL, s.off_inst_size);
    const bool map_ok = s.off_front_stride >= 4UL && s.off_front_stride <= 0x400UL && s.off_map_is_nil < 0x40UL &&
                        s.off_map_key <= 0x3CUL && s.off_map_val <= 0x3CUL && s.obj_mgr_find_slot <= 0x400UL &&
                        (s.obj_mgr_find_slot % 8UL) == 0UL;
    return patch_ok && s.patch_len <= s.prologue_len && reg_ok && inst_ok && map_ok;
}

constexpr bool parse_header(std::string_view& text, unsigned long expected_schema, Step1Spec& out) {
    std::string_view val;
    unsigned long schema_val = 0;
    const bool schema_ok =
        take_line(text, "schema", val) && parse_dec(val, schema_val) && schema_val == expected_schema;
    const bool build_ok =
        schema_ok && take_line(text, "build", val) && parse_dec(val, out.build) && out.build == kBuildId;
    const bool patch_ok = build_ok && take_line(text, "patch_len", val) && parse_dec(val, out.patch_len);
    const bool pro_ok =
        patch_ok && take_line(text, "prologue", val) && parse_hex_bytes(val, out.prologue, out.prologue_len);
    if (!pro_ok) {
        return false;
    }
    out.schema = schema_val;
    if (expected_schema == 2UL) {
        return take_line(text, "find_inst_prologue", val) &&
               parse_hex_bytes(val, out.find_inst_prologue, out.find_inst_prologue_len);
    }
    return true;
}

template <std::size_t N>
constexpr bool parse_fields(std::string_view& text, const std::array<HexField, N>& fields, Step1Spec& out) {
    std::string_view val;
    for (const auto& field : fields) {
        if (!take_line(text, field.key, val) || !parse_hex32(val, out.*field.member)) {
            return false;
        }
    }
    return true;
}

constexpr bool parse_version(std::string_view text, unsigned long expected_schema, Step1Spec& out) {
    out = {};
    if (text.empty() || text.size() >= kMaxSpecBytes || !parse_header(text, expected_schema, out) ||
        !parse_fields(text, kHexFields, out)) {
        return false;
    }
    if (expected_schema == 2UL && !parse_fields(text, kStep2HexFields, out)) {
        return false;
    }
    if (!text.empty() || !valid_rvas(out) || !valid_offsets(out)) {
        return false;
    }
    return expected_schema != 2UL || valid_step2_fields(out);
}

} // namespace detail

constexpr bool parse(std::string_view text, Step1Spec& out) {
    return detail::parse_version(text, 1UL, out);
}

constexpr bool parse_step2(std::string_view text, Step1Spec& out) {
    return detail::parse_version(text, 2UL, out);
}

} // namespace tgwv2::spec

#endif
