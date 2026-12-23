#include "sha256.h"

#include <algorithm>
#include <array>
#include <cstring>
#include <fstream>
#include <span>
#include <string_view>

namespace tgwv2_inst {
namespace {

constexpr std::array<uint32_t, 64> kRoundConstants = {
    0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U,
    0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U,
    0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
    0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U,
    0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U,
    0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
    0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
    0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
};

inline uint32_t rotr(uint32_t value, uint32_t bits) {
    return (value >> bits) | (value << (32U - bits));
}

} // namespace

Sha256::Sha256() = default;

void Sha256::transform(std::span<const uint8_t, 64> block) {
    std::array<uint32_t, 64> words{};
    for (std::size_t i = 0; i < 16; ++i) {
        const std::size_t base = i * 4U;
        words[i] = (static_cast<uint32_t>(block[base]) << 24U) | (static_cast<uint32_t>(block[base + 1U]) << 16U) |
                   (static_cast<uint32_t>(block[base + 2U]) << 8U) | static_cast<uint32_t>(block[base + 3U]);
    }
    for (std::size_t i = 16; i < 64; ++i) {
        const uint32_t s0 = rotr(words[i - 15], 7U) ^ rotr(words[i - 15], 18U) ^ (words[i - 15] >> 3U);
        const uint32_t s1 = rotr(words[i - 2], 17U) ^ rotr(words[i - 2], 19U) ^ (words[i - 2] >> 10U);
        words[i] = words[i - 16] + s0 + words[i - 7] + s1;
    }

    uint32_t a = state_[0];
    uint32_t b = state_[1];
    uint32_t c = state_[2];
    uint32_t d = state_[3];
    uint32_t e = state_[4];
    uint32_t f = state_[5];
    uint32_t g = state_[6];
    uint32_t h = state_[7];

    for (std::size_t i = 0; i < 64; ++i) {
        const uint32_t s1 = rotr(e, 6U) ^ rotr(e, 11U) ^ rotr(e, 25U);
        const uint32_t ch = (e & f) ^ ((~e) & g);
        const uint32_t temp1 = h + s1 + ch + kRoundConstants[i] + words[i];
        const uint32_t s0 = rotr(a, 2U) ^ rotr(a, 13U) ^ rotr(a, 22U);
        const uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
        const uint32_t temp2 = s0 + maj;

        h = g;
        g = f;
        f = e;
        e = d + temp1;
        d = c;
        c = b;
        b = a;
        a = temp1 + temp2;
    }

    state_[0] += a;
    state_[1] += b;
    state_[2] += c;
    state_[3] += d;
    state_[4] += e;
    state_[5] += f;
    state_[6] += g;
    state_[7] += h;
}

void Sha256::update(std::span<const uint8_t> data) {
    if (data.empty()) {
        return;
    }
    std::size_t offset = 0;
    if (buffer_len_ > 0) {
        const std::size_t space = 64U - buffer_len_;
        const std::size_t copy_len = std::min(data.size(), space);
        std::memcpy(buffer_.data() + buffer_len_, data.data(), copy_len);
        buffer_len_ += copy_len;
        offset += copy_len;
        if (buffer_len_ == 64U) {
            transform(std::span<const uint8_t, 64>(buffer_));
            bit_count_ += 512ULL;
            buffer_len_ = 0;
        }
    }
    while (offset + 64U <= data.size()) {
        transform(data.subspan(offset).first<64>());
        bit_count_ += 512ULL;
        offset += 64U;
    }
    if (offset < data.size()) {
        buffer_len_ = data.size() - offset;
        std::memcpy(buffer_.data(), data.data() + offset, buffer_len_);
    }
}

void Sha256::finalize(std::array<uint8_t, 32>& digest) {
    const uint64_t total_bits = bit_count_ + (static_cast<uint64_t>(buffer_len_) * 8ULL);
    buffer_[buffer_len_++] = 0x80U;
    if (buffer_len_ > 56U) {
        std::memset(buffer_.data() + buffer_len_, 0, 64U - buffer_len_);
        transform(std::span<const uint8_t, 64>(buffer_));
        buffer_len_ = 0;
    }
    std::memset(buffer_.data() + buffer_len_, 0, 56U - buffer_len_);
    for (unsigned i = 0; i < 8U; ++i) {
        buffer_[56U + i] = static_cast<uint8_t>((total_bits >> ((7U - i) * 8U)) & 0xFFU);
    }
    transform(std::span<const uint8_t, 64>(buffer_));

    for (std::size_t i = 0; i < 8U; ++i) {
        const std::size_t base = i * 4U;
        digest[base] = static_cast<uint8_t>((state_[i] >> 24U) & 0xFFU);
        digest[base + 1U] = static_cast<uint8_t>((state_[i] >> 16U) & 0xFFU);
        digest[base + 2U] = static_cast<uint8_t>((state_[i] >> 8U) & 0xFFU);
        digest[base + 3U] = static_cast<uint8_t>(state_[i] & 0xFFU);
    }
}

std::string Sha256::to_hex(const std::array<uint8_t, 32>& digest) {
    static constexpr std::string_view kHex = "0123456789abcdef";
    std::string out(64, '0');
    for (std::size_t i = 0; i < 32U; ++i) {
        const unsigned byte = digest[i];
        const std::size_t base = i * 2U;
        out[base] = kHex[(byte >> 4U) & 0x0FU];
        out[base + 1U] = kHex[byte & 0x0FU];
    }
    return out;
}

bool Sha256::hash_file(const std::string& path, std::string& out_hex, uint64_t& out_size) {
    std::ifstream file(path, std::ios::binary);
    if (!file.is_open()) {
        return false;
    }
    Sha256 hasher;
    std::array<uint8_t, 65536> buf{};
    uint64_t total = 0;
    while (file.good()) {
        file.read(reinterpret_cast<char*>(buf.data()), static_cast<std::streamsize>(buf.size()));
        const std::streamsize got = file.gcount();
        if (got > 0) {
            hasher.update(std::span<const uint8_t>(buf.data(), static_cast<std::size_t>(got)));
            total += static_cast<uint64_t>(got);
        }
    }
    if (file.bad()) {
        return false;
    }
    std::array<uint8_t, 32> digest{};
    hasher.finalize(digest);
    out_hex = to_hex(digest);
    out_size = total;
    return true;
}

} // namespace tgwv2_inst
