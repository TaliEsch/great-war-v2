#include <windows.h>

#include <array>
#include <cstdio>
#include <cstring>
#include <utility>

#include "step.hpp"

namespace tgwv2 {
namespace {

struct HostState {
    SRWLOCK lock = SRWLOCK_INIT;
    HANDLE log = INVALID_HANDLE_VALUE;
    const unsigned char* image_base = nullptr;
    DWORD image_size = 0;
    bool hooked = false;
};

HostState& host_state() {
    static HostState state{};
    return state;
}

bool host_write_log(const char* text, DWORD length) {
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.lock);
    const bool ok = write_flushed(state.log, text, length);
    ReleaseSRWLockExclusive(&state.lock);
    return ok;
}

HookInstallResult host_install_hook(const HookRequest* request) {
    HostState& state = host_state();
    if (request == nullptr || state.hooked || state.image_base == nullptr || state.image_size == 0UL) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kBounds};
    }
    const HookInstallResult result = install_x64_hook(state.image_base, state.image_size, *request);
    if (result.ok != 0UL) {
        state.hooked = true;
    }
    return result;
}

HMODULE load_feature_module() {
    HMODULE host = nullptr;
    constexpr DWORD kOwn = GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
    Path path{};
    if (GetModuleHandleExW(kOwn, reinterpret_cast<LPCWSTR>(&load_feature_module), &host) == 0 ||
        !module_path(host, path) || !sibling(path, L"TGWV2_DeepFront.dll")) {
        return nullptr;
    }
    return load_exact(path);
}

ModuleResult probe() {
    HMODULE feature = load_feature_module();
    if (feature == nullptr) {
        return {};
    }
    auto* query = reinterpret_cast<ModuleQuery>(GetProcAddress(feature, "tgwv2_module_get_info"));
    const DWORD abi = query == nullptr ? 0UL : query(kAbi, kGit);
    return {.loaded = 1, .abi = abi == kAbi ? kAbi : 0UL, .released = FreeLibrary(feature) != 0 ? 1UL : 0UL};
}

ObserveResult fail_observe(HMODULE feature, ObserveResult result) {
    if (feature != nullptr) {
        result.released = FreeLibrary(feature) != 0 ? 1UL : 0UL;
    }
    return result;
}

DWORD invoke_module_arm(HMODULE feature, const ObserveHost& iface, const ObserveArgs& args, HookErr& hook_err) {
    if (args.mode == RunMode::kSwap) {
        if (args.map_table == nullptr || args.map_table->count == 0U) {
            return 0UL;
        }
        auto* swap_fn = reinterpret_cast<ModuleSwap>(GetProcAddress(feature, "tgwv2_module_swap"));
        return swap_fn != nullptr ? swap_fn(&iface, args.layout, args.map_table, &hook_err) : 0UL;
    }
    auto* obs_fn = reinterpret_cast<ModuleObserve>(GetProcAddress(feature, "tgwv2_module_observe"));
    return obs_fn != nullptr ? obs_fn(&iface, args.layout, &hook_err) : 0UL;
}

void write_armed_header(const ObserveArgs& args) {
    static_cast<void>(write_flushed(args.log, args.line1, args.line1_len));
    if (args.mode == RunMode::kSwap) {
        std::array<char, 256> line2{};
        const unsigned long entries = args.map_table != nullptr ? static_cast<unsigned long>(args.map_table->count) : 0;
        const int size =
            _snprintf(line2.data(), line2.size(),
                      "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none table=1 table_err=none "
                      "entries=%lu mode=swap hooks=1 hook_err=none armed=1 shutdown=0\n",
                      entries);
        if (size > 0 && static_cast<std::size_t>(size) < line2.size()) {
            static_cast<void>(write_flushed(args.log, line2.data(), static_cast<DWORD>(size)));
        }
        return;
    }
    constexpr std::string_view kLine2 =
        "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=observe hooks=1 hook_err=none "
        "armed=1 shutdown=0\n";
    static_cast<void>(write_flushed(args.log, kLine2.data(), static_cast<DWORD>(kLine2.size())));
}

ObserveResult arm_loaded_module(HMODULE feature, const ObserveArgs& args, const unsigned char* base, DWORD image_size) {
    auto* query = reinterpret_cast<ModuleQuery>(GetProcAddress(feature, "tgwv2_module_get_info"));
    const DWORD abi = query == nullptr ? 0UL : query(kAbi, kGit);
    if (abi != kAbi) {
        return fail_observe(feature, {.module = 1, .module_abi = 0, .spec_ok = 1, .spec_err = SpecErr::kNone});
    }
    HostState& state = host_state();
    AcquireSRWLockExclusive(&state.lock);
    state.log = args.log;
    state.image_base = base;
    state.image_size = image_size;
    const ObserveHost iface{
        .abi = kAbi,
        .size = sizeof(ObserveHost),
        .revision = kGit,
        .image_base = base,
        .image_size = image_size,
        .install_hook = &host_install_hook,
        .write_log = &host_write_log,
    };
    HookErr hook_err = HookErr::kSkipped;
    const DWORD hooked = invoke_module_arm(feature, iface, args, hook_err);
    if (hooked == 0UL) {
        state.log = INVALID_HANDLE_VALUE;
        ReleaseSRWLockExclusive(&state.lock);
        return fail_observe(feature, {
                                         .module = 1,
                                         .module_abi = kAbi,
                                         .spec_ok = 1,
                                         .spec_err = SpecErr::kNone,
                                         .hooks = 0,
                                         .hook_err = hook_err,
                                     });
    }
    write_armed_header(args);
    ReleaseSRWLockExclusive(&state.lock);
    return {
        .module = 1,
        .module_abi = kAbi,
        .spec_ok = 1,
        .spec_err = SpecErr::kNone,
        .hooks = 1,
        .hook_err = HookErr::kNone,
        .armed = 1,
        .released = 0,
    };
}

ObserveResult observe(const ObserveArgs* args) {
    if (args == nullptr || args->log == INVALID_HANDLE_VALUE || args->line1 == nullptr || args->line1_len == 0UL ||
        args->layout == nullptr) {
        return {};
    }
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    const DWORD image_size = pe_image_size(base);
    if (image_size == 0UL || image_size != args->layout->image_size) {
        return {.spec_ok = 0, .spec_err = SpecErr::kImageSize};
    }
    HMODULE feature = load_feature_module();
    if (feature == nullptr) {
        return {.module = 0, .module_abi = 0, .spec_ok = 1, .spec_err = SpecErr::kNone};
    }
    return arm_loaded_module(feature, *args, base, image_size);
}

} // namespace
} // namespace tgwv2

extern "C" __declspec(dllexport) const tgwv2::HostApi* tgwv2_host_get_api() {
    static constexpr tgwv2::HostApi kApi{
        .abi = tgwv2::kAbi,
        .size = sizeof(tgwv2::HostApi),
        .revision = tgwv2::kGit,
        .probe = tgwv2::probe,
        .observe = tgwv2::observe,
    };
    return &kApi;
}
