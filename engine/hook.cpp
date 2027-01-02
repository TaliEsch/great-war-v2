#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

#include "step.hpp"

namespace tgwv2 {
namespace {

constexpr std::size_t kNearJumpBytes = 5U;
constexpr std::size_t kMaxAtomicPatchBytes = 8U;
constexpr std::size_t kMaxRelocPatchBytes = 9U;
constexpr std::size_t kRelayOffset = 16U;
constexpr std::size_t kStubPageSize = 4096U;
constexpr std::uintptr_t kNearSearchSpan = 0x70000000ULL;
constexpr std::size_t kAbsJumpBytes = 14U;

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

// Match `test rcx, rcx; je rel32` (48 85 C9 0F 84 <rel32>, 9 bytes) used at the start of LuaAPI_Order_Company_*.
bool is_test_rcx_je_rel32(const unsigned char* prologue, DWORD patch_len) {
    constexpr std::array<unsigned char, 5> kPrefix = {0x48U, 0x85U, 0xC9U, 0x0FU, 0x84U};
    return patch_len == kMaxRelocPatchBytes && std::memcmp(prologue, kPrefix.data(), kPrefix.size()) == 0;
}

struct TrampolineCtx {
    unsigned char* dest = nullptr;
    const unsigned char* base = nullptr;
    DWORD image_size = 0;
    const unsigned char* target = nullptr;
};

bool emit_trampoline(const TrampolineCtx& ctx, const HookRequest& req) {
    if (is_test_rcx_je_rel32(req.prologue, req.patch_len)) {
        std::int32_t rel32 = 0;
        std::memcpy(&rel32, req.prologue + 5U, sizeof(rel32));
        const std::intptr_t branch_raw =
            reinterpret_cast<std::intptr_t>(ctx.target + kMaxRelocPatchBytes) + static_cast<std::intptr_t>(rel32);
        if (branch_raw <= 0) {
            return false;
        }
        const auto branch_addr = static_cast<std::uintptr_t>(branch_raw);
        if (!in_image_range(ctx.base, ctx.image_size, branch_addr, 1U)) {
            return false;
        }
        // test rcx, rcx (3B); jne +14 (2B); jmp [rip+0] -> branch_target (14B); jmp [rip+0] -> target+9 (14B).
        constexpr std::array<unsigned char, 5> kGuard = {0x48U, 0x85U, 0xC9U, 0x75U,
                                                         static_cast<unsigned char>(kAbsJumpBytes)};
        std::memcpy(ctx.dest, kGuard.data(), kGuard.size());
        write_abs_jump(ctx.dest + kGuard.size(), uptr_to_ptr(branch_addr));
        write_abs_jump(ctx.dest + kGuard.size() + kAbsJumpBytes, ctx.target + req.patch_len);
        return true;
    }
    std::memcpy(ctx.dest, req.prologue, req.patch_len);
    write_abs_jump(ctx.dest + req.patch_len, ctx.target + req.patch_len);
    return true;
}

bool valid_request(DWORD image_size, const HookRequest& req) {
    if (req.prologue == nullptr || req.detour == nullptr || req.trampoline_out == nullptr) {
        return false;
    }
    if (req.prologue_len < spec::kMinPrologueBytes || req.prologue_len > spec::kMaxPrologueBytes) {
        return false;
    }
    const bool patch_ok = req.patch_len >= kNearJumpBytes && req.patch_len <= kMaxRelocPatchBytes;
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

HookErr prepare_stub_page(const TrampolineCtx& base_ctx, const HookRequest& req, unsigned char*& out_page) {
    out_page = alloc_near_page(base_ctx.target);
    if (out_page == nullptr) {
        return HookErr::kAllocFailed;
    }
    write_abs_jump(out_page, req.detour);
    TrampolineCtx ctx = base_ctx;
    ctx.dest = out_page + kRelayOffset;
    if (!emit_trampoline(ctx, req)) {
        static_cast<void>(VirtualFree(out_page, 0, MEM_RELEASE));
        out_page = nullptr;
        return HookErr::kBounds;
    }
    if (!seal_stub_page(out_page)) {
        out_page = nullptr;
        return HookErr::kProtectFailed;
    }
    return HookErr::kNone;
}

HookInstallResult patch_near_atomic(const unsigned char* base, DWORD image_size, unsigned char* target,
                                    const HookRequest& req) {
    unsigned char* page = nullptr;
    const HookErr prep_err = prepare_stub_page({.base = base, .image_size = image_size, .target = target}, req, page);
    if (prep_err != HookErr::kNone) {
        return {.ok = 0, .trampoline = nullptr, .error = prep_err};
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
    const DWORD nop_end = req.patch_len < kMaxAtomicPatchBytes ? req.patch_len : kMaxAtomicPatchBytes;
    for (DWORD i = kNearJumpBytes; i < nop_end; ++i) {
        patch8[i] = 0x90U;
    }
    LONG64 expected_word = 0;
    LONG64 replacement_word = 0;
    std::memcpy(&expected_word, orig8.data(), sizeof(expected_word));
    std::memcpy(&replacement_word, patch8.data(), sizeof(replacement_word));
    const std::size_t protect_len = req.patch_len > orig8.size() ? req.patch_len : orig8.size();
    DWORD old_prot = 0;
    if (!unlock_code_page(target, protect_len, page, old_prot)) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kProtectFailed};
    }
    // Publish the trampoline pointer before exposing the patched entry bytes.
    *req.trampoline_out = page + kRelayOffset;
    const LONG64 observed =
        InterlockedCompareExchange64(reinterpret_cast<volatile LONG64*>(target), replacement_word, expected_word);
    if (observed == expected_word && req.patch_len == kMaxRelocPatchBytes) {
        target[kMaxAtomicPatchBytes] = 0x90U;
    }
    restore_code_page(target, protect_len, old_prot);
    if (observed != expected_word) {
        *req.trampoline_out = nullptr;
        static_cast<void>(VirtualFree(page, 0, MEM_RELEASE));
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kCasRace};
    }
    return {.ok = 1, .trampoline = page + kRelayOffset, .error = HookErr::kNone};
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
    return patch_near_atomic(base, image_size, target, request);
}

} // namespace tgwv2
