#ifndef TGWV2_STEP_HPP
#define TGWV2_STEP_HPP

#include <windows.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <bit>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <string_view>

#include "ai_hooks_spec.hpp"
#include "bridge_spec.hpp"
#include "carryover_spec.hpp"
#include "client_host_spec.hpp"
#include "maps.hpp"
#include "spec.hpp"

namespace tgwv2 {
using Path = std::array<wchar_t, MAX_PATH>;
inline constexpr DWORD kAbi = 1;
#ifdef TGWV2_GIT_SHA
inline constexpr const char* kGit = TGWV2_GIT_SHA;
#else
// A syntax-only build without a revision can never activate.
inline constexpr const char* kGit = "";
#endif
inline constexpr std::string_view kRevision = kGit;
struct PinStatus {
    DWORD matched = 0;
    DWORD error = 0;
};
struct ModuleResult {
    DWORD loaded = 0;
    DWORD abi = 0;
    DWORD released = 0;
};
struct HookRequest {
    DWORD rva = 0;
    DWORD patch_len = 0;
    DWORD prologue_len = 0;
    const unsigned char* prologue = nullptr;
    void* detour = nullptr;
    void** trampoline_out = nullptr;
};
enum class SpecErr : std::uint8_t {
    kNone = 0,
    kSkipped = 1,
    kOpen = 2,
    kRead = 3,
    kParse = 4,
    kImageSize = 5,
};
enum class HookErr : std::uint8_t {
    kNone = 0,
    kSkipped = 1,
    kBounds = 2,
    kPrologueMismatch = 3,
    kAllocFailed = 4,
    kProtectFailed = 5,
    kCasRace = 6,
    kFindFnPrologue = 7,
    kApiPrologue = 8,
};
enum class RunMode : std::uint8_t {
    kObserve = 1,
    kSwap = 2,
    kBridge = 3,
    kCarryover = 4,
    kClientHost = 5,
};
constexpr const char* spec_err_name(SpecErr err) {
    switch (err) {
    case SpecErr::kNone:
        return "none";
    case SpecErr::kOpen:
        return "open";
    case SpecErr::kRead:
        return "read";
    case SpecErr::kParse:
        return "parse";
    case SpecErr::kImageSize:
        return "image_size";
    case SpecErr::kSkipped:
    default:
        return "skipped";
    }
}
constexpr const char* hook_err_name(HookErr err) {
    switch (err) {
    case HookErr::kNone:
        return "none";
    case HookErr::kBounds:
        return "bounds";
    case HookErr::kPrologueMismatch:
        return "prologue_mismatch";
    case HookErr::kAllocFailed:
        return "alloc_failed";
    case HookErr::kProtectFailed:
        return "protect_failed";
    case HookErr::kCasRace:
        return "cas_race";
    case HookErr::kFindFnPrologue:
        return "find_fn_prologue";
    case HookErr::kApiPrologue:
        return "api_prologue";
    case HookErr::kSkipped:
    default:
        return "skipped";
    }
}
struct HookInstallResult {
    DWORD ok = 0;
    void* trampoline = nullptr;
    HookErr error = HookErr::kSkipped;
};
inline constexpr std::size_t kKvMaxEntries = 320U;
inline constexpr std::size_t kKvMaxKeyBytes = 64U;
inline constexpr std::size_t kKvMaxValBytes = 16384U;
inline constexpr std::size_t kMaxRecreateRules = 640U;
// Stock tank-hull wreck debris uses a 300.0s lifetime ([299..301s] guard); -1.0s is the
// engine's permanent immobilized-rubble sentinel (leaving <=10s flying fragments untouched).
inline constexpr float kTankWreckMinLifetimeSec = 299.0F;
inline constexpr float kTankWreckMaxLifetimeSec = 301.0F;
inline constexpr float kPermanentWreckLifetimeSec = -1.0F;

// ntdll _snprintf under -nostdlib has no %f/%.1f formatter, so log floats as signed tenths.
struct TenthsFmt {
    const char* sign = "";
    unsigned long whole = 0UL;
    unsigned long frac = 0UL;
};

inline TenthsFmt split_tenths(float v) {
    if (!std::isfinite(v)) {
        return {};
    }
    const bool neg = v < 0.0F;
    const double scaled = (static_cast<double>(neg ? -v : v) * 10.0) + 0.5;
    const double clamped = scaled > 4294967295.0 ? 4294967295.0 : scaled;
    const auto tenths = static_cast<unsigned long>(clamped);
    return {
        .sign = (neg && tenths > 0UL) ? "-" : "",
        .whole = tenths / 10UL,
        .frac = tenths % 10UL,
    };
}
struct KvView {
    const char* data = nullptr;
    DWORD length = 0;
};
struct KvOut {
    char* data = nullptr;
    DWORD cap = 0;
    DWORD length = 0;
    bool found = false;
};
inline bool valid_kv_key(KvView key) {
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
struct HealthSample {
    float current = 0.0F;
    float max = 0.0F;
};
struct SetHealthReq {
    DWORD obj_id = 0;
    float target_hp = 0.0F;
};
struct RecreateRule {
    bool leaf_bound = false;
    maps::FactionKey faction = maps::FactionKey::kAny;
    DWORD region = 0;
    DWORD depth = 0;
    maps::LeafName leaf{};
};
struct RecreateReq {
    bool allow = true;
    bool scoped = false;
    bool count_bound = false;
    bool leaf_bound = false;
    maps::FactionKey faction = maps::FactionKey::kAny;
    DWORD region = 0;
    DWORD depth = 0;
    DWORD battle_count = 0;
    maps::LeafName leaf{};
};
struct TacticalLaunchInfo {
    bool valid = false;
    bool overridden = false;
    bool leaf_valid = false;
    maps::FactionKey faction = maps::FactionKey::kAny;
    std::int32_t region = 0;
    std::int32_t depth = 0;
    std::int32_t battle_count = -1;
    maps::LeafName leaf{};
};
struct SuppressedRecreateInfo {
    bool suppressed = false;
    bool has_count = false;
    bool has_leaf = false;
    maps::FactionKey faction = maps::FactionKey::kAny;
    DWORD region = 0;
    DWORD depth = 0;
    DWORD battle_count = 0;
    maps::LeafName leaf{};
};
inline constexpr std::size_t kMaxTrenchPoints = 8U;
inline constexpr std::size_t kMaxPointLinks = 8U;
struct TrenchLink {
    DWORD id = 0;
    DWORD point = 0;
};
struct TrenchPointLinks {
    DWORD point = 0;
    DWORD count = 0;
    std::array<TrenchLink, kMaxPointLinks> links{};
};
struct TrenchLinksResult {
    DWORD point_count = 0;
    std::array<TrenchPointLinks, kMaxTrenchPoints> points{};
};
inline constexpr std::size_t kMaxTypeNameBytes = 128U;
inline constexpr std::size_t kMaxVetoCircles = 32U;
struct VetoCircle {
    float x = 0.0F;
    float y = 0.0F;
    float r = 0.0F;
    std::uint32_t region_mask = 0U;
};
struct RegionStateOut {
    DWORD region = 0;
    std::int32_t cur_stars = 0;
    std::int32_t max_stars = 0;
    std::int32_t depth = 0;
    maps::FactionKey owner = maps::FactionKey::kAny;
};
struct PlacementReq {
    const char* type_name = nullptr;
    DWORD owner_id = 0;
    float x = 0.0F;
    float y = 0.0F;
    float facing_deg = 0.0F;
};
struct PlacementCheckResult {
    bool valid = false;
    DWORD reason_code = 0;
    const char* reason_text = "Unknown";
};
enum class CarryErr : std::uint8_t {
    kOk = 0,
    kLogOnly = 1,
    kUnavailable = 2,
    kBadObject = 3,
    kBadComponent = 4,
    kBadRange = 5,
    kOccupied = 6,
    kCallFailed = 7,
    kTruncated = 8,
    kIncomplete = 9,
    kBadType = 10,
    kDuplicate = 11,
    kFull = 12,
    kVetoFull = 13,
};
using BeforeCacheNotifyFn = void (*)();
struct CarryoverOps {
    DWORD abi = 0;
    DWORD size = 0;
    CarryErr (*set_native_recreate)(RecreateReq req) = nullptr;
    CarryErr (*clear_native_recreate_rules)() = nullptr;
    CarryErr (*set_native_recreate_rule)(RecreateRule rule) = nullptr;
    CarryErr (*get_native_recreate_suppressed)(SuppressedRecreateInfo* out) = nullptr;
    CarryErr (*get_object_health)(DWORD obj_id, HealthSample* out) = nullptr;
    CarryErr (*get_trench_occupied)(DWORD obj_id, bool* out_occupied) = nullptr;
    CarryErr (*get_trench_links)(DWORD obj_id, TrenchLinksResult* out) = nullptr;
    CarryErr (*check_structure_placement)(PlacementReq req, PlacementCheckResult* out) = nullptr;
    CarryErr (*get_region_state)(DWORD region_id, RegionStateOut* out) = nullptr;
    CarryErr (*set_object_health)(SetHealthReq req) = nullptr;
    CarryErr (*remove_structure)(DWORD obj_id) = nullptr;
    CarryErr (*clear_work_veto_circles)() = nullptr;
    CarryErr (*add_work_veto_circle)(VetoCircle circle, DWORD* out_count) = nullptr;
    bool (*is_tactical_return)() = nullptr;
    bool (*consume_tactical_return)() = nullptr;
    void (*on_all_vms_closed)() = nullptr;
    void (*set_before_cache_notify)(BeforeCacheNotifyFn fn) = nullptr;
};
inline constexpr std::size_t kMaxAiSideScriptRules = 16U;
inline constexpr std::size_t kMaxAiScriptPathBytes = 128U;
enum class AiErr : std::uint8_t {
    kOk = 0,
    kUnavailable = 1,
    kLogOnly = 2,
    kBadArgs = 3,
    kNoInstance = 4,
    kBadObserver = 5,
    kBadTarget = 6,
    kBadPos = 7,
    kFull = 8,
};
enum class AiFirewallMode : std::uint8_t {
    kOff = 0,
    kLogOnly = 1,
    kBlockNonCommander = 2,
};
enum class AiUnitStance : std::uint8_t {
    kFireAtWill = 0,
    kReturnFire = 1,
    kHoldFire = 2,
};
enum class AiSideRole : std::uint8_t {
    kAny = 0,
    kAttacker = 1,
    kDefender = 2,
};
enum class AiBattleMode : std::uint8_t {
    kAny = 0,
    kCampaign = 1,
    kSkirmish = 2,
};
enum class AiScriptAction : std::uint8_t {
    kStock = 0,
    kReplace = 1,
    kDisable = 2,
};
struct AiCapabilitiesOut {
    bool armed = false;
    bool log_only = true;
    bool vision = false;
    bool firewall = false;
    bool side_script = false;
    bool human_seat_vm = false;
    bool stance = false;
};
struct AiVisionOut {
    bool visible = false;
    bool by_balloon = false;
    bool in_brush = false;
};
struct AiFirewallStatsOut {
    AiFirewallMode mode = AiFirewallMode::kOff;
    std::uint64_t lua_commander = 0;
    std::uint64_t lua_stock = 0;
    std::uint64_t cpp_ai = 0;
    std::uint64_t map_script = 0;
    std::uint64_t human = 0;
    std::uint64_t blocked = 0;
};
struct AiSideScriptRule {
    bool slot_bound = false;
    std::int32_t slot = -1;
    maps::FactionKey faction = maps::FactionKey::kAny;
    AiSideRole role = AiSideRole::kAny;
    AiBattleMode mode = AiBattleMode::kAny;
    AiScriptAction action = AiScriptAction::kStock;
    bool allow_human_seat = false;
    DWORD script_len = 0;
    std::array<char, kMaxAiScriptPathBytes> script_path{};
};
struct AiSideScriptQuery {
    bool has_player_id = false;
    DWORD player_id = 0;
    bool has_slot = false;
    std::int32_t slot = -1;
    maps::FactionKey faction = maps::FactionKey::kAny;
    AiSideRole role = AiSideRole::kAny;
    AiBattleMode mode = AiBattleMode::kAny;
    bool is_human_seat = false;
    bool is_historical = false;
    bool is_tutorial = false;
};
struct AiSideScriptResult {
    AiScriptAction action = AiScriptAction::kStock;
    DWORD script_len = 0;
    std::array<char, kMaxAiScriptPathBytes> script_path{};
};
struct AiUnitStanceOut {
    AiUnitStance stance = AiUnitStance::kFireAtWill;
    bool disable_cpp_micro = false;
};
struct AiVisionPosQuery {
    DWORD observer_id = 0;
    float x = 0.0F;
    float y = 0.0F;
};
struct AiVisionObjQuery {
    DWORD observer_id = 0;
    DWORD target_id = 0;
};
struct AiHooksOps {
    DWORD abi = 0;
    DWORD size = 0;
    void (*get_capabilities)(AiCapabilitiesOut* out) = nullptr;
    AiErr (*query_vision_pos)(AiVisionPosQuery query, AiVisionOut* out) = nullptr;
    AiErr (*query_vision_obj)(AiVisionObjQuery query, AiVisionOut* out) = nullptr;
    AiErr (*set_order_firewall)(DWORD player_id, AiFirewallMode mode, const void* caller_vm) = nullptr;
    AiErr (*begin_commander_orders)(const void* caller_vm, DWORD player_id, DWORD* out_depth) = nullptr;
    AiErr (*end_commander_orders)(const void* caller_vm, DWORD player_id, DWORD* out_depth) = nullptr;
    AiErr (*get_firewall_stats)(DWORD player_id, AiFirewallStatsOut* out) = nullptr;
    AiErr (*set_side_script_rule)(const AiSideScriptRule* rule, DWORD* out_count) = nullptr;
    void (*clear_side_script_rules)() = nullptr;
    void (*get_side_script_rules)(AiSideScriptRule* out_rules, DWORD cap, DWORD* out_count) = nullptr;
    AiErr (*resolve_side_script)(const AiSideScriptQuery* query, AiSideScriptResult* out) = nullptr;
    AiErr (*set_unit_stance)(DWORD company_id, AiUnitStance stance, bool disable_cpp_micro) = nullptr;
    AiErr (*get_unit_stance)(DWORD company_id, AiUnitStanceOut* out) = nullptr;
    bool (*has_active_firewall)() = nullptr;
    void (*on_lua_call_enter)(const void* vm, bool is_map_script) = nullptr;
    void (*on_lua_call_exit)(const void* vm, bool pop_frame) = nullptr;
    void (*on_vm_closed)(const void* vm) = nullptr;
    void (*on_all_vms_closed)() = nullptr;
    void (*on_battle_reset)(const char* reason) = nullptr;
};
enum class StoreBridgeErr : std::uint8_t {
    kOk = 0,
    kUnavailable = 1,
    kNotFound = 2,
    kInvalidJson = 3,
    kTooLarge = 4,
    kIoError = 5,
};
struct StoreOut {
    char* data = nullptr;
    DWORD cap = 0;
    DWORD length = 0;
};
struct ModHookReq {
    const char* mod_id = nullptr;
    DWORD mod_len = 0;
    const char* hook_name = nullptr;
    DWORD hook_len = 0;
    const char* arg = nullptr;
    DWORD arg_len = 0;
};
inline constexpr DWORD kGraphicsBridgeAbi = 1UL;
inline constexpr DWORD kScarsBridgeAbi = 1UL;
inline constexpr float kDefaultPersistShellFadeSec = 0.0F;
inline constexpr float kDefaultPersistBodyLifetimeSec = 8640000.0F;
inline constexpr float kMinBodyLifetimeSec = 1.0F;
inline constexpr float kMaxRemainsLifetimeSec = 31536000.0F;
struct RemainsConfig {
    bool active = true;
    float shell_fade_sec = kDefaultPersistShellFadeSec;
    float body_life_sec = kDefaultPersistBodyLifetimeSec;
};
struct WorkshopBridgeOps {
    DWORD abi = 0;
    DWORD size = 0;
    StoreBridgeErr (*settings_read)(StoreOut* out) = nullptr;
    StoreBridgeErr (*settings_write)(const char* json, DWORD length) = nullptr;
    StoreBridgeErr (*dll_state_read)(StoreOut* out) = nullptr;
    StoreBridgeErr (*dll_list_write)(const char* json, DWORD length) = nullptr;
    bool (*request_restart)() = nullptr;
    bool (*reset_core_crash_stop)() = nullptr;
    StoreBridgeErr (*invoke_mod_hook)(const ModHookReq* req, StoreOut* out) = nullptr;
    bool (*graphics_crash_stopped)() = nullptr;
    bool (*reset_graphics_crash_stop)() = nullptr;
    bool (*graphics_live_switch_allowed)() = nullptr;
    bool (*set_colour_look)(const char* mode, DWORD length) = nullptr;
    bool (*remains_live_switch_allowed)() = nullptr;
    bool (*set_keep_bodies_and_shell_holes)(bool keep) = nullptr;
    bool (*set_remains_lifetime)(RemainsConfig cfg) = nullptr;
    bool (*read_keep_bodies_and_shell_holes)() = nullptr;
};
// Lock-free POD atomic block owned by TGWV2Host.dll to exchange battlefield remains persistence
// state between TGWV2_LuaBridge.dll (client Lua TGWV2.Remains) and TGWV2_ClientScars.dll without
// ever passing lua_State* to the scars module.
struct ScarsBridgeAtomicBlock {
    DWORD abi = kScarsBridgeAbi;
    DWORD size = sizeof(ScarsBridgeAtomicBlock);
    std::atomic<std::uint32_t> armed{0U};
    std::atomic<std::uint32_t> override_active{0U};
    std::atomic<std::uint32_t> shell_fade_bits{std::bit_cast<std::uint32_t>(kDefaultPersistShellFadeSec)};
    std::atomic<std::uint32_t> body_life_bits{std::bit_cast<std::uint32_t>(kDefaultPersistBodyLifetimeSec)};
};
// Lock-free POD atomic block owned by TGWV2Host.dll to exchange clamped visual settings and telemetry
// between TGWV2_LuaBridge.dll (client Lua TGWV2.Graphics) and TGWV2_ClientGraphics.dll without ever
// passing lua_State* to the graphics module.
struct GraphicsBridgeAtomicBlock {
    DWORD abi = kGraphicsBridgeAbi;
    DWORD size = sizeof(GraphicsBridgeAtomicBlock);
    std::atomic<std::uint32_t> master_enabled{0U};
    std::atomic<std::uint32_t> light_wb{0U};
    std::atomic<std::uint32_t> neutral_tonemap{0U};
    std::atomic<std::uint32_t> af16{0U};
    std::atomic<std::uint32_t> ao_mode{0U};
    std::atomic<std::uint32_t> contact_sss{0U};
    std::atomic<std::uint32_t> wet_override{0U};
    std::atomic<std::uint32_t> quality_tier{0U};
    std::atomic<std::uint32_t> dx12_active{0U};
    std::atomic<std::uint32_t> dxr_tier11{0U};
    std::atomic<std::uint32_t> af_active{1U};
    std::atomic<std::uint32_t> faulted{0U};
    std::atomic<std::uint32_t> gpu_frame_us{0U};
    std::atomic<std::uint32_t> normal_rt_format{0U};
    std::atomic<std::uint32_t> hdr_rt_format{0U};
    std::atomic<std::uint32_t> battle_frames_ok{0U};
};
static_assert(std::atomic<std::uint32_t>::is_always_lock_free);
// Size-checked optional-tail helpers: safe even if a smaller pre-graphics ABI struct is inspected.
inline bool has_workshop_graphics_ops(const WorkshopBridgeOps* ops) {
    constexpr auto kMinSize =
        static_cast<DWORD>(offsetof(WorkshopBridgeOps, reset_graphics_crash_stop) + sizeof(std::uintptr_t));
    return ops != nullptr && ops->abi == kAbi && ops->size >= kMinSize && ops->graphics_crash_stopped != nullptr &&
           ops->reset_graphics_crash_stop != nullptr;
}
inline bool has_workshop_colour_look_ops(const WorkshopBridgeOps* ops) {
    constexpr auto kMinSize = static_cast<DWORD>(offsetof(WorkshopBridgeOps, set_colour_look) + sizeof(std::uintptr_t));
    return has_workshop_graphics_ops(ops) && ops->size >= kMinSize && ops->graphics_live_switch_allowed != nullptr &&
           ops->set_colour_look != nullptr;
}
inline bool has_workshop_remains_ops(const WorkshopBridgeOps* ops) {
    constexpr auto kMinSize =
        static_cast<DWORD>(offsetof(WorkshopBridgeOps, set_remains_lifetime) + sizeof(std::uintptr_t));
    return has_workshop_colour_look_ops(ops) && ops->size >= kMinSize && ops->remains_live_switch_allowed != nullptr &&
           ops->set_keep_bodies_and_shell_holes != nullptr && ops->set_remains_lifetime != nullptr;
}
inline bool has_workshop_server_remains_ops(const WorkshopBridgeOps* ops) {
    constexpr auto kMinSize =
        static_cast<DWORD>(offsetof(WorkshopBridgeOps, read_keep_bodies_and_shell_holes) + sizeof(std::uintptr_t));
    return has_workshop_remains_ops(ops) && ops->size >= kMinSize && ops->read_keep_bodies_and_shell_holes != nullptr;
}
// Internal TGWV2_DeepFront handoffs between Step 2/Step 4 modules inside the same DLL.
void record_tactical_launch(TacticalLaunchInfo info);
void reset_ai_battle_state(const char* reason);
struct ObserveHost {
    DWORD abi = 0;
    DWORD size = 0;
    const char* revision = nullptr;
    const unsigned char* image_base = nullptr;
    DWORD image_size = 0;
    HookInstallResult (*install_hook)(const HookRequest* request) = nullptr;
    bool (*write_log)(const char* text, DWORD length) = nullptr;
    bool (*kv_set)(KvView key, KvView value) = nullptr;
    bool (*kv_get)(KvView key, KvOut* out) = nullptr;
    bool (*kv_del)(KvView key) = nullptr;
    void (*kv_clear)() = nullptr;
    const CarryoverOps* ext = nullptr;
    const WorkshopBridgeOps* workshop_ext = nullptr;
    bool client_only = false;
    GraphicsBridgeAtomicBlock* graphics_bridge = nullptr;
    ScarsBridgeAtomicBlock* scars_bridge = nullptr;
    const AiHooksOps* ai_ext = nullptr;
};
inline bool has_observe_ai_hooks(const ObserveHost* host) {
    constexpr auto kMinSize = static_cast<DWORD>(offsetof(ObserveHost, ai_ext) + sizeof(std::uintptr_t));
    return host != nullptr && host->abi == kAbi && host->size >= kMinSize && !host->client_only &&
           host->ai_ext != nullptr && host->ai_ext->abi == kAbi && host->ai_ext->size == sizeof(AiHooksOps);
}
inline constexpr DWORD kClientHostAbi = 1UL;
// Versioned host interface passed to client plugins (held_ground, scars, graphics) during tgwv2_client_module_arm.
// - install_hook and read_spec_key are init-time-only (valid only during tgwv2_client_module_arm).
// - write_log is for runtime hooks after arming completes (do not invoke during tgwv2_client_module_arm).
// - graphics_bridge and clear_graphics_latch are populated exclusively for the graphics slot (nullptr otherwise).
// - scars_bridge is populated exclusively for the scars slot (nullptr otherwise).
struct ClientHostApi {
    DWORD abi = 0;
    DWORD size = 0;
    const char* revision = nullptr;
    const unsigned char* image_base = nullptr;
    DWORD image_size = 0;
    bool is_dry_run = true;
    bool (*write_log)(const char* text, DWORD length) = nullptr;
    HookInstallResult (*install_hook)(const HookRequest* request) = nullptr;
    bool (*verify_prologue)(unsigned long rva, const unsigned char* expected, unsigned long len) = nullptr;
    bool (*read_spec_key)(const char* spec_name, const char* key, char* out, DWORD cap, DWORD* out_len) = nullptr;
    const WorkshopBridgeOps* workshop_ext = nullptr;
    GraphicsBridgeAtomicBlock* graphics_bridge = nullptr;
    void (*clear_graphics_latch)() = nullptr;
    ScarsBridgeAtomicBlock* scars_bridge = nullptr;
};
inline bool has_observe_graphics_bridge(const ObserveHost* host) {
    constexpr auto kMinSize = static_cast<DWORD>(offsetof(ObserveHost, graphics_bridge) + sizeof(std::uintptr_t));
    return host != nullptr && host->abi == kAbi && host->size >= kMinSize && host->graphics_bridge != nullptr &&
           host->graphics_bridge->abi == kGraphicsBridgeAbi &&
           host->graphics_bridge->size >= sizeof(GraphicsBridgeAtomicBlock);
}
inline bool has_observe_scars_bridge(const ObserveHost* host) {
    constexpr auto kMinSize = static_cast<DWORD>(offsetof(ObserveHost, scars_bridge) + sizeof(std::uintptr_t));
    return host != nullptr && host->abi == kAbi && host->size >= kMinSize && host->scars_bridge != nullptr &&
           host->scars_bridge->abi == kScarsBridgeAbi && host->scars_bridge->size >= sizeof(ScarsBridgeAtomicBlock);
}
inline bool has_client_graphics_api(const ClientHostApi* host) {
    constexpr auto kMinSize =
        static_cast<DWORD>(offsetof(ClientHostApi, clear_graphics_latch) + sizeof(std::uintptr_t));
    return host != nullptr && host->abi == kClientHostAbi && host->size >= kMinSize &&
           host->graphics_bridge != nullptr && host->clear_graphics_latch != nullptr &&
           host->graphics_bridge->abi == kGraphicsBridgeAbi &&
           host->graphics_bridge->size >= sizeof(GraphicsBridgeAtomicBlock);
}
inline bool has_client_scars_api(const ClientHostApi* host) {
    constexpr auto kMinSize = static_cast<DWORD>(offsetof(ClientHostApi, scars_bridge) + sizeof(std::uintptr_t));
    return host != nullptr && host->abi == kClientHostAbi && host->size >= kMinSize && host->scars_bridge != nullptr &&
           host->scars_bridge->abi == kScarsBridgeAbi && host->scars_bridge->size >= sizeof(ScarsBridgeAtomicBlock);
}
using ClientModuleInfo = DWORD (*)(DWORD, const char*);
using ClientModuleArm = DWORD (*)(const ClientHostApi*, HookErr*);
struct ObserveArgs {
    HANDLE log = INVALID_HANDLE_VALUE;
    const char* line1 = nullptr;
    DWORD line1_len = 0;
    const spec::Step1Spec* layout = nullptr;
    RunMode mode = RunMode::kObserve;
    const maps::MapTable* map_table = nullptr;
    const bridge_spec::BridgeSpec* bridge_layout = nullptr;
    const carryover_spec::CarryoverSpec* carryover_layout = nullptr;
    const ai_hooks_spec::AiHooksSpec* ai_hooks_layout = nullptr;
    bool ai_hooks_spec_present = false;
    SpecErr ai_hooks_spec_err = SpecErr::kSkipped;
    const client_host_spec::ClientHostSpec* client_host_layout = nullptr;
    SpecErr client_bridge_spec_err = SpecErr::kNone;
    char* disarmed_diag = nullptr;
    DWORD disarmed_diag_cap = 0;
    DWORD* disarmed_diag_len = nullptr;
};
struct ObserveResult {
    DWORD module = 0;
    DWORD module_abi = 0;
    DWORD spec_ok = 0;
    SpecErr spec_err = SpecErr::kSkipped;
    DWORD hooks = 0;
    HookErr hook_err = HookErr::kSkipped;
    DWORD armed = 0;
    DWORD released = 0;
};
struct HostApi {
    DWORD abi;
    DWORD size;
    const char* revision;
    ModuleResult (*probe)();
    ObserveResult (*observe)(const ObserveArgs* args);
};
using HostQuery = const HostApi* (*)();
using ModuleQuery = DWORD (*)(DWORD, const char*);
using ModuleObserve = DWORD (*)(const ObserveHost*, const spec::Step1Spec*, HookErr*);
using ModuleSwap = DWORD (*)(const ObserveHost*, const spec::Step1Spec*, const maps::MapTable*, HookErr*);
using ModuleCarryover = DWORD (*)(const ObserveHost*, const carryover_spec::CarryoverSpec*, CarryoverOps*, HookErr*);
using ModuleAiHooks = DWORD (*)(const ObserveHost*, const ai_hooks_spec::AiHooksSpec*, AiHooksOps*, HookErr*);
using ModuleBridge = DWORD (*)(const ObserveHost*, const bridge_spec::BridgeSpec*, HookErr*);

inline bool module_path(HMODULE module, Path& path) {
    const DWORD size = GetModuleFileNameW(module, path.data(), MAX_PATH);
    return size > 3 && size < MAX_PATH && path[1] == L':' && path[2] == L'\\';
}
inline bool sibling(Path& path, std::wstring_view leaf) {
    const std::wstring_view current(path.data());
    const auto offset = current.rfind(L'\\') + 1;
    if (offset == 0 || offset + leaf.size() >= path.size()) {
        return false;
    }
    std::ranges::copy(leaf, path.begin() + static_cast<std::ptrdiff_t>(offset));
    path[offset + leaf.size()] = L'\0';
    return true;
}
// Proton can report the casing in the import table. Only version.dll has
// this exception; directories and our private host/module must match exactly.
constexpr bool version_path(std::wstring_view actual, std::wstring_view wanted) {
    constexpr std::wstring_view kLeaf = L"\\version.dll";
    constexpr std::wstring_view kUpper = L"\\VERSION.DLL";
    if (!wanted.ends_with(kLeaf) || wanted.size() != actual.size()) {
        return false;
    }
    wanted.remove_suffix(kLeaf.size());
    if (!actual.starts_with(wanted)) {
        return false;
    }
    actual.remove_prefix(wanted.size());
    for (std::size_t i = 0; i < kLeaf.size(); ++i) {
        if (actual[i] != kLeaf[i] && actual[i] != kUpper[i]) {
            return false;
        }
    }
    return true;
}
inline bool exact_path(HMODULE image, const Path& wanted) {
    Path actual{};
    if (image == nullptr || !module_path(image, actual)) {
        return false;
    }
    return std::wstring_view(actual.data()) == wanted.data() || version_path(actual.data(), wanted.data());
}
inline HMODULE load_exact(const Path& path) {
    HMODULE image = LoadLibraryExW(path.data(), nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (exact_path(image, path)) {
        return image;
    }
    if (image != nullptr) {
        SetLastError(FreeLibrary(image) == 0 ? ERROR_INVALID_HANDLE : ERROR_INVALID_NAME);
    }
    return nullptr;
}
inline bool committed_region(const void* ptr, MEMORY_BASIC_INFORMATION& mbi, DWORD& prot) {
    if (ptr == nullptr || VirtualQuery(ptr, &mbi, sizeof(mbi)) == 0 || mbi.State != MEM_COMMIT ||
        (mbi.Protect & PAGE_GUARD) != 0U) {
        return false;
    }
    prot = mbi.Protect & 0xFFU;
    return true;
}
inline bool check_page_range(const void* ptr, std::size_t len, bool need_write) {
    MEMORY_BASIC_INFORMATION mbi{};
    DWORD prot = 0;
    if (len == 0U || !committed_region(ptr, mbi, prot)) {
        return false;
    }
    const bool writable = prot == PAGE_READWRITE || prot == PAGE_EXECUTE_READWRITE || prot == PAGE_WRITECOPY ||
                          prot == PAGE_EXECUTE_WRITECOPY;
    const bool ok = need_write ? writable : (writable || prot == PAGE_READONLY || prot == PAGE_EXECUTE_READ);
    const auto base = reinterpret_cast<std::uintptr_t>(mbi.BaseAddress);
    const auto addr = reinterpret_cast<std::uintptr_t>(ptr);
    return ok && addr >= base && len <= mbi.RegionSize - (addr - base);
}
inline bool readable_range(const void* ptr, std::size_t len) {
    return check_page_range(ptr, len, false);
}
inline bool writable_range(const void* ptr, std::size_t len) {
    return check_page_range(ptr, len, true);
}
inline bool executable_addr(const void* ptr) {
    MEMORY_BASIC_INFORMATION mbi{};
    DWORD prot = 0;
    return committed_region(ptr, mbi, prot) && (prot == PAGE_EXECUTE || prot == PAGE_EXECUTE_READ ||
                                                prot == PAGE_EXECUTE_READWRITE || prot == PAGE_EXECUTE_WRITECOPY);
}
inline bool in_image_range(const unsigned char* base, DWORD image_size, std::uintptr_t addr, std::size_t len) {
    const auto img_start = reinterpret_cast<std::uintptr_t>(base);
    return base != nullptr && addr >= img_start && len <= image_size && (addr - img_start) <= image_size - len;
}
inline bool verify_code_prologue(const unsigned char* base, DWORD image_size, unsigned long rva,
                                 const unsigned char* expected, unsigned long len) {
    if (base == nullptr || expected == nullptr || len == 0UL || rva >= image_size || len > image_size - rva) {
        return false;
    }
    const unsigned char* target = base + rva;
    if (!executable_addr(target) || !readable_range(target, len)) {
        return false;
    }
    return std::equal(expected, expected + len, target);
}
inline DWORD check_module_abi(DWORD host_abi, const char* revision) {
    return (host_abi == kAbi && revision != nullptr && kRevision == revision) ? kAbi : 0UL;
}
inline bool valid_observe_host(const ObserveHost* host, DWORD expected_image_size) {
    return host != nullptr && host->abi == kAbi && host->size == sizeof(ObserveHost) && host->revision != nullptr &&
           kRevision == host->revision && host->image_base != nullptr && host->image_size == expected_image_size &&
           host->install_hook != nullptr && host->write_log != nullptr;
}
template <std::size_t N> inline std::size_t format_utc_log_line(std::array<char, N>& line, std::string_view body) {
    constexpr std::size_t kPrefix = 25U; // "utc=YYYY-MM-DDTHH:MM:SSZ "
    if (body.empty() || body.size() + kPrefix + 1U >= line.size()) {
        return 0U;
    }
    SYSTEMTIME t{};
    GetSystemTime(&t);
    const auto put2 = [&](std::size_t pos, WORD val) {
        line[pos] = static_cast<char>('0' + ((val / 10U) % 10U));
        line[pos + 1U] = static_cast<char>('0' + (val % 10U));
    };
    line[0] = 'u';
    line[1] = 't';
    line[2] = 'c';
    line[3] = '=';
    put2(4U, static_cast<WORD>(t.wYear / 100U));
    put2(6U, static_cast<WORD>(t.wYear % 100U));
    line[8] = '-';
    put2(9U, t.wMonth);
    line[11] = '-';
    put2(12U, t.wDay);
    line[14] = 'T';
    put2(15U, t.wHour);
    line[17] = ':';
    put2(18U, t.wMinute);
    line[20] = ':';
    put2(21U, t.wSecond);
    line[23] = 'Z';
    line[24] = ' ';
    std::ranges::copy(body, line.begin() + static_cast<std::ptrdiff_t>(kPrefix));
    const std::size_t total = kPrefix + body.size();
    line[total] = '\n';
    return total + 1U;
}
inline void emit_utc_log_line(const ObserveHost& host, std::string_view body) {
    if (host.write_log == nullptr) {
        return;
    }
    std::array<char, 768> line{};
    const std::size_t len = format_utc_log_line(line, body);
    if (len != 0U) {
        static_cast<void>(host.write_log(line.data(), static_cast<DWORD>(len)));
    }
}
inline bool write_flushed(HANDLE log, const char* data, DWORD length) {
    DWORD written = 0;
    return log != INVALID_HANDLE_VALUE && data != nullptr && length != 0UL &&
           WriteFile(log, data, length, &written, nullptr) != 0 && written == length && FlushFileBuffers(log) != 0;
}
PinStatus verify_pin(const Path& executable);
PinStatus verify_client_pin(const Path& executable, unsigned long expected_bytes, std::string_view expected_sha256);
void start_probe(HMODULE self, bool from_attach);
DWORD pe_image_size(const unsigned char* base);
HookInstallResult install_x64_hook(const unsigned char* base, DWORD image_size, const HookRequest& request);
DWORD arm_observer(const ObserveHost* host, const spec::Step1Spec* layout, HookErr* hook_err);
DWORD arm_swapper(const ObserveHost* host, const spec::Step1Spec* layout, const maps::MapTable* table,
                  HookErr* hook_err);
CarryErr query_region_state(DWORD region_id, RegionStateOut* out);
DWORD arm_carryover(const ObserveHost* host, const carryover_spec::CarryoverSpec* layout, CarryoverOps* ops_out,
                    HookErr* hook_err);
DWORD arm_ai_hooks(const ObserveHost* host, const ai_hooks_spec::AiHooksSpec* layout, AiHooksOps* ops_out,
                   HookErr* hook_err);
DWORD arm_bridge(const ObserveHost* host, const bridge_spec::BridgeSpec* layout, HookErr* hook_err);
namespace proxy {
// Declare the eight-argument exports here so their MinGW symbols retain external linkage for version.def.
template <int Slot, typename... Args> DWORD WINAPI forward_wide_version_export(Args... args);
} // namespace proxy
} // namespace tgwv2
#endif
