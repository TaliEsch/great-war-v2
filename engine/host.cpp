#include "step.hpp"
namespace tgwv2 {
namespace {
ModuleResult probe() {
    HMODULE host = nullptr;
    constexpr DWORD kOwn = GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
    Path path{};
    if (GetModuleHandleExW(kOwn, reinterpret_cast<LPCWSTR>(&probe), &host) == 0 || !module_path(host, path) ||
        !sibling(path, L"TGWV2_DeepFront.dll")) {
        return {};
    }
    HMODULE feature = load_exact(path);
    if (feature == nullptr) {
        return {};
    }
    auto* query = reinterpret_cast<ModuleQuery>(GetProcAddress(feature, "tgwv2_module_get_info"));
    const DWORD abi = query == nullptr ? 0 : query(kAbi, kGit);
    return {.loaded = 1, .abi = abi == kAbi ? kAbi : 0, .released = FreeLibrary(feature) != 0 ? 1UL : 0UL};
}
} // namespace
} // namespace tgwv2
extern "C" __declspec(dllexport) const tgwv2::HostApi* tgwv2_host_get_api() {
    static constexpr tgwv2::HostApi kApi{
        .abi = tgwv2::kAbi,
        .size = sizeof(tgwv2::HostApi),
        .revision = tgwv2::kGit,
        .probe = tgwv2::probe,
    };
    return &kApi;
}
