#include "step.hpp"
extern "C" __declspec(dllexport) DWORD tgwv2_module_get_info(DWORD host_abi, const char* revision) {
    if (host_abi != tgwv2::kAbi || revision == nullptr || tgwv2::kRevision != revision) {
        return 0;
    }
    return tgwv2::kAbi;
}
