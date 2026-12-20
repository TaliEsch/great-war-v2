#include "step.hpp"

extern "C" __declspec(dllexport) DWORD tgwv2_module_get_info(DWORD host_abi, const char* revision) {
    if (host_abi != tgwv2::kAbi || revision == nullptr || tgwv2::kRevision != revision) {
        return 0;
    }
    return tgwv2::kAbi;
}

extern "C" __declspec(dllexport) DWORD tgwv2_module_observe(const tgwv2::ObserveHost* host,
                                                            const tgwv2::spec::Step1Spec* layout,
                                                            tgwv2::HookErr* hook_err) {
    return tgwv2::arm_observer(host, layout, hook_err);
}

extern "C" __declspec(dllexport) DWORD tgwv2_module_swap(const tgwv2::ObserveHost* host,
                                                         const tgwv2::spec::Step1Spec* layout,
                                                         const tgwv2::maps::MapTable* table, tgwv2::HookErr* hook_err) {
    return tgwv2::arm_swapper(host, layout, table, hook_err);
}
