#include <windows.h>

#include <wincrypt.h>

#include <array>
#include <string_view>
#include <utility>

#include "pin.hpp"
#include "step.hpp"
namespace tgwv2 {
namespace {
bool matching_digest(HCRYPTHASH hash) {
    std::array<BYTE, 32> bytes{};
    DWORD size = bytes.size();
    if (CryptGetHashParam(hash, HP_HASHVAL, bytes.data(), &size, 0) == 0 || size != bytes.size()) {
        return false;
    }
    constexpr std::string_view kDigits = "0123456789abcdef";
    std::array<char, 64> digest{};
    for (std::size_t n = 0; n < bytes.size(); ++n) {
        digest[2 * n] = kDigits[bytes[n] >> 4U];
        digest[(2 * n) + 1] = kDigits[bytes[n] & 15U];
    }
    return std::string_view(digest.data(), digest.size()) == kServer.sha256;
}
bool hash_file(HANDLE file, HCRYPTHASH hash) {
    std::array<BYTE, 2048> buffer{};
    DWORD remaining = kServer.bytes;
    DWORD count = 0;
    while (remaining != 0) {
        const DWORD chunk = (std::min<DWORD>)(remaining, buffer.size());
        if (ReadFile(file, buffer.data(), chunk, &count, nullptr) == 0 || count != chunk ||
            CryptHashData(hash, buffer.data(), count, 0) == 0) {
            return false;
        }
        remaining -= count;
    }
    return ReadFile(file, buffer.data(), 1, &count, nullptr) != 0 && count == 0 && matching_digest(hash);
}
bool check_pin(HANDLE file) {
    LARGE_INTEGER size{};
    if (GetFileSizeEx(file, &size) == 0 || !std::cmp_equal(size.QuadPart, kServer.bytes)) {
        return false;
    }
    HCRYPTPROV provider = 0;
    if (CryptAcquireContextW(&provider, nullptr, MS_ENH_RSA_AES_PROV_W, PROV_RSA_AES,
                             CRYPT_VERIFYCONTEXT | CRYPT_SILENT) == 0) {
        return false;
    }
    HCRYPTHASH hash = 0;
    bool valid = false;
    if (CryptCreateHash(provider, CALG_SHA_256, 0, 0, &hash) != 0) {
        valid = hash_file(file, hash);
        valid = CryptDestroyHash(hash) != 0 && valid;
    }
    return CryptReleaseContext(provider, 0) != 0 && valid;
}
} // namespace
bool verified(const Path& executable) {
    HANDLE file = CreateFileW(executable.data(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return false;
    }
    const bool valid = check_pin(file);
    return CloseHandle(file) != 0 && valid;
}
} // namespace tgwv2
