#include <windows.h>

#include <cstring>

#include "../workshop_loader.hpp"

namespace {

DWORD __stdcall on_echo(const char* arg, char* out_buf, DWORD out_cap) {
    if (out_buf == nullptr || out_cap == 0UL) {
        return 0UL;
    }
    const char* prefix = "core_lib:";
    const std::size_t plen = std::strlen(prefix);
    const std::size_t alen = arg != nullptr ? std::strlen(arg) : 0U;
    if (plen + alen >= out_cap) {
        return 0UL;
    }
    std::memcpy(out_buf, prefix, plen);
    if (alen > 0U) {
        std::memcpy(out_buf + plen, arg, alen);
    }
    out_buf[plen + alen] = '\0';
    return static_cast<DWORD>(plen + alen);
}

} // namespace

extern "C" __declspec(dllexport) DWORD __stdcall tgwv2_workshop_init_host(const tgwv2::WorkshopHostApi* host,
                                                                          const char* mod_id) {
    if (host == nullptr || host->abi != tgwv2::kWorkshopLoaderAbi || host->size != sizeof(tgwv2::WorkshopHostApi) ||
        mod_id == nullptr) {
        return 0UL;
    }
    if (std::strcmp(mod_id, "fail_init_mod") == 0) {
        return 0UL;
    }
    if (std::strcmp(mod_id, "core_lib") == 0) {
        if (host->write_log != nullptr) {
            static_cast<void>(host->write_log(mod_id, "core_lib ready"));
        }
        if (host->register_lua_hook != nullptr) {
            static_cast<void>(host->register_lua_hook(mod_id, "echo", &on_echo));
        }
    }
    return 1UL;
}

extern "C" __declspec(dllexport) DWORD __stdcall tgwv2_workshop_init(DWORD abi, const char* mod_id) {
    if (abi != 1UL || mod_id == nullptr) {
        return 0UL;
    }
    return std::strcmp(mod_id, "fail_init_mod") == 0 ? 0UL : 1UL;
}

extern "C" BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved) {
    static_cast<void>(instance);
    static_cast<void>(reason);
    static_cast<void>(reserved);
    return TRUE;
}
