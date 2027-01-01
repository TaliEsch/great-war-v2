#include <windows.h>

#include <array>
#include <atomic>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <tuple>
#include <utility>

#include "carryover_spec.hpp"
#include "step.hpp"

namespace tgwv2 {
namespace {

using bridge_spec::ApiSpec;
using bridge_spec::HookSpec;
using carryover_spec::AddrId;
using carryover_spec::CarryoverSpec;
using carryover_spec::HelperId;
using carryover_spec::OffId;

using RecreateStateFn = void(__fastcall*)(void* self);
using CacheDataFn = void(__fastcall*)(void* self);
using LoadSaveFn = bool(__fastcall*)(void* mgr, const void* settings, void* instance);

using GetCurrentInstanceFn = void*(__fastcall*)();
using FindObjectByIdFn = void*(__fastcall*)(void* obj_mgr, std::uint32_t obj_id);
using GetCompByTypeIdFn = void*(__fastcall*)(void* game_obj, std::uint16_t comp_type_id);
using DamageCtxCtorFn = void*(__fastcall*)(void* ctx);
using DamageCtxDtorFn = void(__fastcall*)(void* ctx);
using ApplyDamageFn = float(__fastcall*)(void* damageable_comp, void* ctx);
using SellStructureFn = bool(__fastcall*)(void* structure_comp, bool force_sell);
using UpgradeStructureFn = std::uint32_t(__fastcall*)(void* grid, const void* target_type, void* builder_obj,
                                                      void* old_struct_obj, void* payer, std::uint8_t check_cost,
                                                      float build_time);
using GetConnectorPointsFn = void*(__fastcall*)(void* trench_comp, void* out_vec);
using GetAdjacentEdgesFn = void(__fastcall*)(const void* grid_pt, void* out_vec);
using GetObjectOnEdgeFn = void*(__fastcall*)(void* tri_grid, const void* grid_edge);
using EngineFreeFn = void(__fastcall*)(void* ptr);
using GetObjectTypeFn = const void*(__fastcall*)(const char* type_name);
using GetTypeCompFn = const void*(__fastcall*)(const void* obj_type, std::uint16_t comp_id);
using PlaceEntDefaultFn = void*(__fastcall*)(void* ent);
using PlaceEntInitFn = void*(__fastcall*)(void* ent, const void* player, const void* obj_type, const float* xy2,
                                          const float* rot3);
using PlaceEntDtorFn = void(__fastcall*)(void* ignore_set);
using FindSnapFn = void(__fastcall*)(const void* obj_type, const void* player, const float* pos3, float angle_rad,
                                     void* out_set, const void* ignore_obj);
using ValidatePlaceFn = bool(__fastcall*)(const void* query, void* result);
using GetObjectRemainsLifetimeFn = float(__fastcall*)(void* death_comp, bool flag);
using EngineAllocFn = void*(__fastcall*)(std::size_t bytes);
using SetClearFn = void(__fastcall*)(void* tree, void* tree_copy);
using GetTerrainRegionBitsFn = std::uint32_t(__fastcall*)(float x, float y);
using NoArgVCallFn = void*(__fastcall*)(void* self);

// Sentinel written to the engine's current tactical region ID when no tactical battle is active.
constexpr std::uint32_t kNoTacticalRegion = 0x7FFFU;
constexpr std::uint16_t kInvalidCompId = 0xFFFFU;
// Direct non-weapon damage flag passed in the engine's persistence damage replay idiom.
constexpr std::uint32_t kDamageDirectFlag = 8U;
// Stack buffer size with safety headroom for the engine's damage context struct across ctor/dtor.
constexpr std::size_t kDamageCtxBytes = 0x80U;
constexpr std::size_t kMaxOccSlots = 64U;
constexpr std::size_t kMsvcVecBytes = 24U;
constexpr std::size_t kGridPtBytes = 8U;
constexpr std::size_t kGridEdgeBytes = 12U;
constexpr std::size_t kMaxAdjEdges = 16U;
constexpr std::size_t kMsvcBigAllocThreshold = 0x1000U;
// Placement query layout: 4 entity slots (candidate + 3 optional builder/replaced/existing slots) followed by
// 4 flag bytes {is_snapped, has_snap_target, ignore_upgradable, skip_fog_range}, padded to 8-byte tail alignment.
constexpr std::size_t kPlaceSlotCount = 4U;
constexpr std::size_t kPlaceTailBytes = 8U;
// MSVC x64 std::_Tree_node<void*> sentinel/node size (3 pointers + color/isnil + padding + value = 40 bytes).
constexpr std::size_t kRbNodeBytes = 0x28U;
constexpr std::size_t kMaxRttiHops = 16U;
constexpr float kMaxCoordAbs = 1000000.0F;
constexpr float kMaxVetoRadius = 100000.0F;
constexpr std::uint32_t kUpgradeRefusedId = 0xFFFFU;
// Placement refusal reason code 13 ("Failed Additional Constraint").
constexpr std::uint32_t kPlaceRefusedConstraint = 13U;
constexpr float kMaxFacingAbs = 36000.0F;
// Engine placement queries add +90 degrees to Request_Create_Structure's z_facing_degrees convention.
constexpr float kFacingQuarterTurnDeg = 90.0F;
constexpr float kDegToRad = 0.017453292519943295F;
constexpr unsigned kDeletePendingBit = 59U;
constexpr float kMaxReasonableHp = 1000000.0F;
constexpr DWORD kMaxScopedRegion = 32766UL;
constexpr DWORD kMaxScopedDepth = 16UL;
constexpr DWORD kMaxScopedBattleCount = 65535UL;
constexpr float kServerTankWreckMinSec = 299.0F;
constexpr float kServerTankWreckMaxSec = 301.0F;
constexpr float kServerPermanentRemainsSec = -1.0F;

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

const char* leaf_cstr(const maps::LeafName& leaf) {
    return leaf.len > 0U ? leaf.text.data() : "UNKNOWN";
}

const char* rule_mode_cstr(const RecreateRule& rule) {
    return rule.leaf_bound ? leaf_cstr(rule.leaf) : "OVERRIDE";
}

SuppressedRecreateInfo make_suppressed_from_rule(const RecreateRule& rule, const TacticalLaunchInfo& launch) {
    const bool has_count = launch.battle_count >= 0 && std::cmp_less_equal(launch.battle_count, kMaxScopedBattleCount);
    return {
        .suppressed = true,
        .has_count = has_count,
        .has_leaf = rule.leaf_bound && rule.leaf.len > 0U,
        .faction = rule.faction,
        .region = rule.region,
        .depth = rule.depth,
        .battle_count = has_count ? static_cast<DWORD>(launch.battle_count) : 0UL,
        .leaf = rule.leaf_bound ? rule.leaf : maps::LeafName{},
    };
}

SuppressedRecreateInfo make_suppressed_recreate(const RecreateReq& req, const TacticalLaunchInfo& launch) {
    const bool has_count = launch.battle_count >= 0 && std::cmp_less_equal(launch.battle_count, kMaxScopedBattleCount);
    return {
        .suppressed = true,
        .has_count = has_count,
        .has_leaf = req.leaf_bound && req.leaf.len > 0U,
        .faction = req.faction,
        .region = req.region,
        .depth = req.depth,
        .battle_count = has_count ? static_cast<DWORD>(launch.battle_count) : 0UL,
        .leaf = req.leaf_bound ? req.leaf : maps::LeafName{},
    };
}

constexpr const char* launch_faction_name(maps::FactionKey f) {
    switch (f) {
    case maps::FactionKey::kAllied:
        return "ALLIED";
    case maps::FactionKey::kGerman:
        return "GERMAN";
    case maps::FactionKey::kAny:
    default:
        return "UNKNOWN";
    }
}

struct HelperFns {
    GetCurrentInstanceFn get_current_instance = nullptr;
    GetCompByTypeIdFn get_comp_by_type_id = nullptr;
    ApplyDamageFn apply_damage = nullptr;
    DamageCtxCtorFn damage_ctx_ctor = nullptr;
    DamageCtxDtorFn damage_ctx_dtor = nullptr;
    GetConnectorPointsFn get_connector_points = nullptr;
    GetAdjacentEdgesFn get_adjacent_edges = nullptr;
    GetObjectOnEdgeFn get_object_on_edge = nullptr;
    EngineFreeFn engine_free = nullptr;
    GetObjectTypeFn get_object_type = nullptr;
    GetTypeCompFn get_type_comp = nullptr;
    PlaceEntDefaultFn place_ent_default = nullptr;
    PlaceEntInitFn place_ent_init = nullptr;
    PlaceEntDtorFn place_ent_dtor = nullptr;
    FindSnapFn find_snap = nullptr;
    EngineAllocFn engine_alloc = nullptr;
    SetClearFn set_clear = nullptr;
    GetTerrainRegionBitsFn get_terrain_region_bits = nullptr;
};

struct CarryoverState {
    ObserveHost host{};
    CarryoverSpec spec{};
    HelperFns fns{};
    void* orig_recreate = nullptr;
    void* orig_cache_data = nullptr;
    void* orig_load_save = nullptr;
    void* orig_sell_structure = nullptr;
    void* orig_upgrade_structure = nullptr;
    void* orig_validate_place = nullptr;
    void* orig_remains_lifetime = nullptr;
    std::atomic<std::uint32_t> remains_logged_mask{0U};
    std::atomic<bool> armed{false};
    SRWLOCK state_lock = SRWLOCK_INIT;
    RecreateReq recreate_req{};
    std::array<RecreateRule, kMaxRecreateRules> recreate_rules{};
    std::size_t recreate_rule_count = 0U;
    std::array<VetoCircle, kMaxVetoCircles> veto_circles{};
    std::atomic<std::uint32_t> veto_circle_count{0U};
    std::atomic<std::uint32_t> veto_region_union{0U};
    TacticalLaunchInfo last_launch{};
    SuppressedRecreateInfo last_suppressed{};
    std::atomic<bool> battle_cached{false};
    std::atomic<bool> tactical_return{false};
    std::atomic<BeforeCacheNotifyFn> before_cache_notify{nullptr};
};

CarryoverState& carryover_state() {
    static CarryoverState state{};
    return state;
}

void emit_event(std::string_view body) {
    emit_utc_log_line(carryover_state().host, body);
}

unsigned long spec_addr(const CarryoverSpec& sp, AddrId id) {
    return sp.addrs[static_cast<std::size_t>(id)];
}

unsigned long spec_off(const CarryoverSpec& sp, OffId id) {
    return sp.offsets[static_cast<std::size_t>(id)];
}

template <typename T> bool read_pod_at(const void* base, std::size_t offset, T& out) {
    if (base == nullptr) {
        return false;
    }
    const auto* ptr = static_cast<const unsigned char*>(base) + offset;
    if (!readable_range(ptr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, ptr, sizeof(out));
    return true;
}

bool read_finite_float_at(const void* base, std::size_t offset, float& out) {
    return read_pod_at(base, offset, out) && std::isfinite(out);
}

bool read_uptr(const void* base, std::size_t offset, std::uintptr_t& out) {
    return read_pod_at(base, offset, out);
}

void* uptr_to_void(std::uintptr_t addr) {
    void* ptr = nullptr;
    std::memcpy(static_cast<void*>(&ptr), &addr, sizeof(ptr));
    return ptr;
}

bool read_tactical_region_id(const CarryoverState& st, std::uint32_t& out) {
    const auto* addr = st.host.image_base + spec_addr(st.spec, AddrId::kGlobalTacticalRegionId);
    if (!readable_range(addr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(out));
    return true;
}

bool read_instance_strategic_ptr(const CarryoverState& st, std::uintptr_t& strat_ptr) {
    if (st.fns.get_current_instance == nullptr) {
        return false;
    }
    const void* inst = st.fns.get_current_instance();
    if (inst == nullptr) {
        return false;
    }
    std::uintptr_t settings_addr = 0;
    if (!read_uptr(inst, spec_off(st.spec, OffId::kInstSettings), settings_addr) || settings_addr == 0U) {
        return false;
    }
    return read_uptr(uptr_to_void(settings_addr), spec_off(st.spec, OffId::kSettingsStrategic), strat_ptr);
}

bool is_tactical_instance(const CarryoverState& st) {
    std::uintptr_t strat_ptr = 0;
    // Strategic instances carry a non-null strategic-context pointer; tactical instances have null.
    return read_instance_strategic_ptr(st, strat_ptr) && strat_ptr == 0U;
}

bool is_strategic_instance(const CarryoverState& st) {
    std::uintptr_t strat_ptr = 0;
    return read_instance_strategic_ptr(st, strat_ptr) && strat_ptr != 0U;
}

bool read_double_deref_comp_id(const CarryoverState& st, AddrId global_rva, std::uint16_t& out) {
    const auto* slot = st.host.image_base + spec_addr(st.spec, global_rva);
    std::uintptr_t ptr_val = 0;
    if (!readable_range(slot, sizeof(ptr_val))) {
        return false;
    }
    std::memcpy(&ptr_val, slot, sizeof(ptr_val));
    const void* id_ptr = uptr_to_void(ptr_val);
    if (id_ptr == nullptr || !readable_range(id_ptr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, id_ptr, sizeof(out));
    return out != kInvalidCompId;
}

bool match_dual_vtable(const CarryoverState& st, const void* comp, AddrId primary, AddrId secondary, OffId sec_off) {
    std::uintptr_t vt0 = 0;
    std::uintptr_t vt1 = 0;
    if (!read_uptr(comp, 0U, vt0) || !read_uptr(comp, spec_off(st.spec, sec_off), vt1)) {
        return false;
    }
    const auto base = reinterpret_cast<std::uintptr_t>(st.host.image_base);
    return vt0 == base + spec_addr(st.spec, primary) && vt1 == base + spec_addr(st.spec, secondary);
}

void* find_game_object(const CarryoverState& st, DWORD obj_id) {
    if (obj_id == 0UL || st.fns.get_current_instance == nullptr) {
        return nullptr;
    }
    const void* inst = st.fns.get_current_instance();
    if (inst == nullptr) {
        return nullptr;
    }
    std::uintptr_t mgr_addr = 0;
    if (!read_uptr(inst, spec_off(st.spec, OffId::kInstObjMgr), mgr_addr) || mgr_addr == 0U) {
        return nullptr;
    }
    void* mgr = uptr_to_void(mgr_addr);
    std::uintptr_t vt_addr = 0;
    if (!read_uptr(mgr, 0U, vt_addr) ||
        !in_image_range(st.host.image_base, st.host.image_size, vt_addr,
                        spec_off(st.spec, OffId::kObjMgrFindVslot) + sizeof(std::uintptr_t))) {
        return nullptr;
    }
    std::uintptr_t fn_addr = 0;
    if (!read_uptr(uptr_to_void(vt_addr), spec_off(st.spec, OffId::kObjMgrFindVslot), fn_addr) ||
        !in_image_range(st.host.image_base, st.host.image_size, fn_addr, 1U) ||
        !executable_addr(uptr_to_void(fn_addr))) {
        return nullptr;
    }
    FindObjectByIdFn find_fn = nullptr;
    std::memcpy(static_cast<void*>(&find_fn), &fn_addr, sizeof(find_fn));
    return find_fn(mgr, obj_id);
}

void* lookup_component(const CarryoverState& st, void* obj, AddrId comp_global) {
    std::uint16_t comp_id = kInvalidCompId;
    if (obj == nullptr || st.fns.get_comp_by_type_id == nullptr ||
        !read_double_deref_comp_id(st, comp_global, comp_id)) {
        return nullptr;
    }
    return st.fns.get_comp_by_type_id(obj, comp_id);
}

struct VecBounds {
    std::uintptr_t first = 0;
    std::uintptr_t last = 0;
    std::uintptr_t end = 0;
};

bool read_vec_bounds(const void* vec_ptr, std::size_t elem_size, std::size_t max_elems, VecBounds& out) {
    if (vec_ptr == nullptr || !readable_range(vec_ptr, kMsvcVecBytes)) {
        return false;
    }
    std::memcpy(&out, vec_ptr, sizeof(out));
    if (out.first == 0U && out.last == 0U) {
        return true;
    }
    if (out.first == 0U || out.first > out.last || out.last > out.end) {
        return false;
    }
    const std::uintptr_t span = out.last - out.first;
    return (span % elem_size) == 0U && (span / elem_size) <= max_elems &&
           (span == 0U || readable_range(uptr_to_void(out.first), span));
}

bool slot_has_occupant(const void* slot_vec) {
    VecBounds refs{};
    if (!read_vec_bounds(slot_vec, sizeof(std::uintptr_t), kMaxOccSlots, refs)) {
        // Fail closed: treat unreadable occupation vector as occupied so remove refuses.
        return true;
    }
    for (std::uintptr_t cur = refs.first; cur < refs.last; cur += sizeof(std::uintptr_t)) {
        std::uintptr_t ref_ptr = 0;
        std::memcpy(&ref_ptr, uptr_to_void(cur), sizeof(ref_ptr));
        if (ref_ptr != 0U) {
            return true;
        }
    }
    return false;
}

bool read_damageable_sample(const CarryoverState& st, const void* comp, HealthSample& out) {
    const auto* bytes = static_cast<const unsigned char*>(comp);
    const unsigned long off_cur = spec_off(st.spec, OffId::kDmgCurHp);
    const unsigned long off_max = spec_off(st.spec, OffId::kDmgMaxHp);
    if (!readable_range(bytes + off_cur, sizeof(float)) || !readable_range(bytes + off_max, sizeof(float))) {
        return false;
    }
    std::memcpy(&out.current, bytes + off_cur, sizeof(float));
    std::memcpy(&out.max, bytes + off_max, sizeof(float));
    return std::isfinite(out.current) && std::isfinite(out.max) && out.max > 0.0F && out.max <= kMaxReasonableHp &&
           out.current >= -kMaxReasonableHp && out.current <= (out.max * 10.0F) + 1.0F;
}

constexpr bool valid_recreate_req(const RecreateReq& req) {
    if (req.allow) {
        return !req.scoped && !req.count_bound && !req.leaf_bound && req.faction == maps::FactionKey::kAny;
    }
    if (!req.scoped) {
        return !req.count_bound && !req.leaf_bound && req.faction == maps::FactionKey::kAny;
    }
    const bool valid_faction = req.faction == maps::FactionKey::kAllied || req.faction == maps::FactionKey::kGerman;
    const bool valid_count = !req.count_bound || req.battle_count <= kMaxScopedBattleCount;
    if (!valid_faction || !valid_count || req.region < 1UL || req.region > kMaxScopedRegion) {
        return false;
    }
    if (req.depth == 1UL) {
        return req.count_bound && req.leaf_bound && req.leaf.len > 0U && req.leaf.crc32 != 0U;
    }
    // Keep legacy 4/5-arg one-shot overrides restricted to depth >= 2; depth-1 custom overrides use standing rules.
    return !req.leaf_bound && req.depth >= 2UL && req.depth <= kMaxScopedDepth;
}

void log_native_recreate(const RecreateReq& req, bool dry) {
    const int dry_i = dry ? 1 : 0;
    const int allow_i = req.allow ? 1 : 0;
    std::array<char, 384> msg{};
    int n = 0;
    if (req.scoped && req.leaf_bound) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_native_recreate dry_run=%d allow=0 target_region=%lu target_depth=%lu "
                      "target_faction=%s target_count=%lu target_leaf=%s",
                      dry_i, req.region, req.depth, launch_faction_name(req.faction), req.battle_count,
                      leaf_cstr(req.leaf));
    } else if (req.scoped && req.count_bound) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_native_recreate dry_run=%d allow=0 target_region=%lu target_depth=%lu "
                      "target_faction=%s target_count=%lu",
                      dry_i, req.region, req.depth, launch_faction_name(req.faction), req.battle_count);
    } else if (req.scoped) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_native_recreate dry_run=%d allow=0 target_region=%lu target_depth=%lu "
                      "target_faction=%s",
                      dry_i, req.region, req.depth, launch_faction_name(req.faction));
    } else {
        n = _snprintf(msg.data(), msg.size(), "event=df_native_recreate dry_run=%d allow=%d", dry_i, allow_i);
    }
    if (n > 0 && std::cmp_less(n, msg.size())) {
        emit_event({msg.data(), static_cast<std::size_t>(n)});
    }
}

CarryErr op_set_native_recreate(RecreateReq req) {
    CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return CarryErr::kUnavailable;
    }
    if (!valid_recreate_req(req)) {
        return CarryErr::kBadRange;
    }
    const bool dry = st.spec.log_only != 0UL;
    log_native_recreate(req, dry);
    if (dry) {
        return CarryErr::kLogOnly;
    }
    const SrwExclusiveGuard guard(st.state_lock);
    st.recreate_req = req;
    return CarryErr::kOk;
}

constexpr bool valid_recreate_rule(const RecreateRule& rule) {
    const bool valid_faction = rule.faction == maps::FactionKey::kAllied || rule.faction == maps::FactionKey::kGerman;
    const bool valid_region = rule.region >= 1UL && rule.region <= kMaxScopedRegion;
    const bool valid_depth = rule.depth >= 1UL && rule.depth <= kMaxScopedDepth;
    const bool valid_leaf = !rule.leaf_bound || (rule.leaf.len > 0U && rule.leaf.crc32 != 0U);
    return valid_faction && valid_region && valid_depth && valid_leaf;
}

bool same_recreate_rule(const RecreateRule& a, const RecreateRule& b) {
    if (a.region != b.region || a.depth != b.depth || a.faction != b.faction || a.leaf_bound != b.leaf_bound) {
        return false;
    }
    return !a.leaf_bound || maps::same_leaf_name(a.leaf, b.leaf);
}

CarryErr op_clear_native_recreate_rules() {
    CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return CarryErr::kUnavailable;
    }
    const bool dry = st.spec.log_only != 0UL;
    std::size_t cleared = 0U;
    {
        const SrwExclusiveGuard guard(st.state_lock);
        cleared = st.recreate_rule_count;
        if (!dry) {
            st.recreate_rule_count = 0U;
        }
    }
    std::array<char, 128> msg{};
    const int n = _snprintf(msg.data(), msg.size(), "event=df_recreate_rules_clear dry_run=%d cleared=%lu", dry ? 1 : 0,
                            static_cast<unsigned long>(cleared));
    if (n > 0 && std::cmp_less(n, msg.size())) {
        emit_event({msg.data(), static_cast<std::size_t>(n)});
    }
    return dry ? CarryErr::kLogOnly : CarryErr::kOk;
}

CarryErr insert_recreate_rule(CarryoverState& st, const RecreateRule& rule, bool dry) {
    const SrwExclusiveGuard guard(st.state_lock);
    for (std::size_t i = 0; i < st.recreate_rule_count; ++i) {
        if (same_recreate_rule(st.recreate_rules[i], rule)) {
            return CarryErr::kDuplicate;
        }
    }
    if (st.recreate_rule_count >= kMaxRecreateRules) {
        return CarryErr::kFull;
    }
    if (!dry) {
        st.recreate_rules[st.recreate_rule_count] = rule;
        ++st.recreate_rule_count;
    }
    return dry ? CarryErr::kLogOnly : CarryErr::kOk;
}

CarryErr op_set_native_recreate_rule(RecreateRule rule) {
    CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return CarryErr::kUnavailable;
    }
    if (!valid_recreate_rule(rule)) {
        return CarryErr::kBadRange;
    }
    const bool dry = st.spec.log_only != 0UL;
    const CarryErr err = insert_recreate_rule(st, rule, dry);
    if (err == CarryErr::kOk || err == CarryErr::kLogOnly) {
        std::array<char, 256> msg{};
        const int n = _snprintf(
            msg.data(), msg.size(), "event=df_recreate_rule_set dry_run=%d region=%lu depth=%lu faction=%s mode=%s",
            dry ? 1 : 0, rule.region, rule.depth, launch_faction_name(rule.faction), rule_mode_cstr(rule));
        if (n > 0 && std::cmp_less(n, msg.size())) {
            emit_event({msg.data(), static_cast<std::size_t>(n)});
        }
    }
    return err;
}

CarryErr op_get_native_recreate_suppressed(SuppressedRecreateInfo* out) {
    CarryoverState& st = carryover_state();
    if (out == nullptr || !st.armed.load(std::memory_order_acquire) || !is_tactical_instance(st)) {
        return CarryErr::kUnavailable;
    }
    const SrwSharedGuard guard(st.state_lock);
    *out = st.last_suppressed;
    return CarryErr::kOk;
}

CarryErr find_armed_object(const CarryoverState& st, const void* out_ptr, DWORD obj_id, void*& obj_out) {
    if (out_ptr == nullptr || !st.armed.load(std::memory_order_acquire)) {
        return CarryErr::kUnavailable;
    }
    obj_out = find_game_object(st, obj_id);
    return obj_out != nullptr ? CarryErr::kOk : CarryErr::kBadObject;
}

CarryErr op_get_object_health(DWORD obj_id, HealthSample* out) {
    const CarryoverState& st = carryover_state();
    void* obj = nullptr;
    const CarryErr found = find_armed_object(st, out, obj_id, obj);
    if (found != CarryErr::kOk) {
        return found;
    }
    const void* comp = lookup_component(st, obj, AddrId::kCompIdDamageable);
    if (comp == nullptr || !match_dual_vtable(st, comp, AddrId::kVtDamageablePrimary, AddrId::kVtDamageableSecondary,
                                              OffId::kDmgSecondaryVt)) {
        return CarryErr::kBadComponent;
    }
    return read_damageable_sample(st, comp, *out) ? CarryErr::kOk : CarryErr::kBadRange;
}

enum class TrenchStatus : std::uint8_t {
    kFree = 0,
    kNotTrench = 1,
    kOccupied = 2,
    kBadComponent = 3,
    kBadRange = 4,
};

TrenchStatus inspect_trench_status(const CarryoverState& st, void* obj) {
    std::uint16_t comp_id = kInvalidCompId;
    if (obj == nullptr || st.fns.get_comp_by_type_id == nullptr ||
        !read_double_deref_comp_id(st, AddrId::kCompIdTrench, comp_id)) {
        return TrenchStatus::kBadComponent;
    }
    const void* comp = st.fns.get_comp_by_type_id(obj, comp_id);
    if (comp == nullptr) {
        return TrenchStatus::kNotTrench;
    }
    if (!match_dual_vtable(st, comp, AddrId::kVtTrenchPrimary, AddrId::kVtTrenchSecondary, OffId::kTrenchSecondaryVt)) {
        return TrenchStatus::kBadComponent;
    }
    const auto* vec_ptr = static_cast<const unsigned char*>(comp) + spec_off(st.spec, OffId::kTrenchOccVec);
    VecBounds slots{};
    if (!read_vec_bounds(vec_ptr, kMsvcVecBytes, kMaxOccSlots, slots)) {
        return TrenchStatus::kBadRange;
    }
    for (std::uintptr_t cur = slots.first; cur < slots.last; cur += kMsvcVecBytes) {
        if (slot_has_occupant(uptr_to_void(cur))) {
            return TrenchStatus::kOccupied;
        }
    }
    return TrenchStatus::kFree;
}

CarryErr op_get_trench_occupied(DWORD obj_id, bool* out_occupied) {
    const CarryoverState& st = carryover_state();
    void* obj = nullptr;
    const CarryErr found = find_armed_object(st, out_occupied, obj_id, obj);
    if (found != CarryErr::kOk) {
        return found;
    }
    const TrenchStatus status = inspect_trench_status(st, obj);
    if (status == TrenchStatus::kFree || status == TrenchStatus::kOccupied) {
        *out_occupied = status == TrenchStatus::kOccupied;
        return CarryErr::kOk;
    }
    return status == TrenchStatus::kBadRange ? CarryErr::kBadRange : CarryErr::kBadComponent;
}

struct GridPt {
    std::int32_t x = 0;
    std::int32_t y = 0;
};

struct RawMsvcVec {
    std::uintptr_t first = 0;
    std::uintptr_t last = 0;
    std::uintptr_t end = 0;
};

class EngineVecGuard {
  public:
    EngineVecGuard(EngineFreeFn free_fn, RawMsvcVec* vec) : free_fn_(free_fn), vec_(vec) {
    }
    EngineVecGuard(const EngineVecGuard&) = delete;
    EngineVecGuard& operator=(const EngineVecGuard&) = delete;
    EngineVecGuard(EngineVecGuard&&) = delete;
    EngineVecGuard& operator=(EngineVecGuard&&) = delete;
    ~EngineVecGuard() {
        if (free_fn_ == nullptr || vec_ == nullptr || vec_->first == 0U) {
            return;
        }
        void* raw = uptr_to_void(vec_->first);
        if (vec_->end > vec_->first && (vec_->end - vec_->first) >= kMsvcBigAllocThreshold) {
            std::uintptr_t base_ptr = 0;
            if (read_uptr(uptr_to_void(vec_->first - sizeof(std::uintptr_t)), 0U, base_ptr) && base_ptr != 0U) {
                raw = uptr_to_void(base_ptr);
            }
        }
        free_fn_(raw);
    }

  private:
    EngineFreeFn free_fn_;
    RawMsvcVec* vec_;
};

enum class TrenchProbe : std::uint8_t {
    kFound = 0,
    kAbsent = 1,
    kBadVtable = 2,
};

TrenchProbe probe_verified_trench(const CarryoverState& st, void* obj, void*& out_comp) {
    out_comp = nullptr;
    std::uint16_t comp_id = kInvalidCompId;
    if (obj == nullptr || st.fns.get_comp_by_type_id == nullptr ||
        !read_double_deref_comp_id(st, AddrId::kCompIdTrench, comp_id)) {
        return TrenchProbe::kBadVtable;
    }
    void* comp = st.fns.get_comp_by_type_id(obj, comp_id);
    if (comp == nullptr) {
        return TrenchProbe::kAbsent;
    }
    if (!match_dual_vtable(st, comp, AddrId::kVtTrenchPrimary, AddrId::kVtTrenchSecondary, OffId::kTrenchSecondaryVt)) {
        return TrenchProbe::kBadVtable;
    }
    out_comp = comp;
    return TrenchProbe::kFound;
}

void* lookup_verified_trench(const CarryoverState& st, void* obj) {
    void* comp = nullptr;
    return probe_verified_trench(st, obj, comp) == TrenchProbe::kFound ? comp : nullptr;
}

void* call_noarg_vslot(void* obj, std::size_t vslot_off) {
    std::uintptr_t vt = 0;
    std::uintptr_t fn_addr = 0;
    if (!read_uptr(obj, 0U, vt) || !read_uptr(uptr_to_void(vt), vslot_off, fn_addr) ||
        !executable_addr(uptr_to_void(fn_addr))) {
        return nullptr;
    }
    NoArgVCallFn fn = nullptr;
    const void* raw = uptr_to_void(fn_addr);
    std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&raw), sizeof(fn));
    return fn(obj);
}

void* resolve_trench_grid(const CarryoverState& st, void* obj) {
    void* player = call_noarg_vslot(obj, spec_off(st.spec, OffId::kGoGetOwnerVslot));
    if (player == nullptr) {
        return nullptr;
    }
    return call_noarg_vslot(player, spec_off(st.spec, OffId::kPlayerGetGridVslot));
}

bool read_raw_vec_count(const RawMsvcVec& vec, std::size_t elem_size, std::size_t& out_count) {
    if (vec.first == 0U && vec.last == 0U) {
        out_count = 0U;
        return true;
    }
    if (vec.first == 0U || vec.last < vec.first || ((vec.last - vec.first) % elem_size) != 0U) {
        return false;
    }
    const std::size_t bytes = vec.last - vec.first;
    if (bytes > 0U && !readable_range(uptr_to_void(vec.first), bytes)) {
        return false;
    }
    out_count = bytes / elem_size;
    return true;
}

struct ObjMeta {
    bool ok = false;
    bool delete_pending = false;
    DWORD id = 0;
};

ObjMeta read_obj_flags_and_id(const CarryoverState& st, const void* obj) {
    std::uint64_t flags = 0;
    std::uint32_t raw_id = 0;
    const auto* base = static_cast<const unsigned char*>(obj);
    const std::size_t id_off = spec_off(st.spec, OffId::kGoId);
    const std::size_t fl_off = spec_off(st.spec, OffId::kGoFlags);
    if (!readable_range(base + id_off, sizeof(raw_id)) || !readable_range(base + fl_off, sizeof(flags))) {
        return {};
    }
    std::memcpy(&raw_id, base + id_off, sizeof(raw_id));
    std::memcpy(&flags, base + fl_off, sizeof(flags));
    return {.ok = true, .delete_pending = ((flags >> kDeletePendingBit) & 1ULL) != 0ULL, .id = raw_id};
}

struct LinksErrInfo {
    DWORD obj_id = 0;
    const char* stage = "unknown";
    CarryErr err = CarryErr::kIncomplete;
    DWORD pt_idx = 0;
    DWORD peer_id = 0;
};

void emit_links_err(LinksErrInfo info) {
    std::array<char, 160> msg{};
    const int n = _snprintf(msg.data(), msg.size(), "event=df_links_err obj_id=%lu stage=%s err=%u pt=%lu peer=%lu",
                            info.obj_id, info.stage, static_cast<unsigned>(info.err), info.pt_idx, info.peer_id);
    if (n > 0 && std::cmp_less(n, msg.size())) {
        emit_event({msg.data(), static_cast<std::size_t>(n)});
    }
}

struct RecipMatch {
    CarryErr err = CarryErr::kOk;
    bool matched = false;
    DWORD point = 0;
};

RecipMatch find_reciprocal_point(const CarryoverState& st, void* other_obj, GridPt target_pt, const char*& stage) {
    void* other_trench = nullptr;
    const TrenchProbe probe = probe_verified_trench(st, other_obj, other_trench);
    if (probe == TrenchProbe::kAbsent) {
        return {.err = CarryErr::kOk, .matched = false, .point = 0};
    }
    if (probe != TrenchProbe::kFound) {
        stage = "peer_vtable";
        return {.err = CarryErr::kIncomplete, .matched = false, .point = 0};
    }
    RawMsvcVec other_pts{};
    const EngineVecGuard guard(st.fns.engine_free, &other_pts);
    static_cast<void>(st.fns.get_connector_points(other_trench, &other_pts));
    std::size_t count = 0;
    if (!read_raw_vec_count(other_pts, kGridPtBytes, count)) {
        stage = "peer_points_vec";
        return {.err = CarryErr::kIncomplete, .matched = false, .point = 0};
    }
    if (count > kMaxTrenchPoints) {
        stage = "peer_points_cap";
        return {.err = CarryErr::kTruncated, .matched = false, .point = 0};
    }
    for (std::size_t q = 0; q < count; ++q) {
        GridPt candidate{};
        std::memcpy(&candidate, uptr_to_void(other_pts.first + (q * kGridPtBytes)), sizeof(candidate));
        if (candidate.x == target_pt.x && candidate.y == target_pt.y) {
            return {.err = CarryErr::kOk, .matched = true, .point = static_cast<DWORD>(q)};
        }
    }
    // Adjacent grid edge touches target_pt at a non-connector vertex; matches game connector updater.
    return {.err = CarryErr::kOk, .matched = false, .point = 0};
}

CarryErr append_unique_link(TrenchPointLinks& dst, TrenchLink link) {
    for (DWORD i = 0; i < dst.count; ++i) {
        if (dst.links[i].id == link.id && dst.links[i].point == link.point) {
            return CarryErr::kOk;
        }
    }
    if (dst.count >= kMaxPointLinks) {
        return CarryErr::kTruncated;
    }
    dst.links[dst.count] = link;
    ++dst.count;
    return CarryErr::kOk;
}

struct EdgeScanCtx {
    const CarryoverState* st = nullptr;
    void* self_obj = nullptr;
    DWORD self_id = 0;
    void* tri_grid = nullptr;
    DWORD pt_idx = 0;
};

CarryErr process_edge_neighbor(const EdgeScanCtx& ctx, GridPt pt, void* other, TrenchPointLinks& dst) {
    if (other == nullptr || other == ctx.self_obj) {
        return CarryErr::kOk;
    }
    const ObjMeta meta = read_obj_flags_and_id(*ctx.st, other);
    if (!meta.ok) {
        emit_links_err({
            .obj_id = ctx.self_id,
            .stage = "peer_meta",
            .err = CarryErr::kIncomplete,
            .pt_idx = ctx.pt_idx,
            .peer_id = 0,
        });
        return CarryErr::kIncomplete;
    }
    if (meta.delete_pending) {
        return CarryErr::kOk;
    }
    if (meta.id == 0UL || meta.id == ctx.self_id) {
        emit_links_err({
            .obj_id = ctx.self_id,
            .stage = "peer_id",
            .err = CarryErr::kIncomplete,
            .pt_idx = ctx.pt_idx,
            .peer_id = meta.id,
        });
        return CarryErr::kIncomplete;
    }
    const char* err_stage = "peer";
    const RecipMatch recip = find_reciprocal_point(*ctx.st, other, pt, err_stage);
    if (recip.err != CarryErr::kOk) {
        emit_links_err(
            {.obj_id = ctx.self_id, .stage = err_stage, .err = recip.err, .pt_idx = ctx.pt_idx, .peer_id = meta.id});
        return recip.err;
    }
    if (!recip.matched) {
        return CarryErr::kOk;
    }
    const CarryErr add_err = append_unique_link(dst, {.id = meta.id, .point = recip.point});
    if (add_err != CarryErr::kOk) {
        emit_links_err(
            {.obj_id = ctx.self_id, .stage = "links_cap", .err = add_err, .pt_idx = ctx.pt_idx, .peer_id = meta.id});
    }
    return add_err;
}

CarryErr collect_links_for_point(const EdgeScanCtx& ctx, GridPt pt, TrenchPointLinks& dst) {
    RawMsvcVec edges{};
    const EngineVecGuard guard(ctx.st->fns.engine_free, &edges);
    ctx.st->fns.get_adjacent_edges(&pt, &edges);
    std::size_t edge_count = 0;
    const bool vec_ok = read_raw_vec_count(edges, kGridEdgeBytes, edge_count);
    if (!vec_ok || edge_count == 0U) {
        emit_links_err({
            .obj_id = ctx.self_id,
            .stage = !vec_ok ? "edges_vec" : "edges_empty",
            .err = CarryErr::kIncomplete,
            .pt_idx = ctx.pt_idx,
            .peer_id = 0,
        });
        return CarryErr::kIncomplete;
    }
    if (edge_count > kMaxAdjEdges) {
        emit_links_err({
            .obj_id = ctx.self_id,
            .stage = "edges_cap",
            .err = CarryErr::kTruncated,
            .pt_idx = ctx.pt_idx,
            .peer_id = 0,
        });
        return CarryErr::kTruncated;
    }
    for (std::size_t i = 0; i < edge_count; ++i) {
        void* other = ctx.st->fns.get_object_on_edge(ctx.tri_grid, uptr_to_void(edges.first + (i * kGridEdgeBytes)));
        if (const CarryErr err = process_edge_neighbor(ctx, pt, other, dst); err != CarryErr::kOk) {
            return err;
        }
    }
    return CarryErr::kOk;
}

CarryErr op_get_trench_links(DWORD obj_id, TrenchLinksResult* out) {
    const CarryoverState& st = carryover_state();
    void* obj = nullptr;
    if (const CarryErr found = find_armed_object(st, out, obj_id, obj); found != CarryErr::kOk) {
        return found;
    }
    *out = {};
    void* trench_comp = lookup_verified_trench(st, obj);
    void* tri_grid = trench_comp != nullptr ? resolve_trench_grid(st, obj) : nullptr;
    if (trench_comp == nullptr || tri_grid == nullptr) {
        emit_links_err({
            .obj_id = obj_id,
            .stage = trench_comp == nullptr ? "self_trench" : "tri_grid",
            .err = CarryErr::kBadComponent,
            .pt_idx = 0,
            .peer_id = 0,
        });
        return CarryErr::kBadComponent;
    }
    RawMsvcVec self_pts{};
    const EngineVecGuard guard(st.fns.engine_free, &self_pts);
    static_cast<void>(st.fns.get_connector_points(trench_comp, &self_pts));
    std::size_t pt_count = 0;
    if (!read_raw_vec_count(self_pts, kGridPtBytes, pt_count) || pt_count == 0U) {
        emit_links_err({
            .obj_id = obj_id,
            .stage = "self_points",
            .err = CarryErr::kBadComponent,
            .pt_idx = 0,
            .peer_id = 0,
        });
        return CarryErr::kBadComponent;
    }
    if (pt_count > kMaxTrenchPoints) {
        emit_links_err({
            .obj_id = obj_id,
            .stage = "self_points_cap",
            .err = CarryErr::kTruncated,
            .pt_idx = 0,
            .peer_id = 0,
        });
        return CarryErr::kTruncated;
    }
    out->point_count = static_cast<DWORD>(pt_count);
    for (std::size_t p = 0; p < pt_count; ++p) {
        GridPt pt{};
        std::memcpy(&pt, uptr_to_void(self_pts.first + (p * kGridPtBytes)), sizeof(pt));
        out->points[p].point = static_cast<DWORD>(p);
        out->points[p].count = 0UL;
        const EdgeScanCtx ctx{
            .st = &st,
            .self_obj = obj,
            .self_id = obj_id,
            .tri_grid = tri_grid,
            .pt_idx = static_cast<DWORD>(p),
        };
        if (const CarryErr err = collect_links_for_point(ctx, pt, out->points[p]); err != CarryErr::kOk) {
            return err;
        }
    }
    return CarryErr::kOk;
}

void emit_fmt_event(const char* text, int n, std::size_t cap) {
    if (n > 0 && std::cmp_less(n, cap)) {
        emit_event({text, static_cast<std::size_t>(n)});
    }
}

void run_apply_damage(const CarryoverState& st, void* comp, float dmg) {
    alignas(16) std::array<unsigned char, kDamageCtxBytes> ctx{};
    static_cast<void>(st.fns.damage_ctx_ctor(ctx.data()));
    std::memcpy(ctx.data(), &dmg, sizeof(dmg));
    const std::uint32_t flags = kDamageDirectFlag;
    std::memcpy(ctx.data() + spec_off(st.spec, OffId::kDmgCtxFlags), &flags, sizeof(flags));
    static_cast<void>(st.fns.apply_damage(comp, ctx.data()));
    st.fns.damage_ctx_dtor(ctx.data());
}

void* resolve_damageable(const CarryoverState& st, DWORD obj_id, HealthSample& sample, CarryErr& err) {
    void* obj = find_game_object(st, obj_id);
    if (obj == nullptr) {
        err = CarryErr::kBadObject;
        return nullptr;
    }
    void* comp = lookup_component(st, obj, AddrId::kCompIdDamageable);
    if (comp == nullptr ||
        !match_dual_vtable(st, comp, AddrId::kVtDamageablePrimary, AddrId::kVtDamageableSecondary,
                           OffId::kDmgSecondaryVt) ||
        !read_damageable_sample(st, comp, sample)) {
        err = CarryErr::kBadComponent;
        return nullptr;
    }
    err = CarryErr::kOk;
    return comp;
}

constexpr const char* placement_reason_name(std::uint32_t code) {
    switch (code) {
    case 0U:
        return "Success";
    case 1U:
        return "Invalid Query";
    case 2U:
        return "Not Snapped";
    case 3U:
        return "Insufficient Resource Efficiency";
    case 4U:
        return "Collision Failure";
    case 5U:
        return "In Influence Zone";
    case 6U:
        return "Object Collision";
    case 7U:
        return "In Brush";
    case 8U:
        return "On Ramp";
    case 9U:
        return "Terrain Collision";
    case 10U:
        return "Fog Visibility Failure";
    case 11U:
        return "Out Of Range Failure";
    case 12U:
        return "Catastrophic Unspecified Failure";
    case 13U:
        return "Failed Additional Constraint";
    case 14U:
        return "Not Enough Currency";
    default:
        return "Unknown";
    }
}

bool valid_type_name(const char* name) {
    if (name == nullptr || name[0] == '\0') {
        return false;
    }
    for (std::size_t i = 0; i < kMaxTypeNameBytes; ++i) {
        const char ch = name[i];
        if (ch == '\0') {
            return i > 0U;
        }
        const bool ok = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') || ch == '_' ||
                        ch == '-' || ch == '.';
        if (!ok) {
            return false;
        }
    }
    return name[kMaxTypeNameBytes] == '\0';
}

bool valid_placement_req(PlacementReq req) {
    return valid_type_name(req.type_name) && req.owner_id != 0UL && std::isfinite(req.x) && std::isfinite(req.y) &&
           std::isfinite(req.facing_deg) && std::fabs(req.x) <= kMaxCoordAbs && std::fabs(req.y) <= kMaxCoordAbs &&
           std::fabs(req.facing_deg) <= kMaxFacingAbs;
}

bool read_direct_comp_id(const CarryoverState& st, AddrId global_rva, std::uint16_t& out) {
    const auto* addr = st.host.image_base + spec_addr(st.spec, global_rva);
    if (!readable_range(addr, sizeof(out))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(out));
    return out != kInvalidCompId;
}

bool is_verified_player(const CarryoverState& st, void* obj) {
    const std::size_t vslot = spec_off(st.spec, OffId::kGoGetTypeVslot);
    std::uintptr_t vt = 0;
    std::uintptr_t fn_addr = 0;
    if (!read_uptr(obj, 0U, vt) ||
        !in_image_range(st.host.image_base, st.host.image_size, vt, vslot + sizeof(std::uintptr_t)) ||
        !read_uptr(uptr_to_void(vt), vslot, fn_addr) ||
        !in_image_range(st.host.image_base, st.host.image_size, fn_addr, 1U) ||
        !executable_addr(uptr_to_void(fn_addr))) {
        return false;
    }
    NoArgVCallFn get_type_desc = nullptr;
    std::memcpy(static_cast<void*>(&get_type_desc), &fn_addr, sizeof(get_type_desc));
    const auto expected =
        reinterpret_cast<std::uintptr_t>(st.host.image_base) + spec_addr(st.spec, AddrId::kRttiPlayer);
    auto cur = reinterpret_cast<std::uintptr_t>(get_type_desc(obj));
    for (std::size_t hop = 0; hop < kMaxRttiHops && cur != 0U; ++hop) {
        if (cur == expected) {
            return true;
        }
        std::uintptr_t parent = 0;
        if (!read_uptr(uptr_to_void(cur), sizeof(std::uintptr_t), parent)) {
            return false;
        }
        cur = parent;
    }
    return false;
}

void emit_place_err(DWORD owner_id, const char* stage, CarryErr err) {
    std::array<char, 160> msg{};
    const int n = _snprintf(msg.data(), msg.size(), "event=df_place_err owner_id=%lu stage=%s err=%u", owner_id, stage,
                            static_cast<unsigned>(err));
    emit_fmt_event(msg.data(), n, msg.size());
}

struct RawRbTree {
    void* head = nullptr;
    std::size_t size = 0;
};

struct RbNodeHeader {
    void* left = nullptr;
    void* parent = nullptr;
    void* right = nullptr;
    std::uint8_t color = 1;
    std::uint8_t is_nil = 1;
};

class EngineSetGuard {
  public:
    EngineSetGuard(SetClearFn clear_fn, RawRbTree* tree) : clear_fn_(clear_fn), tree_(tree) {
    }
    EngineSetGuard(const EngineSetGuard&) = delete;
    EngineSetGuard& operator=(const EngineSetGuard&) = delete;
    EngineSetGuard(EngineSetGuard&&) = delete;
    EngineSetGuard& operator=(EngineSetGuard&&) = delete;
    ~EngineSetGuard() {
        if (clear_fn_ != nullptr && tree_ != nullptr && tree_->head != nullptr) {
            // set_clear binds MSVC std::_Tree::_Erase_head(this, alloc), freeing child nodes and sentinel head.
            clear_fn_(tree_, tree_);
            tree_->head = nullptr;
            tree_->size = 0U;
        }
    }

  private:
    SetClearFn clear_fn_;
    RawRbTree* tree_;
};

struct PlaceQueryLayout {
    std::size_t ent_size = 0U;
    std::size_t set_off = 0U;
};

class PlaceQueryGuard {
  public:
    PlaceQueryGuard(HANDLE heap, PlaceEntDtorFn dtor_fn, unsigned char* buf, PlaceQueryLayout layout)
        : heap_(heap), dtor_fn_(dtor_fn), buf_(buf), layout_(layout) {
    }
    PlaceQueryGuard(const PlaceQueryGuard&) = delete;
    PlaceQueryGuard& operator=(const PlaceQueryGuard&) = delete;
    PlaceQueryGuard(PlaceQueryGuard&&) = delete;
    PlaceQueryGuard& operator=(PlaceQueryGuard&&) = delete;
    ~PlaceQueryGuard() {
        if (buf_ == nullptr) {
            return;
        }
        if (dtor_fn_ != nullptr) {
            for (std::size_t i = constructed_; i > 0U; --i) {
                dtor_fn_(buf_ + ((i - 1U) * layout_.ent_size) + layout_.set_off);
            }
        }
        if (heap_ != nullptr) {
            static_cast<void>(HeapFree(heap_, 0UL, buf_));
        }
    }
    void mark_constructed(std::size_t count) {
        constructed_ = count;
    }

  private:
    HANDLE heap_;
    PlaceEntDtorFn dtor_fn_;
    unsigned char* buf_;
    PlaceQueryLayout layout_;
    std::size_t constructed_ = 0U;
};

struct PlacementRawResult {
    RawMsvcVec eff{};
    std::uint32_t reason = 0U;
};

CarryErr resolve_snap_flag(const CarryoverState& st, const void* obj_type, const void* player, PlacementReq req,
                           bool& out_has_snap) {
    out_has_snap = false;
    std::uint16_t snap_comp_id = kInvalidCompId;
    if (!read_direct_comp_id(st, AddrId::kTypeCompIdSnap, snap_comp_id)) {
        return CarryErr::kBadComponent;
    }
    const void* snap_comp = st.fns.get_type_comp(obj_type, snap_comp_id);
    if (snap_comp == nullptr) {
        return CarryErr::kOk;
    }
    const auto* req_ptr = static_cast<const unsigned char*>(snap_comp) + spec_off(st.spec, OffId::kSnapRequired);
    if (!readable_range(req_ptr, 1U)) {
        return CarryErr::kBadComponent;
    }
    if (*req_ptr == 0U) {
        return CarryErr::kOk;
    }
    void* head = st.fns.engine_alloc(kRbNodeBytes);
    if (head == nullptr) {
        return CarryErr::kCallFailed;
    }
    std::memset(head, 0, kRbNodeBytes);
    const RbNodeHeader hdr{.left = head, .parent = head, .right = head, .color = 1U, .is_nil = 1U};
    std::memcpy(head, &hdr, sizeof(hdr));
    RawRbTree tree{.head = head, .size = 0U};
    const EngineSetGuard set_guard(st.fns.set_clear, &tree);
    const std::array<float, 3> pos3 = {req.x, req.y, 0.0F};
    // Snap query uses the same +90-degree-shifted facing in radians as the engine's build path.
    const float angle_rad = (req.facing_deg + kFacingQuarterTurnDeg) * kDegToRad;
    st.fns.find_snap(obj_type, player, pos3.data(), angle_rad, &tree, nullptr);
    out_has_snap = tree.size != 0U;
    return CarryErr::kOk;
}

struct ResolvedPlaceInputs {
    void* player = nullptr;
    const void* obj_type = nullptr;
};

CarryErr resolve_placement_inputs(const CarryoverState& st, PlacementReq req, ResolvedPlaceInputs& out) {
    void* player = find_game_object(st, req.owner_id);
    if (player == nullptr) {
        emit_place_err(req.owner_id, "owner_lookup", CarryErr::kBadObject);
        return CarryErr::kBadObject;
    }
    const ObjMeta meta = read_obj_flags_and_id(st, player);
    if (!meta.ok || meta.delete_pending || meta.id != req.owner_id) {
        emit_place_err(req.owner_id, "owner_meta", CarryErr::kBadObject);
        return CarryErr::kBadObject;
    }
    if (!is_verified_player(st, player)) {
        emit_place_err(req.owner_id, "owner_rtti", CarryErr::kBadComponent);
        return CarryErr::kBadComponent;
    }
    const void* obj_type = st.fns.get_object_type(req.type_name);
    if (obj_type == nullptr) {
        emit_place_err(req.owner_id, "type_lookup", CarryErr::kBadType);
        return CarryErr::kBadType;
    }
    std::uint16_t struct_comp_id = kInvalidCompId;
    if (!read_direct_comp_id(st, AddrId::kTypeCompIdStructure, struct_comp_id) ||
        st.fns.get_type_comp(obj_type, struct_comp_id) == nullptr) {
        emit_place_err(req.owner_id, "type_struct", CarryErr::kBadComponent);
        return CarryErr::kBadComponent;
    }
    out = {.player = player, .obj_type = obj_type};
    return CarryErr::kOk;
}

void emit_place_veto_check(CarryoverState& st, const PlacementReq& req, const PlacementCheckResult& verdict);

CarryErr op_check_structure_placement(PlacementReq req, PlacementCheckResult* out) {
    CarryoverState& st = carryover_state();
    if (out == nullptr || !st.armed.load(std::memory_order_acquire) || !is_tactical_instance(st)) {
        return CarryErr::kUnavailable;
    }
    if (!valid_placement_req(req)) {
        return CarryErr::kBadRange;
    }
    ResolvedPlaceInputs resolved{};
    if (const CarryErr in_err = resolve_placement_inputs(st, req, resolved); in_err != CarryErr::kOk) {
        return in_err;
    }
    bool has_snap = false;
    if (const CarryErr snap_err = resolve_snap_flag(st, resolved.obj_type, resolved.player, req, has_snap);
        snap_err != CarryErr::kOk) {
        emit_place_err(req.owner_id, "snap_query", snap_err);
        return snap_err;
    }
    const PlaceQueryLayout layout{
        .ent_size = spec_off(st.spec, OffId::kPlaceEntSize),
        .set_off = spec_off(st.spec, OffId::kPlaceEntSet),
    };
    const std::size_t flags_off = spec_off(st.spec, OffId::kPlaceFlags);
    HANDLE heap = GetProcessHeap();
    auto* query_buf = heap != nullptr
                          ? static_cast<unsigned char*>(HeapAlloc(heap, HEAP_ZERO_MEMORY, flags_off + kPlaceTailBytes))
                          : nullptr;
    if (query_buf == nullptr) {
        emit_place_err(req.owner_id, "query_alloc", CarryErr::kCallFailed);
        return CarryErr::kCallFailed;
    }
    PlaceQueryGuard query_guard(heap, st.fns.place_ent_dtor, query_buf, layout);
    const std::array<float, 2> xy2 = {req.x, req.y};
    // Engine placement query rotates z_facing_degrees by +90 degrees, matching Request_Create_Structure.
    const std::array<float, 3> rot3 = {0.0F, 0.0F, req.facing_deg + kFacingQuarterTurnDeg};
    static_cast<void>(st.fns.place_ent_init(query_buf, resolved.player, resolved.obj_type, xy2.data(), rot3.data()));
    query_guard.mark_constructed(1U);
    for (std::size_t slot = 1U; slot < kPlaceSlotCount; ++slot) {
        static_cast<void>(st.fns.place_ent_default(query_buf + (slot * layout.ent_size)));
        query_guard.mark_constructed(slot + 1U);
    }
    // Query flag bytes: {is_snapped=1, has_snap_target, ignore_upgradable=0, skip_fog_range=0}.
    const std::array<unsigned char, 4> qflags = {1U, static_cast<unsigned char>(has_snap ? 1U : 0U), 0U, 0U};
    std::memcpy(query_buf + flags_off, qflags.data(), qflags.size());
    PlacementRawResult raw{};
    const EngineVecGuard eff_guard(st.fns.engine_free, &raw.eff);
    auto* validate_fn = reinterpret_cast<ValidatePlaceFn>(st.orig_validate_place);
    if (validate_fn == nullptr) {
        return CarryErr::kUnavailable;
    }
    const bool valid = validate_fn(query_buf, &raw);
    *out = {
        .valid = valid,
        .reason_code = raw.reason,
        .reason_text = placement_reason_name(raw.reason),
    };
    emit_place_veto_check(st, req, *out);
    return CarryErr::kOk;
}

CarryErr op_set_object_health(SetHealthReq req) {
    const CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return CarryErr::kUnavailable;
    }
    // Floor at 1.0 HP so damage replay never kills a structure via zero/negative health.
    if (!std::isfinite(req.target_hp) || req.target_hp < 1.0F) {
        return CarryErr::kBadRange;
    }
    HealthSample sample{};
    CarryErr res_err = CarryErr::kOk;
    void* comp = resolve_damageable(st, req.obj_id, sample, res_err);
    if (comp == nullptr) {
        return res_err;
    }
    // Apply_Damage only reduces health; allow 0.01f float tolerance for no-op equality.
    if (req.target_hp > sample.max || req.target_hp > sample.current + 0.01F) {
        return CarryErr::kBadRange;
    }
    const float dmg = sample.current > req.target_hp ? (sample.current - req.target_hp) : 0.0F;
    const bool dry = st.spec.log_only != 0UL;
    const auto tenths = [](float v) { return static_cast<long>(v * 10.0F); };
    const long cur_t = tenths(sample.current);
    const long tgt_t = tenths(req.target_hp);
    const long dmg_t = tenths(dmg);
    std::array<char, 160> msg{};
    const int n = _snprintf(
        msg.data(), msg.size(), "event=df_set_health dry_run=%d obj_id=%lu cur=%ld.%ld target=%ld.%ld dmg=%ld.%ld",
        dry ? 1 : 0, req.obj_id, cur_t / 10L, cur_t % 10L, tgt_t / 10L, tgt_t % 10L, dmg_t / 10L, dmg_t % 10L);
    emit_fmt_event(msg.data(), n, msg.size());
    if (dry) {
        return CarryErr::kLogOnly;
    }
    if (dmg > 0.0F) {
        run_apply_damage(st, comp, dmg);
    }
    return CarryErr::kOk;
}

CarryErr check_trench_free(const CarryoverState& st, void* obj, DWORD obj_id) {
    const TrenchStatus status = inspect_trench_status(st, obj);
    if (status == TrenchStatus::kFree || status == TrenchStatus::kNotTrench) {
        return CarryErr::kOk;
    }
    const char* reason = status == TrenchStatus::kOccupied ? "occupied" : "unverified";
    std::array<char, 96> msg{};
    const int n = _snprintf(msg.data(), msg.size(), "event=df_remove_refused reason=%s obj_id=%lu", reason, obj_id);
    emit_fmt_event(msg.data(), n, msg.size());
    if (status == TrenchStatus::kOccupied) {
        return CarryErr::kOccupied;
    }
    return status == TrenchStatus::kBadRange ? CarryErr::kBadRange : CarryErr::kBadComponent;
}

CarryErr op_remove_structure(DWORD obj_id) {
    const CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return CarryErr::kUnavailable;
    }
    void* obj = find_game_object(st, obj_id);
    if (obj == nullptr) {
        return CarryErr::kBadObject;
    }
    if (const CarryErr trench_err = check_trench_free(st, obj, obj_id); trench_err != CarryErr::kOk) {
        return trench_err;
    }
    void* struct_comp = lookup_component(st, obj, AddrId::kCompIdStructure);
    if (struct_comp == nullptr) {
        return CarryErr::kBadComponent;
    }
    std::array<char, 96> msg{};
    if (st.spec.log_only != 0UL) {
        const int n = _snprintf(msg.data(), msg.size(), "event=df_remove dry_run=1 obj_id=%lu", obj_id);
        emit_fmt_event(msg.data(), n, msg.size());
        return CarryErr::kLogOnly;
    }
    auto* sell_fn = reinterpret_cast<SellStructureFn>(st.orig_sell_structure);
    if (sell_fn == nullptr) {
        return CarryErr::kUnavailable;
    }
    const bool ok = sell_fn(struct_comp, true);
    const int n = _snprintf(msg.data(), msg.size(), "event=df_remove dry_run=0 obj_id=%lu ok=%d", obj_id, ok ? 1 : 0);
    emit_fmt_event(msg.data(), n, msg.size());
    return ok ? CarryErr::kOk : CarryErr::kCallFailed;
}

std::uint32_t clear_veto_circles_locked(CarryoverState& st) {
    st.veto_region_union.store(0U, std::memory_order_release);
    const std::uint32_t prev = st.veto_circle_count.exchange(0U, std::memory_order_acq_rel);
    return prev;
}

CarryErr op_get_region_state(DWORD region_id, RegionStateOut* out) {
    const CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire) || out == nullptr || !is_strategic_instance(st)) {
        return CarryErr::kUnavailable;
    }
    return query_region_state(region_id, out);
}

CarryErr op_clear_work_veto_circles() {
    CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire)) {
        return CarryErr::kUnavailable;
    }
    std::uint32_t cleared = 0U;
    {
        const SrwExclusiveGuard guard(st.state_lock);
        cleared = clear_veto_circles_locked(st);
    }
    const int dry = st.spec.log_only != 0UL ? 1 : 0;
    std::array<char, 96> msg{};
    const int n = _snprintf(msg.data(), msg.size(), "event=df_veto_clear dry_run=%d cleared=%u", dry, cleared);
    emit_fmt_event(msg.data(), n, msg.size());
    return CarryErr::kOk;
}

long round_to_long(float v) {
    if (!std::isfinite(v)) {
        return 0L;
    }
    const auto d = static_cast<double>(v);
    return static_cast<long>(d >= 0.0 ? (d + 0.5) : (d - 0.5));
}

CarryErr op_add_work_veto_circle(VetoCircle circle, DWORD* out_count) {
    CarryoverState& st = carryover_state();
    if (!st.armed.load(std::memory_order_acquire) || !is_tactical_instance(st)) {
        return CarryErr::kUnavailable;
    }
    const bool r_ok = circle.region_mask != 0U ? (circle.r >= 0.0F) : (circle.r > 0.0F);
    if (!std::isfinite(circle.x) || !std::isfinite(circle.y) || !std::isfinite(circle.r) ||
        std::fabs(circle.x) > kMaxCoordAbs || std::fabs(circle.y) > kMaxCoordAbs || !r_ok ||
        circle.r > kMaxVetoRadius) {
        return CarryErr::kBadRange;
    }
    std::uint32_t idx = 0U;
    std::uint32_t count = 0U;
    {
        const SrwExclusiveGuard guard(st.state_lock);
        const std::uint32_t cur = st.veto_circle_count.load(std::memory_order_relaxed);
        if (cur >= kMaxVetoCircles) {
            return CarryErr::kVetoFull;
        }
        idx = cur;
        st.veto_circles[idx] = circle;
        if (circle.region_mask != 0U) {
            st.veto_region_union.fetch_or(circle.region_mask, std::memory_order_acq_rel);
        }
        count = cur + 1U;
        st.veto_circle_count.store(count, std::memory_order_release);
    }
    if (out_count != nullptr) {
        *out_count = count;
    }
    const int dry = st.spec.log_only != 0UL ? 1 : 0;
    std::array<char, 192> msg{};
    const int n =
        _snprintf(msg.data(), msg.size(), "event=df_veto_add dry_run=%d idx=%u x=%ld y=%ld r=%ld mask=0x%x count=%u",
                  dry, idx, round_to_long(circle.x), round_to_long(circle.y), round_to_long(circle.r),
                  static_cast<unsigned>(circle.region_mask), count);
    emit_fmt_event(msg.data(), n, msg.size());
    return CarryErr::kOk;
}

bool op_is_tactical_return() {
    return carryover_state().tactical_return.load(std::memory_order_acquire);
}

bool op_consume_tactical_return() {
    return carryover_state().tactical_return.exchange(false, std::memory_order_acq_rel);
}

void op_on_all_vms_closed() {
    CarryoverState& st = carryover_state();
    // Preserve armed requests, standing rules, and KV across the Strategic->Tactical VM-count-zero gap
    // (where last_launch.valid is true) and Tactical->Strategic return (where battle_cached is true).
    // Wipe everything on quit-to-main-menu or unconsumed tactical return so nothing can leak across sessions.
    const bool cleared_return = st.tactical_return.exchange(false, std::memory_order_acq_rel);
    const bool cached = st.battle_cached.load(std::memory_order_acquire);
    bool wipe_session = cleared_return;
    bool had_rules = false;
    {
        const SrwExclusiveGuard guard(st.state_lock);
        st.last_suppressed = {};
        clear_veto_circles_locked(st);
        if (!st.last_launch.valid && !cached) {
            wipe_session = true;
        }
        if (wipe_session) {
            st.recreate_req = {.allow = true};
            st.last_launch = {};
            had_rules = st.recreate_rule_count > 0U;
            st.recreate_rule_count = 0U;
        }
    }
    if (wipe_session) {
        st.battle_cached.store(false, std::memory_order_release);
        if (st.host.kv_clear != nullptr) {
            st.host.kv_clear();
        }
        if (cleared_return) {
            emit_event("event=df_vm_empty cleared_tactical_return=1");
        } else if (had_rules) {
            emit_event("event=df_vm_empty cleared_rules=1");
        }
    }
}

void op_set_before_cache_notify(BeforeCacheNotifyFn fn) {
    carryover_state().before_cache_notify.store(fn, std::memory_order_release);
}

void log_scoped_recreate_mismatch(const RecreateReq& req, const TacticalLaunchInfo& launch) {
    const char* target_fac = launch_faction_name(req.faction);
    const char* actual_fac = launch_faction_name(launch.faction);
    const int valid_i = launch.valid ? 1 : 0;
    const int ovr_i = launch.overridden ? 1 : 0;
    const int leaf_ok_i = launch.leaf_valid ? 1 : 0;
    std::array<char, 576> msg{};
    int n = 0;
    if (req.leaf_bound) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=0 reason=scope_mismatch target_region=%lu target_depth=%lu "
                      "target_faction=%s target_count=%lu target_leaf=%s actual_valid=%d actual_region=%ld "
                      "actual_depth=%ld actual_faction=%s actual_count=%ld actual_override=%d actual_leaf_valid=%d "
                      "actual_leaf=%s",
                      req.region, req.depth, target_fac, req.battle_count, leaf_cstr(req.leaf), valid_i,
                      static_cast<long>(launch.region), static_cast<long>(launch.depth), actual_fac,
                      static_cast<long>(launch.battle_count), ovr_i, leaf_ok_i, leaf_cstr(launch.leaf));
    } else if (req.count_bound) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=0 reason=scope_mismatch target_region=%lu target_depth=%lu "
                      "target_faction=%s target_count=%lu actual_valid=%d actual_region=%ld actual_depth=%ld "
                      "actual_faction=%s actual_count=%ld actual_override=%d",
                      req.region, req.depth, target_fac, req.battle_count, valid_i, static_cast<long>(launch.region),
                      static_cast<long>(launch.depth), actual_fac, static_cast<long>(launch.battle_count), ovr_i);
    } else {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=0 reason=scope_mismatch target_region=%lu target_depth=%lu "
                      "target_faction=%s actual_valid=%d actual_region=%ld actual_depth=%ld actual_faction=%s "
                      "actual_override=%d",
                      req.region, req.depth, target_fac, valid_i, static_cast<long>(launch.region),
                      static_cast<long>(launch.depth), actual_fac, ovr_i);
    }
    emit_fmt_event(msg.data(), n, msg.size());
}

struct MatchLogHead {
    const char* target_fac = "UNKNOWN";
    const char* actual_fac = "UNKNOWN";
    int sup_i = 0;
    const char* dry_str = "";
};

MatchLogHead make_match_log_head(maps::FactionKey target, maps::FactionKey actual, bool dry) {
    return {
        .target_fac = launch_faction_name(target),
        .actual_fac = launch_faction_name(actual),
        .sup_i = dry ? 0 : 1,
        .dry_str = dry ? " dry_run=1" : "",
    };
}

void log_scoped_recreate_match(const RecreateReq& req, const TacticalLaunchInfo& launch, bool dry) {
    const MatchLogHead h = make_match_log_head(req.faction, launch.faction, dry);
    std::array<char, 576> msg{};
    int n = 0;
    if (req.leaf_bound) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=%d%s target_region=%lu target_depth=%lu target_faction=%s "
                      "target_count=%lu target_leaf=%s actual_region=%ld actual_depth=%ld actual_faction=%s "
                      "actual_count=%ld actual_override=0 actual_leaf=%s",
                      h.sup_i, h.dry_str, req.region, req.depth, h.target_fac, req.battle_count, leaf_cstr(req.leaf),
                      static_cast<long>(launch.region), static_cast<long>(launch.depth), h.actual_fac,
                      static_cast<long>(launch.battle_count), leaf_cstr(launch.leaf));
    } else if (req.count_bound) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=%d%s target_region=%lu target_depth=%lu target_faction=%s "
                      "target_count=%lu actual_region=%ld actual_depth=%ld actual_faction=%s actual_count=%ld "
                      "actual_override=1",
                      h.sup_i, h.dry_str, req.region, req.depth, h.target_fac, req.battle_count,
                      static_cast<long>(launch.region), static_cast<long>(launch.depth), h.actual_fac,
                      static_cast<long>(launch.battle_count));
    } else {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=%d%s target_region=%lu target_depth=%lu target_faction=%s "
                      "actual_region=%ld actual_depth=%ld actual_faction=%s actual_override=1",
                      h.sup_i, h.dry_str, req.region, req.depth, h.target_fac, static_cast<long>(launch.region),
                      static_cast<long>(launch.depth), h.actual_fac);
    }
    emit_fmt_event(msg.data(), n, msg.size());
}

bool handle_scoped_recreate(const CarryoverState& st, const RecreateReq& req, const TacticalLaunchInfo& launch) {
    const bool count_ok =
        !req.count_bound || (launch.battle_count >= 0 && std::cmp_equal(launch.battle_count, req.battle_count));
    const bool mode_ok = req.leaf_bound
                             ? (!launch.overridden && launch.leaf_valid && maps::same_leaf_name(launch.leaf, req.leaf))
                             : launch.overridden;
    const bool matched = launch.valid && mode_ok && launch.faction == req.faction &&
                         std::cmp_equal(launch.region, req.region) && std::cmp_equal(launch.depth, req.depth) &&
                         count_ok;
    if (!matched) {
        log_scoped_recreate_mismatch(req, launch);
        return false;
    }
    const bool dry = st.spec.log_only != 0UL;
    log_scoped_recreate_match(req, launch, dry);
    return !dry;
}

bool rule_matches_launch(const RecreateRule& rule, const TacticalLaunchInfo& launch) {
    if (!launch.valid || launch.faction != rule.faction || !std::cmp_equal(launch.region, rule.region) ||
        !std::cmp_equal(launch.depth, rule.depth)) {
        return false;
    }
    if (rule.leaf_bound) {
        return !launch.overridden && launch.leaf_valid && maps::same_leaf_name(launch.leaf, rule.leaf);
    }
    return launch.overridden;
}

void log_rule_recreate_match(const RecreateRule& rule, const TacticalLaunchInfo& launch, bool dry) {
    const MatchLogHead h = make_match_log_head(rule.faction, launch.faction, dry);
    std::array<char, 576> msg{};
    int n = 0;
    if (rule.leaf_bound) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=%d%s source=rule target_region=%lu target_depth=%lu "
                      "target_faction=%s target_mode=%s actual_region=%ld actual_depth=%ld actual_faction=%s "
                      "actual_count=%ld actual_override=0 actual_leaf=%s",
                      h.sup_i, h.dry_str, rule.region, rule.depth, h.target_fac, rule_mode_cstr(rule),
                      static_cast<long>(launch.region), static_cast<long>(launch.depth), h.actual_fac,
                      static_cast<long>(launch.battle_count), leaf_cstr(launch.leaf));
    } else {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_recreate suppressed=%d%s source=rule target_region=%lu target_depth=%lu "
                      "target_faction=%s target_mode=%s actual_region=%ld actual_depth=%ld actual_faction=%s "
                      "actual_count=%ld actual_override=1",
                      h.sup_i, h.dry_str, rule.region, rule.depth, h.target_fac, rule_mode_cstr(rule),
                      static_cast<long>(launch.region), static_cast<long>(launch.depth), h.actual_fac,
                      static_cast<long>(launch.battle_count));
    }
    emit_fmt_event(msg.data(), n, msg.size());
}

void log_rule_recreate_miss(std::size_t rule_count, const TacticalLaunchInfo& launch) {
    std::array<char, 512> msg{};
    const int n = _snprintf(
        msg.data(), msg.size(),
        "event=df_recreate suppressed=0 source=rule reason=no_matching_rule rules=%lu actual_valid=%d "
        "actual_region=%ld actual_depth=%ld actual_faction=%s actual_count=%ld actual_override=%d "
        "actual_leaf_valid=%d actual_leaf=%s",
        static_cast<unsigned long>(rule_count), launch.valid ? 1 : 0, static_cast<long>(launch.region),
        static_cast<long>(launch.depth), launch_faction_name(launch.faction), static_cast<long>(launch.battle_count),
        launch.overridden ? 1 : 0, launch.leaf_valid ? 1 : 0, leaf_cstr(launch.leaf));
    emit_fmt_event(msg.data(), n, msg.size());
}

bool handle_standing_rules(CarryoverState& st, const TacticalLaunchInfo& launch) {
    std::size_t count = 0U;
    bool found = false;
    RecreateRule matched{};
    {
        const SrwSharedGuard guard(st.state_lock);
        count = st.recreate_rule_count;
        for (std::size_t i = 0; i < count; ++i) {
            if (rule_matches_launch(st.recreate_rules[i], launch)) {
                matched = st.recreate_rules[i];
                found = true;
                break;
            }
        }
    }
    if (count == 0U) {
        return false;
    }
    if (!found) {
        log_rule_recreate_miss(count, launch);
        return false;
    }
    const bool dry = st.spec.log_only != 0UL;
    log_rule_recreate_match(matched, launch, dry);
    if (dry) {
        return false;
    }
    const SrwExclusiveGuard guard(st.state_lock);
    st.last_suppressed = make_suppressed_from_rule(matched, launch);
    return true;
}

void __fastcall detour_recreate_state(void* self) {
    CarryoverState& st = carryover_state();
    // Always consume pending one-shot request, launch record, and any prior suppression confirmation.
    // Standing rules (st.recreate_rules) are intentionally NOT consumed on launch.
    RecreateReq req{};
    TacticalLaunchInfo launch{};
    {
        const SrwExclusiveGuard guard(st.state_lock);
        req = st.recreate_req;
        launch = st.last_launch;
        st.recreate_req = {.allow = true};
        st.last_launch = {};
        st.last_suppressed = {};
        clear_veto_circles_locked(st);
    }
    if (!req.allow) {
        if (req.scoped) {
            if (handle_scoped_recreate(st, req, launch)) {
                const SrwExclusiveGuard guard(st.state_lock);
                st.last_suppressed = make_suppressed_recreate(req, launch);
                return;
            }
        } else if (st.spec.log_only == 0UL) {
            emit_event("event=df_recreate suppressed=1");
            return;
        } else {
            emit_event("event=df_recreate suppressed=0 dry_run=1");
        }
    } else if (handle_standing_rules(st, launch)) {
        return;
    }
    if (st.orig_recreate != nullptr) {
        auto* orig = reinterpret_cast<RecreateStateFn>(st.orig_recreate);
        orig(self);
    }
}

void __fastcall detour_cache_data(void* self) {
    CarryoverState& st = carryover_state();
    if (st.armed.load(std::memory_order_acquire) && is_tactical_instance(st)) {
        std::uint32_t region_id = kNoTacticalRegion;
        if (read_tactical_region_id(st, region_id) && region_id != kNoTacticalRegion) {
            st.battle_cached.store(true, std::memory_order_release);
            std::array<char, 96> msg{};
            const int n = _snprintf(msg.data(), msg.size(), "event=df_before_cache region=%u", region_id);
            emit_fmt_event(msg.data(), n, msg.size());
            const BeforeCacheNotifyFn notify = st.before_cache_notify.load(std::memory_order_acquire);
            if (notify != nullptr) {
                notify();
            }
        }
        // Clear after the battle-end callback so closing-census Lua can still observe the current battle's state.
        const SrwExclusiveGuard guard(st.state_lock);
        st.last_suppressed = {};
        clear_veto_circles_locked(st);
    }
    if (st.orig_cache_data != nullptr) {
        auto* orig = reinterpret_cast<CacheDataFn>(st.orig_cache_data);
        orig(self);
    }
}

unsigned long bounded_caller_rva(const ObserveHost& host, std::uintptr_t ret_addr) {
    const auto base = reinterpret_cast<std::uintptr_t>(host.image_base);
    if (ret_addr < base || (ret_addr - base) >= host.image_size) {
        return 0UL;
    }
    return static_cast<unsigned long>(ret_addr - base);
}

void handle_load_save_transition(CarryoverState& st, std::uintptr_t ret_addr) {
    const auto expected_ret =
        reinterpret_cast<std::uintptr_t>(st.host.image_base) + spec_addr(st.spec, AddrId::kRetTacticalReturn);
    const unsigned long caller_rva = bounded_caller_rva(st.host, ret_addr);
    const bool cached = st.battle_cached.exchange(false, std::memory_order_acq_rel);
    std::uint32_t region_id = kNoTacticalRegion;
    const bool in_region = read_tactical_region_id(st, region_id) && region_id != kNoTacticalRegion;
    const bool is_return = ret_addr == expected_ret && cached && in_region;
    st.tactical_return.store(is_return, std::memory_order_release);
    {
        const SrwExclusiveGuard guard(st.state_lock);
        st.last_suppressed = {};
        clear_veto_circles_locked(st);
        if (!is_return) {
            st.recreate_req = {.allow = true};
            st.recreate_rule_count = 0U;
            st.last_launch = {};
        }
    }
    if (!is_return && st.host.kv_clear != nullptr) {
        st.host.kv_clear();
    }
    const char* kind = is_return ? "tactical_return" : "manual_load";
    std::array<char, 128> msg{};
    const int n = _snprintf(msg.data(), msg.size(),
                            "event=df_load_save kind=%s kv_cleared=%d caller_rva=0x%lx cached=%d in_region=%d", kind,
                            is_return ? 0 : 1, caller_rva, cached ? 1 : 0, in_region ? 1 : 0);
    emit_fmt_event(msg.data(), n, msg.size());
}

bool __fastcall detour_load_save(void* mgr, const void* settings, void* instance) {
    CarryoverState& st = carryover_state();
    if (st.armed.load(std::memory_order_acquire)) {
        handle_load_save_transition(st, reinterpret_cast<std::uintptr_t>(__builtin_return_address(0)));
    }
    if (st.orig_load_save != nullptr) {
        auto* orig = reinterpret_cast<LoadSaveFn>(st.orig_load_save);
        return orig(mgr, settings, instance);
    }
    return false;
}

struct VetoMatch {
    bool hit = false;
    bool by_sector = false;
    std::uint32_t idx = 0U;
    std::uint32_t bits = 0U;
    VetoCircle circle{};
};

struct VetoPoint {
    float x = 0.0F;
    float y = 0.0F;
};

bool point_in_veto_circle(const VetoCircle& c, VetoPoint pt) {
    if (c.r <= 0.0F) {
        return false;
    }
    const double dx = static_cast<double>(pt.x) - static_cast<double>(c.x);
    const double dy = static_cast<double>(pt.y) - static_cast<double>(c.y);
    const double rr = static_cast<double>(c.r) * static_cast<double>(c.r);
    return (dx * dx) + (dy * dy) <= rr;
}

VetoMatch match_veto_circle(CarryoverState& st, float x, float y) {
    VetoMatch res{};
    if (!std::isfinite(x) || !std::isfinite(y)) {
        return res;
    }
    std::uint32_t region_bits = 0U;
    if (st.veto_region_union.load(std::memory_order_acquire) != 0U && st.fns.get_terrain_region_bits != nullptr) {
        region_bits = st.fns.get_terrain_region_bits(x, y);
    }
    res.bits = region_bits;
    const SrwSharedGuard guard(st.state_lock);
    const std::uint32_t count = st.veto_circle_count.load(std::memory_order_relaxed);
    for (std::uint32_t i = 0U; i < count && i < kMaxVetoCircles; ++i) {
        const VetoCircle& c = st.veto_circles[i];
        if (point_in_veto_circle(c, {.x = x, .y = y})) {
            res = {.hit = true, .by_sector = false, .idx = i, .bits = region_bits, .circle = c};
            break;
        }
        if ((region_bits & c.region_mask) != 0U) {
            res = {.hit = true, .by_sector = true, .idx = i, .bits = region_bits, .circle = c};
            break;
        }
    }
    return res;
}

void emit_veto_err(const char* action, const char* stage, unsigned long caller_rva) {
    std::array<char, 160> msg{};
    const int n = _snprintf(msg.data(), msg.size(), "event=df_work_veto_err action=%s stage=%s caller_rva=0x%lx",
                            action, stage, caller_rva);
    emit_fmt_event(msg.data(), n, msg.size());
}

struct VetoHitLog {
    const char* action = "";
    bool refused = false;
    bool dry = false;
    std::uint32_t obj_id = 0U;
    float x = 0.0F;
    float y = 0.0F;
    VetoMatch match{};
    unsigned long caller_rva = 0UL;
};

void emit_veto_hit(const VetoHitLog& hit) {
    std::array<char, 288> msg{};
    const int n = _snprintf(msg.data(), msg.size(),
                            "event=df_work_veto action=%s refused=%d dry_run=%d obj_id=%u x=%ld y=%ld circle=%u "
                            "cx=%ld cy=%ld r=%ld mask=0x%x bits=0x%x by=%s caller_rva=0x%lx",
                            hit.action, hit.refused ? 1 : 0, hit.dry ? 1 : 0, hit.obj_id, round_to_long(hit.x),
                            round_to_long(hit.y), hit.match.idx, round_to_long(hit.match.circle.x),
                            round_to_long(hit.match.circle.y), round_to_long(hit.match.circle.r),
                            static_cast<unsigned>(hit.match.circle.region_mask), static_cast<unsigned>(hit.match.bits),
                            hit.match.by_sector ? "sector" : "circle", hit.caller_rva);
    emit_fmt_event(msg.data(), n, msg.size());
}

struct ObjectLoc {
    float x = 0.0F;
    float y = 0.0F;
    std::uint32_t id = 0U;
};

bool extract_object_loc(const CarryoverState& st, void* obj, ObjectLoc& out) {
    if (obj == nullptr || !readable_range(obj, sizeof(std::uintptr_t))) {
        return false;
    }
    const ObjMeta meta = read_obj_flags_and_id(st, obj);
    if (!meta.ok) {
        return false;
    }
    const void* const pos = lookup_component(st, obj, AddrId::kCompIdPosition);
    if (pos == nullptr) {
        return false;
    }
    std::uintptr_t pos_owner = 0U;
    if (!read_uptr(pos, spec_off(st.spec, OffId::kCompOwner), pos_owner) || uptr_to_void(pos_owner) != obj) {
        return false;
    }
    if (!read_finite_float_at(pos, spec_off(st.spec, OffId::kPosX), out.x) ||
        !read_finite_float_at(pos, spec_off(st.spec, OffId::kPosY), out.y)) {
        return false;
    }
    out.id = meta.id;
    return true;
}

bool veto_active(const CarryoverState& st) {
    return st.veto_circle_count.load(std::memory_order_acquire) != 0U && st.armed.load(std::memory_order_acquire) &&
           is_tactical_instance(st);
}

void emit_place_veto_check(CarryoverState& st, const PlacementReq& req, const PlacementCheckResult& verdict) {
    if (!veto_active(st)) {
        return;
    }
    const VetoMatch m = match_veto_circle(st, req.x, req.y);
    const int log_only = st.spec.log_only != 0UL ? 1 : 0;
    const int stock_valid = verdict.valid ? 1 : 0;
    const char* reason = verdict.reason_text != nullptr ? verdict.reason_text : "Unknown";
    std::array<char, 320> msg{};
    int n = 0;
    if (m.hit) {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_place_veto_check log_only=%d owner=%lu type=%s x=%ld y=%ld hit=1 by=%s circle=%u "
                      "cx=%ld cy=%ld r=%ld mask=0x%x bits=0x%x stock_valid=%d stock_reason=%s",
                      log_only, req.owner_id, req.type_name, round_to_long(req.x), round_to_long(req.y),
                      m.by_sector ? "sector" : "circle", m.idx, round_to_long(m.circle.x), round_to_long(m.circle.y),
                      round_to_long(m.circle.r), static_cast<unsigned>(m.circle.region_mask),
                      static_cast<unsigned>(m.bits), stock_valid, reason);
    } else {
        n = _snprintf(msg.data(), msg.size(),
                      "event=df_place_veto_check log_only=%d owner=%lu type=%s x=%ld y=%ld hit=0 bits=0x%x "
                      "stock_valid=%d stock_reason=%s",
                      log_only, req.owner_id, req.type_name, round_to_long(req.x), round_to_long(req.y),
                      static_cast<unsigned>(m.bits), stock_valid, reason);
    }
    emit_fmt_event(msg.data(), n, msg.size());
}

bool evaluate_object_veto(CarryoverState& st, const char* action, void* obj, unsigned long caller_rva) {
    ObjectLoc loc{};
    if (!extract_object_loc(st, obj, loc)) {
        emit_veto_err(action, "pos", caller_rva);
        return false;
    }
    const VetoMatch m = match_veto_circle(st, loc.x, loc.y);
    if (!m.hit) {
        return false;
    }
    const bool dry = st.spec.log_only != 0UL;
    emit_veto_hit({
        .action = action,
        .refused = !dry,
        .dry = dry,
        .obj_id = loc.id,
        .x = loc.x,
        .y = loc.y,
        .match = m,
        .caller_rva = caller_rva,
    });
    return !dry;
}

bool __fastcall detour_sell_structure(void* struct_comp, bool force_sell) {
    CarryoverState& st = carryover_state();
    if (!force_sell && veto_active(st)) {
        const unsigned long caller_rva =
            bounded_caller_rva(st.host, reinterpret_cast<std::uintptr_t>(__builtin_return_address(0)));
        if (caller_rva != spec_addr(st.spec, AddrId::kRetSellSetupOcc)) {
            std::uintptr_t owner_addr = 0U;
            if (!read_uptr(struct_comp, spec_off(st.spec, OffId::kCompOwner), owner_addr) || owner_addr == 0U) {
                emit_veto_err("sell", "comp", caller_rva);
            } else if (evaluate_object_veto(st, "sell", uptr_to_void(owner_addr), caller_rva)) {
                return false;
            }
        }
    }
    if (st.orig_sell_structure != nullptr) {
        auto* orig = reinterpret_cast<SellStructureFn>(st.orig_sell_structure);
        return orig(struct_comp, force_sell);
    }
    return false;
}

struct UpgradeCall {
    void* grid = nullptr;
    const void* target_type = nullptr;
    void* builder_obj = nullptr;
    void* old_struct_obj = nullptr;
    void* payer = nullptr;
    std::uint8_t check_cost = 0U;
    float build_time = 0.0F;
    std::uintptr_t ret_addr = 0U;
};

std::uint32_t handle_upgrade_structure(const UpgradeCall& call) {
    CarryoverState& st = carryover_state();
    if (veto_active(st)) {
        const unsigned long caller_rva = bounded_caller_rva(st.host, call.ret_addr);
        if (evaluate_object_veto(st, "upgrade", call.old_struct_obj, caller_rva)) {
            return kUpgradeRefusedId;
        }
    }
    if (st.orig_upgrade_structure != nullptr) {
        auto* orig = reinterpret_cast<UpgradeStructureFn>(st.orig_upgrade_structure);
        return orig(call.grid, call.target_type, call.builder_obj, call.old_struct_obj, call.payer, call.check_cost,
                    call.build_time);
    }
    return kUpgradeRefusedId;
}

template <typename... Args> std::uint32_t __fastcall detour_upgrade_structure(Args... args) {
    const auto tup = std::make_tuple(args...);
    return handle_upgrade_structure({
        .grid = std::get<0>(tup),
        .target_type = std::get<1>(tup),
        .builder_obj = std::get<2>(tup),
        .old_struct_obj = std::get<3>(tup),
        .payer = std::get<4>(tup),
        .check_cost = std::get<5>(tup),
        .build_time = std::get<6>(tup),
        .ret_addr = reinterpret_cast<std::uintptr_t>(__builtin_return_address(0)),
    });
}

bool is_build_validate_caller(const CarryoverSpec& sp, unsigned long caller_rva) {
    return caller_rva != 0UL &&
           (caller_rva == spec_addr(sp, AddrId::kRetBuildImpl) || caller_rva == spec_addr(sp, AddrId::kRetBuildAi) ||
            caller_rva == spec_addr(sp, AddrId::kRetBuildAlt));
}

struct ValidatePlaceCall {
    const void* query = nullptr;
    void* result = nullptr;
    unsigned long caller_rva = 0UL;
};

bool try_veto_validate_place(CarryoverState& st, ValidatePlaceCall call) {
    if (!is_build_validate_caller(st.spec, call.caller_rva)) {
        return false;
    }
    float x = 0.0F;
    float y = 0.0F;
    if (!read_finite_float_at(call.query, spec_off(st.spec, OffId::kPlaceX), x) ||
        !read_finite_float_at(call.query, spec_off(st.spec, OffId::kPlaceY), y)) {
        emit_veto_err("build", "query", call.caller_rva);
        return false;
    }
    const VetoMatch m = match_veto_circle(st, x, y);
    if (!m.hit) {
        return false;
    }
    const bool dry = st.spec.log_only != 0UL;
    emit_veto_hit({
        .action = "build",
        .refused = !dry,
        .dry = dry,
        .x = x,
        .y = y,
        .match = m,
        .caller_rva = call.caller_rva,
    });
    if (dry) {
        return false;
    }
    const std::size_t reason_off = spec_off(st.spec, OffId::kPlaceReason);
    if (call.result != nullptr && writable_range(call.result, reason_off + sizeof(std::uint32_t))) {
        auto* dst = static_cast<unsigned char*>(call.result) + reason_off;
        std::memcpy(dst, &kPlaceRefusedConstraint, sizeof(kPlaceRefusedConstraint));
    }
    return true;
}

bool __fastcall detour_validate_place(const void* query, void* result) {
    CarryoverState& st = carryover_state();
    if (veto_active(st)) {
        const unsigned long caller_rva =
            bounded_caller_rva(st.host, reinterpret_cast<std::uintptr_t>(__builtin_return_address(0)));
        if (try_veto_validate_place(st, {.query = query, .result = result, .caller_rva = caller_rva})) {
            return false;
        }
    }
    if (st.orig_validate_place != nullptr) {
        auto* orig = reinterpret_cast<ValidatePlaceFn>(st.orig_validate_place);
        return orig(query, result);
    }
    return false;
}

float __fastcall detour_remains_lifetime(void* death_comp, bool flag) {
    CarryoverState& st = carryover_state();
    if (st.orig_remains_lifetime == nullptr) {
        return 0.0F;
    }
    auto* orig_fn = reinterpret_cast<GetObjectRemainsLifetimeFn>(st.orig_remains_lifetime);
    const float orig = orig_fn(death_comp, flag);
    if (!st.armed.load(std::memory_order_acquire) || !std::isfinite(orig) || orig < kServerTankWreckMinSec ||
        orig > kServerTankWreckMaxSec) {
        return orig;
    }
    const bool keep = st.spec.log_only == 0UL && has_workshop_server_remains_ops(st.host.workshop_ext) &&
                      st.host.workshop_ext->read_keep_bodies_and_shell_holes();
    const float eff = keep ? kServerPermanentRemainsSec : orig;
    const std::uint32_t bit = keep ? 1U : 2U;
    if ((st.remains_logged_mask.fetch_or(bit, std::memory_order_acq_rel) & bit) == 0U) {
        const auto split_tenths = [](float v, const char*& sign, unsigned long& whole, unsigned long& frac) {
            const bool neg = v < 0.0F;
            const double scaled = (static_cast<double>(neg ? -v : v) * 10.0) + 0.5;
            const double clamped = scaled > 4294967295.0 ? 4294967295.0 : scaled;
            const auto tenths = static_cast<unsigned long>(clamped);
            sign = (neg && tenths > 0UL) ? "-" : "";
            whole = tenths / 10UL;
            frac = tenths % 10UL;
        };
        const char* orig_s = "";
        const char* eff_s = "";
        unsigned long orig_w = 0UL;
        unsigned long orig_f = 0UL;
        unsigned long eff_w = 0UL;
        unsigned long eff_f = 0UL;
        split_tenths(orig, orig_s, orig_w, orig_f);
        split_tenths(eff, eff_s, eff_w, eff_f);
        std::array<char, 160> body{};
        const int n = _snprintf(body.data(), body.size(),
                                "event=server_wreck_remains_hit active=%u orig=%s%lu.%lu eff=%s%lu.%lu log_only=%lu",
                                keep ? 1U : 0U, orig_s, orig_w, orig_f, eff_s, eff_w, eff_f, st.spec.log_only);
        if (n > 0 && std::cmp_less(n, body.size())) {
            emit_utc_log_line(st.host, {body.data(), static_cast<std::size_t>(n)});
        }
    }
    return eff;
}

template <typename Fn> bool bind_helper(const ObserveHost& host, const CarryoverSpec& sp, HelperId id, Fn& out) {
    const ApiSpec& entry = sp.helpers[static_cast<std::size_t>(id)];
    if (!verify_code_prologue(host.image_base, host.image_size, entry.rva, entry.prologue.data(), entry.prologue_len)) {
        return false;
    }
    const unsigned char* target = host.image_base + entry.rva;
    std::memcpy(static_cast<void*>(&out), static_cast<const void*>(&target), sizeof(out));
    return true;
}

bool bind_all_helpers(const ObserveHost& host, const CarryoverSpec& sp, HelperFns& fns) {
    return bind_helper(host, sp, HelperId::kGetCurrentInstance, fns.get_current_instance) &&
           bind_helper(host, sp, HelperId::kGetCompByTypeId, fns.get_comp_by_type_id) &&
           bind_helper(host, sp, HelperId::kApplyDamage, fns.apply_damage) &&
           bind_helper(host, sp, HelperId::kDamageCtxCtor, fns.damage_ctx_ctor) &&
           bind_helper(host, sp, HelperId::kDamageCtxDtor, fns.damage_ctx_dtor) &&
           bind_helper(host, sp, HelperId::kGetConnectorPoints, fns.get_connector_points) &&
           bind_helper(host, sp, HelperId::kGetAdjacentEdges, fns.get_adjacent_edges) &&
           bind_helper(host, sp, HelperId::kGetObjectOnEdge, fns.get_object_on_edge) &&
           bind_helper(host, sp, HelperId::kEngineFree, fns.engine_free) &&
           bind_helper(host, sp, HelperId::kGetObjectType, fns.get_object_type) &&
           bind_helper(host, sp, HelperId::kGetTypeComp, fns.get_type_comp) &&
           bind_helper(host, sp, HelperId::kPlaceEntDefault, fns.place_ent_default) &&
           bind_helper(host, sp, HelperId::kPlaceEntInit, fns.place_ent_init) &&
           bind_helper(host, sp, HelperId::kPlaceEntDtor, fns.place_ent_dtor) &&
           bind_helper(host, sp, HelperId::kFindSnap, fns.find_snap) &&
           bind_helper(host, sp, HelperId::kEngineAlloc, fns.engine_alloc) &&
           bind_helper(host, sp, HelperId::kSetClear, fns.set_clear) &&
           bind_helper(host, sp, HelperId::kGetTerrainRegionBits, fns.get_terrain_region_bits);
}

bool verify_hook_prologue(const ObserveHost& host, const HookSpec& h) {
    return verify_code_prologue(host.image_base, host.image_size, h.rva, h.prologue.data(), h.prologue_len);
}

HookRequest make_hook_req(const HookSpec& h, void* detour, void** tramp_out) {
    return {
        .rva = h.rva,
        .patch_len = h.patch_len,
        .prologue_len = h.prologue_len,
        .prologue = h.prologue.data(),
        .detour = detour,
        .trampoline_out = tramp_out,
    };
}

void set_carry_err(HookErr* hook_err, HookErr err) {
    if (hook_err != nullptr) {
        *hook_err = err;
    }
}

bool valid_carryover_host(const ObserveHost* host, const CarryoverSpec* layout, const CarryoverOps* ops_out) {
    return layout != nullptr && ops_out != nullptr && valid_observe_host(host, layout->image_size);
}

HookErr install_carryover_hooks(const ObserveHost& host, CarryoverState& st, DWORD& installed_out) {
    installed_out = 0UL;
    const std::array<HookRequest, 6> reqs = {
        make_hook_req(st.spec.recreate_state, reinterpret_cast<void*>(&detour_recreate_state), &st.orig_recreate),
        make_hook_req(st.spec.cache_data, reinterpret_cast<void*>(&detour_cache_data), &st.orig_cache_data),
        make_hook_req(st.spec.load_save, reinterpret_cast<void*>(&detour_load_save), &st.orig_load_save),
        make_hook_req(st.spec.sell_structure, reinterpret_cast<void*>(&detour_sell_structure), &st.orig_sell_structure),
        make_hook_req(st.spec.upgrade_structure,
                      reinterpret_cast<void*>(
                          &detour_upgrade_structure<void*, const void*, void*, void*, void*, std::uint8_t, float>),
                      &st.orig_upgrade_structure),
        make_hook_req(st.spec.validate_place, reinterpret_cast<void*>(&detour_validate_place), &st.orig_validate_place),
    };
    for (const HookRequest& req : reqs) {
        const HookInstallResult res = host.install_hook(&req);
        if (res.ok == 0UL) {
            return res.error;
        }
        installed_out += 1UL;
    }
    if (st.spec.has_remains_lifetime) {
        const HookRequest req = make_hook_req(
            st.spec.remains_lifetime, reinterpret_cast<void*>(&detour_remains_lifetime), &st.orig_remains_lifetime);
        const HookInstallResult res = host.install_hook(&req);
        if (res.ok == 0UL) {
            return res.error;
        }
        installed_out += 1UL;
    }
    return HookErr::kNone;
}

} // namespace

DWORD arm_carryover(const ObserveHost* host, const carryover_spec::CarryoverSpec* layout, CarryoverOps* ops_out,
                    HookErr* hook_err) {
    set_carry_err(hook_err, HookErr::kBounds);
    CarryoverState& st = carryover_state();
    if (st.armed.load(std::memory_order_acquire) || !valid_carryover_host(host, layout, ops_out)) {
        return 0UL;
    }
    HelperFns fns{};
    if (!bind_all_helpers(*host, *layout, fns)) {
        set_carry_err(hook_err, HookErr::kApiPrologue);
        return 0UL;
    }
    if (!verify_hook_prologue(*host, layout->recreate_state) || !verify_hook_prologue(*host, layout->cache_data) ||
        !verify_hook_prologue(*host, layout->load_save) || !verify_hook_prologue(*host, layout->sell_structure) ||
        !verify_hook_prologue(*host, layout->upgrade_structure) ||
        !verify_hook_prologue(*host, layout->validate_place) ||
        (layout->has_remains_lifetime && !verify_hook_prologue(*host, layout->remains_lifetime))) {
        set_carry_err(hook_err, HookErr::kPrologueMismatch);
        return 0UL;
    }
    st.host = *host;
    st.spec = *layout;
    st.fns = fns;
    st.orig_remains_lifetime = nullptr;
    st.remains_logged_mask.store(0U, std::memory_order_release);
    {
        const SrwExclusiveGuard guard(st.state_lock);
        st.recreate_req = {.allow = true};
        st.recreate_rule_count = 0U;
        clear_veto_circles_locked(st);
        st.last_launch = {};
        st.last_suppressed = {};
    }
    st.battle_cached.store(false, std::memory_order_release);
    st.tactical_return.store(false, std::memory_order_release);
    st.before_cache_notify.store(nullptr, std::memory_order_release);
    DWORD installed = 0UL;
    const HookErr err = install_carryover_hooks(*host, st, installed);
    if (err != HookErr::kNone) {
        set_carry_err(hook_err, err);
        return 0UL;
    }
    *ops_out = {
        .abi = kAbi,
        .size = sizeof(CarryoverOps),
        .set_native_recreate = &op_set_native_recreate,
        .clear_native_recreate_rules = &op_clear_native_recreate_rules,
        .set_native_recreate_rule = &op_set_native_recreate_rule,
        .get_native_recreate_suppressed = &op_get_native_recreate_suppressed,
        .get_object_health = &op_get_object_health,
        .get_trench_occupied = &op_get_trench_occupied,
        .get_trench_links = &op_get_trench_links,
        .check_structure_placement = &op_check_structure_placement,
        .get_region_state = &op_get_region_state,
        .set_object_health = &op_set_object_health,
        .remove_structure = &op_remove_structure,
        .clear_work_veto_circles = &op_clear_work_veto_circles,
        .add_work_veto_circle = &op_add_work_veto_circle,
        .is_tactical_return = &op_is_tactical_return,
        .consume_tactical_return = &op_consume_tactical_return,
        .on_all_vms_closed = &op_on_all_vms_closed,
        .set_before_cache_notify = &op_set_before_cache_notify,
    };
    st.armed.store(true, std::memory_order_release);
    set_carry_err(hook_err, HookErr::kNone);
    return installed;
}

void record_tactical_launch(TacticalLaunchInfo info) {
    CarryoverState& st = carryover_state();
    st.battle_cached.store(false, std::memory_order_release);
    const SrwExclusiveGuard guard(st.state_lock);
    st.last_suppressed = {};
    clear_veto_circles_locked(st);
    st.last_launch = info;
}

} // namespace tgwv2
