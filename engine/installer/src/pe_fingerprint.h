#ifndef TGWV2_INSTALLER_PE_FINGERPRINT_H
#define TGWV2_INSTALLER_PE_FINGERPRINT_H

#include <cstdint>
#include <string>

namespace tgwv2_inst {

struct PeFingerprint {
    bool valid_pe = false;
    uint16_t machine = 0;
    uint32_t time_date_stamp = 0;
    uint32_t size_of_image = 0;
    uint64_t image_base = 0;
    uint64_t file_size = 0;
    bool has_pdb = false;
    std::string pdb_guid;
    uint32_t pdb_age = 0;
    std::string pdb_path;
    std::string sha256;
    std::string error;
};

struct ExpectedFingerprint {
    std::string build_label;
    std::string process_name;
    std::string pdb_guid;
    uint32_t pdb_age = 0;
    uint32_t size_of_image = 0;
    uint32_t time_date_stamp = 0;
    uint64_t file_size = 0;
    std::string sha256;
};

struct FingerprintMatchResult {
    bool matched = false;
    std::string reason;
    PeFingerprint observed;
};

bool load_expected_fingerprint_file(const std::string& path, ExpectedFingerprint& out_exp, std::string& out_error);
std::string extract_basename(const std::string& path);
PeFingerprint read_pe_fingerprint_from_file(const std::string& exe_path);
FingerprintMatchResult verify_target_executable(const std::string& exe_path, const ExpectedFingerprint& expected);

} // namespace tgwv2_inst

#endif
