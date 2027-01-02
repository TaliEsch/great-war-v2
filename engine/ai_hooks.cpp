#include <windows.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <tuple>
#include <utility>

#include "ai_hooks_spec.hpp"
#include "engine_mem.hpp"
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
using engine_mem::kMaxCoordAbs;
using engine_mem::SrwExclusiveGuard;
using engine_mem::SrwSharedGuard;

constexpr std::size_t kMaxFirewallPlayers = 16U;
constexpr std::size_t kMaxThreadCtx = 16U;
constexpr std::size_t kMaxCallFrames = 16U;
constexpr std::size_t kMaxStanceUnits = 256U;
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
using GetCompByTypeIdFn = void*(__fastcall*)(void* game_obj, std::uint16_t comp_type_id);
using CanSeePosFn = bool(__fastcall*)(void* inst, void* player, const Point2D* pos, bool include_alt);
using ObjectStateFn = bool(__fastcall*)(const ObjectRefHandle* obj_ref, const char* state_name);
using SetAiEnabledFn = void(__fastcall*)(void* ai_player, bool enabled);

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

struct FirewallSlot {
    bool used = false;
    DWORD player_id = 0;
    AiFirewallMode mode = AiFirewallMode::kOff;
    const void* owner_vm = nullptr;
    std::uint64_t lua_commander = 0;
    std::uint64_t lua_stock = 0;
    std::uint64_t cpp_ai = 0;
    std::uint64_t map_script = 0;
    std::uint64_t human = 0;
    std::uint64_t blocked = 0;
    bool logged_block = false;
};

struct CallFrame {
    const void* vm = nullptr;
    bool is_map_script = false;
};

struct ThreadCallSlot {
    bool used = false;
    DWORD tid = 0;
    std::array<CallFrame, kMaxCallFrames> frames{};
    DWORD lua_depth = 0;
    const void* cmd_vm = nullptr;
    DWORD cmd_player_id = 0;
    DWORD cmd_depth = 0;
};

struct StanceSlot {
    bool used = false;
    DWORD obj_id = 0;
    const void* obj_ptr = nullptr;
    const void* owner_player = nullptr;
    AiUnitStance stance = AiUnitStance::kFireAtWill;
    bool disable_cpp_micro = false;
    bool added_hold_state = false;
    bool has_hp_baseline = false;
    float baseline_hp = 0.0F;
    bool return_fire_triggered = false;
};

struct StanceIdentity {
    DWORD obj_id = 0UL;
    const void* obj_ptr = nullptr;
    const void* owner_player = nullptr;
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
    mutable SRWLOCK lock = SRWLOCK_INIT;
    ObserveHost host{};
    AiHooksSpec spec{};
    ResolvedHelpers fn{};
    std::array<void*, ai_hooks_spec::kHookCount> orig{};
    std::atomic<bool> armed{false};
    std::atomic<std::uint32_t> active_firewall_count{0U};
    std::atomic<std::uint32_t> active_cmd_bracket_count{0U};
    std::atomic<std::uint32_t> active_stance_count{0U};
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
    std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&ptr), sizeof(fn));
    return fn;
}

void recount_active_firewalls_locked(AiHooksState& st) {
    std::uint32_t active = 0U;
    for (const auto& fw : st.firewalls) {
        if (fw.used && fw.mode != AiFirewallMode::kOff) {
            active += 1U;
        }
    }
    st.active_firewall_count.store(active, std::memory_order_release);
}

void recount_active_cmd_brackets_locked(AiHooksState& st) {
    std::uint32_t active = 0U;
    for (const auto& th : st.threads) {
        if (th.used && th.cmd_depth > 0UL) {
            active += 1U;
        }
    }
    st.active_cmd_bracket_count.store(active, std::memory_order_release);
}

void recount_active_stances_locked(AiHooksState& st) {
    std::uint32_t active = 0U;
    for (const auto& u : st.stances) {
        if (u.used) {
            active += 1U;
        }
    }
    st.active_stance_count.store(active, std::memory_order_release);
}

bool matches_rtti(const AiHooksState& st, void* obj, AddrId rtti_id) {
    return engine_mem::matches_rtti(st.host, obj,
                                    {
                                        .get_type_vslot_off = spec_off(st.spec, OffId::kGoGetTypeVslot),
                                        .expected_rtti_rva = spec_addr(st.spec, rtti_id),
                                    });
}

bool is_delete_pending(const AiHooksState& st, const void* obj) {
    return engine_mem::is_delete_pending(obj, spec_off(st.spec, OffId::kGoFlags));
}

void* unwrap_object_ref(const void* ref_ptr) {
    void* inner = nullptr;
    void* obj = nullptr;
    if (!engine_mem::read_ptr(ref_ptr, 0U, inner) || inner == nullptr || !engine_mem::read_ptr(inner, 8U, obj)) {
        return nullptr;
    }
    return obj;
}

void* find_object_by_id(const AiHooksState& st, const void* inst, DWORD obj_id) {
    return engine_mem::find_game_object(st.host, inst,
                                        {
                                            .off_inst_obj_mgr = spec_off(st.spec, OffId::kInstObjMgr),
                                            .off_obj_mgr_find_vslot = spec_off(st.spec, OffId::kObjMgrFindVslot),
                                            .obj_id = obj_id,
                                        });
}

void* resolve_owner_player(const AiHooksState& st, void* obj) {
    if (obj == nullptr) {
        return nullptr;
    }
    if (matches_rtti(st, obj, AddrId::kRttiPlayer)) {
        return obj;
    }
    void* owner = engine_mem::call_noarg_vslot(st.host, obj, spec_off(st.spec, OffId::kGoGetOwnerVslot));
    if (owner == nullptr) {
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

void* lookup_ai_comp(const AiHooksState& st, void* obj, AddrId comp_addr) {
    if (obj == nullptr || st.fn.get_comp_by_type_id == nullptr) {
        return nullptr;
    }
    std::uint16_t comp_id = engine_mem::kInvalidCompId;
    if (!engine_mem::read_double_deref_comp_id(st.host, spec_addr(st.spec, comp_addr), comp_id)) {
        return nullptr;
    }
    return st.fn.get_comp_by_type_id(obj, comp_id);
}

bool read_object_hp(const AiHooksState& st, void* obj, float& out_hp) {
    out_hp = 0.0F;
    const void* dmg_comp = lookup_ai_comp(st, obj, AddrId::kCompIdDamageable);
    return dmg_comp != nullptr && engine_mem::read_finite_float(dmg_comp, spec_off(st.spec, OffId::kDmgCurHp), out_hp);
}

bool read_object_pos(const AiHooksState& st, void* obj, Point2D& out_pos) {
    out_pos = {};
    const void* pos_comp = lookup_ai_comp(st, obj, AddrId::kCompIdPosition);
    if (pos_comp == nullptr) {
        return false;
    }
    float x = 0.0F;
    float y = 0.0F;
    if (!engine_mem::read_finite_float(pos_comp, spec_off(st.spec, OffId::kPosX), x) ||
        !engine_mem::read_finite_float(pos_comp, spec_off(st.spec, OffId::kPosY), y)) {
        return false;
    }
    out_pos = {.x = x, .y = y};
    return true;
}

struct FmtOut {
    const char* data = nullptr;
    int len = 0;
    std::size_t cap = 0U;
};

void emit_ai_fmt(const ObserveHost& host, FmtOut out) {
    if (out.len > 0 && std::cmp_less(out.len, out.cap)) {
        emit_utc_log_line(host, {out.data, static_cast<std::size_t>(out.len)});
    }
}

bool call_can_see_position(const AiHooksState& st, void* inst, void* player, const Point2D& pos, bool& out_vis) {
    out_vis = false;
    std::uintptr_t fn_addr = 0U;
    if (inst == nullptr ||
        !engine_mem::read_vslot_fn(st.host, inst, spec_off(st.spec, OffId::kInstCanSeePosVslot), fn_addr)) {
        return false;
    }
    CanSeePosFn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), &fn_addr, sizeof(fn));
    out_vis = fn(inst, player, &pos, false);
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

int find_firewall_by_vm_locked(const AiHooksState& st, const void* vm) {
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

struct FirewallCheckCtx {
    DWORD tid = 0UL;
    DWORD player_id = 0UL;
    bool is_human_player = false;
};

OrderSource classify_thread_source(const ThreadCallSlot& th, DWORD player_id) {
    const bool in_lua = th.lua_depth > 0UL;
    const std::size_t fpos = in_lua ? (std::min<std::size_t>(th.lua_depth, kMaxCallFrames) - 1U) : 0U;
    const CallFrame frame = in_lua ? th.frames[fpos] : CallFrame{};
    if (th.cmd_depth > 0UL && th.cmd_player_id == player_id && (!in_lua || th.cmd_vm == frame.vm)) {
        return OrderSource::kLuaCommander;
    }
    return frame.is_map_script ? OrderSource::kMapScript : OrderSource::kLuaStock;
}

OrderSource classify_order_source_locked(const AiHooksState& st, const FirewallCheckCtx& ctx) {
    const int tidx = find_thread_locked(st, ctx.tid);
    if (tidx >= 0) {
        const ThreadCallSlot& th = st.threads[static_cast<std::size_t>(tidx)];
        if (th.lua_depth > 0UL || th.cmd_depth > 0UL) {
            return classify_thread_source(th, ctx.player_id);
        }
    }
    return ctx.is_human_player ? OrderSource::kHuman : OrderSource::kCppAi;
}

void bump_source_counter(FirewallSlot& slot, OrderSource src) {
    switch (src) {
    case OrderSource::kLuaCommander:
        slot.lua_commander += 1ULL;
        break;
    case OrderSource::kMapScript:
        slot.map_script += 1ULL;
        break;
    case OrderSource::kLuaStock:
        slot.lua_stock += 1ULL;
        break;
    case OrderSource::kHuman:
        slot.human += 1ULL;
        break;
    case OrderSource::kCppAi:
        slot.cpp_ai += 1ULL;
        break;
    }
}

struct FirewallDecision {
    bool allow = true;
    bool log_now = false;
    OrderSource src = OrderSource::kCppAi;
    AiFirewallMode mode = AiFirewallMode::kOff;
};

FirewallDecision evaluate_firewall_locked(AiHooksState& st, const FirewallCheckCtx& ctx) {
    FirewallDecision dec{};
    const int fidx = find_firewall_locked(st, ctx.player_id);
    if (fidx < 0) {
        return dec;
    }
    FirewallSlot& slot = st.firewalls[static_cast<std::size_t>(fidx)];
    if (slot.mode == AiFirewallMode::kOff) {
        return dec;
    }
    dec.mode = slot.mode;
    dec.src = classify_order_source_locked(st, ctx);
    bump_source_counter(slot, dec.src);
    const bool non_commander = dec.src != OrderSource::kLuaCommander && dec.src != OrderSource::kHuman;
    if (!non_commander) {
        return dec;
    }
    if (dec.mode == AiFirewallMode::kBlockNonCommander && st.spec.log_only == 0UL) {
        dec.allow = false;
        slot.blocked += 1ULL;
        dec.log_now = !slot.logged_block;
        slot.logged_block = true;
    } else if (dec.mode == AiFirewallMode::kLogOnly && !slot.logged_block) {
        slot.logged_block = true;
        dec.log_now = true;
    }
    return dec;
}

// Returns true if the order is ALLOWED to proceed, false if BLOCKED by the firewall.
bool check_firewall_for_player(AiHooksState& st, DWORD player_id, bool is_human_player, const char* tag) {
    if (!st.armed.load(std::memory_order_acquire) || player_id == 0UL) {
        return true;
    }
    const FirewallCheckCtx ctx{.tid = GetCurrentThreadId(), .player_id = player_id, .is_human_player = is_human_player};
    FirewallDecision dec{};
    {
        SrwExclusiveGuard guard(st.lock);
        dec = evaluate_firewall_locked(st, ctx);
    }
    if (dec.log_now) {
        std::array<char, 192> body{};
        const unsigned allow_u = dec.allow ? 1U : 0U;
        const int n = _snprintf(body.data(), body.size(), "event=ai_firewall player=%lu cmd=%s src=%s mode=%u allow=%u",
                                player_id, tag, source_name(dec.src), static_cast<unsigned>(dec.mode), allow_u);
        emit_ai_fmt(st.host, {.data = body.data(), .len = n, .cap = body.size()});
    }
    return dec.allow;
}

bool check_firewall_for_ref(AiHooksState& st, const void* obj_or_player_ref, const char* tag) {
    if (!st.armed.load(std::memory_order_acquire) || st.active_firewall_count.load(std::memory_order_acquire) == 0U ||
        obj_or_player_ref == nullptr) {
        return true;
    }
    void* obj = unwrap_object_ref(obj_or_player_ref);
    const void* player = resolve_owner_player(st, obj);
    if (player == nullptr) {
        return true;
    }
    std::uint32_t player_id = 0U;
    if (!engine_mem::read_pod(player, spec_off(st.spec, OffId::kGoId), player_id) || player_id == 0U) {
        return true;
    }
    std::uint8_t is_human = 0U;
    static_cast<void>(engine_mem::read_pod(player, spec_off(st.spec, OffId::kPlayerIsHuman), is_human));
    return check_firewall_for_player(st, player_id, is_human != 0U, tag);
}

DWORD lookup_vm_player_id_locked(const AiHooksState& st, DWORD tid) {
    const int tidx = find_thread_locked(st, tid);
    if (tidx < 0) {
        return 0UL;
    }
    const ThreadCallSlot& th = st.threads[static_cast<std::size_t>(tidx)];
    const void* vm =
        th.lua_depth > 0UL ? th.frames[std::min<std::size_t>(th.lua_depth, kMaxCallFrames) - 1U].vm : th.cmd_vm;
    const int fidx = find_firewall_by_vm_locked(st, vm);
    return fidx >= 0 ? st.firewalls[static_cast<std::size_t>(fidx)].player_id : 0UL;
}

bool check_firewall_for_current_vm(AiHooksState& st, const char* tag) {
    if (!st.armed.load(std::memory_order_acquire) || st.active_firewall_count.load(std::memory_order_acquire) == 0U) {
        return true;
    }
    DWORD player_id = 0UL;
    {
        SrwSharedGuard guard(st.lock);
        player_id = lookup_vm_player_id_locked(st, GetCurrentThreadId());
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

template <typename... Args> void* __fastcall detour_create_structure(Args... args) {
    AiHooksState& st = ai_state();
    const auto tup = std::make_tuple(args...);
    if (!check_firewall_for_ref(st, std::get<0>(tup), "create_structure")) {
        return nullptr;
    }
    return trampoline_as<CreateStructureFn>(orig_ptr(st, HookId::kCreateStructure))(args...);
}

template <typename... Args> void* __fastcall detour_call_reinforcement(Args... args) {
    AiHooksState& st = ai_state();
    const auto tup = std::make_tuple(args...);
    if (!check_firewall_for_ref(st, std::get<0>(tup), "call_reinforcement")) {
        return nullptr;
    }
    return trampoline_as<CallReinforcementFn>(orig_ptr(st, HookId::kCallReinforcement))(args...);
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

bool is_non_human_owner(const AiHooksState& st, const void* player) {
    if (player == nullptr) {
        return false;
    }
    std::uint8_t is_human = 0U;
    return engine_mem::read_pod(player, spec_off(st.spec, OffId::kPlayerIsHuman), is_human) && is_human == 0U;
}

bool matches_stance_identity(const StanceSlot& slot, StanceIdentity id) {
    return slot.used && slot.obj_id == id.obj_id && slot.obj_ptr == id.obj_ptr && slot.owner_player == id.owner_player;
}

void evict_stance_if_matching(AiHooksState& st, StanceIdentity id) {
    SrwExclusiveGuard guard(st.lock);
    const int idx = find_stance_locked(st, id.obj_id);
    if (idx >= 0 && matches_stance_identity(st.stances[static_cast<std::size_t>(idx)], id)) {
        st.stances[static_cast<std::size_t>(idx)] = {};
        recount_active_stances_locked(st);
    }
}

bool read_stance_snapshot(const AiHooksState& st, DWORD obj_id, StanceSlot& out_snap) {
    SrwSharedGuard guard(st.lock);
    const int idx = find_stance_locked(st, obj_id);
    if (idx < 0) {
        return false;
    }
    out_snap = st.stances[static_cast<std::size_t>(idx)];
    return true;
}

bool should_block_return_fire(AiHooksState& st, void* obj, StanceIdentity id, const StanceSlot& snap) {
    if (snap.return_fire_triggered) {
        return false;
    }
    float cur_hp = 0.0F;
    if (snap.has_hp_baseline && read_object_hp(st, obj, cur_hp) && cur_hp + kReturnFireHpEpsilon < snap.baseline_hp) {
        SrwExclusiveGuard guard(st.lock);
        const int idx = find_stance_locked(st, id.obj_id);
        if (idx >= 0 && matches_stance_identity(st.stances[static_cast<std::size_t>(idx)], id)) {
            st.stances[static_cast<std::size_t>(idx)].return_fire_triggered = true;
        }
        return false;
    }
    return true;
}

bool stance_target_valid(const AiHooksState& st, void* obj, StanceIdentity id) {
    if (obj == nullptr || is_delete_pending(st, obj) || obj != id.obj_ptr) {
        return false;
    }
    const void* cur_owner = resolve_owner_player(st, obj);
    return cur_owner != nullptr && cur_owner == id.owner_player && is_non_human_owner(st, cur_owner);
}

bool should_suppress_auto_acquire(AiHooksState& st, const void* comp) {
    if (!st.armed.load(std::memory_order_acquire) || st.spec.log_only != 0UL ||
        st.active_stance_count.load(std::memory_order_acquire) == 0U || comp == nullptr) {
        return false;
    }
    void* obj = nullptr;
    std::uint32_t obj_id = 0U;
    if (!engine_mem::read_ptr(comp, spec_off(st.spec, OffId::kCompOwner), obj) || obj == nullptr ||
        !engine_mem::read_pod(obj, spec_off(st.spec, OffId::kGoId), obj_id) || obj_id == 0U) {
        return false;
    }
    StanceSlot snap{};
    if (!read_stance_snapshot(st, obj_id, snap)) {
        return false;
    }
    const StanceIdentity snap_id{.obj_id = snap.obj_id, .obj_ptr = snap.obj_ptr, .owner_player = snap.owner_player};
    if (!stance_target_valid(st, obj, snap_id)) {
        evict_stance_if_matching(st, snap_id);
        return false;
    }
    if (snap.stance == AiUnitStance::kHoldFire || snap.disable_cpp_micro) {
        return true;
    }
    return snap.stance == AiUnitStance::kReturnFire && should_block_return_fire(st, obj, snap_id, snap);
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

AiErr check_armed_and_id(const AiHooksState& st, DWORD id) {
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    return id == 0UL ? AiErr::kBadArgs : AiErr::kOk;
}

AiErr op_query_vision_pos(AiVisionPosQuery query, AiVisionOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    const AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (query.observer_id == 0UL || !std::isfinite(query.x) || !std::isfinite(query.y) ||
        std::fabs(query.x) > kMaxCoordAbs || std::fabs(query.y) > kMaxCoordAbs) {
        return AiErr::kBadPos;
    }
    void* inst = st.fn.get_current_instance();
    if (inst == nullptr) {
        return AiErr::kNoInstance;
    }
    void* obs_raw = find_object_by_id(st, inst, query.observer_id);
    void* obs_player = resolve_owner_player(st, obs_raw);
    if (obs_player == nullptr) {
        return AiErr::kBadObserver;
    }
    bool vis = false;
    if (!call_can_see_position(st, inst, obs_player, {.x = query.x, .y = query.y}, vis)) {
        return AiErr::kUnavailable;
    }
    out->visible = vis;
    return AiErr::kOk;
}

struct VisionTargets {
    void* inst = nullptr;
    void* obs_player = nullptr;
    void* target = nullptr;
    Point2D pos{};
};

AiErr resolve_vision_targets(const AiHooksState& st, AiVisionObjQuery query, VisionTargets& out) {
    out.inst = st.fn.get_current_instance();
    if (out.inst == nullptr) {
        return AiErr::kNoInstance;
    }
    out.obs_player = resolve_owner_player(st, find_object_by_id(st, out.inst, query.observer_id));
    if (out.obs_player == nullptr) {
        return AiErr::kBadObserver;
    }
    out.target = find_object_by_id(st, out.inst, query.target_id);
    if (out.target == nullptr || is_delete_pending(st, out.target) || !read_object_pos(st, out.target, out.pos)) {
        return AiErr::kBadTarget;
    }
    return AiErr::kOk;
}

AiErr op_query_vision_obj(AiVisionObjQuery query, AiVisionOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    const AiHooksState& st = ai_state();
    if (const AiErr pre = check_armed_and_id(st, query.observer_id); pre != AiErr::kOk) {
        return pre;
    }
    if (query.target_id == 0UL) {
        return AiErr::kBadArgs;
    }
    VisionTargets vt{};
    if (const AiErr res = resolve_vision_targets(st, query, vt); res != AiErr::kOk) {
        return res;
    }
    const bool in_brush = call_object_state_fn(st.fn.is_object_in_state, vt.target, kStateInBrush);
    const bool hidden_type = in_brush || call_object_state_fn(st.fn.is_object_in_state, vt.target, kStateStealth);
    const bool is_revealed = call_object_state_fn(st.fn.is_object_in_state, vt.target, kStateRevealed);
    const void* target_owner = resolve_owner_player(st, vt.target);
    if (target_owner != nullptr && target_owner == vt.obs_player) {
        out->visible = true;
        out->in_brush = in_brush;
        return AiErr::kOk;
    }
    bool can_see_pos = false;
    if (!call_can_see_position(st, vt.inst, vt.obs_player, vt.pos, can_see_pos)) {
        return AiErr::kUnavailable;
    }
    const bool concealed = hidden_type && !is_revealed;
    out->visible = can_see_pos && !concealed;
    out->by_balloon = out->visible && hidden_type && is_revealed;
    out->in_brush = in_brush;
    return AiErr::kOk;
}

AiErr op_set_order_firewall(DWORD player_id, AiFirewallMode mode, const void* caller_vm) {
    AiHooksState& st = ai_state();
    if (const AiErr pre = check_armed_and_id(st, player_id); pre != AiErr::kOk) {
        return pre;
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
    recount_active_firewalls_locked(st);
    return AiErr::kOk;
}

AiErr begin_commander_locked(AiHooksState& st, const void* caller_vm, DWORD player_id, DWORD& depth_out) {
    const int tidx = get_or_alloc_thread_locked(st, GetCurrentThreadId());
    if (tidx < 0) {
        return AiErr::kFull;
    }
    ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
    if (slot.cmd_depth > 0UL && (slot.cmd_player_id != player_id || slot.cmd_vm != caller_vm)) {
        return AiErr::kBadArgs;
    }
    slot.cmd_vm = caller_vm;
    slot.cmd_player_id = player_id;
    slot.cmd_depth += 1UL;
    depth_out = slot.cmd_depth;
    return AiErr::kOk;
}

void end_commander_locked(AiHooksState& st, const void* caller_vm, DWORD player_id, DWORD& depth_out) {
    const int tidx = find_thread_locked(st, GetCurrentThreadId());
    if (tidx < 0) {
        return;
    }
    ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
    if (slot.cmd_depth == 0UL || slot.cmd_player_id != player_id || slot.cmd_vm != caller_vm) {
        depth_out = slot.cmd_depth;
        return;
    }
    slot.cmd_depth -= 1UL;
    if (slot.cmd_depth == 0UL) {
        slot.cmd_player_id = 0UL;
        slot.cmd_vm = nullptr;
        if (slot.lua_depth == 0UL) {
            slot = {};
            return;
        }
    }
    depth_out = slot.cmd_depth;
}

AiErr mutate_commander_bracket(const void* caller_vm, DWORD player_id, bool begin, DWORD* out_depth) {
    if (out_depth != nullptr) {
        *out_depth = 0UL;
    }
    AiHooksState& st = ai_state();
    if (const AiErr pre = check_armed_and_id(st, player_id); pre != AiErr::kOk) {
        return pre;
    }
    if (caller_vm == nullptr) {
        return AiErr::kBadArgs;
    }
    DWORD depth = 0UL;
    AiErr err = AiErr::kOk;
    {
        SrwExclusiveGuard guard(st.lock);
        if (begin) {
            err = begin_commander_locked(st, caller_vm, player_id, depth);
        } else {
            end_commander_locked(st, caller_vm, player_id, depth);
        }
        recount_active_cmd_brackets_locked(st);
    }
    if (out_depth != nullptr) {
        *out_depth = depth;
    }
    return err;
}

AiErr op_begin_commander_orders(const void* caller_vm, DWORD player_id, DWORD* out_depth) {
    return mutate_commander_bracket(caller_vm, player_id, true, out_depth);
}

AiErr op_end_commander_orders(const void* caller_vm, DWORD player_id, DWORD* out_depth) {
    return mutate_commander_bracket(caller_vm, player_id, false, out_depth);
}

AiErr op_get_firewall_stats(DWORD player_id, AiFirewallStatsOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    const AiHooksState& st = ai_state();
    if (const AiErr pre = check_armed_and_id(st, player_id); pre != AiErr::kOk) {
        return pre;
    }
    SrwSharedGuard guard(st.lock);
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

bool is_script_path_char(char c) {
    const bool lower = c >= 'a' && c <= 'z';
    const bool upper = c >= 'A' && c <= 'Z';
    const bool digit = c >= '0' && c <= '9';
    const bool punct = c == '_' || c == '-' || c == '/' || c == '.';
    return lower || upper || digit || punct;
}

bool valid_relative_script_path(std::string_view path) {
    if (path.empty() || path.size() >= kMaxAiScriptPathBytes) {
        return false;
    }
    if (path[0] == '/' || path[0] == '\\' || path[0] == '.') {
        return false;
    }
    for (std::size_t i = 0; i < path.size(); ++i) {
        if (!is_script_path_char(path[i])) {
            return false;
        }
        if (path[i] == '.' && i + 1U < path.size() && path[i + 1U] == '.') {
            return false;
        }
    }
    return true;
}

bool same_rule_selector(const AiSideScriptRule& a, const AiSideScriptRule& b) {
    return a.slot_bound == b.slot_bound && (!a.slot_bound || a.slot == b.slot) && a.faction == b.faction &&
           a.role == b.role && a.mode == b.mode;
}

bool valid_side_script_rule(const AiSideScriptRule& rule) {
    if (rule.slot_bound && (rule.slot < 0 || rule.slot > 15)) {
        return false;
    }
    if (rule.action == AiScriptAction::kReplace &&
        (rule.script_len == 0UL || rule.script_len >= kMaxAiScriptPathBytes ||
         !valid_relative_script_path({rule.script_path.data(), rule.script_len}))) {
        return false;
    }
    return true;
}

AiErr upsert_side_rule_locked(AiHooksState& st, const AiSideScriptRule& rule, DWORD& count_out) {
    for (DWORD i = 0; i < st.side_rule_count; ++i) {
        if (same_rule_selector(st.side_rules[i], rule)) {
            st.side_rules[i] = rule;
            count_out = st.side_rule_count;
            return AiErr::kOk;
        }
    }
    if (st.side_rule_count >= kMaxAiSideScriptRules) {
        return AiErr::kFull;
    }
    st.side_rules[st.side_rule_count] = rule;
    st.side_rule_count += 1UL;
    count_out = st.side_rule_count;
    return AiErr::kOk;
}

AiErr op_set_side_script_rule(const AiSideScriptRule* rule, DWORD* out_count) {
    if (out_count != nullptr) {
        *out_count = 0UL;
    }
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    if (rule == nullptr || !valid_side_script_rule(*rule)) {
        return AiErr::kBadArgs;
    }
    DWORD count = 0UL;
    AiErr err = AiErr::kOk;
    {
        SrwExclusiveGuard guard(st.lock);
        err = upsert_side_rule_locked(st, *rule, count);
    }
    if (err == AiErr::kOk && out_count != nullptr) {
        *out_count = count;
    }
    return err;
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

bool find_best_side_rule_locked(const AiHooksState& st, const AiSideScriptQuery& query, AiSideScriptRule& best_out) {
    bool found = false;
    unsigned best_score = 0U;
    for (DWORD i = 0; i < st.side_rule_count; ++i) {
        const AiSideScriptRule& r = st.side_rules[i];
        if (!rule_matches_query(r, query)) {
            continue;
        }
        const unsigned sc = rule_specificity(r);
        if (!found || sc >= best_score) {
            found = true;
            best_score = sc;
            best_out = r;
        }
    }
    return found;
}

void apply_disable_ai_if_live(const AiHooksState& st, const AiSideScriptQuery& query) {
    if (!query.has_player_id || query.player_id == 0UL || st.spec.log_only != 0UL ||
        st.fn.set_ai_player_enabled == nullptr) {
        return;
    }
    const void* inst = st.fn.get_current_instance();
    void* player = find_object_by_id(st, inst, query.player_id);
    if (player != nullptr && matches_rtti(st, player, AddrId::kRttiAiPlayer)) {
        st.fn.set_ai_player_enabled(player, false);
    }
}

AiErr op_resolve_side_script(const AiSideScriptQuery* query, AiSideScriptResult* out) {
    if (query == nullptr || out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {.action = AiScriptAction::kStock};
    const AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return AiErr::kUnavailable;
    }
    // Historical Battles and Tutorials are ALWAYS stock.
    if (query->is_historical || query->is_tutorial) {
        return AiErr::kOk;
    }
    AiSideScriptRule best{};
    bool found = false;
    {
        SrwSharedGuard guard(st.lock);
        found = find_best_side_rule_locked(st, *query, best);
    }
    // Human seats stay stock unless the matched rule explicitly opted in.
    if (!found || (query->is_human_seat && !best.allow_human_seat)) {
        return AiErr::kOk;
    }
    out->action = best.action;
    if (best.action == AiScriptAction::kReplace) {
        out->script_len = best.script_len;
        out->script_path = best.script_path;
    } else if (best.action == AiScriptAction::kDisable) {
        apply_disable_ai_if_live(st, *query);
    }
    return AiErr::kOk;
}

constexpr std::size_t kEvictChunk = 32U;

bool mark_dead_stances(const AiHooksState& st, const void* inst, const std::array<StanceIdentity, kEvictChunk>& ids,
                       std::size_t count, std::array<bool, kEvictChunk>& dead) {
    bool any_dead = false;
    for (std::size_t i = 0U; i < count; ++i) {
        if (ids[i].obj_id == 0UL) {
            continue;
        }
        void* probe = find_object_by_id(st, inst, ids[i].obj_id);
        if (!stance_target_valid(st, probe, ids[i])) {
            dead[i] = true;
            any_dead = true;
        }
    }
    return any_dead;
}

void evict_stance_chunk(AiHooksState& st, const void* inst, std::size_t base) {
    const std::size_t count = std::min(kEvictChunk, st.stances.size() - base);
    std::array<StanceIdentity, kEvictChunk> ids{};
    {
        SrwSharedGuard guard(st.lock);
        for (std::size_t i = 0U; i < count; ++i) {
            const StanceSlot& slot = st.stances[base + i];
            if (slot.used) {
                ids[i] = {.obj_id = slot.obj_id, .obj_ptr = slot.obj_ptr, .owner_player = slot.owner_player};
            }
        }
    }
    std::array<bool, kEvictChunk> dead{};
    if (!mark_dead_stances(st, inst, ids, count, dead)) {
        return;
    }
    SrwExclusiveGuard guard(st.lock);
    for (std::size_t i = 0U; i < count; ++i) {
        if (dead[i] && matches_stance_identity(st.stances[base + i], ids[i])) {
            st.stances[base + i] = {};
        }
    }
    recount_active_stances_locked(st);
}

void evict_dead_stances(AiHooksState& st, const void* inst) {
    // 32-slot chunks (~800B stack) stay well under Windows x64's 4KiB freestanding stack probe threshold.
    for (std::size_t base = 0U; base < st.stances.size(); base += kEvictChunk) {
        evict_stance_chunk(st, inst, base);
    }
}

int find_free_stance_locked(const AiHooksState& st) {
    for (std::size_t i = 0; i < st.stances.size(); ++i) {
        if (!st.stances[i].used) {
            return static_cast<int>(i);
        }
    }
    return -1;
}

struct StanceUpdate {
    StanceIdentity id{};
    AiUnitStance stance = AiUnitStance::kFireAtWill;
    bool disable_cpp_micro = false;
    bool has_hp = false;
    float cur_hp = 0.0F;
};

bool store_stance_locked(AiHooksState& st, const StanceUpdate& req, bool& prev_added_hold) {
    SrwExclusiveGuard guard(st.lock);
    int idx = find_stance_locked(st, req.id.obj_id);
    if (req.stance == AiUnitStance::kFireAtWill && !req.disable_cpp_micro) {
        if (idx >= 0) {
            const StanceSlot& cur = st.stances[static_cast<std::size_t>(idx)];
            prev_added_hold = matches_stance_identity(cur, req.id) && cur.added_hold_state;
            st.stances[static_cast<std::size_t>(idx)] = {};
            recount_active_stances_locked(st);
        }
        return true;
    }
    if (idx < 0) {
        idx = find_free_stance_locked(st);
    }
    if (idx < 0) {
        return false;
    }
    StanceSlot& slot = st.stances[static_cast<std::size_t>(idx)];
    prev_added_hold = matches_stance_identity(slot, req.id) && slot.added_hold_state;
    slot = {
        .used = true,
        .obj_id = req.id.obj_id,
        .obj_ptr = req.id.obj_ptr,
        .owner_player = req.id.owner_player,
        .stance = req.stance,
        .disable_cpp_micro = req.disable_cpp_micro,
        .added_hold_state = prev_added_hold,
        .has_hp_baseline = req.has_hp,
        .baseline_hp = req.cur_hp,
        .return_fire_triggered = false,
    };
    recount_active_stances_locked(st);
    return true;
}

void set_added_hold_flag(AiHooksState& st, StanceIdentity id, bool added) {
    SrwExclusiveGuard guard(st.lock);
    const int idx = find_stance_locked(st, id.obj_id);
    if (idx >= 0 && matches_stance_identity(st.stances[static_cast<std::size_t>(idx)], id)) {
        st.stances[static_cast<std::size_t>(idx)].added_hold_state = added;
    }
}

void sync_hold_fire_object_state(AiHooksState& st, void* obj, StanceIdentity id, bool want_hold, bool prev_added) {
    if (want_hold && !prev_added) {
        if (!call_object_state_fn(st.fn.is_object_in_state, obj, kStateHoldFire) &&
            call_object_state_fn(st.fn.add_object_state, obj, kStateHoldFire)) {
            set_added_hold_flag(st, id, true);
        }
    } else if (!want_hold && prev_added) {
        static_cast<void>(call_object_state_fn(st.fn.remove_object_state, obj, kStateHoldFire));
        set_added_hold_flag(st, id, false);
    }
}

AiErr op_set_unit_stance(DWORD company_id, AiUnitStance stance, bool disable_cpp_micro) {
    AiHooksState& st = ai_state();
    if (const AiErr pre = check_armed_and_id(st, company_id); pre != AiErr::kOk) {
        return pre;
    }
    if (st.spec.log_only != 0UL) {
        return AiErr::kLogOnly;
    }
    const void* inst = st.fn.get_current_instance();
    if (inst == nullptr) {
        return AiErr::kNoInstance;
    }
    void* obj = find_object_by_id(st, inst, company_id);
    if (obj == nullptr || is_delete_pending(st, obj)) {
        return AiErr::kBadTarget;
    }
    const void* owner = resolve_owner_player(st, obj);
    if (!is_non_human_owner(st, owner)) {
        return AiErr::kBadTarget;
    }
    float cur_hp = 0.0F;
    const bool has_hp = read_object_hp(st, obj, cur_hp);
    if (stance == AiUnitStance::kReturnFire && !has_hp) {
        return AiErr::kBadTarget;
    }
    const StanceIdentity id{.obj_id = company_id, .obj_ptr = obj, .owner_player = owner};
    const StanceUpdate req{
        .id = id,
        .stance = stance,
        .disable_cpp_micro = disable_cpp_micro,
        .has_hp = has_hp,
        .cur_hp = cur_hp,
    };
    bool prev_added_hold = false;
    if (!store_stance_locked(st, req, prev_added_hold)) {
        evict_dead_stances(st, inst);
        if (!store_stance_locked(st, req, prev_added_hold)) {
            return AiErr::kFull;
        }
    }
    sync_hold_fire_object_state(st, obj, id, stance == AiUnitStance::kHoldFire, prev_added_hold);
    return AiErr::kOk;
}

AiErr op_get_unit_stance(DWORD company_id, AiUnitStanceOut* out) {
    if (out == nullptr) {
        return AiErr::kBadArgs;
    }
    *out = {};
    AiHooksState& st = ai_state();
    if (const AiErr pre = check_armed_and_id(st, company_id); pre != AiErr::kOk) {
        return pre;
    }
    StanceSlot snap{};
    if (!read_stance_snapshot(st, company_id, snap)) {
        return AiErr::kOk;
    }
    const void* inst = st.fn.get_current_instance();
    if (inst != nullptr) {
        const StanceIdentity snap_id{.obj_id = snap.obj_id, .obj_ptr = snap.obj_ptr, .owner_player = snap.owner_player};
        void* obj = find_object_by_id(st, inst, company_id);
        if (!stance_target_valid(st, obj, snap_id)) {
            evict_stance_if_matching(st, snap_id);
            return AiErr::kOk;
        }
    }
    out->stance = snap.stance;
    out->disable_cpp_micro = snap.disable_cpp_micro;
    return AiErr::kOk;
}

bool op_has_active_firewall() {
    const AiHooksState& st = ai_state();
    return st.active_firewall_count.load(std::memory_order_acquire) != 0U ||
           st.active_cmd_bracket_count.load(std::memory_order_acquire) != 0U;
}

void op_on_lua_call_enter(const void* vm, bool is_map_script) {
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    const int tidx = get_or_alloc_thread_locked(st, GetCurrentThreadId());
    if (tidx >= 0) {
        ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
        if (slot.lua_depth < kMaxCallFrames) {
            slot.frames[slot.lua_depth] = {.vm = vm, .is_map_script = is_map_script};
        }
        slot.lua_depth += 1UL;
    }
}

bool thread_has_active_vm_frame(const ThreadCallSlot& slot, const void* vm) {
    const std::size_t rem = std::min<std::size_t>(slot.lua_depth, kMaxCallFrames);
    for (std::size_t i = 0; i < rem; ++i) {
        if (slot.frames[i].vm == vm) {
            return true;
        }
    }
    return false;
}

const void* pop_lua_call_frame_locked(ThreadCallSlot& slot, const void* fallback_vm) {
    const void* exiting_vm = fallback_vm;
    if (slot.lua_depth > 0UL) {
        slot.lua_depth -= 1UL;
        if (slot.lua_depth < kMaxCallFrames) {
            if (slot.frames[slot.lua_depth].vm != nullptr) {
                exiting_vm = slot.frames[slot.lua_depth].vm;
            }
            slot.frames[slot.lua_depth] = {};
        }
    }
    return exiting_vm;
}

void op_on_lua_call_exit(const void* vm, bool pop_frame) {
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    const int tidx = find_thread_locked(st, GetCurrentThreadId());
    if (tidx < 0) {
        return;
    }
    ThreadCallSlot& slot = st.threads[static_cast<std::size_t>(tidx)];
    const void* exiting_vm = pop_frame ? pop_lua_call_frame_locked(slot, vm) : vm;
    // Auto-reset any leaked commander-order bracket whenever the last active frame for cmd_vm exits.
    if (slot.cmd_vm != nullptr && slot.cmd_vm == exiting_vm && !thread_has_active_vm_frame(slot, slot.cmd_vm)) {
        slot.cmd_vm = nullptr;
        slot.cmd_player_id = 0UL;
        slot.cmd_depth = 0UL;
        recount_active_cmd_brackets_locked(st);
    }
    if (slot.lua_depth == 0UL && slot.cmd_depth == 0UL) {
        slot = {};
    }
}

std::uint32_t clear_vm_firewalls_locked(AiHooksState& st, const void* vm) {
    std::uint32_t cleared_fw = 0U;
    for (auto& fw : st.firewalls) {
        if (fw.used && fw.owner_vm == vm) {
            cleared_fw += fw.mode != AiFirewallMode::kOff ? 1U : 0U;
            fw = {};
        }
    }
    recount_active_firewalls_locked(st);
    return cleared_fw;
}

void scrub_thread_vm_locked(ThreadCallSlot& th, const void* vm) {
    if (th.cmd_vm == vm) {
        th.cmd_vm = nullptr;
        th.cmd_player_id = 0UL;
        th.cmd_depth = 0UL;
    }
    const std::size_t n = std::min<std::size_t>(th.lua_depth, kMaxCallFrames);
    for (std::size_t i = 0; i < n; ++i) {
        if (th.frames[i].vm == vm) {
            th.frames[i].vm = nullptr;
        }
    }
    if (th.lua_depth == 0UL && th.cmd_depth == 0UL) {
        th = {};
    }
}

void op_on_vm_closed(const void* vm) {
    if (vm == nullptr) {
        return;
    }
    AiHooksState& st = ai_state();
    std::uint32_t cleared_fw = 0U;
    {
        SrwExclusiveGuard guard(st.lock);
        cleared_fw = clear_vm_firewalls_locked(st, vm);
        for (auto& th : st.threads) {
            if (th.used) {
                scrub_thread_vm_locked(th, vm);
            }
        }
        recount_active_cmd_brackets_locked(st);
    }
    if (cleared_fw > 0U && st.armed.load(std::memory_order_acquire)) {
        std::array<char, 96> body{};
        const int n = _snprintf(body.data(), body.size(), "event=ai_vm_close_reset cleared_fw=%u", cleared_fw);
        emit_ai_fmt(st.host, {.data = body.data(), .len = n, .cap = body.size()});
    }
}

struct BattleResetCounts {
    std::uint32_t fw = 0U;
    std::uint32_t stances = 0U;
    std::uint32_t side_rules = 0U;
};

bool should_clear_side_rules(const char* reason) {
    if (reason == nullptr) {
        return false;
    }
    const std::string_view sv(reason);
    return sv == "load_save" || sv == "session_wipe";
}

BattleResetCounts clear_battle_tables_locked(AiHooksState& st, bool clear_side_rules) {
    BattleResetCounts cnt{};
    for (auto& fw : st.firewalls) {
        cnt.fw += (fw.used && fw.mode != AiFirewallMode::kOff) ? 1U : 0U;
        fw = {};
    }
    for (auto& th : st.threads) {
        th = {};
    }
    for (auto& u : st.stances) {
        cnt.stances += u.used ? 1U : 0U;
        u = {};
    }
    if (clear_side_rules) {
        cnt.side_rules = static_cast<std::uint32_t>(st.side_rule_count);
        st.side_rule_count = 0UL;
        st.side_rules = {};
    }
    st.active_firewall_count.store(0U, std::memory_order_release);
    st.active_cmd_bracket_count.store(0U, std::memory_order_release);
    st.active_stance_count.store(0U, std::memory_order_release);
    return cnt;
}

void op_on_battle_reset(const char* reason) {
    AiHooksState& st = ai_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return;
    }
    BattleResetCounts cnt{};
    {
        SrwExclusiveGuard guard(st.lock);
        cnt = clear_battle_tables_locked(st, should_clear_side_rules(reason));
    }
    if (cnt.fw > 0U || cnt.stances > 0U || cnt.side_rules > 0U) {
        std::array<char, 160> body{};
        const int n =
            _snprintf(body.data(), body.size(), "event=ai_battle_reset reason=%s fw=%u stances=%u side_rules=%u",
                      reason != nullptr ? reason : "unknown", cnt.fw, cnt.stances, cnt.side_rules);
        emit_ai_fmt(st.host, {.data = body.data(), .len = n, .cap = body.size()});
    }
}

void op_on_all_vms_closed() {
    AiHooksState& st = ai_state();
    SrwExclusiveGuard guard(st.lock);
    static_cast<void>(clear_battle_tables_locked(st, false));
    // Note: side_rules intentionally persist across Strategic -> Tactical VM transitions.
}

std::array<void*, ai_hooks_spec::kHookCount> detour_table() {
    return {
        reinterpret_cast<void*>(&detour_order_object),
        reinterpret_cast<void*>(&detour_order_garrison),
        reinterpret_cast<void*>(&detour_order_ungarrison),
        reinterpret_cast<void*>(&detour_order_target_obj),
        reinterpret_cast<void*>(&detour_order_target_pos),
        reinterpret_cast<void*>(&detour_order_no_target),
        reinterpret_cast<void*>(&detour_set_formation),
        reinterpret_cast<void*>(&detour_retreat_company),
        reinterpret_cast<void*>(&detour_ability_target_obj),
        reinterpret_cast<void*>(&detour_ability_target_pos),
        reinterpret_cast<void*>(&detour_ability_no_target),
        reinterpret_cast<void*>(&detour_ability_lead_target),
        reinterpret_cast<void*>(&detour_create_structure<void*, const char*, float, float, float, bool, bool>),
        reinterpret_cast<void*>(&detour_call_reinforcement<void*, const char*, float, float, void*, void*>),
        reinterpret_cast<void*>(&detour_prebattle_arty),
        reinterpret_cast<void*>(&detour_strategic_event),
        reinterpret_cast<void*>(&detour_auto_acquire),
    };
}

bool preflight_ai_hooks(const ObserveHost& host, const AiHooksSpec& layout, HookErr& err) {
    for (const unsigned long rva : layout.addrs) {
        if (rva == 0UL || rva >= host.image_size) {
            err = HookErr::kBounds;
            return false;
        }
    }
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

void store_hook_err(HookErr* out, HookErr err) {
    if (out != nullptr) {
        *out = err;
    }
}

DWORD install_all_ai_hooks(const ObserveHost& host, const AiHooksSpec& layout, AiHooksState& st, HookErr& err) {
    const auto detours = detour_table();
    DWORD installed = 0UL;
    for (std::size_t i = 0; i < ai_hooks_spec::kHookCount; ++i) {
        const HookSpec& h = layout.hooks[i];
        const HookRequest req{
            .rva = h.rva,
            .patch_len = h.patch_len,
            .prologue_len = h.prologue_len,
            .prologue = h.prologue.data(),
            .detour = detours[i],
            .trampoline_out = &st.orig[i],
        };
        const HookInstallResult res = host.install_hook(&req);
        if (res.ok == 0UL) {
            err = res.error;
            return 0UL;
        }
        installed += 1UL;
    }
    err = HookErr::kNone;
    return installed;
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
        .has_active_firewall = &op_has_active_firewall,
        .on_lua_call_enter = &op_on_lua_call_enter,
        .on_lua_call_exit = &op_on_lua_call_exit,
        .on_vm_closed = &op_on_vm_closed,
        .on_all_vms_closed = &op_on_all_vms_closed,
        .on_battle_reset = &op_on_battle_reset,
    };
}

} // namespace

void reset_ai_battle_state(const char* reason) {
    op_on_battle_reset(reason);
}

DWORD arm_ai_hooks(const ObserveHost* host, const AiHooksSpec* layout, AiHooksOps* ops_out, HookErr* hook_err) {
    HookErr err = HookErr::kBounds;
    store_hook_err(hook_err, err);
    if (layout == nullptr || ops_out == nullptr || !valid_observe_host(host, layout->image_size) || host->client_only) {
        return 0UL;
    }
    AiHooksState& st = ai_state();
    if (st.armed.load(std::memory_order_acquire)) {
        store_hook_err(hook_err, HookErr::kCasRace);
        return 0UL;
    }
    if (!preflight_ai_hooks(*host, *layout, err)) {
        store_hook_err(hook_err, err);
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
    const DWORD installed = install_all_ai_hooks(*host, *layout, st, err);
    store_hook_err(hook_err, err);
    if (installed == 0UL) {
        return 0UL;
    }
    st.armed.store(true, std::memory_order_release);
    populate_ai_ops(*ops_out);
    return installed;
}

} // namespace tgwv2
