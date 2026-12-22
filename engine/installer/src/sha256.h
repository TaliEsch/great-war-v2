#ifndef TGWV2_INSTALLER_SHA256_H
#define TGWV2_INSTALLER_SHA256_H

#include <array>
#include <cstddef>
#include <cstdint>
#include <span>
#include <string>

namespace tgwv2_inst {

class Sha256 {
  public:
    Sha256();

    void update(std::span<const uint8_t> data);
    void finalize(std::array<uint8_t, 32>& digest);
    static std::string to_hex(const std::array<uint8_t, 32>& digest);
    static bool hash_file(const std::string& path, std::string& out_hex, uint64_t& out_size);

  private:
    void transform(std::span<const uint8_t, 64> block);

    std::array<uint32_t, 8> state_ = {
        0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U,
    };
    uint64_t bit_count_ = 0;
    std::array<uint8_t, 64> buffer_{};
    std::size_t buffer_len_ = 0;
};

} // namespace tgwv2_inst

#endif
