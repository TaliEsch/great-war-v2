#include <windows.h>

#include <array>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "step.hpp"

namespace tgwv2 {
namespace {

constexpr DWORD kMaxHooks = 8UL;

struct HostState {
    SRWLOCK lock = SRWLOCK_INIT;
    HANDLE log = INVALID_HANDLE_VALUE;
    const unsigned char* image_base = nullptr;
    DWORD image_size = 0;
    DWORD hook_count = 0;
};

struct KvSlot {
    bool used = false;
    DWORD key_len = 0;
    DWORD val_len = 0;
    std::array<char, kKvMaxKeyBytes> key{};
    std::array<char, kKvMaxValBytes> val{};
};

struct KvStore {
    SRWLOCK lock = SRWLOCK_INIT;
    std::array<KvSlot, kKvMaxEntries> slots{};
};

HostState& host_state() {
    static HostState state{};
    return state;
}

KvStore& kv_store() {
    static KvStore store{};
    return store;
}

bool valid_kv_key(KvView key) {
    if (key.data == nullptr || key.length == 0UL || key.length > kKvMaxKeyBytes) {
        return false;
    }
    for (DWORD i = 0; i < key.length; ++i) {
        const char c = key.data[i];
        const bool alnum = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
        const bool punct = c == '_' || c == '.' || c == ':' || c == '-';
        if (!alnum && !punct) {
            return false;
        }
    }
    return true;
}

int find_kv_slot(const KvStore& store, KvView key) {
    for (std::size_t i = 0; i < store.slots.size(); ++i) {
        const KvSlot& slot = store.slots[i];
        if (slot.used && slot.key_len == key.length && std::memcmp(slot.key.data(), key.data, key.length) == 0) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_free_kv_slot(const KvStore& store) {
    for (std::size_t i = 0; i < store.slots.size(); ++i) {
        if (!store.slots[i].used) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

bool host_kv_set(KvView key, KvView value) {
    if (!valid_kv_key(key) || value.length > kKvMaxValBytes || (value.length != 0UL && value.data == nullptr)) {
        return false;
    }
    KvStore& store = kv_store();
    AcquireSRWLockExclusive(&store.lock);
    int idx = find_kv_slot(store, key);
    if (idx < 0) {
        idx = find_free_kv_slot(store);
    }
    bool ok = false;
    if (idx >= 0) {
        KvSlot& slot = store.slots[static_cast<std::size_t>(idx)];
        slot.used = true;
        slot.key_len = key.length;
        slot.val_len = value.length;
        std::memcpy(slot.key.data(), key.data, key.length);
        if (value.length != 0UL) {
            std::memcpy(slot.val.data(), value.data, value.length);
        }
        ok = true;
    }
    ReleaseSRWLockExclusive(&store.lock);
    return ok;
}

bool host_kv_get(KvView key, KvOut* out) {
    if (!valid_kv_key(key) || out == nullptr) {
        return false;
    }
    out->found = false;
    out->length = 0;
    KvStore& store = kv_store();
    AcquireSRWLockShared(&store.lock);
    const int idx = find_kv_slot(store, key);
    bool ok = true;
    if (idx >= 0) {
        const KvSlot& slot = store.slots[static_cast<std::size_t>(idx)];
        out->found = true;
        out->length = slot.val_len;
        if (slot.val_len > out->cap || (slot.val_len != 0UL && out->data == nullptr)) {
            ok = false;
        } else if (slot.val_len != 0UL) {
            std::memcpy(out->data, slot.val.data(), slot.val_len);
        }
    }
    ReleaseSRWLockShared(&store.lock);
    return ok;
}

bool host_kv_del(KvView key) {
    if (!valid_kv_key(key)) {
        return false;
    }
    KvStore& store = kv_store();
    AcquireSRWLockExclusive(&store.lock);
    const int idx = find_kv_slot(store, key);
    bool removed = false;
    if (idx >= 0) {
        KvSlot& slot = store.slots[static_cast<std::size_t>(idx)];
        slot.used = false;
        slot.key_len = 0;
        slot.val_len = 0;
        removed = true;
    }
    ReleaseSRWLockExclusive(&store.lock);
    return removed;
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
    if (request == nullptr || state.hook_count >= kMaxHooks || state.image_base == nullptr || state.image_size == 0UL) {
        return {.ok = 0, .trampoline = nullptr, .error = HookErr::kBounds};
    }
    const HookInstallResult result = install_x64_hook(state.image_base, state.image_size, *request);
    if (result.ok != 0UL) {
        state.hook_count += 1UL;
    }
    return result;
}

HMODULE load_feature_module(std::wstring_view leaf) {
    HMODULE host = nullptr;
    constexpr DWORD kOwn = GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT;
    Path path{};
    if (GetModuleHandleExW(kOwn, reinterpret_cast<LPCWSTR>(&load_feature_module), &host) == 0 ||
        !module_path(host, path) || !sibling(path, leaf)) {
        return nullptr;
    }
    return load_exact(path);
}

ModuleResult probe() {
    HMODULE feature = load_feature_module(L"TGWV2_DeepFront.dll");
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
    if (args.mode == RunMode::kBridge) {
        if (args.bridge_layout == nullptr) {
            return 0UL;
        }
        auto* bridge_fn = reinterpret_cast<ModuleBridge>(GetProcAddress(feature, "tgwv2_module_bridge"));
        return bridge_fn != nullptr ? bridge_fn(&iface, args.bridge_layout, &hook_err) : 0UL;
    }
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

void write_armed_header(const ObserveArgs& args, DWORD hooks) {
    static_cast<void>(write_flushed(args.log, args.line1, args.line1_len));
    std::array<char, 256> line2{};
    int size = 0;
    if (args.mode == RunMode::kBridge) {
        const unsigned long log_only = args.bridge_layout != nullptr ? args.bridge_layout->log_only : 1UL;
        size = _snprintf(line2.data(), line2.size(),
                         "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=bridge log_only=%lu "
                         "hooks=%lu hook_err=none armed=1 shutdown=0\n",
                         log_only, hooks);
    } else if (args.mode == RunMode::kSwap) {
        const unsigned long entries = args.map_table != nullptr ? static_cast<unsigned long>(args.map_table->count) : 0;
        size = _snprintf(line2.data(), line2.size(),
                         "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none table=1 table_err=none "
                         "entries=%lu mode=swap hooks=%lu hook_err=none armed=1 shutdown=0\n",
                         entries, hooks);
    } else {
        size = _snprintf(line2.data(), line2.size(),
                         "host=1 host_abi=1 module=1 module_abi=1 spec=1 spec_err=none mode=observe hooks=%lu "
                         "hook_err=none armed=1 shutdown=0\n",
                         hooks);
    }
    if (size > 0 && static_cast<std::size_t>(size) < line2.size()) {
        static_cast<void>(write_flushed(args.log, line2.data(), static_cast<DWORD>(size)));
    }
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
        .kv_set = &host_kv_set,
        .kv_get = &host_kv_get,
        .kv_del = &host_kv_del,
    };
    const DWORD hooks_before = state.hook_count;
    HookErr hook_err = HookErr::kSkipped;
    const DWORD hooked = invoke_module_arm(feature, iface, args, hook_err);
    if (hooked == 0UL) {
        const bool any_installed = state.hook_count > hooks_before;
        if (!any_installed) {
            state.log = INVALID_HANDLE_VALUE;
        }
        ReleaseSRWLockExclusive(&state.lock);
        const ObserveResult err_res{
            .module = 1,
            .module_abi = kAbi,
            .spec_ok = 1,
            .spec_err = SpecErr::kNone,
            .hooks = state.hook_count - hooks_before,
            .hook_err = hook_err,
        };
        return any_installed ? err_res : fail_observe(feature, err_res);
    }
    write_armed_header(args, hooked);
    ReleaseSRWLockExclusive(&state.lock);
    return {
        .module = 1,
        .module_abi = kAbi,
        .spec_ok = 1,
        .spec_err = SpecErr::kNone,
        .hooks = hooked,
        .hook_err = HookErr::kNone,
        .armed = 1,
        .released = 0,
    };
}

DWORD expected_image_size(const ObserveArgs& args) {
    if (args.mode == RunMode::kBridge) {
        return args.bridge_layout != nullptr ? args.bridge_layout->image_size : 0UL;
    }
    return args.layout != nullptr ? args.layout->image_size : 0UL;
}

ObserveResult observe(const ObserveArgs* args) {
    if (args == nullptr || args->log == INVALID_HANDLE_VALUE || args->line1 == nullptr || args->line1_len == 0UL) {
        return {};
    }
    const bool is_bridge = args->mode == RunMode::kBridge;
    const DWORD expected_size = expected_image_size(*args);
    if (expected_size == 0UL) {
        return {};
    }
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    const DWORD image_size = pe_image_size(base);
    if (image_size == 0UL || image_size != expected_size) {
        return {.spec_ok = 0, .spec_err = SpecErr::kImageSize};
    }
    const std::wstring_view leaf = is_bridge ? L"TGWV2_LuaBridge.dll" : L"TGWV2_DeepFront.dll";
    HMODULE feature = load_feature_module(leaf);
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
