#include <windows.h>

#include "../step.hpp"

namespace {

const tgwv2::WorkshopBridgeOps*& saved_ops() {
    static const tgwv2::WorkshopBridgeOps* ops = nullptr;
    return ops;
}

bool verify_optional_tail_guards(const tgwv2::ObserveHost* host) {
    if (tgwv2::has_workshop_graphics_ops(nullptr) || tgwv2::has_workshop_colour_look_ops(nullptr) ||
        tgwv2::has_observe_graphics_bridge(nullptr)) {
        return false;
    }
    const tgwv2::WorkshopBridgeOps tiny_ops{.abi = tgwv2::kAbi, .size = 16UL};
    const tgwv2::ObserveHost tiny_host{.abi = tgwv2::kAbi, .size = 16UL};
    if (tgwv2::has_workshop_graphics_ops(&tiny_ops) || tgwv2::has_workshop_colour_look_ops(&tiny_ops) ||
        tgwv2::has_observe_graphics_bridge(&tiny_host)) {
        return false;
    }
    return host != nullptr && tgwv2::has_workshop_colour_look_ops(host->workshop_ext) &&
           tgwv2::has_observe_graphics_bridge(host);
}

} // namespace

extern "C" __declspec(dllexport) DWORD tgwv2_module_get_info(DWORD host_abi, const char* revision) {
    return tgwv2::check_module_abi(host_abi, revision);
}

extern "C" __declspec(dllexport) DWORD tgwv2_test_call_reset_gfx_crash_stop() {
    const tgwv2::WorkshopBridgeOps* const ops = saved_ops();
    if (!tgwv2::has_workshop_graphics_ops(ops)) {
        return 0UL;
    }
    return ops->reset_graphics_crash_stop() ? 1UL : 0UL;
}

extern "C" __declspec(dllexport) DWORD tgwv2_module_bridge(const tgwv2::ObserveHost* host,
                                                           const tgwv2::bridge_spec::BridgeSpec* layout,
                                                           tgwv2::HookErr* hook_err) {
    if (!verify_optional_tail_guards(host)) {
        if (hook_err != nullptr) {
            *hook_err = tgwv2::HookErr::kBounds;
        }
        return 0UL;
    }
    saved_ops() = host->workshop_ext;
    if (host->workshop_ext->graphics_crash_stopped()) {
        const bool reset_ok = host->workshop_ext->reset_graphics_crash_stop();
        const bool cleared = !host->workshop_ext->graphics_crash_stopped();
        if (!reset_ok || !cleared) {
            if (hook_err != nullptr) {
                *hook_err = tgwv2::HookErr::kBounds;
            }
            return 0UL;
        }
    }
    return tgwv2::arm_bridge(host, layout, hook_err);
}
