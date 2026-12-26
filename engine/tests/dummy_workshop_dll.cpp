#include <windows.h>

#include <cstring>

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
