#include "bridge.hpp"

#include <windows.h>

#include <array>
#include <atomic>
#include <bit>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>

#include "bridge_spec.hpp"
#include "settings_store.hpp"
#include "step.hpp"

namespace tgwv2 {
namespace {

using namespace bridge;
using bridge_spec::ApiId;
using bridge_spec::BridgeSpec;
using bridge_spec::HookSpec;

using CallGlobalFn = void(__fastcall*)(void* managed_state, const char* func_name, void* args_refptr);
using LuaCloseFn = void(__cdecl*)(LuaState* state);

constexpr std::size_t kMaxVms = 32U;
constexpr std::size_t kMaxLogMsgBytes = 512U;
constexpr std::string_view kBridgeVersion = "0.1.0";
constexpr std::string_view kTargetBuild = "17044257";

enum class PrimId : std::uint8_t {
    kGetInfo = 1,
    kPing = 2,
    kLog = 3,
    kSafeInvoke = 4,
    kKvSet = 5,
    kKvGet = 6,
    kKvDel = 7,
    kKvClear = 8,
    kSetNativeRecreate = 9,
    kGetObjectHealth = 10,
    kGetTrenchOccupied = 11,
    kOnBeforeCacheTactical = 12,
    kSetObjectHealth = 13,
    kRemoveStructure = 14,
    kIsTacticalReturn = 15,
    kConsumeTacticalReturn = 16,
    kGetTrenchLinks = 17,
    kCheckStructurePlacement = 18,
    kGetNativeRecreateSuppressed = 19,
    kClearNativeRecreateRules = 20,
    kSetNativeRecreateRule = 21,
    kSettingsRead = 22,
    kSettingsWrite = 23,
    kDllStateRead = 24,
    kDllListWrite = 25,
    kRequestRestart = 26,
    kClearWorkVetoCircles = 27,
    kAddWorkVetoCircle = 28,
    kGetRegionState = 29,
    kModCall = 30,
    kCoreResetCrashStop = 31,
    kGraphicsGetCapabilities = 32,
    kGraphicsGetColourLook = 33,
    kGraphicsSetColourLook = 34,
    kRemainsGetCapabilities = 35,
    kRemainsGetKeepBodiesAndShellHoles = 36,
    kRemainsSetKeepBodiesAndShellHoles = 37,
    kRemainsGetLifetime = 38,
    kRemainsSetLifetime = 39,
    kAiGetCapabilities = 40,
    kAiQueryVision = 41,
    kAiSetOrderFirewall = 42,
    kAiBeginCommanderOrders = 43,
    kAiEndCommanderOrders = 44,
    kAiGetFirewallStats = 45,
    kAiSetSideScriptRule = 46,
    kAiClearSideScriptRules = 47,
    kAiGetSideScriptRules = 48,
    kAiResolveSideScript = 49,
    kAiSetUnitStance = 50,
    kAiGetUnitStance = 51,
};

struct PrimEntry {
    const char* name;
    PrimId id;
};

constexpr std::array<PrimEntry, 8> kPrimitives = {
    {
        {.name = "Get_Info", .id = PrimId::kGetInfo},
        {.name = "Ping", .id = PrimId::kPing},
        {.name = "Log", .id = PrimId::kLog},
        {.name = "Safe_Invoke", .id = PrimId::kSafeInvoke},
        {.name = "KV_Set", .id = PrimId::kKvSet},
        {.name = "KV_Get", .id = PrimId::kKvGet},
        {.name = "KV_Del", .id = PrimId::kKvDel},
        {.name = "KV_Clear", .id = PrimId::kKvClear},
    },
};

constexpr std::array<PrimEntry, 16> kCarryoverPrimitives = {
    {
        {.name = "Set_Native_Recreate", .id = PrimId::kSetNativeRecreate},
        {.name = "Clear_Native_Recreate_Rules", .id = PrimId::kClearNativeRecreateRules},
        {.name = "Set_Native_Recreate_Rule", .id = PrimId::kSetNativeRecreateRule},
        {.name = "Get_Native_Recreate_Suppressed", .id = PrimId::kGetNativeRecreateSuppressed},
        {.name = "Get_Object_Health", .id = PrimId::kGetObjectHealth},
        {.name = "Get_Trench_Occupied", .id = PrimId::kGetTrenchOccupied},
        {.name = "Get_Trench_Links", .id = PrimId::kGetTrenchLinks},
        {.name = "Check_Structure_Placement", .id = PrimId::kCheckStructurePlacement},
        {.name = "Get_Region_State", .id = PrimId::kGetRegionState},
        {.name = "On_Before_Cache_Tactical", .id = PrimId::kOnBeforeCacheTactical},
        {.name = "Set_Object_Health", .id = PrimId::kSetObjectHealth},
        {.name = "Remove_Structure", .id = PrimId::kRemoveStructure},
        {.name = "Clear_Work_Veto_Circles", .id = PrimId::kClearWorkVetoCircles},
        {.name = "Add_Work_Veto_Circle", .id = PrimId::kAddWorkVetoCircle},
        {.name = "Is_Tactical_Return", .id = PrimId::kIsTacticalReturn},
        {.name = "Consume_Tactical_Return", .id = PrimId::kConsumeTacticalReturn},
    },
};

constexpr std::array<PrimEntry, 7> kStorePrimitives = {
    {
        {.name = "Settings_Read", .id = PrimId::kSettingsRead},
        {.name = "Settings_Write", .id = PrimId::kSettingsWrite},
        {.name = "DLL_State_Read", .id = PrimId::kDllStateRead},
        {.name = "DLL_List_Write", .id = PrimId::kDllListWrite},
        {.name = "Request_Restart", .id = PrimId::kRequestRestart},
        {.name = "Mod_Call", .id = PrimId::kModCall},
        {.name = "Core_Reset_Crash_Stop", .id = PrimId::kCoreResetCrashStop},
    },
};

constexpr std::array<PrimEntry, 3> kGraphicsPrimitives = {
    {
        {.name = "Get_Capabilities", .id = PrimId::kGraphicsGetCapabilities},
        {.name = "Get_Colour_Look", .id = PrimId::kGraphicsGetColourLook},
        {.name = "Set_Colour_Look", .id = PrimId::kGraphicsSetColourLook},
    },
};

constexpr std::array<PrimEntry, 5> kRemainsPrimitives = {
    {
        {.name = "Get_Capabilities", .id = PrimId::kRemainsGetCapabilities},
        {.name = "Get_Keep_Bodies_And_Shell_Holes", .id = PrimId::kRemainsGetKeepBodiesAndShellHoles},
        {.name = "Set_Keep_Bodies_And_Shell_Holes", .id = PrimId::kRemainsSetKeepBodiesAndShellHoles},
        {.name = "Get_Lifetime", .id = PrimId::kRemainsGetLifetime},
        {.name = "Set_Lifetime", .id = PrimId::kRemainsSetLifetime},
    },
};

constexpr std::array<PrimEntry, 12> kAiPrimitives = {
    {
        {.name = "Get_Capabilities", .id = PrimId::kAiGetCapabilities},
        {.name = "Query_Vision", .id = PrimId::kAiQueryVision},
        {.name = "Set_Order_Firewall", .id = PrimId::kAiSetOrderFirewall},
        {.name = "Begin_Commander_Orders", .id = PrimId::kAiBeginCommanderOrders},
        {.name = "End_Commander_Orders", .id = PrimId::kAiEndCommanderOrders},
        {.name = "Get_Firewall_Stats", .id = PrimId::kAiGetFirewallStats},
        {.name = "Set_Side_Script_Rule", .id = PrimId::kAiSetSideScriptRule},
        {.name = "Clear_Side_Script_Rules", .id = PrimId::kAiClearSideScriptRules},
        {.name = "Get_Side_Script_Rules", .id = PrimId::kAiGetSideScriptRules},
        {.name = "Resolve_Side_Script", .id = PrimId::kAiResolveSideScript},
        {.name = "Set_Unit_Stance", .id = PrimId::kAiSetUnitStance},
        {.name = "Get_Unit_Stance", .id = PrimId::kAiGetUnitStance},
    },
};

constexpr const char* kBeforeCacheRegKey = "__tgwv2_before_cache_tactical";

struct VmSlot {
    LuaState* state = nullptr;
    DWORD id = 0;
    DWORD calls = 0;
    bool wrapped = false;
    bool attaching = false;
    bool is_ai_vm = false;
};

struct BridgeState {
    SRWLOCK vm_lock = SRWLOCK_INIT;
    ObserveHost host{};
    BridgeSpec spec{};
    LuaApi api{};
    void* orig_call_global = nullptr;
    void* orig_lua_close = nullptr;
    std::atomic<bool> armed{false};
    std::atomic<DWORD> next_vm_id{0};
    std::atomic<LuaState*> before_cache_vm{nullptr};
    std::array<VmSlot, kMaxVms> vms{};
};

bool is_client_only(const BridgeState& st) {
    return st.host.client_only;
}

bool has_carryover(const BridgeState& st) {
    return !is_client_only(st) && st.host.ext != nullptr && st.host.ext->abi == kAbi &&
           st.host.ext->size == sizeof(CarryoverOps);
}

bool has_ai_hooks(const BridgeState& st) {
    return has_observe_ai_hooks(&st.host);
}

bool has_workshop_bridge(const BridgeState& st) {
    return st.host.workshop_ext != nullptr && st.host.workshop_ext->abi == kAbi &&
           st.host.workshop_ext->size == sizeof(WorkshopBridgeOps);
}

BridgeState& bridge_state() {
    static BridgeState state{};
    return state;
}

class StackGuard {
  public:
    StackGuard(const LuaApi& api, LuaState* state) : api_(api), state_(state), top_(api.gettop(state)) {
    }
    ~StackGuard() {
        if (state_ != nullptr) {
            api_.settop(state_, top_);
        }
    }
    StackGuard(const StackGuard&) = delete;
    StackGuard& operator=(const StackGuard&) = delete;
    StackGuard(StackGuard&&) = delete;
    StackGuard& operator=(StackGuard&&) = delete;

  private:
    const LuaApi& api_;
    LuaState* state_;
    int top_;
};

void emit_utc_event(std::string_view body) {
    emit_utc_log_line(bridge_state().host, body);
}

std::size_t sanitize_ascii(const char* src, std::size_t len, char* dst, std::size_t cap) {
    if (src == nullptr || cap <= 1U) {
        if (cap > 0U) {
            dst[0] = '\0';
        }
        return 0U;
    }
    const std::size_t limit = len < (cap - 1U) ? len : (cap - 1U);
    for (std::size_t i = 0; i < limit; ++i) {
        const auto ch = static_cast<unsigned char>(src[i]);
        dst[i] = (ch >= 0x20U && ch <= 0x7EU) ? static_cast<char>(ch) : ' ';
    }
    dst[limit] = '\0';
    return limit;
}

DWORD lookup_vm_id(const LuaState* state, bool bump_calls) {
    BridgeState& st = bridge_state();
    DWORD found = 0UL;
    AcquireSRWLockExclusive(&st.vm_lock);
    for (auto& slot : st.vms) {
        if (slot.state == state) {
            found = slot.id;
            if (bump_calls) {
                slot.calls += 1UL;
            }
            break;
        }
    }
    ReleaseSRWLockExclusive(&st.vm_lock);
    return found;
}

struct VmSlotLookup {
    VmSlot* existing = nullptr;
    VmSlot* free_slot = nullptr;
};

VmSlotLookup find_vm_slot_locked(BridgeState& st, const LuaState* state) {
    VmSlotLookup out{};
    for (auto& slot : st.vms) {
        if (slot.state == state) {
            out.existing = &slot;
            return out;
        }
        if (slot.state == nullptr && out.free_slot == nullptr) {
            out.free_slot = &slot;
        }
    }
    return out;
}

void mark_vm_as_ai(LuaState* state) {
    if (state == nullptr) {
        return;
    }
    BridgeState& st = bridge_state();
    AcquireSRWLockExclusive(&st.vm_lock);
    const VmSlotLookup hit = find_vm_slot_locked(st, state);
    if (hit.existing != nullptr) {
        hit.existing->is_ai_vm = true;
    } else if (hit.free_slot != nullptr) {
        *hit.free_slot = {
            .state = state,
            .id = 0UL,
            .calls = 0UL,
            .wrapped = false,
            .attaching = false,
            .is_ai_vm = true,
        };
    }
    ReleaseSRWLockExclusive(&st.vm_lock);
}

bool is_vm_ai(const LuaState* state) {
    if (state == nullptr) {
        return false;
    }
    BridgeState& st = bridge_state();
    bool ai = false;
    AcquireSRWLockShared(&st.vm_lock);
    for (const auto& slot : st.vms) {
        if (slot.state == state) {
            ai = slot.is_ai_vm;
            break;
        }
    }
    ReleaseSRWLockShared(&st.vm_lock);
    return ai;
}

enum class VmReserve : std::uint8_t {
    kReserved = 0,
    kAlreadyWrapped = 1,
    kTableFull = 2,
};

VmReserve reserve_vm_slot(LuaState* state) {
    BridgeState& st = bridge_state();
    VmReserve res = VmReserve::kTableFull;
    AcquireSRWLockExclusive(&st.vm_lock);
    const VmSlotLookup hit = find_vm_slot_locked(st, state);
    if (hit.existing != nullptr) {
        if (!hit.existing->wrapped && !hit.existing->attaching) {
            hit.existing->attaching = true;
            res = VmReserve::kReserved;
        } else {
            res = VmReserve::kAlreadyWrapped;
        }
    } else if (hit.free_slot != nullptr) {
        *hit.free_slot = {
            .state = state,
            .id = 0UL,
            .calls = 0UL,
            .wrapped = false,
            .attaching = true,
            .is_ai_vm = false,
        };
        res = VmReserve::kReserved;
    }
    ReleaseSRWLockExclusive(&st.vm_lock);
    return res;
}

DWORD finalize_vm_slot(const LuaState* state) {
    BridgeState& st = bridge_state();
    const DWORD id = st.next_vm_id.fetch_add(1UL, std::memory_order_relaxed) + 1UL;
    AcquireSRWLockExclusive(&st.vm_lock);
    for (auto& slot : st.vms) {
        if (slot.state == state) {
            slot.id = id;
            slot.calls = 0UL;
            slot.wrapped = true;
            slot.attaching = false;
            break;
        }
    }
    ReleaseSRWLockExclusive(&st.vm_lock);
    return id;
}

void release_vm_slot(const LuaState* state) {
    BridgeState& st = bridge_state();
    AcquireSRWLockExclusive(&st.vm_lock);
    for (auto& slot : st.vms) {
        if (slot.state == state && !slot.wrapped) {
            if (slot.is_ai_vm) {
                slot.attaching = false;
            } else {
                slot = {};
            }
            break;
        }
    }
    ReleaseSRWLockExclusive(&st.vm_lock);
}

struct DetachInfo {
    bool found = false;
    DWORD id = 0;
    DWORD calls = 0;
    DWORD remaining = 0;
};

DetachInfo unregister_vm(const LuaState* state) {
    BridgeState& st = bridge_state();
    DetachInfo info{};
    AcquireSRWLockExclusive(&st.vm_lock);
    for (auto& slot : st.vms) {
        if (slot.state == state) {
            info.found = slot.wrapped;
            info.id = slot.id;
            info.calls = slot.calls;
            slot = {};
        } else if (slot.state != nullptr && slot.wrapped) {
            info.remaining += 1UL;
        }
    }
    ReleaseSRWLockExclusive(&st.vm_lock);
    return info;
}

int push_err(const LuaApi& api, LuaState* state, const char* msg) {
    api.pushnil(state);
    api.pushstring(state, msg);
    return 2;
}

struct StrArgSpec {
    int idx = 0;
    std::size_t max_len = 0;
};

bool read_string_arg(const LuaApi& api, LuaState* state, StrArgSpec req, std::string_view& out) {
    if (api.type(state, req.idx) != kLuaTString) {
        return false;
    }
    std::size_t len = 0;
    const char* ptr = api.tolstring(state, req.idx, &len);
    if (ptr == nullptr || len > req.max_len) {
        return false;
    }
    out = {ptr, len};
    return true;
}

int handle_get_info(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (api.checkstack(state, 4) == 0) {
        return push_err(api, state, "ERR_STACK: cannot grow Lua stack");
    }
    api.createtable(state, 0, 8);
    api.pushlstring(state, kBridgeVersion.data(), kBridgeVersion.size());
    api.setfield(state, -2, "bridge_version");
    api.pushinteger(state, static_cast<LuaInteger>(kAbi));
    api.setfield(state, -2, "abi_version");
    api.pushlstring(state, kTargetBuild.data(), kTargetBuild.size());
    api.setfield(state, -2, "target_build");
    api.pushstring(state, kGit);
    api.setfield(state, -2, "revision");
    api.pushinteger(state, static_cast<LuaInteger>(lookup_vm_id(state, false)));
    api.setfield(state, -2, "vm_id");
    api.pushboolean(state, st.spec.log_only != 0UL ? 1 : 0);
    api.setfield(state, -2, "log_only");
    api.pushboolean(state, st.armed.load(std::memory_order_acquire) ? 1 : 0);
    api.setfield(state, -2, "enabled");
    api.pushboolean(state, has_carryover(st) ? 1 : 0);
    api.setfield(state, -2, "carryover");
    return 1;
}

int handle_ping(const LuaApi& api, LuaState* state) {
    if (api.gettop(state) < 1) {
        return push_err(api, state, "ERR_ARG_COUNT: Ping expects 1 argument");
    }
    const int tp = api.type(state, 1);
    if (tp != kLuaTString && tp != kLuaTNumber && tp != kLuaTBoolean) {
        return push_err(api, state, "ERR_ARG_TYPE: Ping expects string, number, or boolean");
    }
    api.pushvalue(state, 1);
    return 1;
}

bool valid_log_level(std::string_view level) {
    return level == "DEBUG" || level == "INFO" || level == "WARN" || level == "ERROR";
}

int handle_log(const LuaApi& api, LuaState* state) {
    if (api.gettop(state) < 2) {
        return push_err(api, state, "ERR_ARG_COUNT: Log expects (level, message)");
    }
    std::string_view level;
    std::string_view msg;
    if (!read_string_arg(api, state, {.idx = 1, .max_len = 16U}, level)) {
        return push_err(api, state, "ERR_ARG_TYPE: arg #1 (level) must be string");
    }
    if (!valid_log_level(level)) {
        return push_err(api, state, "ERR_ARG_VALUE: arg #1 must be DEBUG, INFO, WARN, or ERROR");
    }
    if (!read_string_arg(api, state, {.idx = 2, .max_len = kMaxLogMsgBytes}, msg)) {
        return push_err(api, state, "ERR_ARG_VALUE: arg #2 (message) must be string <= 512 bytes");
    }
    std::array<char, kMaxLogMsgBytes + 1U> clean{};
    const std::size_t clean_len = sanitize_ascii(msg.data(), msg.size(), clean.data(), clean.size());
    std::array<char, 640> body{};
    const int n =
        _snprintf(body.data(), body.size(), "event=bridge_log vm=%lu level=%.*s msg=%.*s", lookup_vm_id(state, false),
                  static_cast<int>(level.size()), level.data(), static_cast<int>(clean_len), clean.data());
    if (n > 0 && static_cast<std::size_t>(n) < body.size()) {
        emit_utc_event({body.data(), static_cast<std::size_t>(n)});
    }
    api.pushboolean(state, 1);
    return 1;
}

int report_pcall_failure(const LuaApi& api, LuaState* state, int status) {
    std::string_view raw = "lua error";
    if (api.type(state, -1) == kLuaTString) {
        std::size_t len = 0;
        const char* s = api.tolstring(state, -1, &len);
        if (s != nullptr) {
            raw = {s, len};
        }
    }
    std::array<char, 256> clean{};
    const std::size_t clean_len = sanitize_ascii(raw.data(), raw.size(), clean.data(), clean.size());
    lua_pop(api, state, 1);
    std::array<char, 384> body{};
    const int n = _snprintf(body.data(), body.size(), "event=bridge_pcall_err vm=%lu status=%d err=%.*s",
                            lookup_vm_id(state, false), status, static_cast<int>(clean_len), clean.data());
    if (n > 0 && static_cast<std::size_t>(n) < body.size()) {
        emit_utc_event({body.data(), static_cast<std::size_t>(n)});
    }
    api.pushboolean(state, 0);
    api.pushlstring(state, clean.data(), clean_len);
    return 2;
}

int handle_safe_invoke(const LuaApi& api, LuaState* state) {
    const int nargs = api.gettop(state);
    if (nargs < 1 || api.type(state, 1) != kLuaTFunction) {
        return push_err(api, state, "ERR_ARG_TYPE: Safe_Invoke expects function as arg #1");
    }
    if (api.checkstack(state, nargs + 4) == 0) {
        return push_err(api, state, "ERR_STACK: cannot grow Lua stack");
    }
    for (int i = 1; i <= nargs; ++i) {
        api.pushvalue(state, i);
    }
    const int status = api.pcall(state, nargs - 1, 1, 0);
    if (status != kLuaOk) {
        return report_pcall_failure(api, state, status);
    }
    api.pushboolean(state, 1);
    api.pushvalue(state, -2);
    api.remove(state, -3);
    return 2;
}

void log_kv_event(const LuaState* state, const char* op, std::string_view key, bool dry_run) {
    std::array<char, kKvMaxKeyBytes + 1U> clean{};
    const std::size_t clean_len = sanitize_ascii(key.data(), key.size(), clean.data(), clean.size());
    std::array<char, 192> body{};
    const int n = _snprintf(body.data(), body.size(), "event=bridge_kv vm=%lu op=%s dry_run=%d key=%.*s",
                            lookup_vm_id(state, false), op, dry_run ? 1 : 0, static_cast<int>(clean_len), clean.data());
    if (n > 0 && static_cast<std::size_t>(n) < body.size()) {
        emit_utc_event({body.data(), static_cast<std::size_t>(n)});
    }
}

bool parse_kv_key_arg(const LuaApi& api, LuaState* state, const char* count_err, std::string_view& key) {
    if (api.gettop(state) < 1) {
        push_err(api, state, count_err);
        return false;
    }
    if (!read_string_arg(api, state, {.idx = 1, .max_len = kKvMaxKeyBytes}, key) ||
        !valid_kv_key({.data = key.data(), .length = static_cast<DWORD>(key.size())})) {
        push_err(api, state, "ERR_ARG_VALUE: arg #1 (key) must match [A-Za-z0-9_.:-]{1,64}");
        return false;
    }
    return true;
}

int handle_kv_set(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (api.gettop(state) < 2) {
        return push_err(api, state, "ERR_ARG_COUNT: KV_Set expects (key, value)");
    }
    std::string_view key;
    if (!parse_kv_key_arg(api, state, "ERR_ARG_COUNT: KV_Set expects (key, value)", key)) {
        return 2;
    }
    std::string_view val;
    if (!read_string_arg(api, state, {.idx = 2, .max_len = kKvMaxValBytes}, val)) {
        return push_err(api, state, "ERR_ARG_VALUE: arg #2 (value) must be string <= 16384 bytes");
    }
    if (st.spec.log_only != 0UL) {
        log_kv_event(state, "set", key, true);
        return push_err(api, state, "ERR_LOG_ONLY: bridge is in log_only mode");
    }
    if (st.host.kv_set == nullptr || !st.host.kv_set({.data = key.data(), .length = static_cast<DWORD>(key.size())},
                                                     {.data = val.data(), .length = static_cast<DWORD>(val.size())})) {
        return push_err(api, state, "ERR_KV_REJECTED: invalid key or store full");
    }
    log_kv_event(state, "set", key, false);
    api.pushboolean(state, 1);
    return 1;
}

int push_large_kv_value(const BridgeState& st, LuaState* state, KvView key_view, DWORD needed) {
    const LuaApi& api = st.api;
    if (needed == 0UL || needed > kKvMaxValBytes) {
        return push_err(api, state, "ERR_KV_REJECTED: value size out of bounds");
    }
    HANDLE heap = GetProcessHeap();
    auto* buf = heap != nullptr ? static_cast<char*>(HeapAlloc(heap, 0, needed)) : nullptr;
    if (buf == nullptr) {
        return push_err(api, state, "ERR_OOM: cannot allocate kv read buffer");
    }
    KvOut out{.data = buf, .cap = needed};
    const bool ok = st.host.kv_get(key_view, &out);
    if (!ok) {
        static_cast<void>(HeapFree(heap, 0, buf));
        return push_err(api, state, "ERR_KV_REJECTED: kv read changed concurrently");
    }
    if (!out.found) {
        static_cast<void>(HeapFree(heap, 0, buf));
        api.pushnil(state);
        return 1;
    }
    api.pushlstring(state, buf, out.length);
    static_cast<void>(HeapFree(heap, 0, buf));
    return 1;
}

int handle_kv_get(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    std::string_view key;
    if (!parse_kv_key_arg(api, state, "ERR_ARG_COUNT: KV_Get expects (key)", key)) {
        return 2;
    }
    if (st.host.kv_get == nullptr) {
        return push_err(api, state, "ERR_UNAVAILABLE: host kv_get unavailable");
    }
    std::array<char, 512> small_buf{};
    const KvView key_view{.data = key.data(), .length = static_cast<DWORD>(key.size())};
    KvOut out{.data = small_buf.data(), .cap = static_cast<DWORD>(small_buf.size())};
    const bool ok = st.host.kv_get(key_view, &out);
    if (!ok) {
        if (out.found && out.length > small_buf.size()) {
            return push_large_kv_value(st, state, key_view, out.length);
        }
        return push_err(api, state, "ERR_KV_REJECTED: invalid key or read failed");
    }
    if (!out.found) {
        api.pushnil(state);
        return 1;
    }
    api.pushlstring(state, small_buf.data(), out.length);
    return 1;
}

int handle_kv_del(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    std::string_view key;
    if (!parse_kv_key_arg(api, state, "ERR_ARG_COUNT: KV_Del expects (key)", key)) {
        return 2;
    }
    if (st.spec.log_only != 0UL) {
        log_kv_event(state, "del", key, true);
        return push_err(api, state, "ERR_LOG_ONLY: bridge is in log_only mode");
    }
    if (st.host.kv_del == nullptr) {
        return push_err(api, state, "ERR_UNAVAILABLE: host kv_del unavailable");
    }
    const bool removed = st.host.kv_del({.data = key.data(), .length = static_cast<DWORD>(key.size())});
    log_kv_event(state, "del", key, false);
    api.pushboolean(state, removed ? 1 : 0);
    return 1;
}

int handle_kv_clear(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (st.spec.log_only != 0UL) {
        log_kv_event(state, "clear", "*", true);
        return push_err(api, state, "ERR_LOG_ONLY: bridge is in log_only mode");
    }
    if (st.host.kv_clear == nullptr) {
        return push_err(api, state, "ERR_UNAVAILABLE: host kv_clear unavailable");
    }
    st.host.kv_clear();
    log_kv_event(state, "clear", "*", false);
    api.pushboolean(state, 1);
    return 1;
}

int push_carry_err(const LuaApi& api, LuaState* state, CarryErr err) {
    switch (err) {
    case CarryErr::kLogOnly:
        return push_err(api, state, "ERR_LOG_ONLY: carryover is in log_only mode");
    case CarryErr::kBadObject:
        return push_err(api, state, "ERR_BAD_OBJECT: object not found");
    case CarryErr::kBadComponent:
        return push_err(api, state, "ERR_BAD_COMPONENT: component missing or vtable mismatch");
    case CarryErr::kBadRange:
        return push_err(api, state, "ERR_ARG_RANGE: value out of valid range");
    case CarryErr::kOccupied:
        return push_err(api, state, "ERR_OCCUPIED: trench is occupied");
    case CarryErr::kCallFailed:
        return push_err(api, state, "ERR_CALL_FAILED: engine call returned false");
    case CarryErr::kTruncated:
        return push_err(api, state, "ERR_TRUNCATED: trench points or links exceed cap");
    case CarryErr::kIncomplete:
        return push_err(api, state, "ERR_INCOMPLETE: trench neighbour missing reciprocal point");
    case CarryErr::kBadType:
        return push_err(api, state, "ERR_BAD_TYPE: unknown structure type");
    case CarryErr::kDuplicate:
        return push_err(api, state, "ERR_DUPLICATE: duplicate recreate rule");
    case CarryErr::kFull:
        return push_err(api, state, "ERR_RULES_FULL: recreate rule table full");
    case CarryErr::kVetoFull:
        return push_err(api, state, "ERR_VETO_FULL: work veto circle table full");
    case CarryErr::kUnavailable:
    case CarryErr::kOk:
    default:
        return push_err(api, state, "ERR_UNAVAILABLE: carryover extension unavailable");
    }
}

struct IntArgSpec {
    int idx = 1;
    DWORD min_val = 1UL;
    DWORD max_val = 2147483647UL;
};

bool read_int_arg(const LuaApi& api, LuaState* state, IntArgSpec spec, DWORD& out_val) {
    if (api.gettop(state) < spec.idx || api.type(state, spec.idx) != kLuaTNumber) {
        return false;
    }
    const LuaNumber raw = api.tonumber(state, spec.idx);
    if (raw < static_cast<LuaNumber>(spec.min_val) || raw > static_cast<LuaNumber>(spec.max_val) || !(raw == raw)) {
        return false;
    }
    const auto val = static_cast<DWORD>(raw);
    if (static_cast<LuaNumber>(val) != raw) {
        return false;
    }
    out_val = val;
    return true;
}

bool read_pos_int_arg(const LuaApi& api, LuaState* state, int idx, DWORD& out_val) {
    return read_int_arg(api, state, {.idx = idx, .min_val = 1UL, .max_val = 2147483647UL}, out_val);
}

bool read_obj_id_arg(const LuaApi& api, LuaState* state, DWORD& out_id) {
    return read_pos_int_arg(api, state, 1, out_id);
}

const char* faction_key_name(maps::FactionKey f) {
    switch (f) {
    case maps::FactionKey::kAllied:
        return "ALLIED";
    case maps::FactionKey::kGerman:
        return "GERMAN";
    case maps::FactionKey::kAny:
    default:
        return nullptr;
    }
}

bool parse_scoped_faction(std::string_view tok, maps::FactionKey& out) {
    if (tok == "ALLIED") {
        out = maps::FactionKey::kAllied;
        return true;
    }
    if (tok == "GERMAN") {
        out = maps::FactionKey::kGerman;
        return true;
    }
    return false;
}

bool parse_scope_side(const LuaApi& api, LuaState* state, maps::FactionKey& faction) {
    if (api.type(state, 4) != kLuaTString) {
        push_err(api, state, "ERR_ARG_TYPE: Set_Native_Recreate scope arg #4 (side) must be string");
        return false;
    }
    std::string_view side;
    if (!read_string_arg(api, state, {.idx = 4, .max_len = 16U}, side) || !parse_scoped_faction(side, faction)) {
        push_err(api, state, "ERR_ARG_VALUE: Set_Native_Recreate scope arg #4 (side) must be ALLIED or GERMAN");
        return false;
    }
    return true;
}

bool parse_scope_count(const LuaApi& api, LuaState* state, DWORD& battle_count) {
    if (api.type(state, 5) != kLuaTNumber) {
        push_err(api, state, "ERR_ARG_TYPE: Set_Native_Recreate scope arg #5 (battle_count) must be integer");
        return false;
    }
    if (!read_int_arg(api, state, {.idx = 5, .min_val = 0UL, .max_val = 65535UL}, battle_count)) {
        push_err(api, state, "ERR_ARG_RANGE: Set_Native_Recreate scope arg #5 (battle_count) must be integer 0..65535");
        return false;
    }
    return true;
}

bool parse_scope_leaf(const LuaApi& api, LuaState* state, maps::LeafName& leaf) {
    if (api.type(state, 6) != kLuaTString) {
        push_err(api, state, "ERR_ARG_TYPE: Set_Native_Recreate scope arg #6 (stock_leaf_name) must be string");
        return false;
    }
    std::string_view raw;
    if (!read_string_arg(api, state, {.idx = 6, .max_len = maps::kMaxMapNameLen}, raw) ||
        !maps::copy_leaf_name(raw, leaf)) {
        push_err(api, state,
                 "ERR_ARG_VALUE: Set_Native_Recreate scope arg #6 (stock_leaf_name) must be valid instance name");
        return false;
    }
    return true;
}

bool parse_recreate_scope(const LuaApi& api, LuaState* state, int top, bool allow, RecreateReq& req) {
    if (allow) {
        push_err(api, state, "ERR_ARG_RANGE: Set_Native_Recreate(true) takes no scope arguments");
        return false;
    }
    DWORD region = 0;
    DWORD depth = 0;
    if (!read_pos_int_arg(api, state, 2, region) || !read_pos_int_arg(api, state, 3, depth)) {
        push_err(api, state, "ERR_ARG_VALUE: Set_Native_Recreate scope expects positive integer region and depth");
        return false;
    }
    // Legacy 3-argument calls stay strictly Allied-only (never wildcard) until Lua callers migrate to arg #4.
    maps::FactionKey faction = maps::FactionKey::kAllied;
    if (top >= 4 && !parse_scope_side(api, state, faction)) {
        return false;
    }
    DWORD battle_count = 0;
    if (top >= 5 && !parse_scope_count(api, state, battle_count)) {
        return false;
    }
    maps::LeafName leaf{};
    if (top == 6 && !parse_scope_leaf(api, state, leaf)) {
        return false;
    }
    req.scoped = true;
    req.count_bound = top >= 5;
    req.leaf_bound = top == 6;
    req.faction = faction;
    req.region = region;
    req.depth = depth;
    req.battle_count = battle_count;
    req.leaf = leaf;
    return true;
}

int handle_set_native_recreate(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->set_native_recreate == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    const int top = api.gettop(state);
    if (top != 1 && top != 3 && top != 4 && top != 5 && top != 6) {
        return push_err(api, state,
                        "ERR_ARG_COUNT: Set_Native_Recreate expects (allow), "
                        "(false, region, depth[, side[, battle_count]]), or "
                        "(false, region, 1, side, battle_count, stock_leaf_name)");
    }
    if (api.type(state, 1) != kLuaTBoolean) {
        return push_err(api, state, "ERR_ARG_TYPE: Set_Native_Recreate expects boolean");
    }
    const bool allow = api.toboolean(state, 1) != 0;
    RecreateReq req{.allow = allow};
    if (top >= 3 && !parse_recreate_scope(api, state, top, allow, req)) {
        return 2;
    }
    const CarryErr err = st.host.ext->set_native_recreate(req);
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

int handle_clear_native_recreate_rules(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->clear_native_recreate_rules == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    if (api.gettop(state) != 0) {
        return push_err(api, state, "ERR_ARG_COUNT: Clear_Native_Recreate_Rules takes no arguments");
    }
    const CarryErr err = st.host.ext->clear_native_recreate_rules();
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

bool parse_rule_leaf(const LuaApi& api, LuaState* state, RecreateRule& rule) {
    if (api.gettop(state) < 4 || api.type(state, 4) == bridge::kLuaTNil) {
        rule.leaf_bound = false;
        rule.leaf = {};
        return true;
    }
    if (api.type(state, 4) != kLuaTString) {
        push_err(api, state, "ERR_ARG_TYPE: Set_Native_Recreate_Rule arg #4 (leaf_or_nil) must be string or nil");
        return false;
    }
    std::string_view raw;
    if (!read_string_arg(api, state, {.idx = 4, .max_len = maps::kMaxMapNameLen}, raw) ||
        !maps::copy_leaf_name(raw, rule.leaf)) {
        push_err(api, state,
                 "ERR_ARG_VALUE: Set_Native_Recreate_Rule arg #4 (leaf_or_nil) must be valid instance name");
        return false;
    }
    rule.leaf_bound = true;
    return true;
}

bool parse_rule_side(const LuaApi& api, LuaState* state, maps::FactionKey& faction) {
    if (api.type(state, 3) != kLuaTString) {
        push_err(api, state, "ERR_ARG_TYPE: Set_Native_Recreate_Rule arg #3 (side) must be string");
        return false;
    }
    std::string_view side;
    if (!read_string_arg(api, state, {.idx = 3, .max_len = 16U}, side) || !parse_scoped_faction(side, faction)) {
        push_err(api, state, "ERR_ARG_VALUE: Set_Native_Recreate_Rule arg #3 (side) must be ALLIED or GERMAN");
        return false;
    }
    return true;
}

int handle_set_native_recreate_rule(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->set_native_recreate_rule == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    const int top = api.gettop(state);
    if (top != 3 && top != 4) {
        return push_err(api, state,
                        "ERR_ARG_COUNT: Set_Native_Recreate_Rule expects (region, depth, side[, leaf_or_nil])");
    }
    RecreateRule rule{};
    if (!read_pos_int_arg(api, state, 1, rule.region) || !read_pos_int_arg(api, state, 2, rule.depth)) {
        return push_err(api, state,
                        "ERR_ARG_VALUE: Set_Native_Recreate_Rule expects positive integer region and depth");
    }
    if (!parse_rule_side(api, state, rule.faction) || !parse_rule_leaf(api, state, rule)) {
        return 2;
    }
    const CarryErr err = st.host.ext->set_native_recreate_rule(rule);
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

int handle_get_native_recreate_suppressed(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->get_native_recreate_suppressed == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    if (api.gettop(state) != 0) {
        return push_err(api, state, "ERR_ARG_COUNT: Get_Native_Recreate_Suppressed takes no arguments");
    }
    SuppressedRecreateInfo info{};
    const CarryErr err = st.host.ext->get_native_recreate_suppressed(&info);
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    if (!info.suppressed) {
        api.pushboolean(state, 0);
        return 1;
    }
    const char* side = faction_key_name(info.faction);
    if (side == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    api.pushboolean(state, 1);
    api.pushnumber(state, static_cast<LuaNumber>(info.region));
    api.pushnumber(state, static_cast<LuaNumber>(info.depth));
    api.pushlstring(state, side, std::strlen(side));
    if (info.has_count) {
        api.pushnumber(state, static_cast<LuaNumber>(info.battle_count));
    } else {
        api.pushnil(state);
    }
    if (info.has_leaf && info.leaf.len > 0U) {
        api.pushlstring(state, info.leaf.text.data(), info.leaf.len);
        return 6;
    }
    return 5;
}

int handle_get_object_health(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->get_object_health == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    DWORD obj_id = 0;
    if (!read_obj_id_arg(api, state, obj_id)) {
        return push_err(api, state, "ERR_ARG_VALUE: Get_Object_Health expects positive integer obj_id");
    }
    HealthSample sample{};
    const CarryErr err = st.host.ext->get_object_health(obj_id, &sample);
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushnumber(state, static_cast<LuaNumber>(sample.current));
    api.pushnumber(state, static_cast<LuaNumber>(sample.max));
    return 2;
}

int handle_get_trench_occupied(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->get_trench_occupied == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    DWORD obj_id = 0;
    if (!read_obj_id_arg(api, state, obj_id)) {
        return push_err(api, state, "ERR_ARG_VALUE: Get_Trench_Occupied expects positive integer obj_id");
    }
    bool occupied = false;
    const CarryErr err = st.host.ext->get_trench_occupied(obj_id, &occupied);
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, occupied ? 1 : 0);
    return 1;
}

void push_point_links_table(const LuaApi& api, LuaState* state, const TrenchPointLinks& pt) {
    api.createtable(state, 0, 2);
    api.pushinteger(state, static_cast<LuaInteger>(pt.point));
    api.setfield(state, -2, "point");
    api.createtable(state, static_cast<int>(pt.count), 0);
    for (DWORD j = 0; j < pt.count; ++j) {
        api.createtable(state, 0, 2);
        api.pushinteger(state, static_cast<LuaInteger>(pt.links[j].id));
        api.setfield(state, -2, "id");
        api.pushinteger(state, static_cast<LuaInteger>(pt.links[j].point));
        api.setfield(state, -2, "point");
        api.rawseti(state, -2, static_cast<int>(j) + 1);
    }
    api.setfield(state, -2, "links");
}

int handle_get_trench_links(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->get_trench_links == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    DWORD obj_id = 0;
    if (api.gettop(state) != 1 || !read_obj_id_arg(api, state, obj_id)) {
        return push_err(api, state, "ERR_ARG_VALUE: Get_Trench_Links expects single positive integer obj_id");
    }
    TrenchLinksResult res{};
    if (const CarryErr err = st.host.ext->get_trench_links(obj_id, &res); err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    if (api.checkstack(state, 8) == 0) {
        return push_err(api, state, "ERR_STACK: Lua stack overflow");
    }
    api.createtable(state, static_cast<int>(res.point_count), 0);
    for (DWORD i = 0; i < res.point_count; ++i) {
        push_point_links_table(api, state, res.points[i]);
        api.rawseti(state, -2, static_cast<int>(i) + 1);
    }
    return 1;
}

bool read_finite_float_arg(const LuaApi& api, LuaState* state, int idx, float& out_val) {
    if (api.gettop(state) < idx || api.type(state, idx) != kLuaTNumber) {
        return false;
    }
    const LuaNumber raw = api.tonumber(state, idx);
    if (!std::isfinite(raw)) {
        return false;
    }
    const auto val = static_cast<float>(raw);
    if (!std::isfinite(val)) {
        return false;
    }
    out_val = val;
    return true;
}

int handle_check_structure_placement(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->check_structure_placement == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    if (api.gettop(state) != 5) {
        return push_err(api, state,
                        "ERR_ARG_COUNT: Check_Structure_Placement expects (type_name, owner_id, x, y, facing_deg)");
    }
    if (api.type(state, 1) != kLuaTString) {
        return push_err(api, state, "ERR_ARG_TYPE: Check_Structure_Placement expects string type_name");
    }
    std::size_t type_len = 0;
    const char* raw_type = api.tolstring(state, 1, &type_len);
    if (raw_type == nullptr || type_len == 0U || type_len > kMaxTypeNameBytes ||
        std::memchr(raw_type, '\0', type_len) != nullptr) {
        return push_err(api, state, "ERR_ARG_VALUE: Check_Structure_Placement invalid type_name");
    }
    std::array<char, kMaxTypeNameBytes + 1U> type_buf{};
    std::memcpy(type_buf.data(), raw_type, type_len);
    type_buf[type_len] = '\0';
    DWORD owner_id = 0;
    float pos_x = 0.0F;
    float pos_y = 0.0F;
    float facing_deg = 0.0F;
    if (!read_pos_int_arg(api, state, 2, owner_id) || !read_finite_float_arg(api, state, 3, pos_x) ||
        !read_finite_float_arg(api, state, 4, pos_y) || !read_finite_float_arg(api, state, 5, facing_deg)) {
        return push_err(api, state,
                        "ERR_ARG_VALUE: Check_Structure_Placement expects (type_name, owner_id, x, y, facing_deg)");
    }
    const PlacementReq req{
        .type_name = type_buf.data(),
        .owner_id = owner_id,
        .x = pos_x,
        .y = pos_y,
        .facing_deg = facing_deg,
    };
    PlacementCheckResult res{};
    if (const CarryErr err = st.host.ext->check_structure_placement(req, &res); err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, res.valid ? 1 : 0);
    api.pushstring(state, res.reason_text != nullptr ? res.reason_text : "Unknown");
    api.pushinteger(state, static_cast<LuaInteger>(res.reason_code));
    return 3;
}

int handle_on_before_cache_tactical(BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->set_before_cache_notify == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    if (api.gettop(state) < 1) {
        return push_err(api, state, "ERR_ARG_COUNT: On_Before_Cache_Tactical expects function or nil");
    }
    const int tp = api.type(state, 1);
    if (tp == bridge::kLuaTNil) {
        api.pushnil(state);
        api.setfield(state, kLuaRegistryIndex, kBeforeCacheRegKey);
        LuaState* expected = state;
        static_cast<void>(st.before_cache_vm.compare_exchange_strong(expected, nullptr, std::memory_order_acq_rel));
        api.pushboolean(state, 1);
        return 1;
    }
    if (tp != kLuaTFunction) {
        return push_err(api, state, "ERR_ARG_TYPE: On_Before_Cache_Tactical expects function or nil");
    }
    api.pushvalue(state, 1);
    api.setfield(state, kLuaRegistryIndex, kBeforeCacheRegKey);
    st.before_cache_vm.store(state, std::memory_order_release);
    api.pushboolean(state, 1);
    return 1;
}

int handle_set_object_health(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->set_object_health == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    DWORD obj_id = 0;
    if (!read_obj_id_arg(api, state, obj_id) || api.gettop(state) < 2 || api.type(state, 2) != kLuaTNumber) {
        return push_err(api, state, "ERR_ARG_VALUE: Set_Object_Health expects (obj_id, target_hp)");
    }
    const LuaNumber target = api.tonumber(state, 2);
    const CarryErr err = st.host.ext->set_object_health({.obj_id = obj_id, .target_hp = static_cast<float>(target)});
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

int handle_remove_structure(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->remove_structure == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    DWORD obj_id = 0;
    if (!read_obj_id_arg(api, state, obj_id)) {
        return push_err(api, state, "ERR_ARG_VALUE: Remove_Structure expects positive integer obj_id");
    }
    const CarryErr err = st.host.ext->remove_structure(obj_id);
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

int handle_tactical_return(const BridgeState& st, LuaState* state, bool consume) {
    const LuaApi& api = st.api;
    if (!has_carryover(st)) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    auto* fn = consume ? st.host.ext->consume_tactical_return : st.host.ext->is_tactical_return;
    if (fn == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    api.pushboolean(state, fn() ? 1 : 0);
    return 1;
}

const char* store_err_code(StoreBridgeErr err) {
    switch (err) {
    case StoreBridgeErr::kOk:
        return "ok";
    case StoreBridgeErr::kUnavailable:
        return "ERR_STORE_UNAVAILABLE";
    case StoreBridgeErr::kNotFound:
        return "ERR_STORE_NOT_FOUND";
    case StoreBridgeErr::kInvalidJson:
        return "ERR_STORE_INVALID_JSON";
    case StoreBridgeErr::kTooLarge:
        return "ERR_STORE_TOO_LARGE";
    case StoreBridgeErr::kIoError:
        return "ERR_STORE_IO";
    }
    return "ERR_STORE_IO";
}

int push_store_lstring_thunk(LuaState* state) noexcept {
    const BridgeState& st = bridge_state();
    const LuaApi& api = st.api;
    const auto lo = static_cast<std::uint32_t>(static_cast<std::int32_t>(api.tointeger(state, 1)));
    const auto hi = static_cast<std::uint32_t>(static_cast<std::int32_t>(api.tointeger(state, 2)));
    const LuaInteger raw_len = api.tointeger(state, 3);
    if (raw_len < 0) {
        api.pushnil(state);
        return 1;
    }
    const auto len = static_cast<std::size_t>(raw_len);
    const std::uintptr_t addr = (static_cast<std::uintptr_t>(hi) << 32U) | static_cast<std::uintptr_t>(lo);
    const char* ptr = nullptr;
    std::memcpy(static_cast<void*>(&ptr), &addr, sizeof(ptr));
    api.pushlstring(state, ptr, len);
    return 1;
}

int push_store_json_protected(const LuaApi& api, LuaState* state, const char* buf, DWORD len) {
    const auto addr = reinterpret_cast<std::uintptr_t>(buf);
    const auto lo = static_cast<std::int32_t>(static_cast<std::uint32_t>(addr));
    const auto hi = static_cast<std::int32_t>(static_cast<std::uint32_t>(addr >> 32U));
    api.pushinteger(state, static_cast<LuaInteger>(lo));
    api.pushinteger(state, static_cast<LuaInteger>(hi));
    api.pushinteger(state, static_cast<LuaInteger>(len));
    return api.pcall(state, 3, 1, 0);
}

int handle_store_read(const BridgeState& st, LuaState* state, bool is_dll_state) {
    const LuaApi& api = st.api;
    if (!has_workshop_bridge(st)) {
        api.pushnil(state);
        return 1;
    }
    auto* fn = is_dll_state ? st.host.workshop_ext->dll_state_read : st.host.workshop_ext->settings_read;
    if (fn == nullptr || api.checkstack(state, 4) == 0) {
        api.pushnil(state);
        return 1;
    }
    // Push the thunk before HeapAlloc so a LUA_ERRMEM unwind here cannot leak the heap buffer.
    api.pushcclosure(state, &push_store_lstring_thunk, 0);
    HANDLE heap = GetProcessHeap();
    auto* buf = heap != nullptr ? static_cast<char*>(HeapAlloc(heap, 0, kMaxStoreJsonBytes)) : nullptr;
    if (buf == nullptr) {
        lua_pop(api, state, 1);
        api.pushnil(state);
        return 1;
    }
    StoreOut out{.data = buf, .cap = static_cast<DWORD>(kMaxStoreJsonBytes), .length = 0};
    const StoreBridgeErr err = fn(&out);
    if (err != StoreBridgeErr::kOk || out.length > kMaxStoreJsonBytes) {
        static_cast<void>(HeapFree(heap, 0, buf));
        lua_pop(api, state, 1);
        api.pushnil(state);
        return 1;
    }
    const int status = push_store_json_protected(api, state, buf, out.length);
    static_cast<void>(HeapFree(heap, 0, buf));
    if (status != kLuaOk) {
        lua_pop(api, state, 1);
        api.pushnil(state);
    }
    return 1;
}

int handle_store_write(const BridgeState& st, LuaState* state, bool is_dll_list) {
    const LuaApi& api = st.api;
    if (!has_workshop_bridge(st)) {
        api.pushboolean(state, 0);
        api.pushstring(state, store_err_code(StoreBridgeErr::kUnavailable));
        return 2;
    }
    auto* fn = is_dll_list ? st.host.workshop_ext->dll_list_write : st.host.workshop_ext->settings_write;
    if (fn == nullptr) {
        api.pushboolean(state, 0);
        api.pushstring(state, store_err_code(StoreBridgeErr::kUnavailable));
        return 2;
    }
    if (api.gettop(state) < 1 || api.type(state, 1) != kLuaTString) {
        api.pushboolean(state, 0);
        api.pushstring(state, "ERR_ARG_TYPE");
        return 2;
    }
    std::size_t len = 0;
    const char* raw = api.tolstring(state, 1, &len);
    if (raw == nullptr || len > kMaxStoreJsonBytes) {
        api.pushboolean(state, 0);
        api.pushstring(state, store_err_code(StoreBridgeErr::kTooLarge));
        return 2;
    }
    const StoreBridgeErr err = fn(raw, static_cast<DWORD>(len));
    if (err == StoreBridgeErr::kOk) {
        api.pushboolean(state, 1);
        return 1;
    }
    api.pushboolean(state, 0);
    api.pushstring(state, store_err_code(err));
    return 2;
}

const char* region_faction_name(maps::FactionKey key) {
    if (key == maps::FactionKey::kAllied) {
        return "ALLIED";
    }
    if (key == maps::FactionKey::kGerman) {
        return "GERMAN";
    }
    return "UNKNOWN";
}

const char* region_holder_token(maps::FactionKey key) {
    if (key == maps::FactionKey::kAllied) {
        return "F1";
    }
    if (key == maps::FactionKey::kGerman) {
        return "F2";
    }
    return "UNKNOWN";
}

int handle_get_region_state(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->get_region_state == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    if (api.gettop(state) != 1) {
        return push_err(api, state, "ERR_ARG_COUNT: Get_Region_State expects single positive integer region_id");
    }
    DWORD region_id = 0;
    if (!read_obj_id_arg(api, state, region_id)) {
        return push_err(api, state, "ERR_ARG_VALUE: Get_Region_State expects positive integer region_id");
    }
    RegionStateOut res{};
    if (const CarryErr err = st.host.ext->get_region_state(region_id, &res); err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    if (api.checkstack(state, 4) == 0) {
        return push_err(api, state, "ERR_STACK: Lua stack overflow");
    }
    api.createtable(state, 0, 6);
    api.pushinteger(state, static_cast<LuaInteger>(res.region));
    api.setfield(state, -2, "region");
    api.pushinteger(state, static_cast<LuaInteger>(res.cur_stars));
    api.setfield(state, -2, "cur_stars");
    api.pushinteger(state, static_cast<LuaInteger>(res.max_stars));
    api.setfield(state, -2, "max_stars");
    api.pushinteger(state, static_cast<LuaInteger>(res.depth));
    api.setfield(state, -2, "depth");
    api.pushstring(state, region_faction_name(res.owner));
    api.setfield(state, -2, "faction");
    api.pushstring(state, region_holder_token(res.owner));
    api.setfield(state, -2, "holder");
    return 1;
}

int handle_clear_work_veto_circles(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->clear_work_veto_circles == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    if (api.gettop(state) != 0) {
        return push_err(api, state, "ERR_ARG_COUNT: Clear_Work_Veto_Circles takes no arguments");
    }
    const CarryErr err = st.host.ext->clear_work_veto_circles();
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

const char* read_opt_region_mask_arg(const LuaApi& api, LuaState* state, int argc, std::uint32_t& out_mask) {
    out_mask = 0U;
    if (argc < 4 || api.type(state, 4) == bridge::kLuaTNil) {
        return nullptr;
    }
    if (api.type(state, 4) != kLuaTNumber) {
        return "ERR_ARG_VALUE: Add_Work_Veto_Circle region_mask must be a uint32 number";
    }
    const double raw = api.tonumber(state, 4);
    if (!std::isfinite(raw)) {
        return "ERR_ARG_VALUE: Add_Work_Veto_Circle region_mask must be a finite integer";
    }
    if (raw < 0.0 || raw > 4294967295.0) {
        return "ERR_ARG_RANGE: Add_Work_Veto_Circle region_mask out of uint32 range";
    }
    const auto mask = static_cast<std::uint32_t>(raw);
    if (static_cast<double>(mask) != raw) {
        return "ERR_ARG_VALUE: Add_Work_Veto_Circle region_mask must be a finite integer";
    }
    out_mask = mask;
    return nullptr;
}

int handle_add_work_veto_circle(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_carryover(st) || st.host.ext->add_work_veto_circle == nullptr) {
        return push_carry_err(api, state, CarryErr::kUnavailable);
    }
    const int argc = api.gettop(state);
    if (argc != 3 && argc != 4) {
        return push_err(api, state, "ERR_ARG_COUNT: Add_Work_Veto_Circle expects (x, y, r [, region_mask])");
    }
    VetoCircle circle{};
    if (!read_finite_float_arg(api, state, 1, circle.x) || !read_finite_float_arg(api, state, 2, circle.y) ||
        !read_finite_float_arg(api, state, 3, circle.r)) {
        return push_err(api, state, "ERR_ARG_VALUE: Add_Work_Veto_Circle expects finite numbers (x, y, r)");
    }
    if (const char* mask_err = read_opt_region_mask_arg(api, state, argc, circle.region_mask); mask_err != nullptr) {
        return push_err(api, state, mask_err);
    }
    DWORD count = 0UL;
    const CarryErr err = st.host.ext->add_work_veto_circle(circle, &count);
    if (err != CarryErr::kOk) {
        return push_carry_err(api, state, err);
    }
    api.pushboolean(state, 1);
    api.pushinteger(state, static_cast<LuaInteger>(count));
    return 2;
}

int handle_request_restart(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    const bool ok = has_workshop_bridge(st) && st.host.workshop_ext->request_restart != nullptr &&
                    st.host.workshop_ext->request_restart();
    api.pushboolean(state, ok ? 1 : 0);
    return 1;
}

int handle_core_reset_crash_stop(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    const bool ok = has_workshop_bridge(st) && st.host.workshop_ext->reset_core_crash_stop != nullptr &&
                    st.host.workshop_ext->reset_core_crash_stop();
    api.pushboolean(state, ok ? 1 : 0);
    return 1;
}

struct GraphicsCapsSnapshot {
    bool dx12_active = false;
    bool faulted = false;
    bool crash_stopped = false;
    bool live_look_switch = false;
};

GraphicsCapsSnapshot read_graphics_caps(const BridgeState& st) {
    GraphicsCapsSnapshot caps{};
    if (!is_client_only(st)) {
        return caps;
    }
    const bool has_bridge = has_observe_graphics_bridge(&st.host);
    if (has_bridge) {
        caps.dx12_active = st.host.graphics_bridge->dx12_active.load(std::memory_order_acquire) != 0U;
        caps.faulted = st.host.graphics_bridge->faulted.load(std::memory_order_acquire) != 0U;
    }
    if (has_workshop_graphics_ops(st.host.workshop_ext)) {
        caps.crash_stopped = st.host.workshop_ext->graphics_crash_stopped();
    }
    const bool host_allowed =
        has_workshop_colour_look_ops(st.host.workshop_ext) && st.host.workshop_ext->graphics_live_switch_allowed();
    caps.live_look_switch = has_bridge && host_allowed && !caps.crash_stopped && caps.dx12_active && !caps.faulted;
    return caps;
}

int handle_graphics_get_capabilities(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (api.checkstack(state, 6) == 0) {
        api.pushnil(state);
        return 1;
    }
    const GraphicsCapsSnapshot caps = read_graphics_caps(st);
    api.createtable(state, 0, 6);
    api.pushboolean(state, caps.dx12_active ? 1 : 0);
    api.setfield(state, -2, "dx12_active");
    api.pushboolean(state, caps.faulted ? 1 : 0);
    api.setfield(state, -2, "faulted");
    api.pushboolean(state, caps.crash_stopped ? 1 : 0);
    api.setfield(state, -2, "crash_stopped");
    api.pushboolean(state, caps.live_look_switch ? 1 : 0);
    api.setfield(state, -2, "live_look_switch");
    api.pushboolean(state, caps.live_look_switch ? 1 : 0);
    api.setfield(state, -2, "supported");
    api.createtable(state, 2, 0);
    api.pushstring(state, "neutral_daylight");
    api.rawseti(state, -2, 1);
    api.pushstring(state, "warm");
    api.rawseti(state, -2, 2);
    api.setfield(state, -2, "looks");
    return 1;
}

int handle_graphics_get_colour_look(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    const GraphicsCapsSnapshot caps = read_graphics_caps(st);
    if (!caps.live_look_switch) {
        api.pushnil(state);
        return 1;
    }
    const GraphicsBridgeAtomicBlock& blk = *st.host.graphics_bridge;
    const std::uint32_t master = blk.master_enabled.load(std::memory_order_acquire);
    const std::uint32_t neutral = blk.neutral_tonemap.load(std::memory_order_acquire);
    const std::uint32_t wb = blk.light_wb.load(std::memory_order_acquire);
    const bool still_live =
        blk.dx12_active.load(std::memory_order_acquire) != 0U && blk.faulted.load(std::memory_order_acquire) == 0U;
    if (!still_live || master == 0U) {
        api.pushnil(state);
        return 1;
    }
    if (neutral != 0U && wb != 0U) {
        api.pushstring(state, "neutral_daylight");
        return 1;
    }
    if (neutral == 0U && wb == 0U) {
        api.pushstring(state, "warm");
        return 1;
    }
    api.pushnil(state);
    return 1;
}

int handle_graphics_set_colour_look(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    const GraphicsCapsSnapshot caps = read_graphics_caps(st);
    if (!caps.live_look_switch || api.gettop(state) != 1 || api.type(state, 1) != kLuaTString) {
        api.pushboolean(state, 0);
        return 1;
    }
    std::size_t len = 0;
    const char* raw = api.tolstring(state, 1, &len);
    if (raw == nullptr || len == 0U || len > 32U) {
        api.pushboolean(state, 0);
        return 1;
    }
    const bool ok = st.host.workshop_ext->set_colour_look(raw, static_cast<DWORD>(len));
    api.pushboolean(state, ok ? 1 : 0);
    return 1;
}

struct RemainsCapsSnapshot {
    bool armed = false;
    bool live_switch = false;
};

RemainsCapsSnapshot read_remains_caps(const BridgeState& st) {
    RemainsCapsSnapshot caps{};
    if (!is_client_only(st) || !has_observe_scars_bridge(&st.host)) {
        return caps;
    }
    caps.armed = st.host.scars_bridge->armed.load(std::memory_order_acquire) != 0U;
    const bool host_allowed =
        has_workshop_remains_ops(st.host.workshop_ext) && st.host.workshop_ext->remains_live_switch_allowed();
    caps.live_switch = caps.armed && host_allowed;
    return caps;
}

int handle_remains_get_capabilities(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (api.checkstack(state, 6) == 0) {
        api.pushnil(state);
        return 1;
    }
    const RemainsCapsSnapshot caps = read_remains_caps(st);
    api.createtable(state, 0, 5);
    api.pushboolean(state, caps.armed ? 1 : 0);
    api.setfield(state, -2, "armed");
    api.pushboolean(state, caps.live_switch ? 1 : 0);
    api.setfield(state, -2, "live_switch");
    api.pushboolean(state, caps.live_switch ? 1 : 0);
    api.setfield(state, -2, "supported");
    api.pushnumber(state, static_cast<LuaNumber>(kDefaultPersistShellFadeSec));
    api.setfield(state, -2, "default_shell_fade");
    api.pushnumber(state, static_cast<LuaNumber>(kDefaultPersistBodyLifetimeSec));
    api.setfield(state, -2, "default_body_lifetime");
    return 1;
}

int push_remains_state(const BridgeState& st, LuaState* state, bool include_lifetimes) {
    const LuaApi& api = st.api;
    const RemainsCapsSnapshot caps = read_remains_caps(st);
    if (!caps.armed || !caps.live_switch) {
        api.pushnil(state);
        return 1;
    }
    const ScarsBridgeAtomicBlock& blk = *st.host.scars_bridge;
    const bool active = blk.override_active.load(std::memory_order_acquire) != 0U;
    api.pushboolean(state, active ? 1 : 0);
    if (!include_lifetimes) {
        return 1;
    }
    const auto shell_fade = std::bit_cast<float>(blk.shell_fade_bits.load(std::memory_order_acquire));
    const auto body_life = std::bit_cast<float>(blk.body_life_bits.load(std::memory_order_acquire));
    api.pushnumber(state, static_cast<LuaNumber>(shell_fade));
    api.pushnumber(state, static_cast<LuaNumber>(body_life));
    return 3;
}

int handle_remains_get_keep(const BridgeState& st, LuaState* state) {
    return push_remains_state(st, state, false);
}

int handle_remains_set_keep(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    const RemainsCapsSnapshot caps = read_remains_caps(st);
    if (!caps.live_switch || api.gettop(state) != 1 || api.type(state, 1) != kLuaTBoolean) {
        api.pushboolean(state, 0);
        return 1;
    }
    const bool keep = api.toboolean(state, 1) != 0;
    const bool ok = st.host.workshop_ext->set_keep_bodies_and_shell_holes(keep);
    api.pushboolean(state, ok ? 1 : 0);
    return 1;
}

int handle_remains_get_lifetime(const BridgeState& st, LuaState* state) {
    return push_remains_state(st, state, true);
}

int handle_remains_set_lifetime(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    const RemainsCapsSnapshot caps = read_remains_caps(st);
    const int top = api.gettop(state);
    if (!caps.live_switch || (top != 1 && top != 2)) {
        api.pushboolean(state, 0);
        return 1;
    }
    const int t1 = api.type(state, 1);
    bool ok = false;
    if (top == 1 && t1 == kLuaTNil) {
        ok = st.host.workshop_ext->set_remains_lifetime({.active = false});
    } else if (top == 1 && t1 == kLuaTBoolean) {
        const bool enable = api.toboolean(state, 1) != 0;
        ok = st.host.workshop_ext->set_remains_lifetime({.active = enable});
    } else if (top == 2) {
        float shell_fade = 0.0F;
        float body_life = 0.0F;
        if (read_finite_float_arg(api, state, 1, shell_fade) && read_finite_float_arg(api, state, 2, body_life)) {
            ok = st.host.workshop_ext->set_remains_lifetime(
                {.active = true, .shell_fade_sec = shell_fade, .body_life_sec = body_life});
        }
    }
    api.pushboolean(state, ok ? 1 : 0);
    return 1;
}

struct ModCallArgs {
    const char* mod_id = nullptr;
    std::size_t mod_len = 0;
    const char* hook_name = nullptr;
    std::size_t hook_len = 0;
    const char* arg = "";
    std::size_t arg_len = 0;
};

bool read_mod_call_args(const LuaApi& api, LuaState* state, ModCallArgs& out, const char*& err_msg) {
    if (api.gettop(state) < 2 || api.type(state, 1) != kLuaTString || api.type(state, 2) != kLuaTString) {
        err_msg = "ERR_BAD_ARG: expected mod_id and hook_name strings";
        return false;
    }
    out.mod_id = api.tolstring(state, 1, &out.mod_len);
    out.hook_name = api.tolstring(state, 2, &out.hook_len);
    if (out.mod_id == nullptr || out.hook_name == nullptr || out.mod_len == 0U || out.hook_len == 0U ||
        out.mod_len > 64U || out.hook_len > 64U) {
        err_msg = "ERR_BAD_ARG: invalid mod_id or hook_name";
        return false;
    }
    if (api.gettop(state) >= 3 && api.type(state, 3) != kLuaTNil) {
        if (api.type(state, 3) != kLuaTString) {
            err_msg = "ERR_BAD_ARG: optional arg must be a string";
            return false;
        }
        out.arg = api.tolstring(state, 3, &out.arg_len);
        if (out.arg == nullptr || out.arg_len > 256U) {
            err_msg = "ERR_BAD_ARG: arg too long";
            return false;
        }
    }
    return true;
}

int handle_mod_call(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (is_client_only(st) || !has_workshop_bridge(st) || st.host.workshop_ext->invoke_mod_hook == nullptr) {
        return push_err(api, state, "ERR_MOD_HOOK_UNAVAILABLE: mod hook unavailable");
    }
    ModCallArgs req{};
    const char* err_msg = nullptr;
    if (!read_mod_call_args(api, state, req, err_msg)) {
        return push_err(api, state, err_msg);
    }
    std::array<char, 512> buf{};
    StoreOut out{.data = buf.data(), .cap = static_cast<DWORD>(buf.size()), .length = 0};
    const ModHookReq call{
        .mod_id = req.mod_id,
        .mod_len = static_cast<DWORD>(req.mod_len),
        .hook_name = req.hook_name,
        .hook_len = static_cast<DWORD>(req.hook_len),
        .arg = req.arg,
        .arg_len = static_cast<DWORD>(req.arg_len),
    };
    const StoreBridgeErr err = st.host.workshop_ext->invoke_mod_hook(&call, &out);
    if (err != StoreBridgeErr::kOk) {
        return push_err(api, state, "ERR_MOD_HOOK_UNAVAILABLE: hook not registered");
    }
    api.pushlstring(state, out.data, out.length);
    return 1;
}

void on_before_cache_notify() {
    const BridgeState& st = bridge_state();
    LuaState* cb_vm = st.before_cache_vm.load(std::memory_order_acquire);
    if (!st.armed.load(std::memory_order_acquire) || cb_vm == nullptr) {
        return;
    }
    const LuaApi& api = st.api;
    const StackGuard guard(api, cb_vm);
    if (api.checkstack(cb_vm, 4) == 0) {
        return;
    }
    api.getfield(cb_vm, kLuaRegistryIndex, kBeforeCacheRegKey);
    if (api.type(cb_vm, -1) != kLuaTFunction) {
        return;
    }
    const int status = api.pcall(cb_vm, 0, 0, 0);
    if (status != kLuaOk) {
        static_cast<void>(report_pcall_failure(api, cb_vm, status));
    }
}

BridgeState* active_bridge(const LuaState* state) noexcept {
    BridgeState& st = bridge_state();
    return (state != nullptr && st.armed.load(std::memory_order_acquire)) ? &st : nullptr;
}

const char* ai_err_str(AiErr err) {
    switch (err) {
    case AiErr::kOk:
        return "OK";
    case AiErr::kUnavailable:
        return "ERR_UNAVAILABLE";
    case AiErr::kLogOnly:
        return "ERR_LOG_ONLY";
    case AiErr::kBadArgs:
        return "ERR_BAD_ARGS";
    case AiErr::kNoInstance:
        return "ERR_NO_INSTANCE";
    case AiErr::kBadObserver:
        return "ERR_BAD_OBSERVER";
    case AiErr::kBadTarget:
        return "ERR_BAD_TARGET";
    case AiErr::kBadPos:
        return "ERR_BAD_POS";
    case AiErr::kFull:
        return "ERR_FULL";
    }
    return "ERR_UNKNOWN";
}

int push_ai_bool_err(const LuaApi& api, LuaState* state, AiErr err) {
    api.pushboolean(state, 0);
    api.pushstring(state, ai_err_str(err));
    return 2;
}

int push_ai_nil_err(const LuaApi& api, LuaState* state, AiErr err) {
    api.pushnil(state);
    api.pushstring(state, ai_err_str(err));
    return 2;
}

bool read_ai_pos_id(const LuaApi& api, LuaState* state, int idx, DWORD& out_id) {
    out_id = 0UL;
    if (api.type(state, idx) != kLuaTNumber) {
        return false;
    }
    const LuaNumber raw = api.tonumber(state, idx);
    if (!std::isfinite(raw) || raw < 1.0 || raw > 4294967295.0) {
        return false;
    }
    const auto id = static_cast<DWORD>(raw);
    if (static_cast<LuaNumber>(id) != raw) {
        return false;
    }
    out_id = id;
    return true;
}

bool parse_ai_firewall_mode(std::string_view sv, AiFirewallMode& out) {
    if (sv == "off") {
        out = AiFirewallMode::kOff;
        return true;
    }
    if (sv == "log_only") {
        out = AiFirewallMode::kLogOnly;
        return true;
    }
    if (sv == "block_non_commander") {
        out = AiFirewallMode::kBlockNonCommander;
        return true;
    }
    return false;
}

const char* ai_firewall_mode_name(AiFirewallMode mode) {
    switch (mode) {
    case AiFirewallMode::kOff:
        return "off";
    case AiFirewallMode::kLogOnly:
        return "log_only";
    case AiFirewallMode::kBlockNonCommander:
        return "block_non_commander";
    }
    return "off";
}

bool parse_ai_stance(std::string_view sv, AiUnitStance& out) {
    if (sv == "fire_at_will") {
        out = AiUnitStance::kFireAtWill;
        return true;
    }
    if (sv == "return_fire") {
        out = AiUnitStance::kReturnFire;
        return true;
    }
    if (sv == "hold_fire") {
        out = AiUnitStance::kHoldFire;
        return true;
    }
    return false;
}

const char* ai_stance_name(AiUnitStance stance) {
    switch (stance) {
    case AiUnitStance::kFireAtWill:
        return "fire_at_will";
    case AiUnitStance::kReturnFire:
        return "return_fire";
    case AiUnitStance::kHoldFire:
        return "hold_fire";
    }
    return "fire_at_will";
}

bool parse_ai_faction(std::string_view sv, maps::FactionKey& out) {
    if (sv == "ANY" || sv == "any") {
        out = maps::FactionKey::kAny;
        return true;
    }
    if (sv == "ALLIED" || sv == "allied") {
        out = maps::FactionKey::kAllied;
        return true;
    }
    if (sv == "GERMAN" || sv == "german") {
        out = maps::FactionKey::kGerman;
        return true;
    }
    return false;
}

const char* ai_faction_name(maps::FactionKey fk) {
    switch (fk) {
    case maps::FactionKey::kAllied:
        return "ALLIED";
    case maps::FactionKey::kGerman:
        return "GERMAN";
    case maps::FactionKey::kAny:
    default:
        return "ANY";
    }
}

bool parse_ai_role(std::string_view sv, AiSideRole& out) {
    if (sv == "ANY" || sv == "any") {
        out = AiSideRole::kAny;
        return true;
    }
    if (sv == "ATTACKER" || sv == "attacker") {
        out = AiSideRole::kAttacker;
        return true;
    }
    if (sv == "DEFENDER" || sv == "defender") {
        out = AiSideRole::kDefender;
        return true;
    }
    return false;
}

const char* ai_role_name(AiSideRole role) {
    switch (role) {
    case AiSideRole::kAttacker:
        return "ATTACKER";
    case AiSideRole::kDefender:
        return "DEFENDER";
    case AiSideRole::kAny:
    default:
        return "ANY";
    }
}

bool parse_ai_battle_mode(std::string_view sv, AiBattleMode& out) {
    if (sv == "ANY" || sv == "any") {
        out = AiBattleMode::kAny;
        return true;
    }
    if (sv == "CAMPAIGN" || sv == "campaign") {
        out = AiBattleMode::kCampaign;
        return true;
    }
    if (sv == "SKIRMISH" || sv == "skirmish") {
        out = AiBattleMode::kSkirmish;
        return true;
    }
    return false;
}

const char* ai_battle_mode_name(AiBattleMode mode) {
    switch (mode) {
    case AiBattleMode::kCampaign:
        return "CAMPAIGN";
    case AiBattleMode::kSkirmish:
        return "SKIRMISH";
    case AiBattleMode::kAny:
    default:
        return "ANY";
    }
}

bool parse_ai_script_action(std::string_view sv, AiScriptAction& out) {
    if (sv == "stock") {
        out = AiScriptAction::kStock;
        return true;
    }
    if (sv == "replace") {
        out = AiScriptAction::kReplace;
        return true;
    }
    if (sv == "disable") {
        out = AiScriptAction::kDisable;
        return true;
    }
    return false;
}

const char* ai_script_action_name(AiScriptAction action) {
    switch (action) {
    case AiScriptAction::kReplace:
        return "replace";
    case AiScriptAction::kDisable:
        return "disable";
    case AiScriptAction::kStock:
    default:
        return "stock";
    }
}

enum class OptField : std::uint8_t {
    kMissing = 0,
    kMismatch = 1,
    kFound = 2,
};

OptField fetch_opt_field(const LuaApi& api, LuaState* state, const char* key, int want_type) {
    api.getfield(state, 1, key);
    const int ty = api.type(state, -1);
    if (ty == kLuaTNil) {
        lua_pop(api, state, 1);
        return OptField::kMissing;
    }
    if (ty != want_type) {
        lua_pop(api, state, 1);
        return OptField::kMismatch;
    }
    return OptField::kFound;
}

bool read_opt_str_field(const LuaApi& api, LuaState* state, const char* key, bool& present, std::string_view& out) {
    present = false;
    out = {};
    const OptField f = fetch_opt_field(api, state, key, kLuaTString);
    if (f != OptField::kFound) {
        return f == OptField::kMissing;
    }
    std::size_t len = 0U;
    const char* s = api.tolstring(state, -1, &len);
    lua_pop(api, state, 1);
    if (s == nullptr) {
        return false;
    }
    present = true;
    out = {s, len};
    return true;
}

bool read_opt_bool_field(const LuaApi& api, LuaState* state, const char* key, bool& out) {
    out = false;
    const OptField f = fetch_opt_field(api, state, key, kLuaTBoolean);
    if (f != OptField::kFound) {
        return f == OptField::kMissing;
    }
    out = api.toboolean(state, -1) != 0;
    lua_pop(api, state, 1);
    return true;
}

struct OptSlot {
    bool bound = false;
    std::int32_t slot = -1;
};

bool read_opt_slot_field(const LuaApi& api, LuaState* state, const char* key, OptSlot& out) {
    out = {};
    const OptField f = fetch_opt_field(api, state, key, kLuaTNumber);
    if (f != OptField::kFound) {
        return f == OptField::kMissing;
    }
    const LuaNumber raw = api.tonumber(state, -1);
    lua_pop(api, state, 1);
    if (!std::isfinite(raw) || raw < 0.0 || raw > 15.0) {
        return false;
    }
    const auto val = static_cast<std::int32_t>(raw);
    if (static_cast<LuaNumber>(val) != raw) {
        return false;
    }
    out.bound = true;
    out.slot = val;
    return true;
}

int handle_ai_get_capabilities(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (api.checkstack(state, 4) == 0) {
        return 0;
    }
    AiCapabilitiesOut caps{};
    if (has_ai_hooks(st) && st.host.ai_ext->get_capabilities != nullptr) {
        st.host.ai_ext->get_capabilities(&caps);
    }
    api.createtable(state, 0, 7);
    api.pushboolean(state, caps.armed ? 1 : 0);
    api.setfield(state, -2, "armed");
    api.pushboolean(state, caps.log_only ? 1 : 0);
    api.setfield(state, -2, "log_only");
    api.pushboolean(state, caps.vision ? 1 : 0);
    api.setfield(state, -2, "vision");
    api.pushboolean(state, caps.firewall ? 1 : 0);
    api.setfield(state, -2, "firewall");
    api.pushboolean(state, caps.side_script ? 1 : 0);
    api.setfield(state, -2, "side_script");
    api.pushboolean(state, caps.human_seat_vm ? 1 : 0);
    api.setfield(state, -2, "human_seat_vm");
    api.pushboolean(state, caps.stance ? 1 : 0);
    api.setfield(state, -2, "stance");
    return 1;
}

AiErr dispatch_vision_query(const BridgeState& st, LuaState* state, DWORD observer_id, AiVisionOut& out) {
    const LuaApi& api = st.api;
    if (api.gettop(state) >= 3 && api.type(state, 3) != kLuaTNil) {
        if (api.type(state, 2) != kLuaTNumber || api.type(state, 3) != kLuaTNumber) {
            return AiErr::kBadArgs;
        }
        const auto x = static_cast<float>(api.tonumber(state, 2));
        const auto y = static_cast<float>(api.tonumber(state, 3));
        return st.host.ai_ext->query_vision_pos({.observer_id = observer_id, .x = x, .y = y}, &out);
    }
    DWORD target_id = 0UL;
    if (!read_ai_pos_id(api, state, 2, target_id)) {
        return AiErr::kBadArgs;
    }
    return st.host.ai_ext->query_vision_obj({.observer_id = observer_id, .target_id = target_id}, &out);
}

int handle_ai_query_vision(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->query_vision_pos == nullptr ||
        st.host.ai_ext->query_vision_obj == nullptr) {
        return push_ai_nil_err(api, state, AiErr::kUnavailable);
    }
    DWORD observer_id = 0UL;
    if (api.gettop(state) < 2 || !read_ai_pos_id(api, state, 1, observer_id)) {
        return push_ai_nil_err(api, state, AiErr::kBadArgs);
    }
    AiVisionOut out{};
    const AiErr err = dispatch_vision_query(st, state, observer_id, out);
    if (err != AiErr::kOk) {
        return push_ai_nil_err(api, state, err);
    }
    api.pushboolean(state, out.visible ? 1 : 0);
    api.pushboolean(state, out.by_balloon ? 1 : 0);
    api.pushboolean(state, out.in_brush ? 1 : 0);
    return 3;
}

int handle_ai_set_order_firewall(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->set_order_firewall == nullptr) {
        return push_ai_bool_err(api, state, AiErr::kUnavailable);
    }
    DWORD player_id = 0UL;
    if (api.gettop(state) < 2 || !read_ai_pos_id(api, state, 1, player_id) || api.type(state, 2) != kLuaTString) {
        return push_ai_bool_err(api, state, AiErr::kBadArgs);
    }
    std::size_t mlen = 0U;
    const char* mstr = api.tolstring(state, 2, &mlen);
    AiFirewallMode mode = AiFirewallMode::kOff;
    if (mstr == nullptr || !parse_ai_firewall_mode({mstr, mlen}, mode)) {
        return push_ai_bool_err(api, state, AiErr::kBadArgs);
    }
    mark_vm_as_ai(state);
    const AiErr err = st.host.ai_ext->set_order_firewall(player_id, mode, state);
    if (err != AiErr::kOk) {
        return push_ai_bool_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

int handle_ai_commander_bracket(const BridgeState& st, LuaState* state, bool begin) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st)) {
        return push_ai_bool_err(api, state, AiErr::kUnavailable);
    }
    auto* fn = begin ? st.host.ai_ext->begin_commander_orders : st.host.ai_ext->end_commander_orders;
    if (fn == nullptr) {
        return push_ai_bool_err(api, state, AiErr::kUnavailable);
    }
    DWORD player_id = 0UL;
    if (api.gettop(state) < 1 || !read_ai_pos_id(api, state, 1, player_id)) {
        return push_ai_bool_err(api, state, AiErr::kBadArgs);
    }
    if (begin) {
        mark_vm_as_ai(state);
    }
    DWORD depth = 0UL;
    const AiErr err = fn(state, player_id, &depth);
    if (err != AiErr::kOk) {
        return push_ai_bool_err(api, state, err);
    }
    api.pushboolean(state, 1);
    api.pushinteger(state, static_cast<LuaInteger>(depth));
    return 2;
}

int handle_ai_get_firewall_stats(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->get_firewall_stats == nullptr) {
        return push_ai_nil_err(api, state, AiErr::kUnavailable);
    }
    DWORD player_id = 0UL;
    if (api.gettop(state) < 1 || !read_ai_pos_id(api, state, 1, player_id)) {
        return push_ai_nil_err(api, state, AiErr::kBadArgs);
    }
    AiFirewallStatsOut out{};
    const AiErr err = st.host.ai_ext->get_firewall_stats(player_id, &out);
    if (err != AiErr::kOk) {
        return push_ai_nil_err(api, state, err);
    }
    api.createtable(state, 0, 7);
    api.pushstring(state, ai_firewall_mode_name(out.mode));
    api.setfield(state, -2, "mode");
    api.pushnumber(state, static_cast<LuaNumber>(out.lua_commander));
    api.setfield(state, -2, "lua_commander");
    api.pushnumber(state, static_cast<LuaNumber>(out.lua_stock));
    api.setfield(state, -2, "lua_stock");
    api.pushnumber(state, static_cast<LuaNumber>(out.cpp_ai));
    api.setfield(state, -2, "cpp_ai");
    api.pushnumber(state, static_cast<LuaNumber>(out.map_script));
    api.setfield(state, -2, "map_script");
    api.pushnumber(state, static_cast<LuaNumber>(out.human));
    api.setfield(state, -2, "human");
    api.pushnumber(state, static_cast<LuaNumber>(out.blocked));
    api.setfield(state, -2, "blocked");
    return 1;
}

bool read_common_selector_fields(const LuaApi& api, LuaState* state, maps::FactionKey& faction, AiSideRole& role,
                                 AiBattleMode& mode) {
    bool has_str = false;
    std::string_view sv{};
    if (!read_opt_str_field(api, state, "faction", has_str, sv) || (has_str && !parse_ai_faction(sv, faction))) {
        return false;
    }
    if (!read_opt_str_field(api, state, "role", has_str, sv) || (has_str && !parse_ai_role(sv, role))) {
        return false;
    }
    return read_opt_str_field(api, state, "mode", has_str, sv) && (!has_str || parse_ai_battle_mode(sv, mode));
}

bool parse_ai_side_rule_table(const LuaApi& api, LuaState* state, AiSideScriptRule& rule) {
    OptSlot opt_slot{};
    if (!read_opt_slot_field(api, state, "slot", opt_slot) ||
        !read_opt_bool_field(api, state, "allow_human_seat", rule.allow_human_seat) ||
        !read_common_selector_fields(api, state, rule.faction, rule.role, rule.mode)) {
        return false;
    }
    rule.slot_bound = opt_slot.bound;
    rule.slot = opt_slot.slot;
    bool has_str = false;
    std::string_view sv{};
    if (!read_opt_str_field(api, state, "action", has_str, sv) || !has_str ||
        !parse_ai_script_action(sv, rule.action)) {
        return false;
    }
    if (!read_opt_str_field(api, state, "script_path", has_str, sv)) {
        return false;
    }
    if (!has_str) {
        return true;
    }
    if (sv.size() >= rule.script_path.size()) {
        return false;
    }
    std::memcpy(rule.script_path.data(), sv.data(), sv.size());
    rule.script_path[sv.size()] = '\0';
    rule.script_len = static_cast<DWORD>(sv.size());
    return true;
}

int handle_ai_set_side_script_rule(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->set_side_script_rule == nullptr) {
        return push_ai_bool_err(api, state, AiErr::kUnavailable);
    }
    AiSideScriptRule rule{};
    if (api.gettop(state) < 1 || api.type(state, 1) != kLuaTTable || !parse_ai_side_rule_table(api, state, rule)) {
        return push_ai_bool_err(api, state, AiErr::kBadArgs);
    }
    DWORD count = 0UL;
    const AiErr err = st.host.ai_ext->set_side_script_rule(&rule, &count);
    if (err != AiErr::kOk) {
        return push_ai_bool_err(api, state, err);
    }
    api.pushboolean(state, 1);
    api.pushinteger(state, static_cast<LuaInteger>(count));
    return 2;
}

int handle_ai_clear_side_script_rules(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->clear_side_script_rules == nullptr) {
        return push_ai_bool_err(api, state, AiErr::kUnavailable);
    }
    st.host.ai_ext->clear_side_script_rules();
    api.pushboolean(state, 1);
    return 1;
}

int handle_ai_get_side_script_rules(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->get_side_script_rules == nullptr) {
        return push_ai_nil_err(api, state, AiErr::kUnavailable);
    }
    std::array<AiSideScriptRule, kMaxAiSideScriptRules> rules{};
    DWORD count = 0UL;
    st.host.ai_ext->get_side_script_rules(rules.data(), static_cast<DWORD>(rules.size()), &count);
    api.createtable(state, static_cast<int>(count), 0);
    for (DWORD i = 0; i < count; ++i) {
        const AiSideScriptRule& r = rules[i];
        api.createtable(state, 0, 7);
        if (r.slot_bound) {
            api.pushinteger(state, static_cast<LuaInteger>(r.slot));
            api.setfield(state, -2, "slot");
        }
        api.pushstring(state, ai_faction_name(r.faction));
        api.setfield(state, -2, "faction");
        api.pushstring(state, ai_role_name(r.role));
        api.setfield(state, -2, "role");
        api.pushstring(state, ai_battle_mode_name(r.mode));
        api.setfield(state, -2, "mode");
        api.pushstring(state, ai_script_action_name(r.action));
        api.setfield(state, -2, "action");
        api.pushboolean(state, r.allow_human_seat ? 1 : 0);
        api.setfield(state, -2, "allow_human_seat");
        if (r.script_len > 0UL) {
            api.pushlstring(state, r.script_path.data(), r.script_len);
            api.setfield(state, -2, "script_path");
        }
        api.rawseti(state, -2, static_cast<int>(i + 1UL));
    }
    return 1;
}

bool parse_ai_side_query_table(const LuaApi& api, LuaState* state, AiSideScriptQuery& q) {
    api.getfield(state, 1, "player_id");
    if (api.type(state, -1) != kLuaTNil) {
        if (!read_ai_pos_id(api, state, -1, q.player_id)) {
            lua_pop(api, state, 1);
            return false;
        }
        q.has_player_id = true;
    }
    lua_pop(api, state, 1);
    OptSlot opt_slot{};
    if (!read_opt_slot_field(api, state, "slot", opt_slot)) {
        return false;
    }
    q.has_slot = opt_slot.bound;
    q.slot = opt_slot.slot;
    return read_opt_bool_field(api, state, "is_human_seat", q.is_human_seat) &&
           read_opt_bool_field(api, state, "is_historical", q.is_historical) &&
           read_opt_bool_field(api, state, "is_tutorial", q.is_tutorial) &&
           read_common_selector_fields(api, state, q.faction, q.role, q.mode);
}

int handle_ai_resolve_side_script(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->resolve_side_script == nullptr) {
        return push_ai_nil_err(api, state, AiErr::kUnavailable);
    }
    AiSideScriptQuery q{};
    if (api.gettop(state) < 1 || api.type(state, 1) != kLuaTTable || !parse_ai_side_query_table(api, state, q)) {
        return push_ai_nil_err(api, state, AiErr::kBadArgs);
    }
    AiSideScriptResult res{};
    const AiErr err = st.host.ai_ext->resolve_side_script(&q, &res);
    if (err != AiErr::kOk) {
        return push_ai_nil_err(api, state, err);
    }
    api.pushstring(state, ai_script_action_name(res.action));
    if (res.action == AiScriptAction::kReplace && res.script_len > 0UL) {
        api.pushlstring(state, res.script_path.data(), res.script_len);
    } else {
        api.pushnil(state);
    }
    return 2;
}

bool read_opt_bool_arg(const LuaApi& api, LuaState* state, int arg_idx, bool& out) {
    out = false;
    if (api.gettop(state) < arg_idx || api.type(state, arg_idx) == kLuaTNil) {
        return true;
    }
    if (api.type(state, arg_idx) != kLuaTBoolean) {
        return false;
    }
    out = api.toboolean(state, arg_idx) != 0;
    return true;
}

int handle_ai_set_unit_stance(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->set_unit_stance == nullptr) {
        return push_ai_bool_err(api, state, AiErr::kUnavailable);
    }
    DWORD company_id = 0UL;
    if (api.gettop(state) < 2 || !read_ai_pos_id(api, state, 1, company_id) || api.type(state, 2) != kLuaTString) {
        return push_ai_bool_err(api, state, AiErr::kBadArgs);
    }
    std::size_t slen = 0U;
    const char* sstr = api.tolstring(state, 2, &slen);
    AiUnitStance stance = AiUnitStance::kFireAtWill;
    bool disable_micro = false;
    if (sstr == nullptr || !parse_ai_stance({sstr, slen}, stance) || !read_opt_bool_arg(api, state, 3, disable_micro)) {
        return push_ai_bool_err(api, state, AiErr::kBadArgs);
    }
    const AiErr err = st.host.ai_ext->set_unit_stance(company_id, stance, disable_micro);
    if (err != AiErr::kOk) {
        return push_ai_bool_err(api, state, err);
    }
    api.pushboolean(state, 1);
    return 1;
}

int handle_ai_get_unit_stance(const BridgeState& st, LuaState* state) {
    const LuaApi& api = st.api;
    if (!has_ai_hooks(st) || st.host.ai_ext->get_unit_stance == nullptr) {
        return push_ai_nil_err(api, state, AiErr::kUnavailable);
    }
    DWORD company_id = 0UL;
    if (api.gettop(state) < 1 || !read_ai_pos_id(api, state, 1, company_id)) {
        return push_ai_nil_err(api, state, AiErr::kBadArgs);
    }
    AiUnitStanceOut out{};
    const AiErr err = st.host.ai_ext->get_unit_stance(company_id, &out);
    if (err != AiErr::kOk) {
        return push_ai_nil_err(api, state, err);
    }
    api.pushstring(state, ai_stance_name(out.stance));
    api.pushboolean(state, out.disable_cpp_micro ? 1 : 0);
    return 2;
}

int dispatch_ai_sub_primitive(const BridgeState& st, LuaState* state, PrimId id) {
    switch (id) {
    case PrimId::kAiGetCapabilities:
        return handle_ai_get_capabilities(st, state);
    case PrimId::kAiQueryVision:
        return handle_ai_query_vision(st, state);
    case PrimId::kAiSetOrderFirewall:
        return handle_ai_set_order_firewall(st, state);
    case PrimId::kAiBeginCommanderOrders:
        return handle_ai_commander_bracket(st, state, true);
    case PrimId::kAiEndCommanderOrders:
        return handle_ai_commander_bracket(st, state, false);
    case PrimId::kAiGetFirewallStats:
        return handle_ai_get_firewall_stats(st, state);
    case PrimId::kAiSetSideScriptRule:
        return handle_ai_set_side_script_rule(st, state);
    case PrimId::kAiClearSideScriptRules:
        return handle_ai_clear_side_script_rules(st, state);
    case PrimId::kAiGetSideScriptRules:
        return handle_ai_get_side_script_rules(st, state);
    case PrimId::kAiResolveSideScript:
        return handle_ai_resolve_side_script(st, state);
    case PrimId::kAiSetUnitStance:
        return handle_ai_set_unit_stance(st, state);
    case PrimId::kAiGetUnitStance:
        return handle_ai_get_unit_stance(st, state);
    default:
        return push_err(st.api, state, "ERR_UNKNOWN_PRIMITIVE: unrecognized primitive");
    }
}

int dispatch_client_sub_primitive(const BridgeState& st, LuaState* state, PrimId id) {
    switch (id) {
    case PrimId::kGraphicsGetCapabilities:
        return handle_graphics_get_capabilities(st, state);
    case PrimId::kGraphicsGetColourLook:
        return handle_graphics_get_colour_look(st, state);
    case PrimId::kGraphicsSetColourLook:
        return handle_graphics_set_colour_look(st, state);
    case PrimId::kRemainsGetCapabilities:
        return handle_remains_get_capabilities(st, state);
    case PrimId::kRemainsGetKeepBodiesAndShellHoles:
        return handle_remains_get_keep(st, state);
    case PrimId::kRemainsSetKeepBodiesAndShellHoles:
        return handle_remains_set_keep(st, state);
    case PrimId::kRemainsGetLifetime:
        return handle_remains_get_lifetime(st, state);
    case PrimId::kRemainsSetLifetime:
        return handle_remains_set_lifetime(st, state);
    default:
        return push_err(st.api, state, "ERR_UNKNOWN_PRIMITIVE: unrecognized primitive");
    }
}

int v2_primitive_entry(LuaState* state) noexcept {
    BridgeState* st = active_bridge(state);
    if (st == nullptr) {
        return 0;
    }
    const LuaApi& api = st->api;
    const auto id = static_cast<PrimId>(api.tointeger(state, lua_upvalue_index(1)));
    static_cast<void>(lookup_vm_id(state, true));
    if (static_cast<std::uint8_t>(id) >= static_cast<std::uint8_t>(PrimId::kAiGetCapabilities)) {
        return dispatch_ai_sub_primitive(*st, state, id);
    }
    if (static_cast<std::uint8_t>(id) >= static_cast<std::uint8_t>(PrimId::kGraphicsGetCapabilities)) {
        return dispatch_client_sub_primitive(*st, state, id);
    }
    switch (id) {
    case PrimId::kGetInfo:
        return handle_get_info(*st, state);
    case PrimId::kPing:
        return handle_ping(api, state);
    case PrimId::kLog:
        return handle_log(api, state);
    case PrimId::kSafeInvoke:
        return handle_safe_invoke(api, state);
    case PrimId::kKvSet:
        return handle_kv_set(*st, state);
    case PrimId::kKvGet:
        return handle_kv_get(*st, state);
    case PrimId::kKvDel:
        return handle_kv_del(*st, state);
    case PrimId::kKvClear:
        return handle_kv_clear(*st, state);
    case PrimId::kSetNativeRecreate:
        return handle_set_native_recreate(*st, state);
    case PrimId::kClearNativeRecreateRules:
        return handle_clear_native_recreate_rules(*st, state);
    case PrimId::kSetNativeRecreateRule:
        return handle_set_native_recreate_rule(*st, state);
    case PrimId::kGetNativeRecreateSuppressed:
        return handle_get_native_recreate_suppressed(*st, state);
    case PrimId::kGetObjectHealth:
        return handle_get_object_health(*st, state);
    case PrimId::kGetTrenchOccupied:
        return handle_get_trench_occupied(*st, state);
    case PrimId::kGetTrenchLinks:
        return handle_get_trench_links(*st, state);
    case PrimId::kCheckStructurePlacement:
        return handle_check_structure_placement(*st, state);
    case PrimId::kGetRegionState:
        return handle_get_region_state(*st, state);
    case PrimId::kOnBeforeCacheTactical:
        return handle_on_before_cache_tactical(*st, state);
    case PrimId::kSetObjectHealth:
        return handle_set_object_health(*st, state);
    case PrimId::kRemoveStructure:
        return handle_remove_structure(*st, state);
    case PrimId::kClearWorkVetoCircles:
        return handle_clear_work_veto_circles(*st, state);
    case PrimId::kAddWorkVetoCircle:
        return handle_add_work_veto_circle(*st, state);
    case PrimId::kIsTacticalReturn:
        return handle_tactical_return(*st, state, false);
    case PrimId::kConsumeTacticalReturn:
        return handle_tactical_return(*st, state, true);
    case PrimId::kSettingsRead:
        return handle_store_read(*st, state, false);
    case PrimId::kSettingsWrite:
        return handle_store_write(*st, state, false);
    case PrimId::kDllStateRead:
        return handle_store_read(*st, state, true);
    case PrimId::kDllListWrite:
        return handle_store_write(*st, state, true);
    case PrimId::kRequestRestart:
        return handle_request_restart(*st, state);
    case PrimId::kModCall:
        return handle_mod_call(*st, state);
    case PrimId::kCoreResetCrashStop:
        return handle_core_reset_crash_stop(*st, state);
    default:
        break;
    }
    return push_err(api, state, "ERR_UNKNOWN_PRIMITIVE: unrecognized primitive");
}

void emit_vm_event(const char* event_name, const LuaState* state) {
    std::array<char, 96> body{};
    const int n = _snprintf(body.data(), body.size(), "event=%s vm=%lu", event_name, lookup_vm_id(state, false));
    if (n > 0 && static_cast<std::size_t>(n) < body.size()) {
        emit_utc_event({body.data(), static_cast<std::size_t>(n)});
    }
}

int v2_readonly_newindex(LuaState* state) noexcept {
    const BridgeState* st = active_bridge(state);
    if (st != nullptr) {
        static_cast<void>(st->api.gettop(state));
        emit_vm_event("bridge_readonly", state);
    }
    return 0;
}

void attach_env_metatable(const LuaApi& api, LuaState* state, int nargs) {
    if (nargs < 2 || api.type(state, 2) != kLuaTTable) {
        return;
    }
    if (api.getmetatable(state, 2) == 0) {
        api.pushvalue(state, lua_upvalue_index(2));
        api.setmetatable(state, 2);
        return;
    }
    lua_pop(api, state, 1);
    emit_vm_event("bridge_localg_mt", state);
}

int v2_sandbox_setup_wrapper(LuaState* state) noexcept {
    const BridgeState* st = active_bridge(state);
    if (st == nullptr) {
        return 0;
    }
    const LuaApi& api = st->api;
    const int nargs = api.gettop(state);
    if (api.checkstack(state, nargs + 4) == 0) {
        return 0;
    }
    api.pushvalue(state, lua_upvalue_index(1));
    for (int i = 1; i <= nargs; ++i) {
        api.pushvalue(state, i);
    }
    if (api.pcall(state, nargs, 0, 0) != kLuaOk) {
        lua_pop(api, state, 1);
        emit_vm_event("bridge_sandbox_orig_err", state);
        return 0;
    }
    attach_env_metatable(api, state, nargs);
    return 0;
}

bool blacklist_top_fn(const LuaApi& api, LuaState* state, int blacklist_idx, int fn_idx) {
    if (blacklist_idx == 0 || api.type(state, fn_idx) != kLuaTFunction) {
        return false;
    }
    api.pushvalue(state, blacklist_idx);
    api.pushvalue(state, fn_idx);
    if (api.pcall(state, 1, 0, 0) != kLuaOk) {
        lua_pop(api, state, 1);
        return false;
    }
    return true;
}

int push_blacklist_fn(const LuaApi& api, LuaState* state) {
    api.getfield(state, kLuaGlobalsIndex, "PG_Require");
    if (api.type(state, -1) != kLuaTFunction) {
        lua_pop(api, state, 1);
        return 0;
    }
    api.pushstring(state, "Utils.SaveLoad.Functions");
    if (api.pcall(state, 1, 1, 0) != kLuaOk || api.type(state, -1) != kLuaTTable) {
        lua_pop(api, state, 1);
        return 0;
    }
    api.getfield(state, -1, "Blacklist_Function");
    if (api.type(state, -1) != kLuaTFunction) {
        lua_pop(api, state, 2);
        return 0;
    }
    api.remove(state, -2);
    return api.gettop(state);
}

struct BindSlots {
    int backing = 0;
    int blacklist = 0;
};

template <std::size_t N>
bool bind_primitive_list(const LuaApi& api, LuaState* state, BindSlots slots, const std::array<PrimEntry, N>& list) {
    return std::ranges::all_of(list, [&](const PrimEntry& entry) {
        api.pushinteger(state, static_cast<LuaInteger>(entry.id));
        api.pushcclosure(state, &v2_primitive_entry, 1);
        if (!blacklist_top_fn(api, state, slots.blacklist, api.gettop(state))) {
            return false;
        }
        api.setfield(state, slots.backing, entry.name);
        return true;
    });
}

bool wrap_readonly_proxy(const LuaApi& api, LuaState* state, BindSlots slots, const char* mt_name) {
    api.createtable(state, 0, 0);
    api.createtable(state, 0, 3);
    api.pushvalue(state, slots.backing);
    api.setfield(state, -2, "__index");
    api.pushcclosure(state, &v2_readonly_newindex, 0);
    if (!blacklist_top_fn(api, state, slots.blacklist, api.gettop(state))) {
        return false;
    }
    api.setfield(state, -2, "__newindex");
    api.pushstring(state, mt_name);
    api.setfield(state, -2, "__metatable");
    api.setmetatable(state, -2);
    api.remove(state, slots.backing);
    return true;
}

struct ProxyBackingSpec {
    int nrec = 0;
    int blacklist_idx = 0;
};

template <std::size_t N>
bool init_proxy_backing(const LuaApi& api, LuaState* state, ProxyBackingSpec cfg, const std::array<PrimEntry, N>& list,
                        BindSlots& out_slots) {
    if (api.checkstack(state, 12) == 0) {
        return false;
    }
    api.createtable(state, 0, cfg.nrec);
    out_slots = {.backing = api.gettop(state), .blacklist = cfg.blacklist_idx};
    return bind_primitive_list(api, state, out_slots, list);
}

bool push_v2engine_ai_proxy(const BridgeState& st, LuaState* state, int blacklist_idx) {
    BindSlots slots{};
    const ProxyBackingSpec cfg{.nrec = static_cast<int>(kAiPrimitives.size()), .blacklist_idx = blacklist_idx};
    if (!init_proxy_backing(st.api, state, cfg, kAiPrimitives, slots)) {
        return false;
    }
    return wrap_readonly_proxy(st.api, state, slots, "V2Engine.AI");
}

bool push_v2engine_proxy(const BridgeState& st, LuaState* state, int blacklist_idx) {
    const int nrec = static_cast<int>(kPrimitives.size() + (has_carryover(st) ? kCarryoverPrimitives.size() : 0U) + 1U);
    BindSlots slots{};
    if (!init_proxy_backing(st.api, state, {.nrec = nrec, .blacklist_idx = blacklist_idx}, kPrimitives, slots)) {
        return false;
    }
    if (has_carryover(st) && !bind_primitive_list(st.api, state, slots, kCarryoverPrimitives)) {
        return false;
    }
    if (!push_v2engine_ai_proxy(st, state, blacklist_idx)) {
        return false;
    }
    st.api.setfield(state, slots.backing, "AI");
    return wrap_readonly_proxy(st.api, state, slots, "V2Engine");
}

bool push_tgwv2_graphics_proxy(const BridgeState& st, LuaState* state, int blacklist_idx) {
    BindSlots slots{};
    const ProxyBackingSpec cfg{.nrec = static_cast<int>(kGraphicsPrimitives.size()), .blacklist_idx = blacklist_idx};
    if (!init_proxy_backing(st.api, state, cfg, kGraphicsPrimitives, slots)) {
        return false;
    }
    return wrap_readonly_proxy(st.api, state, slots, "TGWV2.Graphics");
}

bool push_tgwv2_remains_proxy(const BridgeState& st, LuaState* state, int blacklist_idx) {
    BindSlots slots{};
    const ProxyBackingSpec cfg{.nrec = static_cast<int>(kRemainsPrimitives.size()), .blacklist_idx = blacklist_idx};
    if (!init_proxy_backing(st.api, state, cfg, kRemainsPrimitives, slots)) {
        return false;
    }
    return wrap_readonly_proxy(st.api, state, slots, "TGWV2.Remains");
}

bool push_tgwv2_store_proxy(const BridgeState& st, LuaState* state, int blacklist_idx) {
    const int nrec = static_cast<int>(kStorePrimitives.size()) + (is_client_only(st) ? 2 : 0);
    BindSlots slots{};
    if (!init_proxy_backing(st.api, state, {.nrec = nrec, .blacklist_idx = blacklist_idx}, kStorePrimitives, slots)) {
        return false;
    }
    if (is_client_only(st)) {
        if (!push_tgwv2_graphics_proxy(st, state, blacklist_idx)) {
            return false;
        }
        st.api.setfield(state, slots.backing, "Graphics");
        if (!push_tgwv2_remains_proxy(st, state, blacklist_idx)) {
            return false;
        }
        st.api.setfield(state, slots.backing, "Remains");
    }
    return wrap_readonly_proxy(st.api, state, slots, "TGWV2");
}

struct SandboxSlots {
    bool ok = false;
    int sandbox_idx = 0;
    int orig_setup_idx = 0;
};

SandboxSlots require_sandbox_table(const LuaApi& api, LuaState* state) {
    api.getfield(state, kLuaGlobalsIndex, "PG_Require");
    if (api.type(state, -1) != kLuaTFunction) {
        return {};
    }
    api.pushstring(state, "Utils.Sandbox");
    if (api.pcall(state, 1, 1, 0) != kLuaOk || api.type(state, -1) != kLuaTTable) {
        return {};
    }
    api.getfield(state, -1, "Sandbox");
    if (api.type(state, -1) != kLuaTTable) {
        return {};
    }
    const int sandbox_idx = api.gettop(state);
    api.getfield(state, sandbox_idx, "setup_custom_globals");
    if (api.type(state, -1) != kLuaTFunction) {
        return {};
    }
    return {.ok = true, .sandbox_idx = sandbox_idx, .orig_setup_idx = api.gettop(state)};
}

bool build_and_bind_sandbox(const BridgeState& st, LuaState* state, SandboxSlots slots, int blacklist_idx) {
    const LuaApi& api = st.api;
    const bool expose_v2 = !is_client_only(st);
    const bool expose_tgwv2 = has_workshop_bridge(st);
    api.createtable(state, 0, 1);
    api.createtable(state, 0, (expose_v2 ? 1 : 0) + (expose_tgwv2 ? 1 : 0));
    if (expose_v2) {
        if (!push_v2engine_proxy(st, state, blacklist_idx)) {
            return false;
        }
        api.setfield(state, -2, "V2Engine");
    }
    if (expose_tgwv2) {
        if (!push_tgwv2_store_proxy(st, state, blacklist_idx)) {
            return false;
        }
        api.setfield(state, -2, "TGWV2");
    }
    api.setfield(state, -2, "__index");
    const int env_mt_idx = api.gettop(state);
    api.pushvalue(state, slots.orig_setup_idx);
    api.pushvalue(state, env_mt_idx);
    api.pushcclosure(state, &v2_sandbox_setup_wrapper, 2);
    if (!blacklist_top_fn(api, state, blacklist_idx, api.gettop(state))) {
        return false;
    }
    api.setfield(state, slots.sandbox_idx, "setup_custom_globals");
    return true;
}

void install_sandbox_hook(const BridgeState& st, LuaState* state) {
    if (state == nullptr) {
        return;
    }
    const VmReserve res = reserve_vm_slot(state);
    if (res == VmReserve::kAlreadyWrapped) {
        return;
    }
    if (res == VmReserve::kTableFull) {
        emit_utc_event("event=bridge_attach_skip reason=vm_table_full");
        return;
    }
    const LuaApi& api = st.api;
    const StackGuard guard(api, state);
    if (api.checkstack(state, 20) == 0) {
        release_vm_slot(state);
        return;
    }
    const SandboxSlots slots = require_sandbox_table(api, state);
    if (!slots.ok) {
        release_vm_slot(state);
        emit_utc_event("event=bridge_attach_skip reason=sandbox_missing");
        return;
    }
    const int blacklist_idx = push_blacklist_fn(api, state);
    if (blacklist_idx == 0) {
        release_vm_slot(state);
        emit_utc_event("event=bridge_attach_skip reason=blacklist_missing");
        return;
    }
    if (!build_and_bind_sandbox(st, state, slots, blacklist_idx)) {
        release_vm_slot(state);
        emit_utc_event("event=bridge_attach_skip reason=blacklist_failed");
        return;
    }
    const DWORD vm_id = finalize_vm_slot(state);
    std::array<char, 128> body{};
    const int n =
        is_client_only(st)
            ? _snprintf(body.data(), body.size(), "event=bridge_attach vm=%lu mode=client_tgwv2 tgwv2=%u blacklist=1",
                        vm_id, has_workshop_bridge(st) ? 1U : 0U)
            : _snprintf(body.data(), body.size(), "event=bridge_attach vm=%lu mode=sandbox_metatable blacklist=1",
                        vm_id);
    if (n > 0 && static_cast<std::size_t>(n) < body.size()) {
        emit_utc_event({body.data(), static_cast<std::size_t>(n)});
    }
}

LuaState* extract_lua_state(const BridgeSpec& spec, const void* managed_state) {
    if (managed_state == nullptr || !readable_range(managed_state, spec.off_managed_script + sizeof(std::uintptr_t))) {
        return nullptr;
    }
    const auto* managed_bytes = static_cast<const unsigned char*>(managed_state);
    std::uintptr_t script_addr = 0;
    std::memcpy(&script_addr, managed_bytes + spec.off_managed_script, sizeof(script_addr));
    const void* script_ptr = nullptr;
    std::memcpy(static_cast<void*>(&script_ptr), &script_addr, sizeof(std::uintptr_t));
    if (script_ptr == nullptr || !readable_range(script_ptr, spec.off_script_state + sizeof(std::uintptr_t))) {
        return nullptr;
    }
    const auto* script_bytes = static_cast<const unsigned char*>(script_ptr);
    std::uintptr_t lua_addr = 0;
    std::memcpy(&lua_addr, script_bytes + spec.off_script_state, sizeof(lua_addr));
    LuaState* lua_state = nullptr;
    std::memcpy(static_cast<void*>(&lua_state), &lua_addr, sizeof(std::uintptr_t));
    if (lua_state == nullptr || !readable_range(lua_state, 64U)) {
        return nullptr;
    }
    return lua_state;
}

bool is_init_sandbox_name(const char* func_name) {
    if (func_name == nullptr || func_name[0] != 'P' || func_name[1] != 'G' || func_name[2] != '_' ||
        func_name[3] != 'I') {
        return false;
    }
    return std::strcmp(func_name, "PG_Initialize_Sandbox") == 0;
}

bool is_init_ai_name(const char* func_name) {
    if (func_name == nullptr || func_name[0] != 'I' || func_name[1] != 'n') {
        return false;
    }
    return std::strcmp(func_name, "InitializeAI") == 0;
}

bool ai_firewall_active(const BridgeState& st) {
    return has_ai_hooks(st) && st.host.ai_ext->has_active_firewall != nullptr && st.host.ai_ext->has_active_firewall();
}

const LuaState* enter_call_global_hooks(const BridgeState& st, const void* managed_state, const char* func_name,
                                        bool& entered_ai) {
    entered_ai = false;
    if (!st.armed.load(std::memory_order_acquire)) {
        return nullptr;
    }
    const bool fw_active = ai_firewall_active(st);
    const bool init_sandbox = is_init_sandbox_name(func_name);
    const bool init_ai = has_ai_hooks(st) && is_init_ai_name(func_name);
    if (!fw_active && !init_sandbox && !init_ai) {
        return nullptr;
    }
    LuaState* lua_state = extract_lua_state(st.spec, managed_state);
    if (lua_state == nullptr) {
        return nullptr;
    }
    if (init_sandbox) {
        install_sandbox_hook(st, lua_state);
    }
    if (init_ai) {
        mark_vm_as_ai(lua_state);
    }
    if ((fw_active || init_ai) && st.host.ai_ext->on_lua_call_enter != nullptr) {
        st.host.ai_ext->on_lua_call_enter(lua_state, !is_vm_ai(lua_state));
        entered_ai = true;
    }
    return lua_state;
}

void __fastcall detour_call_global(void* managed_state, const char* func_name, void* args_refptr) {
    const BridgeState& st = bridge_state();
    bool entered_ai = false;
    const LuaState* lua_state = enter_call_global_hooks(st, managed_state, func_name, entered_ai);
    if (st.orig_call_global != nullptr) {
        auto* orig = reinterpret_cast<CallGlobalFn>(st.orig_call_global);
        orig(managed_state, func_name, args_refptr);
    }
    if (!has_ai_hooks(st) || st.host.ai_ext->on_lua_call_exit == nullptr) {
        return;
    }
    if (entered_ai) {
        st.host.ai_ext->on_lua_call_exit(lua_state, true);
    } else if (ai_firewall_active(st)) {
        st.host.ai_ext->on_lua_call_exit(extract_lua_state(st.spec, managed_state), false);
    }
}

void notify_all_vms_closed(const BridgeState& st) {
    if (has_carryover(st) && st.host.ext->on_all_vms_closed != nullptr) {
        st.host.ext->on_all_vms_closed();
    }
    if (has_ai_hooks(st) && st.host.ai_ext->on_all_vms_closed != nullptr) {
        st.host.ai_ext->on_all_vms_closed();
    }
}

void handle_vm_detach(BridgeState& st, LuaState* state) {
    LuaState* expected = state;
    static_cast<void>(st.before_cache_vm.compare_exchange_strong(expected, nullptr, std::memory_order_acq_rel));
    if (has_ai_hooks(st) && st.host.ai_ext->on_vm_closed != nullptr) {
        st.host.ai_ext->on_vm_closed(state);
    }
    const DetachInfo info = unregister_vm(state);
    if (!info.found) {
        return;
    }
    std::array<char, 128> body{};
    const int n = _snprintf(body.data(), body.size(), "event=bridge_detach vm=%lu calls=%lu", info.id, info.calls);
    if (n > 0 && static_cast<std::size_t>(n) < body.size()) {
        emit_utc_event({body.data(), static_cast<std::size_t>(n)});
    }
    if (info.remaining == 0UL) {
        notify_all_vms_closed(st);
    }
}

void __cdecl detour_lua_close(LuaState* state) {
    BridgeState& st = bridge_state();
    if (state != nullptr) {
        handle_vm_detach(st, state);
    }
    if (st.orig_lua_close != nullptr) {
        auto* orig = reinterpret_cast<LuaCloseFn>(st.orig_lua_close);
        orig(state);
    }
}

bool match_code_bytes(const unsigned char* base, DWORD image_size, unsigned long rva, const unsigned char* bytes,
                      unsigned long len) {
    if (base == nullptr || rva >= image_size || len > image_size - rva) {
        return false;
    }
    const unsigned char* addr = base + rva;
    return executable_addr(addr) && readable_range(addr, len) && std::memcmp(addr, bytes, len) == 0;
}

template <typename Fn> Fn resolve_api(const unsigned char* base, const BridgeSpec& spec, ApiId id) {
    const auto idx = static_cast<std::size_t>(id);
    const unsigned char* addr = base + spec.apis[idx].rva;
    Fn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&addr), sizeof(fn));
    return fn;
}

bool verify_and_bind_lua_api(const unsigned char* base, DWORD image_size, const BridgeSpec& spec, LuaApi& out) {
    for (const auto& entry : spec.apis) {
        if (!match_code_bytes(base, image_size, entry.rva, entry.prologue.data(), entry.prologue_len)) {
            return false;
        }
    }
    out.gettop = resolve_api<decltype(out.gettop)>(base, spec, ApiId::kGettop);
    out.settop = resolve_api<decltype(out.settop)>(base, spec, ApiId::kSettop);
    out.pushvalue = resolve_api<decltype(out.pushvalue)>(base, spec, ApiId::kPushvalue);
    out.remove = resolve_api<decltype(out.remove)>(base, spec, ApiId::kRemove);
    out.checkstack = resolve_api<decltype(out.checkstack)>(base, spec, ApiId::kCheckstack);
    out.type = resolve_api<decltype(out.type)>(base, spec, ApiId::kType);
    out.toboolean = resolve_api<decltype(out.toboolean)>(base, spec, ApiId::kToboolean);
    out.tointeger = resolve_api<decltype(out.tointeger)>(base, spec, ApiId::kTointeger);
    out.tonumber = resolve_api<decltype(out.tonumber)>(base, spec, ApiId::kTonumber);
    out.tolstring = resolve_api<decltype(out.tolstring)>(base, spec, ApiId::kTolstring);
    out.pushnil = resolve_api<decltype(out.pushnil)>(base, spec, ApiId::kPushnil);
    out.pushboolean = resolve_api<decltype(out.pushboolean)>(base, spec, ApiId::kPushboolean);
    out.pushinteger = resolve_api<decltype(out.pushinteger)>(base, spec, ApiId::kPushinteger);
    out.pushnumber = resolve_api<decltype(out.pushnumber)>(base, spec, ApiId::kPushnumber);
    out.pushlstring = resolve_api<decltype(out.pushlstring)>(base, spec, ApiId::kPushlstring);
    out.pushstring = resolve_api<decltype(out.pushstring)>(base, spec, ApiId::kPushstring);
    out.pushcclosure = resolve_api<decltype(out.pushcclosure)>(base, spec, ApiId::kPushcclosure);
    out.pushlightuserdata = resolve_api<decltype(out.pushlightuserdata)>(base, spec, ApiId::kPushlightuserdata);
    out.createtable = resolve_api<decltype(out.createtable)>(base, spec, ApiId::kCreatetable);
    out.getfield = resolve_api<decltype(out.getfield)>(base, spec, ApiId::kGetfield);
    out.setfield = resolve_api<decltype(out.setfield)>(base, spec, ApiId::kSetfield);
    out.rawgeti = resolve_api<decltype(out.rawgeti)>(base, spec, ApiId::kRawgeti);
    out.rawseti = resolve_api<decltype(out.rawseti)>(base, spec, ApiId::kRawseti);
    out.getmetatable = resolve_api<decltype(out.getmetatable)>(base, spec, ApiId::kGetmetatable);
    out.setmetatable = resolve_api<decltype(out.setmetatable)>(base, spec, ApiId::kSetmetatable);
    out.pcall = resolve_api<decltype(out.pcall)>(base, spec, ApiId::kPcall);
    out.next = resolve_api<decltype(out.next)>(base, spec, ApiId::kNext);
    out.objlen = resolve_api<decltype(out.objlen)>(base, spec, ApiId::kObjlen);
    return true;
}

bool valid_bridge_host(const ObserveHost* host, const BridgeSpec* layout) {
    return layout != nullptr && valid_observe_host(host, layout->image_size);
}

bool verify_hook_prologues(const ObserveHost& host, const BridgeSpec& spec) {
    return match_code_bytes(host.image_base, host.image_size, spec.call_global.rva, spec.call_global.prologue.data(),
                            spec.call_global.prologue_len) &&
           match_code_bytes(host.image_base, host.image_size, spec.lua_close.rva, spec.lua_close.prologue.data(),
                            spec.lua_close.prologue_len);
}

HookInstallResult install_one_hook(const ObserveHost& host, const HookSpec& spec, void* detour, void** tramp_out) {
    const HookRequest req{
        .rva = spec.rva,
        .patch_len = spec.patch_len,
        .prologue_len = spec.prologue_len,
        .prologue = spec.prologue.data(),
        .detour = detour,
        .trampoline_out = tramp_out,
    };
    return host.install_hook(&req);
}

void set_hook_err(HookErr* hook_err, HookErr err) {
    if (hook_err != nullptr) {
        *hook_err = err;
    }
}

HookErr install_bridge_hooks(const ObserveHost& host, const BridgeSpec& layout, BridgeState& st) {
    const HookInstallResult r1 =
        install_one_hook(host, layout.call_global, reinterpret_cast<void*>(&detour_call_global), &st.orig_call_global);
    if (r1.ok == 0UL || st.orig_call_global == nullptr) {
        return r1.error;
    }
    const HookInstallResult r2 =
        install_one_hook(host, layout.lua_close, reinterpret_cast<void*>(&detour_lua_close), &st.orig_lua_close);
    if (r2.ok == 0UL || st.orig_lua_close == nullptr) {
        return r2.error;
    }
    return HookErr::kNone;
}

} // namespace

DWORD arm_bridge(const ObserveHost* host, const BridgeSpec* layout, HookErr* hook_err) {
    set_hook_err(hook_err, HookErr::kBounds);
    BridgeState& st = bridge_state();
    if (st.armed.load(std::memory_order_acquire) || !valid_bridge_host(host, layout)) {
        return 0UL;
    }
    LuaApi bound_api{};
    if (!verify_and_bind_lua_api(host->image_base, host->image_size, *layout, bound_api)) {
        set_hook_err(hook_err, HookErr::kApiPrologue);
        return 0UL;
    }
    if (!verify_hook_prologues(*host, *layout)) {
        set_hook_err(hook_err, HookErr::kPrologueMismatch);
        return 0UL;
    }
    st.host = *host;
    if (st.host.client_only) {
        st.host.ext = nullptr;
    }
    st.spec = *layout;
    st.api = bound_api;
    st.before_cache_vm.store(nullptr, std::memory_order_release);
    if (has_carryover(st) && st.host.ext->set_before_cache_notify != nullptr) {
        st.host.ext->set_before_cache_notify(&on_before_cache_notify);
    }
    const HookErr err = install_bridge_hooks(*host, *layout, st);
    if (err != HookErr::kNone) {
        if (has_carryover(st) && st.host.ext->set_before_cache_notify != nullptr) {
            st.host.ext->set_before_cache_notify(nullptr);
        }
        set_hook_err(hook_err, err);
        return 0UL;
    }
    st.armed.store(true, std::memory_order_release);
    set_hook_err(hook_err, HookErr::kNone);
    return 2UL;
}

} // namespace tgwv2
