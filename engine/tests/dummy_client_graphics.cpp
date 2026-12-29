#include <windows.h>

#include <array>
#include <atomic>
#include <cstring>
#include <string_view>

#include "../step.hpp"

namespace {

void*& partial_trampoline() {
    static void* ptr = nullptr;
    return ptr;
}

std::uint32_t __fastcall partial_hook_detour(void* player) {
    using OrigFn = std::uint32_t(__fastcall*)(void*);
    OrigFn orig = nullptr;
    const void* raw = partial_trampoline();
    std::memcpy(static_cast<void*>(&orig), static_cast<const void*>(&raw), sizeof(orig));
    return orig != nullptr ? orig(player) : 0U;
}

bool valid_base_host(const tgwv2::ClientHostApi* host) {
    if (host == nullptr || host->abi != tgwv2::kClientHostAbi || host->size != sizeof(tgwv2::ClientHostApi)) {
        return false;
    }
    return host->revision != nullptr && tgwv2::kRevision == host->revision && host->image_base != nullptr &&
           host->image_size != 0UL;
}

bool valid_graphics_host(const tgwv2::ClientHostApi* host) {
    if (!valid_base_host(host) || host->write_log == nullptr || host->install_hook == nullptr ||
        host->verify_prologue == nullptr || host->read_spec_key == nullptr) {
        return false;
    }
    return host->workshop_ext == nullptr && tgwv2::has_client_graphics_api(host);
}

bool read_gfx_key(const tgwv2::ClientHostApi* host, const char* key, std::array<char, 96>& buf, std::string_view& out) {
    DWORD len = 0UL;
    if (!host->read_spec_key("client_graphics.spec", key, buf.data(), static_cast<DWORD>(buf.size()), &len)) {
        return false;
    }
    out = {buf.data(), len};
    return true;
}

bool install_partial_hook_from_spec(const tgwv2::ClientHostApi* host) {
    std::array<char, 96> rva_buf{};
    std::array<char, 96> len_buf{};
    std::array<char, 96> pro_buf{};
    std::string_view rva_sv{};
    std::string_view len_sv{};
    std::string_view pro_sv{};
    unsigned long rva = 0UL;
    unsigned long patch_len = 0UL;
    std::array<unsigned char, tgwv2::spec::kMaxPrologueBytes> prologue{};
    unsigned long pro_len = 0UL;
    if (!read_gfx_key(host, "hook_rva", rva_buf, rva_sv) || !read_gfx_key(host, "hook_patch_len", len_buf, len_sv) ||
        !read_gfx_key(host, "hook_prologue", pro_buf, pro_sv) || !tgwv2::spec::detail::parse_hex32(rva_sv, rva) ||
        !tgwv2::spec::detail::parse_dec(len_sv, patch_len) ||
        !tgwv2::spec::detail::parse_hex_bytes(pro_sv, prologue, pro_len)) {
        return false;
    }
    auto* detour_fn = &partial_hook_detour;
    void* detour_ptr = nullptr;
    std::memcpy(static_cast<void*>(&detour_ptr), static_cast<const void*>(&detour_fn), sizeof(detour_ptr));
    const tgwv2::HookRequest req{
        .rva = rva,
        .patch_len = patch_len,
        .prologue_len = pro_len,
        .prologue = prologue.data(),
        .detour = detour_ptr,
        .trampoline_out = &partial_trampoline(),
    };
    return host->install_hook(&req).ok != 0UL;
}

void write_err(tgwv2::HookErr* hook_err, tgwv2::HookErr err) {
    if (hook_err != nullptr) {
        *hook_err = err;
    }
}

bool invoke_early_reset_race() {
    HMODULE bridge = GetModuleHandleW(L"TGWV2_LuaBridge.dll");
    if (bridge == nullptr) {
        return false;
    }
    FARPROC proc = GetProcAddress(bridge, "tgwv2_test_call_reset_gfx_crash_stop");
    if (proc == nullptr) {
        return false;
    }
    using ResetFn = DWORD (*)();
    ResetFn reset_fn = nullptr;
    std::memcpy(static_cast<void*>(&reset_fn), static_cast<const void*>(&proc), sizeof(reset_fn));
    return reset_fn() != 0UL;
}

DWORD dispatch_gfx_mode(const tgwv2::ClientHostApi* host, std::string_view mode, tgwv2::HookErr* hook_err) {
    if (mode == "clean_refuse") {
        write_err(hook_err, tgwv2::HookErr::kPrologueMismatch);
        return 0UL;
    }
    if (mode == "partial_hook_fail") {
        if (install_partial_hook_from_spec(host)) {
            write_err(hook_err, tgwv2::HookErr::kPrologueMismatch);
        }
        return 0UL;
    }
    if (mode == "dx11_inactive") {
        host->graphics_bridge->dx12_active.store(0U, std::memory_order_release);
        host->graphics_bridge->faulted.store(0U, std::memory_order_release);
        write_err(hook_err, tgwv2::HookErr::kNone);
        return 1UL;
    }
    if (mode == "dx12_faulted") {
        host->graphics_bridge->dx12_active.store(1U, std::memory_order_release);
        host->graphics_bridge->faulted.store(1U, std::memory_order_release);
        write_err(hook_err, tgwv2::HookErr::kNone);
        return 1UL;
    }
    host->graphics_bridge->dx12_active.store(1U, std::memory_order_release);
    if (mode == "early_reset_race") {
        if (!invoke_early_reset_race()) {
            return 0UL;
        }
    } else if (mode == "deferred_clear_ok") {
        // Call twice to prove idempotency from the graphics module.
        host->clear_graphics_latch();
        host->clear_graphics_latch();
    } else if (mode != "deferred_stay_armed") {
        return 0UL;
    }
    write_err(hook_err, tgwv2::HookErr::kNone);
    return 1UL;
}

} // namespace

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_info(DWORD abi, const char* rev) {
    const bool matched = abi == tgwv2::kClientHostAbi && rev != nullptr && tgwv2::kRevision == rev;
    return matched ? tgwv2::kClientHostAbi : 0UL;
}

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_arm(const tgwv2::ClientHostApi* host,
                                                               tgwv2::HookErr* hook_err) {
    write_err(hook_err, tgwv2::HookErr::kBounds);
    std::array<char, 96> mode_buf{};
    std::string_view mode{};
    if (!valid_graphics_host(host) || !read_gfx_key(host, "mode", mode_buf, mode)) {
        return 0UL;
    }
    return dispatch_gfx_mode(host, mode, hook_err);
}
