#include "pe_fingerprint.h"

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <span>
#include <string_view>
#include <vector>

#include "sha256.h"

namespace tgwv2_inst {
namespace {

constexpr uint16_t kDosMagic = 0x5A4DU;
constexpr uint32_t kPeMagic = 0x00004550U;
constexpr uint16_t kMachineAmd64 = 0x8664U;
constexpr uint16_t kOptMagicPe32Plus = 0x020BU;
constexpr std::size_t kDebugDirIndex = 6U;
constexpr uint32_t kDebugTypeCodeview = 2U;

struct PeSection {
    uint32_t virtual_size = 0;
    uint32_t virtual_address = 0;
    uint32_t raw_size = 0;
    uint32_t raw_ptr = 0;
};

struct SpecKeyVal {
    std::string key;
    std::string val;
};

struct PeLayout {
    uint32_t pe_offset = 0;
    uint16_t num_sections = 0;
    uint16_t opt_header_size = 0;
    uint64_t sec_table_off = 0;
};

uint16_t read_u16(const uint8_t* ptr) {
    const unsigned b0 = ptr[0];
    const unsigned b1 = ptr[1];
    return static_cast<uint16_t>(b0 | (b1 << 8U));
}

uint32_t read_u32(const uint8_t* ptr) {
    return static_cast<uint32_t>(ptr[0]) | (static_cast<uint32_t>(ptr[1]) << 8U) |
           (static_cast<uint32_t>(ptr[2]) << 16U) | (static_cast<uint32_t>(ptr[3]) << 24U);
}

uint64_t read_u64(const uint8_t* ptr) {
    return static_cast<uint64_t>(read_u32(ptr)) | (static_cast<uint64_t>(read_u32(ptr + 4)) << 32U);
}

std::string to_lower_ascii(std::string text) {
    std::ranges::transform(text, text.begin(), [](unsigned char ch) { return static_cast<char>(std::tolower(ch)); });
    return text;
}

bool equals_ignore_case(const std::string& lhs, const std::string& rhs) {
    return to_lower_ascii(lhs) == to_lower_ascii(rhs);
}

std::string trim_ascii(const std::string& raw) {
    std::size_t start = 0;
    while (start < raw.size() && std::isspace(static_cast<unsigned char>(raw[start])) != 0) {
        ++start;
    }
    std::size_t end = raw.size();
    while (end > start && std::isspace(static_cast<unsigned char>(raw[end - 1])) != 0) {
        --end;
    }
    return raw.substr(start, end - start);
}

bool parse_u64_auto(const std::string& text, uint64_t& out) {
    if (text.empty()) {
        return false;
    }
    char* end_ptr = nullptr;
    const unsigned long long val = std::strtoull(text.c_str(), &end_ptr, 0);
    if (end_ptr == text.c_str() || *end_ptr != '\0') {
        return false;
    }
    out = static_cast<uint64_t>(val);
    return true;
}

bool rva_to_file_offset(const std::vector<PeSection>& sections, uint32_t rva, uint64_t& out_off) {
    for (const auto& sec : sections) {
        const uint32_t span = std::max(sec.virtual_size, sec.raw_size);
        if (rva >= sec.virtual_address && rva < sec.virtual_address + span) {
            out_off = static_cast<uint64_t>(sec.raw_ptr) + (rva - sec.virtual_address);
            return true;
        }
    }
    return false;
}

std::string format_guid(std::span<const uint8_t, 16> bytes) {
    const uint32_t d1 = read_u32(bytes.data());
    const uint16_t d2 = read_u16(bytes.data() + 4);
    const uint16_t d3 = read_u16(bytes.data() + 6);
    std::array<char, 64> buf{};
    const int written =
        std::snprintf(buf.data(), buf.size(), "{%08X-%04X-%04X-%02X%02X-%02X%02X%02X%02X%02X%02X}", d1, d2, d3,
                      bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]);
    if (written <= 0) {
        return {};
    }
    return {buf.data()};
}

bool read_bytes_at(std::ifstream& stream, uint64_t offset, std::vector<uint8_t>& out, std::size_t size) {
    out.resize(size);
    stream.seekg(static_cast<std::streamoff>(offset), std::ios::beg);
    if (!stream.good()) {
        return false;
    }
    stream.read(reinterpret_cast<char*>(out.data()), static_cast<std::streamsize>(size));
    return stream.gcount() == static_cast<std::streamsize>(size);
}

bool try_parse_codeview_record(std::ifstream& file, const uint8_t* rec, PeFingerprint& fp) {
    const uint32_t type = read_u32(rec + 12);
    const uint32_t data_size = read_u32(rec + 16);
    const uint32_t ptr_raw = read_u32(rec + 24);
    if (type != kDebugTypeCodeview || data_size < 25U || data_size > 1024U ||
        static_cast<uint64_t>(ptr_raw) + data_size > fp.file_size) {
        return false;
    }
    std::vector<uint8_t> cv;
    if (!read_bytes_at(file, ptr_raw, cv, data_size) || std::memcmp(cv.data(), "RSDS", 4) != 0) {
        return false;
    }
    fp.has_pdb = true;
    fp.pdb_guid = format_guid(std::span<const uint8_t>(cv).subspan(4).first<16>());
    fp.pdb_age = read_u32(cv.data() + 20);
    std::size_t path_len = 0;
    while (24U + path_len < cv.size() && cv[24U + path_len] != 0) {
        ++path_len;
    }
    fp.pdb_path.assign(reinterpret_cast<const char*>(cv.data() + 24), path_len);
    return true;
}

void read_codeview_pdb(std::ifstream& file, const std::vector<uint8_t>& opt, const std::vector<PeSection>& sections,
                       PeFingerprint& fp) {
    const uint32_t num_rva_and_sizes = read_u32(opt.data() + 108);
    if (num_rva_and_sizes <= kDebugDirIndex || opt.size() < 112U + ((kDebugDirIndex + 1U) * 8U)) {
        return;
    }
    const std::size_t dir_off = 112U + (kDebugDirIndex * 8U);
    const uint32_t dbg_rva = read_u32(opt.data() + dir_off);
    const uint32_t dbg_size = read_u32(opt.data() + dir_off + 4U);
    uint64_t dbg_file_off = 0;
    if (dbg_rva == 0 || dbg_size < 28U || dbg_size > 4096U || !rva_to_file_offset(sections, dbg_rva, dbg_file_off)) {
        return;
    }

    std::vector<uint8_t> dbg_buf;
    if (!read_bytes_at(file, dbg_file_off, dbg_buf, dbg_size)) {
        return;
    }

    const std::size_t count = dbg_size / 28U;
    for (std::size_t i = 0; i < count; ++i) {
        if (try_parse_codeview_record(file, dbg_buf.data() + (i * 28U), fp)) {
            return;
        }
    }
}

bool parse_sections(std::ifstream& file, uint64_t sec_table_off, uint16_t num_sections,
                    std::vector<PeSection>& out_sections) {
    std::vector<uint8_t> sec_bytes;
    if (!read_bytes_at(file, sec_table_off, sec_bytes, static_cast<std::size_t>(num_sections) * 40U)) {
        return false;
    }
    out_sections.reserve(num_sections);
    for (uint16_t i = 0; i < num_sections; ++i) {
        const uint8_t* entry = sec_bytes.data() + (static_cast<std::size_t>(i) * 40U);
        PeSection sec;
        sec.virtual_size = read_u32(entry + 8);
        sec.virtual_address = read_u32(entry + 12);
        sec.raw_size = read_u32(entry + 16);
        sec.raw_ptr = read_u32(entry + 20);
        out_sections.push_back(sec);
    }
    return true;
}

bool parse_pe_headers(std::ifstream& file, PeFingerprint& fp, PeLayout& out_layout) {
    std::vector<uint8_t> dos_hdr;
    if (!read_bytes_at(file, 0, dos_hdr, 64) || read_u16(dos_hdr.data()) != kDosMagic) {
        fp.error = "invalid_dos_magic";
        return false;
    }
    out_layout.pe_offset = read_u32(dos_hdr.data() + 0x3C);
    if (static_cast<uint64_t>(out_layout.pe_offset) + 264U > fp.file_size) {
        fp.error = "pe_header_out_of_bounds";
        return false;
    }
    std::vector<uint8_t> coff;
    if (!read_bytes_at(file, out_layout.pe_offset, coff, 24) || read_u32(coff.data()) != kPeMagic) {
        fp.error = "invalid_pe_signature";
        return false;
    }
    fp.machine = read_u16(coff.data() + 4);
    out_layout.num_sections = read_u16(coff.data() + 6);
    fp.time_date_stamp = read_u32(coff.data() + 8);
    out_layout.opt_header_size = read_u16(coff.data() + 20);
    if (fp.machine != kMachineAmd64) {
        fp.error = "unsupported_machine_not_amd64";
        return false;
    }
    out_layout.sec_table_off = static_cast<uint64_t>(out_layout.pe_offset) + 24U + out_layout.opt_header_size;
    if (out_layout.opt_header_size < 112U ||
        out_layout.sec_table_off + (static_cast<uint64_t>(out_layout.num_sections) * 40U) > fp.file_size) {
        fp.error = "optional_header_or_sections_out_of_bounds";
        return false;
    }
    return true;
}

bool apply_spec_kv(const SpecKeyVal& kv, ExpectedFingerprint& exp, std::string& out_error) {
    uint64_t parsed = 0;
    if (kv.key == "build_label") {
        exp.build_label = kv.val;
        return true;
    }
    if (kv.key == "process_name") {
        exp.process_name = kv.val;
        return true;
    }
    if (kv.key == "pdb_guid") {
        exp.pdb_guid = kv.val;
        return true;
    }
    if (kv.key == "sha256") {
        exp.sha256 = kv.val;
        return true;
    }
    if (!parse_u64_auto(kv.val, parsed)) {
        out_error = "invalid numeric value in build spec for key: " + kv.key;
        return false;
    }
    if (kv.key == "pdb_age") {
        exp.pdb_age = static_cast<uint32_t>(parsed);
    } else if (kv.key == "size_of_image") {
        exp.size_of_image = static_cast<uint32_t>(parsed);
    } else if (kv.key == "time_date_stamp") {
        exp.time_date_stamp = static_cast<uint32_t>(parsed);
    } else if (kv.key == "file_size") {
        exp.file_size = parsed;
    } else {
        out_error = "unknown key in build spec: " + kv.key;
        return false;
    }
    return true;
}

std::string_view check_pdb_field(const PeFingerprint& obs, const ExpectedFingerprint& exp) {
    if (exp.pdb_guid.empty()) {
        return {};
    }
    if (!obs.has_pdb) {
        return "missing_pdb_codeview";
    }
    if (!equals_ignore_case(obs.pdb_guid, exp.pdb_guid) || obs.pdb_age != exp.pdb_age) {
        return "pdb_guid_or_age_mismatch";
    }
    return {};
}

std::string_view check_fingerprint_fields(const PeFingerprint& obs, const ExpectedFingerprint& exp) {
    if (exp.size_of_image != 0 && obs.size_of_image != exp.size_of_image) {
        return "image_size_mismatch";
    }
    if (exp.time_date_stamp != 0 && obs.time_date_stamp != exp.time_date_stamp) {
        return "timestamp_mismatch";
    }
    if (exp.file_size != 0 && obs.file_size != exp.file_size) {
        return "file_size_mismatch";
    }
    if (const std::string_view pdb_err = check_pdb_field(obs, exp); !pdb_err.empty()) {
        return pdb_err;
    }
    if (!exp.sha256.empty() && !equals_ignore_case(obs.sha256, exp.sha256)) {
        return "sha256_mismatch";
    }
    return {};
}

} // namespace

bool load_expected_fingerprint_file(const std::string& path, ExpectedFingerprint& out_exp, std::string& out_error) {
    std::ifstream in(path);
    if (!in.is_open()) {
        out_error = "cannot open build spec file: " + path;
        return false;
    }
    ExpectedFingerprint exp;
    std::string line;
    while (std::getline(in, line)) {
        const std::string trimmed = trim_ascii(line);
        if (trimmed.empty() || trimmed[0] == '#') {
            continue;
        }
        const std::size_t eq = trimmed.find('=');
        if (eq == std::string::npos) {
            out_error = "invalid line in build spec (expected key=value): " + trimmed;
            return false;
        }
        const SpecKeyVal kv{
            .key = to_lower_ascii(trim_ascii(trimmed.substr(0, eq))),
            .val = trim_ascii(trimmed.substr(eq + 1)),
        };
        if (!apply_spec_kv(kv, exp, out_error)) {
            return false;
        }
    }
    if (exp.build_label.empty() || exp.process_name.empty() || exp.pdb_guid.empty() || exp.size_of_image == 0 ||
        exp.sha256.empty()) {
        out_error = "build spec missing required build_label, process_name, pdb_guid, size_of_image, or sha256";
        return false;
    }
    out_exp = std::move(exp);
    return true;
}

std::string extract_basename(const std::string& path) {
    const std::size_t slash = path.find_last_of("/\\");
    return slash == std::string::npos ? path : path.substr(slash + 1);
}

PeFingerprint read_pe_fingerprint_from_file(const std::string& exe_path) {
    PeFingerprint fp;
    if (!Sha256::hash_file(exe_path, fp.sha256, fp.file_size)) {
        fp.error = "unable_to_open_or_hash_exe";
        return fp;
    }
    if (fp.file_size < 0x100U) {
        fp.error = "file_too_small";
        return fp;
    }

    std::ifstream file(exe_path, std::ios::binary);
    if (!file.is_open()) {
        fp.error = "unable_to_open_pe";
        return fp;
    }

    PeLayout layout{};
    if (!parse_pe_headers(file, fp, layout)) {
        return fp;
    }

    std::vector<uint8_t> opt;
    if (!read_bytes_at(file, static_cast<uint64_t>(layout.pe_offset) + 24U, opt, layout.opt_header_size) ||
        read_u16(opt.data()) != kOptMagicPe32Plus) {
        fp.error = "not_pe32_plus";
        return fp;
    }

    fp.image_base = read_u64(opt.data() + 24);
    fp.size_of_image = read_u32(opt.data() + 56);

    std::vector<PeSection> sections;
    if (!parse_sections(file, layout.sec_table_off, layout.num_sections, sections)) {
        fp.error = "failed_reading_sections";
        return fp;
    }

    fp.valid_pe = true;
    read_codeview_pdb(file, opt, sections, fp);
    return fp;
}

FingerprintMatchResult verify_target_executable(const std::string& exe_path, const ExpectedFingerprint& expected) {
    FingerprintMatchResult result;
    const std::string base = extract_basename(exe_path);
    if (!expected.process_name.empty() && !equals_ignore_case(base, expected.process_name)) {
        result.reason = "wrong_process_name";
        return result;
    }

    result.observed = read_pe_fingerprint_from_file(exe_path);
    if (!result.observed.valid_pe) {
        result.reason = result.observed.error.empty() ? "invalid_pe" : result.observed.error;
        return result;
    }
    const std::string_view mismatch = check_fingerprint_fields(result.observed, expected);
    if (!mismatch.empty()) {
        result.reason = std::string(mismatch);
        return result;
    }

    result.matched = true;
    result.reason = "ok";
    return result;
}

} // namespace tgwv2_inst
