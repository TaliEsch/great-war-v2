// Clean control for tools/lint/check-c: must pass format, strict compile and clang-tidy.
#include <windows.h>

#include <array>
#include <cstddef>
#include <string_view>

namespace tgwv2::control {
namespace {

constexpr std::size_t kMaxModules = 4;

struct ModuleInfo {
    std::string_view name;
    bool loaded = false;
};

constexpr std::size_t count_loaded(const std::array<ModuleInfo, kMaxModules>& modules) {
    std::size_t count = 0;
    for (const ModuleInfo& module : modules) {
        if (module.loaded) {
            ++count;
        }
    }
    return count;
}

constexpr std::array<ModuleInfo, kMaxModules> kModules = {{{.name = "TGWV2Host", .loaded = true}}};

} // namespace
} // namespace tgwv2::control

extern "C" BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID /*reserved*/) {
    if (reason == DLL_PROCESS_ATTACH && tgwv2::control::count_loaded(tgwv2::control::kModules) > 0) {
        DisableThreadLibraryCalls(instance);
    }
    return TRUE;
}
