#include <windows.h>

#include <array>
#include <cstring>
#include <string_view>

#include "../step.hpp"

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
    if (host == nullptr || host->abi != tgwv2::kClientHostAbi || host->size != sizeof(tgwv2::ClientHostApi) ||
        host->revision == nullptr || tgwv2::kRevision != host->revision || host->image_base == nullptr ||
        host->image_size == 0UL || host->write_log == nullptr || host->install_hook == nullptr ||
        host->verify_prologue == nullptr || host->read_spec_key == nullptr) {
        return 0UL;
    }
    // Non-bridge client modules MUST NEVER receive workshop_ext or graphics/scars-only host slots.
    if (host->workshop_ext != nullptr || host->graphics_bridge != nullptr || host->clear_graphics_latch != nullptr ||
        host->scars_bridge != nullptr) {
        return 0UL;
    }
    std::array<char, 64> val{};
    DWORD val_len = 0UL;
    // Path traversal / invalid spec names must be refused by read_spec_key.
    if (host->read_spec_key("../client_host.spec", "schema", val.data(), static_cast<DWORD>(val.size()), &val_len)) {
        return 0UL;
    }
    if (!host->read_spec_key("client_held_ground.spec", "mode", val.data(), static_cast<DWORD>(val.size()), &val_len) ||
        std::string_view(val.data(), val_len) != "synthetic_ok") {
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
