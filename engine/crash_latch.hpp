#ifndef TGWV2_CRASH_LATCH_HPP
#define TGWV2_CRASH_LATCH_HPP

#include <array>
#include <cstddef>
#include <string_view>

#include "settings_store.hpp"

namespace tgwv2 {

inline constexpr std::size_t kLatchTokenCap = 64U;

struct LatchToken {
    std::array<char, kLatchTokenCap + 1U> data{};
    std::size_t len = 0;
};

inline std::string_view token_view(const LatchToken& tok) {
    return {tok.data.data(), tok.len};
}

struct PendingBoot {
    LatchToken mod_id{};
    LatchToken workshop_id{};
};

// Parse a boot_pending.json payload into mod_id and workshop_id.
bool parse_boot_pending_json(std::string_view json_text, PendingBoot& out);

// Inspect a stale boot latch read-only without deleting or logging.
bool peek_stale_boot_latch(std::wstring_view base_dir, PendingBoot& out, StoreFile file = StoreFile::kBootPending);

// Check if a stale boot latch survived a previous startup crash.
// If present, logs to loader-report.txt, deletes the latch file, and returns true with out populated.
bool recover_stale_boot_latch(std::wstring_view base_dir, PendingBoot& out, StoreFile file = StoreFile::kBootPending);

// Arm the boot latch (flushed) immediately before loading a DLL module.
StoreErr arm_boot_latch(std::wstring_view base_dir, std::string_view mod_id, std::string_view workshop_id,
                        StoreFile file = StoreFile::kBootPending);

// Clear the boot latch after enabled DLL modules initialize cleanly.
StoreErr clear_boot_latch(std::wstring_view base_dir, StoreFile file = StoreFile::kBootPending);

} // namespace tgwv2

#endif
