#include <windows.h>

#include <wincrypt.h>

#include <array>
#include <string_view>
#include <utility>

#include "pin.hpp"
#include "step.hpp"
namespace tgwv2 {
namespace {
DWORD last_error_or(DWORD fallback) {
    const DWORD error = GetLastError();
    return error != 0 ? error : fallback;
}
DWORD matching_digest(HCRYPTHASH hash, const Pin& pin) {
    std::array<BYTE, 32> bytes{};
    DWORD size = bytes.size();
    if (CryptGetHashParam(hash, HP_HASHVAL, bytes.data(), &size, 0) == 0) {
        return last_error_or(ERROR_GEN_FAILURE);
    }
    if (size != bytes.size()) {
        return ERROR_BAD_LENGTH;
    }
    constexpr std::string_view kDigits = "0123456789abcdef";
    std::array<char, 64> digest{};
    for (std::size_t n = 0; n < bytes.size(); ++n) {
        digest[2 * n] = kDigits[bytes[n] >> 4U];
        digest[(2 * n) + 1] = kDigits[bytes[n] & 15U];
    }
    return std::string_view(digest.data(), digest.size()) == pin.sha256 ? 0UL : ERROR_INVALID_DATA;
}
DWORD hash_file(HANDLE file, HCRYPTHASH hash, const Pin& pin) {
    std::array<BYTE, 2048> buffer{};
    DWORD remaining = pin.bytes;
    DWORD count = 0;
    while (remaining != 0) {
        const DWORD chunk = (std::min<DWORD>)(remaining, buffer.size());
        if (ReadFile(file, buffer.data(), chunk, &count, nullptr) == 0) {
            return last_error_or(ERROR_READ_FAULT);
        }
        if (count != chunk) {
            return ERROR_BAD_LENGTH;
        }
        if (CryptHashData(hash, buffer.data(), count, 0) == 0) {
            return last_error_or(ERROR_GEN_FAILURE);
        }
        remaining -= count;
    }
    if (ReadFile(file, buffer.data(), 1, &count, nullptr) == 0) {
        return last_error_or(ERROR_READ_FAULT);
    }
    return count == 0 ? matching_digest(hash, pin) : ERROR_BAD_LENGTH;
}
DWORD check_pin(HANDLE file, const Pin& pin) {
    LARGE_INTEGER size{};
    if (GetFileSizeEx(file, &size) == 0) {
        return last_error_or(ERROR_GEN_FAILURE);
    }
    if (!std::cmp_equal(size.QuadPart, pin.bytes)) {
        return ERROR_BAD_LENGTH;
    }
    HCRYPTPROV provider = 0;
    if (CryptAcquireContextW(&provider, nullptr, MS_ENH_RSA_AES_PROV_W, PROV_RSA_AES,
                             CRYPT_VERIFYCONTEXT | CRYPT_SILENT) == 0) {
        return last_error_or(ERROR_GEN_FAILURE);
    }
    HCRYPTHASH hash = 0;
    DWORD error = 0;
    if (CryptCreateHash(provider, CALG_SHA_256, 0, 0, &hash) == 0) {
        error = last_error_or(ERROR_GEN_FAILURE);
    } else {
        error = hash_file(file, hash, pin);
        if (CryptDestroyHash(hash) == 0 && error == 0) {
            error = last_error_or(ERROR_GEN_FAILURE);
        }
    }
    if (CryptReleaseContext(provider, 0) == 0 && error == 0) {
        error = last_error_or(ERROR_GEN_FAILURE);
    }
    return error;
}
PinStatus verify_with_pin(const Path& executable, const Pin& pin) {
    HANDLE file = CreateFileW(executable.data(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return {.matched = 0, .error = last_error_or(ERROR_OPEN_FAILED)};
    }
    DWORD error = check_pin(file, pin);
    if (CloseHandle(file) == 0 && error == 0) {
        error = last_error_or(ERROR_INVALID_HANDLE);
    }
    return {.matched = error == 0 ? 1UL : 0UL, .error = error};
}
} // namespace
PinStatus verify_pin(const Path& executable) {
    return verify_with_pin(executable, kServer);
}
PinStatus verify_client_pin(const Path& executable, unsigned long expected_bytes, std::string_view expected_sha256) {
    const Pin pin{.bytes = expected_bytes, .sha256 = expected_sha256};
    return verify_with_pin(executable, pin);
}
} // namespace tgwv2
