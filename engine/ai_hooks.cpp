#include <windows.h>

#include <array>
#include <atomic>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "ai_hooks_spec.hpp"
#include "step.hpp"

namespace tgwv2 {
namespace {

using ai_hooks_spec::AddrId;
using ai_hooks_spec::AiHooksSpec;
using ai_hooks_spec::HelperId;
using ai_hooks_spec::HookId;
using ai_hooks_spec::OffId;
using bridge_spec::ApiSpec;
using bridge_spec::HookSpec;

constexpr std::size_t kMaxFirewallPlayers = 16U;
constexpr std::size_t kMaxThreadCtx = 16U;
constexpr std::size_t kMaxStanceUnits = 256U;
constexpr std::size_t kMaxRttiHops = 16U;
constexpr unsigned kDeletePendingBit = 59U;
constexpr float kMaxCoordAbs = 1000000.0F;
constexpr float kReturnFireHpEpsilon = 0.01F;
constexpr const char* kStateInBrush = "IsInBrush";
constexpr const char* kStateStealth = "Stealth";
constexpr const char* kStateRevealed = "IsRevealed";
constexpr const char* kStateHoldFire = "TemporaryHoldFireAutonomous";

struct Point2D {
    float x = 0.0F;
    float y = 0.0F;
};

struct ObjectRefInner {
    std::uintptr_t reserved = 0;
    void* object = nullptr;
};

struct ObjectRefHandle {
    const ObjectRefInner* inner = nullptr;
};

// Engine helper signatures verified against build 17044257.
using GetCurrentInstanceFn = void*(__fastcall*)();
using FindObjectByIdFn = void*(__fastcall*)(void* obj_mgr, std::uint32_t obj_id);
using GetCompByTypeIdFn = void*(__fastcall*)(void* game_obj, std::uint16_t comp_type_id);
using CanSeePosFn = bool(__fastcall*)(void* inst, void* player, const Point2D* pos, bool include_alt);
using ObjectStateFn = bool(__fastcall*)(const ObjectRefHandle* obj_ref, const char* state_name);
using SetAiEnabledFn = void(__fastcall*)(void* ai_player, bool enabled);
using NoArgVCallFn = void*(__fastcall*)(void* self);

// Hooked LuaAPI order / ability / structure / reinforcement / stance signatures.
using OrderObjectFn = void(__fastcall*)(void* obj_ref, void* lua_order);
using OrderGarrisonFn = void(__fastcall*)(void* company_ref, void* trench_ref);
using OrderUngarrisonFn = void(__fastcall*)(void* company_ref);
using OrderTargetObjFn = void(__fastcall*)(void* company_ref, const char* order_type, void* target_ref);
using OrderTargetPosFn = void(__fastcall*)(void* company_ref, const char* order_type, float x, float y);
using OrderNoTargetFn = void(__fastcall*)(void* company_ref, const char* order_type);
using SetFormationFn = void(__fastcall*)(void* company_ref, const char* formation_type);
using RetreatCompanyFn = void(__fastcall*)(void* company_ref);
using AbilityTargetObjFn = bool(__fastcall*)(void* obj_ref, const char* item_name, void* target_ref);
using AbilityTargetPosFn = bool(__fastcall*)(void* obj_ref, const char* item_name, float x, float y, float facing);
using AbilityNoTargetFn = bool(__fastcall*)(void* obj_ref, const char* item_name);
using AbilityLeadTargetFn = bool(__fastcall*)(void* obj_ref, const char* item_name, void* target_ref, float lead_sec,
                                              float facing_off);
using CreateStructureFn = void*(__fastcall*)(void* player_ref, const char* type_name, float x, float y, float facing,
                                             bool add_pop, bool from_persist);
using CallReinforcementFn = void*(__fastcall*)(void* player_ref, const char* type_name, float x, float y,
                                               void* target_obj, void* out_reason);
using PrebattleArtyFn = void(__fastcall*)(void* player_ref, float days);
using StrategicEventFn = bool(__fastcall*)(const char* event_name);
using AutoAcquireFn = void(__fastcall*)(void* comp, unsigned char* out_acquired);

class SrwExclusiveGuard {
  public:
    explicit SrwExclusiveGuard(SRWLOCK& lock) : lock_(&lock) {
        AcquireSRWLockExclusive(lock_);
    }
    ~SrwExclusiveGuard() {
        ReleaseSRWLockExclusive(lock_);
    }
    SrwExclusiveGuard(const SrwExclusiveGuard&) = delete;
    SrwExclusiveGuard& operator=(const SrwExclusiveGuard&) = delete;
    SrwExclusiveGuard(SrwExclusiveGuard&&) = delete;
    SrwExclusiveGuard& operator=(SrwExclusiveGuard&&) = delete;

  private:
    SRWLOCK* lock_;
};

class SrwSharedGuard {
  public:
    explicit SrwSharedGuard(SRWLOCK& lock) : lock_(&lock) {
        AcquireSRWLockShared(lock_);
    }
    ~SrwSharedGuard() {
        ReleaseSRWLockShared(lock_);
    }
    SrwSharedGuard(const SrwSharedGuard&) = delete;
    SrwSharedGuard& operator=(const SrwSharedGuard&) = delete;
    SrwSharedGuard(SrwSharedGuard&&) = delete;
    SrwSharedGuard& operator=(SrwSharedGuard&&) = delete;

  private:
    SRWLOCK* lock_;
};

struct FirewallSlot {
    bool used = false;
    DWORD player_id = 0;
    AiFirewallMode mode = AiFirewallMode::kOff;
    void* owner_vm = nullptr;
    std::uint64_t lua_commander = 0;
    std::uint64_t lua_stock = 0;
    std::uint64_t cpp_ai = 0;
    std::uint64_t map_script = 0;
    std::uint64_t human = 0;
    std::uint64_t blocked = 0;
    bool logged_block = false;
};

struct ThreadCallSlot {
    bool used = false;
    DWORD tid = 0;
    void* vm = nullptr;
    DWORD lua_depth = 0;
    bool is_map_script = false;
    DWORD cmd_player_id = 0;
    DWORD cmd_depth = 0;
};

struct StanceSlot {
    bool used = false;
    DWORD obj_id = 0;
    AiUnitStance stance = AiUnitStance::kFireAtWill;
    bool disable_cpp_micro = false;
    bool added_hold_state = false;
    bool has_hp_baseline = false;
    float baseline_hp = 0.0F;
    bool return_fire_triggered = false;
};

struct ResolvedHelpers {
    GetCurrentInstanceFn get_current_instance = nullptr;
    GetCompByTypeIdFn get_comp_by_type_id = nullptr;
    ObjectStateFn is_object_in_state = nullptr;
    ObjectStateFn add_object_state = nullptr;
    ObjectStateFn remove_object_state = nullptr;
    SetAiEnabledFn set_ai_player_enabled = nullptr;
};

struct AiHooksState {
    SRWLOCK lock = SRWLOCK_INIT;
    ObserveHost host{};
    AiHooksSpec spec{};
    ResolvedHelpers fn{};
    std::array<void*, ai_hooks_spec::kHookCount> orig{};
    std::atomic<bool> armed{false};
    std::array<FirewallSlot, kMaxFirewallPlayers> firewalls{};
    std::array<ThreadCallSlot, kMaxThreadCtx> threads{};
    std::array<AiSideScriptRule, kMaxAiSideScriptRules> side_rules{};
    DWORD side_rule_count = 0;
    std::array<StanceSlot, kMaxStanceUnits> stances{};
};

AiHooksState& ai_state() {
    static AiHooksState state{};
    return state;
}

unsigned long spec_addr(const AiHooksSpec& sp, AddrId id) {
    return sp.addrs[static_cast<std::size_t>(id)];
}

unsigned long spec_off(const AiHooksSpec& sp, OffId id) {
    return sp.offsets[static_cast<std::size_t>(id)];
}

void* orig_ptr(const AiHooksState& st, HookId id) {
    return st.orig[static_cast<std::size_t>(id)];
}

template <typename Fn> Fn resolve_fn(const unsigned char* base, const ApiSpec& api) {
    Fn fn = nullptr;
    const auto addr = reinterpret_cast<std::uintptr_t>(base) + api.rva;
    std::memcpy(static_cast<void*>(&fn), &addr, sizeof(fn));
    return fn;
}

template <typename Fn> Fn trampoline_as(void* ptr) {
    Fn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), &ptr, sizeof(fn));
    return fn;
}

bool read_ptr(const void* base, std::size_t off, void*& out) {
    out = nullptr;
    if (base == nullptr) {
        return false;
    }
    const auto* addr = static_cast<const unsigned char*>(base) + off;
    if (!readable_range(addr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(out));
    return true;
}

bool read_u32(const void* base, std::size_t off, std::uint32_t& out) {
    out = 0U;
    if (base == nullptr) {
        return false;
    }
    const auto* addr = static_cast<const unsigned char*>(base) + off;
    if (!readable_range(addr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(out));
    return true;
}

bool read_u64(const void* base, std::size_t off, std::uint64_t& out) {
    out = 0ULL;
    if (base == nullptr) {
        return false;
    }
    const auto* addr = static_cast<const unsigned char*>(base) + off;
    if (!readable_range(addr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(out));
    return true;
}

bool read_u8(const void* base, std::size_t off, std::uint8_t& out) {
    out = 0U;
    if (base == nullptr) {
        return false;
    }
    const auto* addr = static_cast<const unsigned char*>(base) + off;
    if (!readable_range(addr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(out));
    return true;
}

bool read_f32(const void* base, std::size_t off, float& out) {
    out = 0.0F;
    if (base == nullptr) {
        return false;
    }
    const auto* addr = static_cast<const unsigned char*>(base) + off;
    if (!readable_range(addr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(out));
    return true;
}

bool read_comp_type_id(const AiHooksState& st, AddrId id, std::uint16_t& out_id) {
    out_id = 0xFFFFU;
    const unsigned long rva = spec_addr(st.spec, id);
    if (st.host.image_base == nullptr || rva >= st.host.image_size) {
        return false;
    }
    void* type_ptr = nullptr;
    if (!read_ptr(st.host.image_base, rva, type_ptr) || type_ptr == nullptr ||
        !readable_range(type_ptr, sizeof(std::uint16_t))) {
        return false;
    }
    std::memcpy(&out_id, type_ptr, sizeof(out_id));
    return out_id != 0xFFFFU;
}

bool call_noarg_vslot(void* obj, std::size_t vslot_off, void*& out) {
    out = nullptr;
    void* vtable = nullptr;
    void* slot_fn = nullptr;
    if (!read_ptr(obj, 0U, vtable) || vtable == nullptr || !read_ptr(vtable, vslot_off, slot_fn) ||
        !executable_addr(slot_fn)) {
        return false;
    }
    out = trampoline_as<NoArgVCallFn>(slot_fn)(obj);
    return true;
}

bool matches_rtti(const AiHooksState& st, void* obj, AddrId rtti_id) {
    if (obj == nullptr || st.host.image_base == nullptr) {
        return false;
    }
    void* node = nullptr;
    if (!call_noarg_vslot(obj, 0x10U, node) || node == nullptr) {
        return false;
    }
    const auto expected = reinterpret_cast<std::uintptr_t>(st.host.image_base + spec_addr(st.spec, rtti_id));
    for (std::size_t hop = 0; hop < kMaxRttiHops && node != nullptr; ++hop) {
        if (reinterpret_cast<std::uintptr_t>(node) == expected) {
            return true;
        }
        void* next = nullptr;
        if (!read_ptr(node, 8U, next)) {
            return false;
        }
        node = next;
    }
    return false;
}

bool is_delete_pending(const AiHooksState& st, void* obj) {
    std::uint64_t flags = 0ULL;
    if (!read_u64(obj, spec_off(st.spec, OffId::kGoFlags), flags)) {
        return true;
    }
    return ((flags >> kDeletePendingBit) & 1ULL) != 0ULL;
}

void* unwrap_object_ref(void* ref_ptr) {
    void* inner = nullptr;
    void* obj = nullptr;
    if (!read_ptr(ref_ptr, 0U, inner) || inner == nullptr || !read_ptr(inner, 8U, obj)) {
        return nullptr;
    }
    return obj;
}

void* find_object_by_id(const AiHooksState& st, void* inst, DWORD obj_id) {
    if (inst == nullptr || obj_id == 0UL) {
        return nullptr;
    }
    void* obj_mgr = nullptr;
    void* mgr_vt = nullptr;
    void* find_fn = nullptr;
    if (!read_ptr(inst, spec_off(st.spec, OffId::kInstObjMgr), obj_mgr) || obj_mgr == nullptr ||
        !read_ptr(obj_mgr, 0U, mgr_vt) || mgr_vt == nullptr ||
        !read_ptr(mgr_vt, spec_off(st.spec, OffId::kObjMgrFindVslot), find_fn) || !executable_addr(find_fn)) {
        return nullptr;
    }
    return trampoline_as<FindObjectByIdFn>(find_fn)(obj_mgr, obj_id);
}

void* resolve_owner_player(const AiHooksState& st, void* obj) {
    if (obj == nullptr) {
        return nullptr;
    }
    if (matches_rtti(st, obj, AddrId::kRttiPlayer)) {
        return obj;
    }
    void* owner = nullptr;
    if (!call_noarg_vslot(obj, spec_off(st.spec, OffId::kGoGetOwnerVslot), owner) || owner == nullptr) {
        return nullptr;
    }
    return matches_rtti(st, owner, AddrId::kRttiPlayer) ? owner : nullptr;
}

bool call_object_state_fn(ObjectStateFn fn, void* obj, const char* state_name) {
    if (fn == nullptr || obj == nullptr || state_name == nullptr) {
        return false;
    }
    const ObjectRefInner inner{.reserved = 0U, .object = obj};
    const ObjectRefHandle handle{.inner = &inner};
    return fn(&handle, state_name);
}

bool read_object_hp(const AiHooksState& st, void* obj, float& out_hp) {
    out_hp = 0.0F;
    if (obj == nullptr || st.fn.get_comp_by_type_id == nullptr) {
        return false;
    }
    std::uint16_t comp_id = 0xFFFFU;
    if (!read_comp_type_id(st, AddrId::kCompIdDamageable, comp_id)) {
        return false;
    }
    void* dmg_comp = st.fn.get_comp_by_type_id(obj, comp_id);
    if (dmg_comp == nullptr) {
        return false;
    }
    float hp = 0.0F;
    if (!read_f32(dmg_comp, spec_off(st.spec, OffId::kDmgCurHp), hp) || !std::isfinite(hp)) {
        return false;
    }
    out_hp = hp;
    return true;
}

bool read_object_pos(const AiHooksState& st, void* obj, Point2D& out_pos) {
    out_pos = {};
    if (obj == nullptr || st.fn.get_comp_by_type_id == nullptr) {
        return false;
    }
    std::uint16_t comp_id = 0xFFFFU;
    if (!read_comp_type_id(st, AddrId::kCompIdPosition, comp_id)) {
        return false;
    }
    void* pos_comp = st.fn.get_comp_by_type_id(obj, comp_id);
    if (pos_comp == nullptr) {
        return false;
    }
    float x = 0.0F;
    float y = 0.0F;
    if (!read_f32(pos_comp, spec_off(st.spec, OffId::kPosX), x) ||
        !read_f32(pos_comp, spec_off(st.spec, OffId::kPosY), y) || !std::isfinite(x) || !std::isfinite(y)) {
        return false;
    }
    out_pos = {.x = x, .y = y};
    return true;
}

bool call_can_see_position(const AiHooksState& st, void* inst, void* player, const Point2D& pos, bool& out_vis) {
    out_vis = false;
    void* inst_vt = nullptr;
    void* slot_fn = nullptr;
    if (!read_ptr(inst, 0U, inst_vt) || inst_vt == nullptr ||
        !read_ptr(inst_vt, spec_off(st.spec, OffId::kInstCanSeePosVslot), slot_fn) || !executable_addr(slot_fn)) {
        return false;
    }
    out_vis = trampoline_as<CanSeePosFn>(slot_fn)(inst, player, &pos, false);
    return true;
}

int find_firewall_locked(const AiHooksState& st, DWORD player_id) {
    for (std::size_t i = 0; i < st.firewalls.size(); ++i) {
        if (st.firewalls[i].used && st.firewalls[i].player_id == player_id) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_firewall_by_vm_locked(const AiHooksState& st, void* vm) {
    if (vm == nullptr) {
        return -1;
    }
    for (std::size_t i = 0; i < st.firewalls.size(); ++i) {
        if (st.firewalls[i].used && st.firewalls[i].owner_vm == vm) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_thread_locked(const AiHooksState& st, DWORD tid) {
    for (std::size_t i = 0; i < st.threads.size(); ++i) {
        if (st.threads[i].used && st.threads[i].tid == tid) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

int get_or_alloc_thread_locked(AiHooksState& st, DWORD tid) {
    const int idx = find_thread_locked(st, tid);
    if (idx >= 0) {
        return idx;
    }
    for (std::size_t i = 0; i < st.threads.size(); ++i) {
        if (!st.threads[i].used) {
            st.threads[i] = {.used = true, .tid = tid};
            return static_cast<int>(i);
        }
    }
    return -1;
}

int find_stance_locked(const AiHooksState& st, DWORD obj_id) {
    for (std::size_t i = 0; i < st.stances.size(); ++i) {
        if (st.stances[i].used && st.stances[i].obj_id == obj_id) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

enum class OrderSource : std::uint8_t {
    kLuaCommander = 0,
    kLuaStock = 1,
    kCppAi = 2,
    kMapScript = 3,
    kHuman = 4,
};

const char* source_name(OrderSource src) {
    switch (src) {
    case OrderSource::kLuaCommander:
        return "lua_commander";
    case OrderSource::kLuaStock:
        return "lua_stock";
    case OrderSource::kCppAi:
        return "cpp_ai";
    case OrderSource::kMapScript:
        return "map_script";
    case OrderSource::kHuman:
        return "human";
    }
    return "unknown";
}

// Returns true if the order is ALLOWED to proceed, false if BLOCKED by the firewall.
bool check_firewall_for_player(AiHooksState& st, DWORD player_id, bool is_human_player, const char* tag) {
    if (!st.armed.load(std::memory_order_acquire) || player_id == 0UL) {
        return true;
    }
    const DWORD tid = GetCurrentThreadId();
    bool allow = true;
    bool log_now = false;
    OrderSource src = OrderSource::kCppAi;
    AiFirewallMode mode = AiFirewallMode::kOff;
    {
        SrwExclusiveGuard guard(st.lock);
        const int fidx = find_firewall_locked(st, player_id);
        if (fidx < 0 || st.firewalls[static_cast<std::size_t>(fidx)].mode == AiFirewallMode::kOff) {
            return true;
        }
        FirewallSlot& slot = st.firewalls[static_cast<std::size_t>(fidx)];
        mode = slot.mode;
        const int tidx = find_thread_locked(st, tid);
        const bool in_lua = tidx >= 0 && st.threads[static_cast<std::size_t>(tidx)].lua_depth > 0UL;
        const bool in_cmd = tidx >= 0 && st.threads[static_cast<std::size_t>(tidx)].cmd_depth > 0UL &&
                            st.threads[static_cast<std::size_t>(tidx)].cmd_player_id == player_id;
        if (in_cmd) {
            src = OrderSource::kLuaCommander;
            slot.lua_commander += 1ULL;
        } else if (in_lua) {
            if (st.threads[static_cast<std::size_t>(tidx)].is_map_script) {
                src = OrderSource::kMapScript;
                slot.map_script += 1ULL;
            } else {
                src = OrderSource::kLuaStock;
                slot.lua_stock += 1ULL;
            }
        } else if (is_human_player) {
            src = OrderSource::kHuman;
            slot.human += 1ULL;
        } else {
            src = OrderSource::kCppAi;
            slot.cpp_ai += 1ULL;
        }
        const bool non_commander = src != OrderSource::kLuaCommander && src != OrderSource::kHuman;
        if (non_commander && mode == AiFirewallMode::kBlockNonCommander && st.spec.log_only == 0UL) {
            allow = false;
            slot.blocked += 1ULL;
            if (!slot.logged_block) {
                slot.logged_block = true;
                log_now = true;
            }
        } else if (non_commander && mode == AiFirewallMode::kLogOnly && !slot.logged_block) {
            slot.logged_block = true;
            log_now = true;
        }
    }
    if (log_now) {
        std::array<char, 192> body{};
        const int n = _snprintf(body.data(), body.size(), "event=ai_firewall player=%lu cmd=%s src=%s mode=%u allow=%u",
                                player_id, tag, source_name(src), static_cast<unsigned>(mode), allow ? 1U : 0U);
        if (n > 0 && std::cmp_less(n, body.size())) {
            emit_utc_log_line(st.host, {body.data(), static_cast<std::size_t>(n)});
        }
    }
    return allow;
}

bool check_firewall_for_ref(AiHooksState& st, void* obj_or_player_ref, const char* tag) {
    if (!st.armed.load(std::memory_order_acquire) || obj_or_player_ref == nullptr) {
        return true;
    }
    void* obj = unwrap_object_ref(obj_or_player_ref);
    void* player = resolve_owner_player(st, obj);
    if (player == nullptr) {
        return true;
    }
    std::uint32_t player_id = 0U;
    if (!read_u32(player, spec_off(st.spec, OffId::kGoId), player_id) || player_id == 0U) {
        return true;
    }
    std::uint8_t is_human = 0U;
    static_cast<void>(read_u8(player, spec_off(st.spec, OffId::kPlayerIsHuman), is_human));
    return check_firewall_for_player(st, player_id, is_human != 0U, tag);
}

bool check_firewall_for_current_vm(AiHooksState& st, const char* tag) {
    if (!st.armed.load(std::memory_order_acquire)) {
        return true;
    }
    DWORD player_id = 0UL;
    {
        SrwSharedGuard guard(st.lock);
        const int tidx = find_thread_locked(st, GetCurrentThreadId());
        if (tidx >= 0 && st.threads[static_cast<std::size_t>(tidx)].vm != nullptr) {
            const int fidx = find_firewall_by_vm_locked(st, st.threads[static_cast<std::size_t>(tidx)].vm);
            if (fidx >= 0) {
                player_id = st.firewalls[static_cast<std::size_t>(fidx)].player_id;
            }
        }
    }
    return player_id == 0UL || check_firewall_for_player(st, player_id, false, tag);
}

// --- Hook Detours (16 Order Firewall + 1 Auto-Acquire Stance) ---

void __fastcall detour_order_object(void* obj_ref, void* lua_order) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, obj_ref, "order_object")) {
        return;
    }
    trampoline_as<OrderObjectFn>(orig_ptr(st, HookId::kOrderObject))(obj_ref, lua_order);
}

void __fastcall detour_order_garrison(void* company_ref, void* trench_ref) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, company_ref, "order_garrison")) {
        return;
    }
    trampoline_as<OrderGarrisonFn>(orig_ptr(st, HookId::kOrderGarrison))(company_ref, trench_ref);
}

void __fastcall detour_order_ungarrison(void* company_ref) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, company_ref, "order_ungarrison")) {
        return;
    }
    trampoline_as<OrderUngarrisonFn>(orig_ptr(st, HookId::kOrderUngarrison))(company_ref);
}

void __fastcall detour_order_target_obj(void* company_ref, const char* order_type, void* target_ref) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, company_ref, "order_target_obj")) {
        return;
    }
    trampoline_as<OrderTargetObjFn>(orig_ptr(st, HookId::kOrderTargetObj))(company_ref, order_type, target_ref);
}

void __fastcall detour_order_target_pos(void* company_ref, const char* order_type, float x, float y) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, company_ref, "order_target_pos")) {
        return;
    }
    trampoline_as<OrderTargetPosFn>(orig_ptr(st, HookId::kOrderTargetPos))(company_ref, order_type, x, y);
}

void __fastcall detour_order_no_target(void* company_ref, const char* order_type) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, company_ref, "order_no_target")) {
        return;
    }
    trampoline_as<OrderNoTargetFn>(orig_ptr(st, HookId::kOrderNoTarget))(company_ref, order_type);
}

void __fastcall detour_set_formation(void* company_ref, const char* formation_type) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, company_ref, "set_formation")) {
        return;
    }
    trampoline_as<SetFormationFn>(orig_ptr(st, HookId::kSetFormation))(company_ref, formation_type);
}

void __fastcall detour_retreat_company(void* company_ref) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, company_ref, "retreat_company")) {
        return;
    }
    trampoline_as<RetreatCompanyFn>(orig_ptr(st, HookId::kRetreatCompany))(company_ref);
}

bool __fastcall detour_ability_target_obj(void* obj_ref, const char* item_name, void* target_ref) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, obj_ref, "ability_target_obj")) {
        return false;
    }
    return trampoline_as<AbilityTargetObjFn>(orig_ptr(st, HookId::kAbilityTargetObj))(obj_ref, item_name, target_ref);
}

bool __fastcall detour_ability_target_pos(void* obj_ref, const char* item_name, float x, float y, float facing) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, obj_ref, "ability_target_pos")) {
        return false;
    }
    return trampoline_as<AbilityTargetPosFn>(orig_ptr(st, HookId::kAbilityTargetPos))(obj_ref, item_name, x, y, facing);
}

bool __fastcall detour_ability_no_target(void* obj_ref, const char* item_name) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, obj_ref, "ability_no_target")) {
        return false;
    }
    return trampoline_as<AbilityNoTargetFn>(orig_ptr(st, HookId::kAbilityNoTarget))(obj_ref, item_name);
}

bool __fastcall detour_ability_lead_target(void* obj_ref, const char* item_name, void* target_ref, float lead_sec,
                                           float facing_off) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, obj_ref, "ability_lead_target")) {
        return false;
    }
    return trampoline_as<AbilityLeadTargetFn>(orig_ptr(st, HookId::kAbilityLeadTarget))(obj_ref, item_name, target_ref,
                                                                                        lead_sec, facing_off);
}

void* __fastcall detour_create_structure(void* player_ref, const char* type_name, float x, float y, float facing,
                                         bool add_pop, bool from_persist) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, player_ref, "create_structure")) {
        return nullptr;
    }
    return trampoline_as<CreateStructureFn>(orig_ptr(st, HookId::kCreateStructure))(player_ref, type_name, x, y, facing,
                                                                                    add_pop, from_persist);
}

void* __fastcall detour_call_reinforcement(void* player_ref, const char* type_name, float x, float y, void* target_obj,
                                           void* out_reason) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, player_ref, "call_reinforcement")) {
        return nullptr;
    }
    return trampoline_as<CallReinforcementFn>(orig_ptr(st, HookId::kCallReinforcement))(player_ref, type_name, x, y,
                                                                                        target_obj, out_reason);
}

void __fastcall detour_prebattle_arty(void* player_ref, float days) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_ref(st, player_ref, "prebattle_arty")) {
        return;
    }
    trampoline_as<PrebattleArtyFn>(orig_ptr(st, HookId::kPrebattleArty))(player_ref, days);
}

bool __fastcall detour_strategic_event(const char* event_name) {
    AiHooksState& st = ai_state();
    if (!check_firewall_for_current_vm(st, "strategic_event")) {
        return false;
    }
    return trampoline_as<StrategicEventFn>(orig_ptr(st, HookId::kStrategicEvent))(event_name);
}

bool should_suppress_auto_acquire(AiHooksState& st, void* comp) {
    if (!st.armed.load(std::memory_order_acquire) || st.spec.log_only != 0UL || comp == nullptr) {
        return false;
    }
    void* obj = nullptr;
    if (!read_ptr(comp, spec_off(st.spec, OffId::kCompOwner), obj) || obj == nullptr) {
        return false;
    }
    std::uint32_t obj_id = 0U;
    if (!read_u32(obj, spec_off(st.spec, OffId::kGoId), obj_id) || obj_id == 0U) {
        return false;
    }
    AiUnitStance stance = AiUnitStance::kFireAtWill;
    bool disable_micro = false;
    bool has_hp_base = false;
    float base_hp = 0.0F;
    bool triggered = false;
    {
        SrwSharedGuard guard(st.lock);
        const int idx = find_stance_locked(st, obj_id);
        if (idx < 0) {
            return false;
        }
        const StanceSlot& slot = st.stances[static_cast<std::size_t>(idx)];
        stance = slot.stance;
        disable_micro = slot.disable_cpp_micro;
        has_hp_base = slot.has_hp_baseline;
        base_hp = slot.baseline_hp;
        triggered = slot.return_fire_triggered;
    }
    if (stance == AiUnitStance::kHoldFire || disable_micro) {
        return true;
    }
    if (stance == AiUnitStance::kReturnFire) {
        if (triggered) {
            return false;
        }
        float cur_hp = 0.0F;
        if (has_hp_base && read_object_hp(st, obj, cur_hp) && cur_hp + kReturnFireHpEpsilon < base_hp) {
            SrwExclusiveGuard guard(st.lock);
            const int idx = find_stance_locked(st, obj_id);
            if (idx >= 0) {
                st.stances[static_cast<std::size_t>(idx)].return_fire_triggered = true;
            }
            return false;
        }
        return true;
    }
    return false;
}

void __fastcall detour_auto_acquire(void* comp, unsigned char* out_acquired) {
    AiHooksState& st = ai_state();
    if (should_suppress_auto_acquire(st, comp)) {
        if (out_acquired != nullptr && writable_range(out_acquired, 1U)) {
            *out_acquired = 0U;
        }
        return;
    }
    trampoline_as<AutoAcquireFn>(orig_ptr(st, HookId::kAutoAcquire))(comp, out_acquired);
}

// --- AiHooksOps Implementation ---

void op_get_capabilities(AiCapabilitiesOut* out) {
    if (out == nullptr) {
        return;
    }
    const AiHooksState& st = ai_state();
    const bool armed = st.armed.load(std::memory_order_acquire);
    *out = {
        .armed = armed,
        .log_only = !armed || st.spec.log_only != 0UL,
        .vision = armed,
        .firewall = armed,
        .side_script = armed,
        .human_seat_vm = false,
        .stance = armed,
    };
}

AiErr op_query_vision_pos(DWORD observer_id, float x, float y, AiVisionOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    const AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (observer_id == 0UL || !std::isfinite(x) || !std::isfinite(y) || std::fabs(x) > kMaxCoordAbs ||
        std::fabs(y) > kMaxCoordAbs) {
        return AiErr::kBadPos;
    }
    void* inst = st.fn.get_current_instance();
    if (inst == nullptr) {
        return AiErr::kNoInstance;
    }
    void* obs_raw = find_object_by_id(st, inst, observer_id);
    void* obs_player = resolve_owner_player(st, obs_raw);
    if (obs_player == nullptr) {
        return AiErr::kBadObserver;
    }
    bool vis = false;
    if (!call_can_see_position(st, inst, obs_player, {.x = x, .y = y}, vis)) {
        return AiErr::kUnavailable;
    }
    out->visible = vis;
    out->by_balloon = false;
    out->in_brush = false;
    return AiErr::kOk;
}

AiErr op_query_vision_obj(DWORD observer_id, DWORD target_id, AiVisionOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    const AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (observer_id == 0UL || target_id == 0UL) {
        return AiErr::kBadArgs;
    }
    void* inst = st.fn.get_current_instance();
    if (inst == nullptr) {
        return AiErr::kNoInstance;
    }
    void* obs_player = resolve_owner_player(st, find_object_by_id(st, inst, observer_id));
    if (obs_player == nullptr) {
        return AiErr::kBadObserver;
    }
    void* target = find_object_by_id(st, inst, target_id);
    if (target == nullptr || is_delete_pending(st, target)) {
        return AiErr::kBadTarget;
    }
    Point2D pos{};
    if (!read_object_pos(st, target, pos)) {
        return AiErr::kBadTarget;
    }
    const bool in_brush = call_object_state_fn(st.fn.is_object_in_state, target, kStateInBrush);
    const bool is_stealth = call_object_state_fn(st.fn.is_object_in_state, target, kStateStealth);
    const bool is_revealed = call_object_state_fn(st.fn.is_object_in_state, target, kStateRevealed);
    void* target_owner = resolve_owner_player(st, target);
    if (target_owner != nullptr && target_owner == obs_player) {
        out->visible = true;
        out->by_balloon = false;
        out->in_brush = in_brush;
        return AiErr::kOk;
    }
    bool can_see_pos = false;
    if (!call_can_see_position(st, inst, obs_player, pos, can_see_pos)) {
        return AiErr::kUnavailable;
    }
    const bool concealed = (in_brush || is_stealth) && !is_revealed;
    out->visible = can_see_pos && !concealed;
    out->by_balloon = out->visible && is_revealed && (in_brush || is_stealth);
    out->in_brush = in_brush;
    return AiErr::kOk;
}

AiErr op_set_order_firewall(DWORD player_id, AiFirewallMode mode, void* caller_vm) {
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (player_id == 0UL) {
        return AiErr::kBadArgs;
    }
    if (mode == AiFirewallMode::kBlockNonCommander && st.spec.log_only != 0UL) {
        return AiErr::kLogOnly;
    }
    SrwExclusiveGuard guard(st.lock);
    int idx = find_firewall_locked(st, player_id);
    if (idx < 0) {
        for (std::size_t i = 0; i < st.firewalls.size(); ++i) {
            if (!st.firewalls[i].used) {
                idx = static_cast<int>(i);
                break;
            }
        }
    }
    if (idx < 0) {
        return AiErr::kFull;
    }
    FirewallSlot& slot = st.firewalls[static_cast<std::size_t>(idx)];
    if (!slot.used) {
        slot = {.used = true, .player_id = player_id};
    }
    slot.mode = mode;
    slot.logged_block = false;
    if (caller_vm != nullptr) {
        slot.owner_vm = caller_vm;
    }
    return AiErr::kOk;
}

AiErr op_begin_commander_orders(DWORD player_id, DWORD* out_depth) {
    if (out_depth != nullptr) {
        *out_depth = 0UL;
    }
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (player_id == 0UL) {
        return AiErr::kBadArgs;
    }
    SrwExclusiveGuard guard(st.lock);
    const int tidx = get_or_alloc_thread_locked(st, GetCurrentThreadId());
    if (tidx < 0) {
        return AiErr::kFull;
    }
    ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
    if (slot.cmd_depth > 0UL && slot.cmd_player_id != player_id) {
        return AiErr::kBadArgs;
    }
    slot.cmd_player_id = player_id;
    slot.cmd_depth += 1UL;
    if (out_depth != nullptr) {
        *out_depth = slot.cmd_depth;
    }
    return AiErr::kOk;
}

AiErr op_end_commander_orders(DWORD player_id, DWORD* out_depth) {
    if (out_depth != nullptr) {
        *out_depth = 0UL;
    }
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (player_id == 0UL) {
        return AiErr::kBadArgs;
    }
    SrwExclusiveGuard guard(st.lock);
    const int tidx = find_thread_locked(st, GetCurrentThreadId());
    if (tidx < 0) {
        return AiErr::kOk;
    }
    ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
    if (slot.cmd_depth > 0UL && slot.cmd_player_id == player_id) {
        slot.cmd_depth -= 1UL;
        if (slot.cmd_depth == 0UL) {
            slot.cmd_player_id = 0UL;
        }
    }
    if (out_depth != nullptr) {
        *out_depth = slot.cmd_depth;
    }
    return AiErr::kOk;
}

AiErr op_get_firewall_stats(DWORD player_id, AiFirewallStatsOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    const AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (player_id == 0UL) {
        return AiErr::kBadArgs;
    }
    SrwSharedGuard guard(const_cast<SRWLOCK&>(st.lock));
    const int idx = find_firewall_locked(st, player_id);
    if (idx >= 0) {
        const FirewallSlot& s = st.firewalls[static_cast<std::size_t>(idx)];
        *out = {
            .mode = s.mode,
            .lua_commander = s.lua_commander,
            .lua_stock = s.lua_stock,
            .cpp_ai = s.cpp_ai,
            .map_script = s.map_script,
            .human = s.human,
            .blocked = s.blocked,
        };
    }
    return AiErr::kOk;
}

bool valid_relative_script_path(std::string_view path) {
    if (path.empty() || path.size() >= kMaxAiScriptPathBytes) {
        return false;
    }
    if (path[0] == '/' || path[0] == '\\' || path[0] == '.') {
        return false;
    }
    for (std::size_t i = 0; i < path.size(); ++i) {
        const char c = path[i];
        const bool alnum = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
        const bool punct = c == '_' || c == '-' || c == '/' || c == '.';
        if (!alnum && !punct) {
            return false;
        }
        if (c == '.' && i + 1U < path.size() && path[i + 1U] == '.') {
            return false;
        }
    }
    return true;
}

bool same_rule_selector(const AiSideScriptRule& a, const AiSideScriptRule& b) {
    return a.slot_bound == b.slot_bound && (!a.slot_bound || a.slot == b.slot) && a.faction == b.faction &&
           a.role == b.role && a.mode == b.mode;
}

AiErr op_set_side_script_rule(const AiSideScriptRule* rule, DWORD* out_count) {
    if (out_count != nullptr) {
        *out_count = 0UL;
    }
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (rule == nullptr) {
        return AiErr::kBadArgs;
    }
    if (rule->slot_bound && (rule->slot < 0 || rule->slot > 15)) {
        return AiErr::kBadArgs;
    }
    if (rule->action == AiScriptAction::kReplace) {
        if (rule->script_len == 0UL || rule->script_len >= kMaxAiScriptPathBytes ||
            !valid_relative_script_path({rule->script_path.data(), rule->script_len})) {
            return AiErr::kBadArgs;
        }
    }
    SrwExclusiveGuard guard(st.lock);
    for (DWORD i = 0; i < st.side_rule_count; ++i) {
        if (same_rule_selector(st.side_rules[i], *rule)) {
            st.side_rules[i] = *rule;
            if (out_count != nullptr) {
                *out_count = st.side_rule_count;
            }
            return AiErr::kOk;
        }
    }
    if (st.side_rule_count >= kMaxAiSideScriptRules) {
        return AiErr::kFull;
    }
    st.side_rules[st.side_rule_count] = *rule;
    st.side_rule_count += 1UL;
    if (out_count != nullptr) {
        *out_count = st.side_rule_count;
    }
    return AiErr::kOk;
}

void op_clear_side_script_rules() {
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    st.side_rule_count = 0UL;
}

void op_get_side_script_rules(AiSideScriptRule* out_rules, DWORD cap, DWORD* out_count) {
    if (out_count != nullptr) {
        *out_count = 0UL;
    }
    AiHooksState& st = ai_state();
    SrwSharedGuard guard(st.lock);
    const DWORD n = (out_rules != nullptr && cap < st.side_rule_count) ? cap : st.side_rule_count;
    if (out_rules != nullptr) {
        for (DWORD i = 0; i < n; ++i) {
            out_rules[i] = st.side_rules[i];
        }
    }
    if (out_count != nullptr) {
        *out_count = out_rules != nullptr ? n : st.side_rule_count;
    }
}

bool rule_matches_query(const AiSideScriptRule& rule, const AiSideScriptQuery& q) {
    if (rule.slot_bound && (!q.has_slot || rule.slot != q.slot)) {
        return false;
    }
    if (rule.faction != maps::FactionKey::kAny && rule.faction != q.faction) {
        return false;
    }
    if (rule.role != AiSideRole::kAny && rule.role != q.role) {
        return false;
    }
    if (rule.mode != AiBattleMode::kAny && rule.mode != q.mode) {
        return false;
    }
    return true;
}

unsigned rule_specificity(const AiSideScriptRule& rule) {
    unsigned score = 0U;
    if (rule.slot_bound) {
        score += 8U;
    }
    if (rule.faction != maps::FactionKey::kAny) {
        score += 4U;
    }
    if (rule.role != AiSideRole::kAny) {
        score += 2U;
    }
    if (rule.mode != AiBattleMode::kAny) {
        score += 1U;
    }
    return score;
}

AiErr op_resolve_side_script(const AiSideScriptQuery* query, AiSideScriptResult* out) {
    if (query == nullptr || out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {.action = AiScriptAction::kStock};
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    // Historical Battles and Tutorials are ALWAYS stock.
    if (query->is_historical || query->is_tutorial) {
        return AiErr::kOk;
    }
    bool found = false;
    AiSideScriptRule best{};
    unsigned best_score = 0U;
    {
        SrwSharedGuard guard(st.lock);
        for (DWORD i = 0; i < st.side_rule_count; ++i) {
            const AiSideScriptRule& r = st.side_rules[i];
            if (!rule_matches_query(r, *query)) {
                continue;
            }
            const unsigned sc = rule_specificity(r);
            if (!found || sc >= best_score) {
                found = true;
                best_score = sc;
                best = r;
            }
        }
    }
    if (!found) {
        return AiErr::kOk;
    }
    // Human seats stay stock unless the matched rule explicitly opted in.
    if (query->is_human_seat && !best.allow_human_seat) {
        return AiErr::kOk;
    }
    out->action = best.action;
    if (best.action == AiScriptAction::kReplace) {
        out->script_len = best.script_len;
        out->script_path = best.script_path;
    } else if (best.action == AiScriptAction::kDisable && query->has_player_id && query->player_id != 0UL &&
               st.spec.log_only == 0UL && st.fn.set_ai_player_enabled != nullptr) {
        void* inst = st.fn.get_current_instance();
        void* player = find_object_by_id(st, inst, query->player_id);
        if (player != nullptr && matches_rtti(st, player, AddrId::kRttiAiPlayer)) {
            st.fn.set_ai_player_enabled(player, false);
        }
    }
    return AiErr::kOk;
}

AiErr op_set_unit_stance(DWORD company_id, AiUnitStance stance, bool disable_cpp_micro) {
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (company_id == 0UL) {
        return AiErr::kBadArgs;
    }
    if (st.spec.log_only != 0UL) {
        return AiErr::kLogOnly;
    }
    void* inst = st.fn.get_current_instance();
    if (inst == nullptr) {
        return AiErr::kNoInstance;
    }
    void* obj = find_object_by_id(st, inst, company_id);
    if (obj == nullptr || is_delete_pending(st, obj)) {
        return AiErr::kBadTarget;
    }
    float cur_hp = 0.0F;
    const bool has_hp = read_object_hp(st, obj, cur_hp);
    bool prev_added_hold = false;
    {
        SrwExclusiveGuard guard(st.lock);
        int idx = find_stance_locked(st, company_id);
        if (stance == AiUnitStance::kFireAtWill && !disable_cpp_micro) {
            if (idx >= 0) {
                prev_added_hold = st.stances[static_cast<std::size_t>(idx)].added_hold_state;
                st.stances[static_cast<std::size_t>(idx)] = {};
            }
        } else {
            if (idx < 0) {
                for (std::size_t i = 0; i < st.stances.size(); ++i) {
                    if (!st.stances[i].used) {
                        idx = static_cast<int>(i);
                        break;
                    }
                }
            }
            if (idx < 0) {
                return AiErr::kFull;
            }
            StanceSlot& slot = st.stances[static_cast<std::size_t>(idx)];
            prev_added_hold = slot.used && slot.added_hold_state;
            slot = {
                .used = true,
                .obj_id = company_id,
                .stance = stance,
                .disable_cpp_micro = disable_cpp_micro,
                .added_hold_state = prev_added_hold,
                .has_hp_baseline = has_hp,
                .baseline_hp = cur_hp,
                .return_fire_triggered = false,
            };
        }
    }
    const bool want_hold_state = (stance == AiUnitStance::kHoldFire);
    if (want_hold_state && !prev_added_hold) {
        if (!call_object_state_fn(st.fn.is_object_in_state, obj, kStateHoldFire)) {
            if (call_object_state_fn(st.fn.add_object_state, obj, kStateHoldFire)) {
                SrwExclusiveGuard guard(st.lock);
                const int idx = find_stance_locked(st, company_id);
                if (idx >= 0) {
                    st.stances[static_cast<std::size_t>(idx)].added_hold_state = true;
                }
            }
        }
    } else if (!want_hold_state && prev_added_hold) {
        static_cast<void>(call_object_state_fn(st.fn.remove_object_state, obj, kStateHoldFire));
        SrwExclusiveGuard guard(st.lock);
        const int idx = find_stance_locked(st, company_id);
        if (idx >= 0) {
            st.stances[static_cast<std::size_t>(idx)].added_hold_state = false;
        }
    }
    return AiErr::kOk;
}

AiErr op_get_unit_stance(DWORD company_id, AiUnitStanceOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    const AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (company_id == 0UL) {
        return AiErr::kBadArgs;
    }
    SrwSharedGuard guard(const_cast<SRWLOCK&>(st.lock));
    const int idx = find_stance_locked(st, company_id);
    if (idx >= 0) {
        const StanceSlot& slot = st.stances[static_cast<std::size_t>(idx)];
        out->stance = slot.stance;
        out->disable_cpp_micro = slot.disable_cpp_micro;
    }
    return AiErr::kOk;
}

void op_on_lua_call_enter(void* vm, bool is_map_script) {
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    const int tidx = get_or_alloc_thread_locked(st, GetCurrentThreadId());
    if (tidx >= 0) {
        ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
        slot.vm = vm;
        slot.lua_depth += 1UL;
        slot.is_map_script = is_map_script;
    }
}

void op_on_lua_call_exit(void* /*vm*/) {
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    const int tidx = find_thread_locked(st, GetCurrentThreadId());
    if (tidx < 0) {
        return;
    }
    ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
    if (slot.lua_depth > 0UL) {
        slot.lua_depth -= 1UL;
    }
    // Always auto-reset any leaked commander-order bracket when a top-level Lua call exits (normal or error).
    if (slot.lua_depth == 0UL) {
        slot = {};
    }
}

void op_on_vm_closed(void* vm) {
    if (vm == nullptr) {
        return;
    }
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    for (auto& fw : st.firewalls) {
        if (fw.used && fw.owner_vm == vm) {
            fw.owner_vm = nullptr;
        }
    }
    for (auto& th : st.threads) {
        if (th.used && th.vm == vm) {
            th = {};
        }
    }
}

void op_on_all_vms_closed() {
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    for (auto& fw : st.firewalls) {
        fw = {};
    }
    for (auto& th : st.threads) {
        th = {};
    }
    for (auto& u : st.stances) {
        u = {};
    }
    // Note: side_rules intentionally persist across Strategic -> Tactical VM transitions.
}

std::array<void*, ai_hooks_spec::kHookCount> detour_table() {
    return {
        reinterpret_cast<void*>(&detour_order_object),       reinterpret_cast<void*>(&detour_order_garrison),
        reinterpret_cast<void*>(&detour_order_ungarrison),   reinterpret_cast<void*>(&detour_order_target_obj),
        reinterpret_cast<void*>(&detour_order_target_pos),   reinterpret_cast<void*>(&detour_order_no_target),
        reinterpret_cast<void*>(&detour_set_formation),      reinterpret_cast<void*>(&detour_retreat_company),
        reinterpret_cast<void*>(&detour_ability_target_obj), reinterpret_cast<void*>(&detour_ability_target_pos),
        reinterpret_cast<void*>(&detour_ability_no_target),  reinterpret_cast<void*>(&detour_ability_lead_target),
        reinterpret_cast<void*>(&detour_create_structure),   reinterpret_cast<void*>(&detour_call_reinforcement),
        reinterpret_cast<void*>(&detour_prebattle_arty),     reinterpret_cast<void*>(&detour_strategic_event),
        reinterpret_cast<void*>(&detour_auto_acquire),
    };
}

bool preflight_ai_hooks(const ObserveHost& host, const AiHooksSpec& layout, HookErr& err) {
    for (const ApiSpec& api : layout.helpers) {
        if (!verify_code_prologue(host.image_base, host.image_size, api.rva, api.prologue.data(), api.prologue_len)) {
            err = HookErr::kApiPrologue;
            return false;
        }
    }
    for (const HookSpec& h : layout.hooks) {
        if (!verify_code_prologue(host.image_base, host.image_size, h.rva, h.prologue.data(), h.prologue_len)) {
            err = HookErr::kPrologueMismatch;
            return false;
        }
    }
    return true;
}

void populate_ai_ops(AiHooksOps& out) {
    out = {
        .abi = kAbi,
        .size = sizeof(AiHooksOps),
        .get_capabilities = &op_get_capabilities,
        .query_vision_pos = &op_query_vision_pos,
        .query_vision_obj = &op_query_vision_obj,
        .set_order_firewall = &op_set_order_firewall,
        .begin_commander_orders = &op_begin_commander_orders,
        .end_commander_orders = &op_end_commander_orders,
        .get_firewall_stats = &op_get_firewall_stats,
        .set_side_script_rule = &op_set_side_script_rule,
        .clear_side_script_rules = &op_clear_side_script_rules,
        .get_side_script_rules = &op_get_side_script_rules,
        .resolve_side_script = &op_resolve_side_script,
        .set_unit_stance = &op_set_unit_stance,
        .get_unit_stance = &op_get_unit_stance,
        .on_lua_call_enter = &op_on_lua_call_enter,
        .on_lua_call_exit = &op_on_lua_call_exit,
        .on_vm_closed = &op_on_vm_closed,
        .on_all_vms_closed = &op_on_all_vms_closed,
    };
}

} // namespace

DWORD arm_ai_hooks(const ObserveHost* host, const AiHooksSpec* layout, AiHooksOps* ops_out, HookErr* hook_err) {
    HookErr err = HookErr::kBounds;
    if (hook_err != nullptr) {
        *hook_err = err;
    }
    if (layout == nullptr || ops_out == nullptr || !valid_observe_host(host, layout->image_size) || host->client_only) {
        return 0UL;
    }
    AiHooksState& st = ai_state();
    if (st.armed.load(std::memory_order_acquire)) {
        err = HookErr::kCasRace;
        if (hook_err != nullptr) {
            *hook_err = err;
        }
        return 0UL;
    }
    if (!preflight_ai_hooks(*host, *layout, err)) {
        if (hook_err != nullptr) {
            *hook_err = err;
        }
        return 0UL;
    }
    st.host = *host;
    st.spec = *layout;
    st.fn = {
        .get_current_instance = resolve_fn<GetCurrentInstanceFn>(
            host->image_base, layout->helpers[static_cast<std::size_t>(HelperId::kGetCurrentInstance)]),
        .get_comp_by_type_id = resolve_fn<GetCompByTypeIdFn>(
            host->image_base, layout->helpers[static_cast<std::size_t>(HelperId::kGetCompByTypeId)]),
        .is_object_in_state = resolve_fn<ObjectStateFn>(
            host->image_base, layout->helpers[static_cast<std::size_t>(HelperId::kIsObjectInState)]),
        .add_object_state = resolve_fn<ObjectStateFn>(
            host->image_base, layout->helpers[static_cast<std::size_t>(HelperId::kAddObjectState)]),
        .remove_object_state = resolve_fn<ObjectStateFn>(
            host->image_base, layout->helpers[static_cast<std::size_t>(HelperId::kRemoveObjectState)]),
        .set_ai_player_enabled = resolve_fn<SetAiEnabledFn>(
            host->image_base, layout->helpers[static_cast<std::size_t>(HelperId::kSetAiPlayerEnabled)]),
    };
    const auto& detours = detour_table();
    DWORD installed = 0UL;
    for (std::size_t i = 0; i < ai_hooks_spec::kHookCount; ++i) {
        const HookSpec& h = layout->hooks[i];
        const HookRequest req{
            .rva = h.rva,
            .patch_len = h.patch_len,
            .prologue_len = h.prologue_len,
            .prologue = h.prologue.data(),
            .detour = detours[i],
            .trampoline_out = &st.orig[i],
        };
        const HookInstallResult res = host->install_hook(&req);
        if (res.ok == 0UL) {
            err = res.error;
            if (hook_err != nullptr) {
                *hook_err = err;
            }
            return 0UL;
        }
        installed += 1UL;
    }
    st.armed.store(true, std::memory_order_release);
    populate_ai_ops(*ops_out);
    if (hook_err != nullptr) {
        *hook_err = HookErr::kNone;
    }
    return installed;
}

} // namespace tgwv2
