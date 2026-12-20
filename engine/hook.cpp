#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

#include "step.hpp"

namespace tgwv2 {
namespace {

constexpr std::size_t kAbsJumpBytes = 14U;
constexpr std::size_t kNearJumpBytes = 5U;
constexpr std::size_t kRelayOffset = 16U;
constexpr std::size_t kStubPageSize = 4096U;
constexpr std::uintptr_t kNearSearchSpan = 0x70000000ULL;

unsigned char* uptr_to_ptr(std::uintptr_t raw) {
    unsigned char* ptr = nullptr;
    std::memcpy(static_cast<void*>(&ptr), &raw, sizeof(ptr));
    return ptr;
}

void write_abs_jump(unsigned char* dest, const void* target) {
    constexpr std::array<unsigned char, 6> kJumpOp = {0xFFU, 0x25U, 0x00U, 0x00U, 0x00U, 0x00U};
    std::memcpy(dest, kJumpOp.data(), kJumpOp.size());
    std::uintptr_t addr = 0;
    std::memcpy(&addr, static_cast<const void*>(&target), sizeof(addr));
    std::memcpy(dest + kJumpOp.size(), &addr, sizeof(addr));
}

bool valid_request(DWORD image_size, const HookRequest& req) {
    if (req.prologue == nullptr || req.detour == nullptr || req.trampoline_out == nullptr) {
        return false;
    }
    if (req.prologue_len < spec::kMinPrologueBytes || req.prologue_len > spec::kMaxPrologueBytes) {
        return false;
    }
    const bool patch_ok = (req.patch_len >= 5UL && req.patch_len <= 8UL) || req.patch_len >= kAbsJumpBytes;
    return patch_ok && req.patch_len <= req.prologue_len && req.rva < image_size &&
           req.prologue_len <= image_size - req.rva;
}

struct NearRange {
    std::uintptr_t start = 0;
    std::uintptr_t limit = 0;
    std::uintptr_t step = 0;
    bool forward = true;
};

bool advance_cursor(std::uintptr_t& cursor, const MEMORY_BASIC_INFORMATION& mbi, const NearRange& range) {
    const auto base = reinterpret_cast<std::uintptr_t>(mbi.BaseAddress);
    if (range.forward) {
        const std::uintptr_t next = (base + mbi.RegionSize + range.step - 1U) & ~(range.step - 1U);
        if (next <= cursor || next >= range.limit) {
            return false;
        }
        cursor = next;
        return true;
    }
    if (base <= range.step) {
        return false;
    }
    const std::uintptr_t prev = (base - range.step) & ~(range.step - 1U);
    if (prev <= range.limit || prev >= cursor) {
        return false;
    }
    cursor = prev;
    return true;
}

unsigned char* try_alloc_near(const NearRange& range) {
    MEMORY_BASIC_INFORMATION mbi{};
    std::uintptr_t cursor = range.start;
    while (VirtualQuery(uptr_to_ptr(cursor), &mbi, sizeof(mbi)) != 0) {
        if (mbi.State == MEM_FREE && mbi.RegionSize >= kStubPageSize) {
            auto* page = static_cast<unsigned char*>(
                VirtualAlloc(uptr_to_ptr(cursor), kStubPageSize, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE));
            if (page != nullptr) {
                return page;
            }
        }
        if (!advance_cursor(cursor, mbi, range)) {
            break;
        }
    }
    return nullptr;
}

unsigned char* alloc_near_page(const unsigned char* target) {
    SYSTEM_INFO si{};
    GetSystemInfo(&si);
    const std::uintptr_t gran = si.dwAllocationGranularity >= kStubPageSize ? si.dwAllocationGranularity : 0x10000ULL;
    const auto origin = reinterpret_cast<std::uintptr_t>(target);
    const auto min_addr = reinterpret_cast<std::uintptr_t>(si.lpMinimumApplicationAddress);
    const auto max_addr = reinterpret_cast<std::uintptr_t>(si.lpMaximumApplicationAddress);
    const std::uintptr_t up_start = (origin + gran) & ~(gran - 1U);
    const std::uintptr_t up_limit = (origin + kNearSearchSpan < max_addr) ? (origin + kNearSearchSpan) : max_addr;
    if (auto* page = try_alloc_near({.start = up_start, .limit = up_limit, .step = gran, .forward = true});
        page != nullptr) {
        return page;
    }
    const std::uintptr_t down_limit = (origin > kNearSearchSpan + min_addr) ? (origin - kNearSearchSpan) : min_addr;
    const std::uintptr_t down_start = origin > gran ? ((origin - gran) & ~(gran - 1U)) : min_addr;
    return try_alloc_near({.start = down_start, .limit = down_limit, .step = gran, .forward = false});
}

void restore_code_page(unsigned char* target, std::size_t len, DWORD old_prot) {
    DWORD ignored = 0;
    static_cast<void>(VirtualProtect(target, len, old_prot, &ignored));
    static_cast<void>(FlushInstructionCache(GetCurrentProcess(), target, len));
}

bool unlock_code_page(unsigned char* target, std::size_t len, unsigned char* page, DWORD& old_prot) {
    if (VirtualProtect(target, len, PAGE_EXECUTE_READWRITE, &old_prot) == 0) {
        static_cast<void>(VirtualFree(page, 0, MEM_RELEASE));
        return false;
    }
    return true;
}

bool seal_stub_page(unsigned char* page) {
    DWORD old_prot = 0;
    if (VirtualProtect(page, kStubPageSize, PAGE_EXECUTE_READ, &old_prot) == 0) {
        static_cast<void>(VirtualFree(page, 0, MEM_RELEASE));
        return false;
    }
    static_cast<void>(FlushInstructionCache(GetCurrentProcess(), page, kStubPageSize));
    return true;
}

HookInstallResult patch_near_atomic(unsigned char* target, const HookRequest& req) {
    unsigned char* page = alloc_near_page(target);
    if (page == nullptr) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kAllocFailed};
    }
    write_abs_jump(page, req.detour);
    std::memcpy(page + kRelayOffset, req.prologue, req.patch_len);
    write_abs_jump(page + kRelayOffset + req.patch_len, target + req.patch_len);
    if (!seal_stub_page(page)) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kProtectFailed};
    }
    const std::intptr_t delta =
        reinterpret_cast<std::intptr_t>(page) - reinterpret_cast<std::intptr_t>(target + kNearJumpBytes);
    if (delta < INT32_MIN || delta > INT32_MAX) {
        static_cast<void>(VirtualFree(page, 0, MEM_RELEASE));
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kAllocFailed};
    }
    std::array<unsigned char, 8> orig8{};
    std::memcpy(orig8.data(), req.prologue, orig8.size());
    std::array<unsigned char, 8> patch8 = orig8;
    patch8[0] = 0xE9U;
    const auto rel32 = static_cast<std::int32_t>(delta);
    std::memcpy(patch8.data() + 1U, &rel32, sizeof(rel32));
    for (DWORD i = kNearJumpBytes; i < req.patch_len; ++i) {
        patch8[i] = 0x90U;
    }
    LONG64 expected_word = 0;
    LONG64 replacement_word = 0;
    std::memcpy(&expected_word, orig8.data(), sizeof(expected_word));
    std::memcpy(&replacement_word, patch8.data(), sizeof(replacement_word));
    DWORD old_prot = 0;
    if (!unlock_code_page(target, orig8.size(), page, old_prot)) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kProtectFailed};
    }
    // Publish the trampoline pointer before exposing the patched entry bytes.
    *req.trampoline_out = page + kRelayOffset;
    const LONG64 observed =
        InterlockedCompareExchange64(reinterpret_cast<volatile LONG64*>(target), replacement_word, expected_word);
    restore_code_page(target, orig8.size(), old_prot);
    if (observed != expected_word) {
        *req.trampoline_out = nullptr;
        static_cast<void>(VirtualFree(page, 0, MEM_RELEASE));
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kCasRace};
    }
    return {.ok = 1, .trampoline = page + kRelayOffset, .error = HookErr::kNone};
}

HookInstallResult patch_direct_abs(unsigned char* target, const HookRequest& req) {
    auto* page =
        static_cast<unsigned char*>(VirtualAlloc(nullptr, kStubPageSize, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE));
    if (page == nullptr) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kAllocFailed};
    }
    std::memcpy(page, req.prologue, req.patch_len);
    write_abs_jump(page + req.patch_len, target + req.patch_len);
    if (!seal_stub_page(page)) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kProtectFailed};
    }
    DWORD old_prot = 0;
    if (!unlock_code_page(target, req.patch_len, page, old_prot)) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kProtectFailed};
    }
    *req.trampoline_out = page;
    write_abs_jump(target, req.detour);
    for (DWORD i = kAbsJumpBytes; i < req.patch_len; ++i) {
        target[i] = 0x90U;
    }
    restore_code_page(target, req.patch_len, old_prot);
    return {.ok = 1, .trampoline = page, .error = HookErr::kNone};
}

} // namespace

DWORD pe_image_size(const unsigned char* base) {
    if (!readable_range(base, sizeof(IMAGE_DOS_HEADER))) {
        return 0;
    }
    IMAGE_DOS_HEADER dos{};
    std::memcpy(&dos, base, sizeof(dos));
    if (dos.e_magic != IMAGE_DOS_SIGNATURE || dos.e_lfanew < 0 || dos.e_lfanew > 0x10000) {
        return 0;
    }
    const unsigned char* nt_ptr = base + static_cast<std::size_t>(dos.e_lfanew);
    if (!readable_range(nt_ptr, sizeof(IMAGE_NT_HEADERS64))) {
        return 0;
    }
    IMAGE_NT_HEADERS64 nt{};
    std::memcpy(&nt, nt_ptr, sizeof(nt));
    if (nt.Signature != IMAGE_NT_SIGNATURE || nt.OptionalHeader.Magic != IMAGE_NT_OPTIONAL_HDR64_MAGIC) {
        return 0;
    }
    return nt.OptionalHeader.SizeOfImage;
}

HookInstallResult install_x64_hook(const unsigned char* base, DWORD image_size, const HookRequest& request) {
    if (base == nullptr || !valid_request(image_size, request)) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kBounds};
    }
    const unsigned char* target_ro = base + request.rva;
    if (!readable_range(target_ro, request.prologue_len) ||
        std::memcmp(target_ro, request.prologue, request.prologue_len) != 0) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kPrologueMismatch};
    }
    auto* target = uptr_to_ptr(reinterpret_cast<std::uintptr_t>(target_ro));
    if (request.patch_len <= 8UL) {
        return patch_near_atomic(target, request);
    }
    return patch_direct_abs(target, request);
}

} // namespace tgwv2
