#include <windows.h>

#include <array>
#include <atomic>
#include <cstring>
#include <string_view>

#include "../step.hpp"

namespace {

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
    if (host->workshop_ext != nullptr || host->graphics_bridge == nullptr || host->clear_graphics_latch == nullptr) {
        return false;
    }
    return host->graphics_bridge->abi == tgwv2::kGraphicsBridgeAbi &&
           host->graphics_bridge->size == sizeof(tgwv2::GraphicsBridgeAtomicBlock);
}

} // namespace

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_info(DWORD host_abi, const char* revision) {
    return (host_abi == tgwv2::kClientHostAbi && revision != nullptr && tgwv2::kRevision == revision)
               ? tgwv2::kClientHostAbi
               : 0UL;
}

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_arm(const tgwv2::ClientHostApi* host,
                                                               tgwv2::HookErr* hook_err) {
    if (hook_err != nullptr) {
        *hook_err = tgwv2::HookErr::kBounds;
    }
    if (!valid_graphics_host(host)) {
        return 0UL;
    }
    std::array<char, 64> val{};
    DWORD val_len = 0UL;
    if (!host->read_spec_key("client_graphics.spec", "mode", val.data(), static_cast<DWORD>(val.size()), &val_len)) {
        return 0UL;
    }
    const std::string_view mode(val.data(), val_len);
    if (mode == "clean_refuse") {
        if (hook_err != nullptr) {
            *hook_err = tgwv2::HookErr::kPrologueMismatch;
        }
        return 0UL;
    }
    host->graphics_bridge->dx12_active.store(1U, std::memory_order_release);
    if (mode == "deferred_clear_ok") {
        // Call twice to prove idempotency from the graphics module.
        host->clear_graphics_latch();
        host->clear_graphics_latch();
    } else if (mode != "deferred_stay_armed") {
        return 0UL;
    }
    if (hook_err != nullptr) {
        *hook_err = tgwv2::HookErr::kNone;
    }
    return 1UL;
}

extern "C" BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved) {
    static_cast<void>(instance);
    static_cast<void>(reason);
    static_cast<void>(reserved);
    return TRUE;
}
