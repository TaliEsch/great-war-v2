#include <windows.h>

#include "workshop_loader.hpp"

// Test-only Workshop DLL demonstrating a contained startup refusal (returns 0 without crashing).
extern "C" __declspec(dllexport) DWORD __stdcall tgwv2_workshop_init_host(const tgwv2::WorkshopHostApi* api,
                                                                          const char* mod_id) {
    if (api != nullptr && api->abi == tgwv2::kWorkshopLoaderAbi && api->size == sizeof(tgwv2::WorkshopHostApi) &&
        mod_id != nullptr && api->write_log != nullptr) {
        static_cast<void>(api->write_log(mod_id, "example_broken refused startup"));
    }
    return 0UL;
}

extern "C" BOOL WINAPI DllMain(HINSTANCE module_handle, DWORD reason, LPVOID reserved) {
    static_cast<void>(module_handle);
    static_cast<void>(reason);
    static_cast<void>(reserved);
    return TRUE;
}
