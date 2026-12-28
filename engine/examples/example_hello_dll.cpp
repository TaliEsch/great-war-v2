#include <windows.h>

#include <algorithm>
#include <string_view>

#include "workshop_loader.hpp"

namespace {

DWORD __stdcall handle_ping_hook(const char* input, char* output, DWORD capacity) {
    if (output == nullptr || capacity == 0UL) {
        return 0UL;
    }
    constexpr std::string_view kGreeting = "hello:";
    const std::string_view suffix = input != nullptr ? std::string_view(input) : std::string_view{};
    const std::size_t total = kGreeting.size() + suffix.size();
    if (total >= capacity) {
        return capacity;
    }
    char* cursor = std::ranges::copy(kGreeting, output).out;
    cursor = std::ranges::copy(suffix, cursor).out;
    *cursor = '\0';
    return static_cast<DWORD>(total);
}

} // namespace

extern "C" __declspec(dllexport) DWORD __stdcall tgwv2_workshop_init_host(const tgwv2::WorkshopHostApi* api,
                                                                          const char* mod_id) {
    if (api == nullptr || api->abi != tgwv2::kWorkshopLoaderAbi || api->size != sizeof(tgwv2::WorkshopHostApi) ||
        mod_id == nullptr) {
        return 0UL;
    }
    if (api->write_log != nullptr) {
        static_cast<void>(api->write_log(mod_id, "hello from example_hello"));
    }
    if (api->register_lua_hook == nullptr || !api->register_lua_hook(mod_id, "ping", &handle_ping_hook)) {
        return 0UL;
    }
    return 1UL;
}

extern "C" BOOL WINAPI DllMain(HINSTANCE module_handle, DWORD reason, LPVOID reserved) {
    static_cast<void>(module_handle);
    static_cast<void>(reason);
    static_cast<void>(reserved);
    return TRUE;
}
