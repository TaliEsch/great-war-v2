#include "step.hpp"

extern "C" __declspec(dllexport) DWORD tgwv2_module_get_info(DWORD host_abi, const char* revision) {
    return tgwv2::check_module_abi(host_abi, revision);
}

extern "C" __declspec(dllexport) DWORD tgwv2_module_bridge(const tgwv2::ObserveHost* host,
                                                           const tgwv2::bridge_spec::BridgeSpec* layout,
                                                           tgwv2::HookErr* hook_err) {
    return tgwv2::arm_bridge(host, layout, hook_err);
}
