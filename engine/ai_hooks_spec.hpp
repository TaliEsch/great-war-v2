#ifndef TGWV2_AI_HOOKS_SPEC_HPP
#define TGWV2_AI_HOOKS_SPEC_HPP

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <string_view>
#include <utility>

#include "bridge_spec.hpp"
#include "spec.hpp"

namespace tgwv2::ai_hooks_spec {

inline constexpr std::size_t kMaxSpecBytes = 8192U;
inline constexpr std::size_t kHookCount = 17U;
inline constexpr std::size_t kHelperCount = 6U;
inline constexpr std::size_t kAddrCount = 4U;
inline constexpr std::size_t kOffsetCount = 11U;

enum class HookId : std::uint8_t {
    kOrderObject = 0,
    kOrderGarrison = 1,
    kOrderUngarrison = 2,
    kOrderTargetObj = 3,
    kOrderTargetPos = 4,
    kOrderNoTarget = 5,
    kSetFormation = 6,
    kRetreatCompany = 7,
    kAbilityTargetObj = 8,
    kAbilityTargetPos = 9,
    kAbilityNoTarget = 10,
    kAbilityLeadTarget = 11,
    kCreateStructure = 12,
    kCallReinforcement = 13,
    kPrebattleArty = 14,
    kStrategicEvent = 15,
    kAutoAcquire = 16,
};

enum class HelperId : std::uint8_t {
    kGetCurrentInstance = 0,
    kGetCompByTypeId = 1,
    kIsObjectInState = 2,
    kAddObjectState = 3,
    kRemoveObjectState = 4,
    kSetAiPlayerEnabled = 5,
};

enum class AddrId : std::uint8_t {
    kRttiPlayer = 0,
    kRttiAiPlayer = 1,
    kCompIdPosition = 2,
    kCompIdDamageable = 3,
};

enum class OffId : std::uint8_t {
    kInstObjMgr = 0,
    kObjMgrFindVslot = 1,
    kInstCanSeePosVslot = 2,
    kGoId = 3,
    kGoFlags = 4,
    kGoGetOwnerVslot = 5,
    kPlayerIsHuman = 6,
    kCompOwner = 7,
    kPosX = 8,
    kPosY = 9,
    kDmgCurHp = 10,
};

// Runtime-loaded generic V2Engine.AI hooks specification (schema=1; engine/specs/ai_hooks.spec).
// C++ source carries no build-specific RVAs, vtable RVAs, struct offsets, or prologues.
struct AiHooksSpec {
    unsigned long schema = 0;
    unsigned long build = 0;
    unsigned long image_size = 0;
    unsigned long log_only = 1;
    std::array<bridge_spec::HookSpec, kHookCount> hooks{};
    std::array<bridge_spec::ApiSpec, kHelperCount> helpers{};
    std::array<unsigned long, kAddrCount> addrs{};
    std::array<unsigned long, kOffsetCount> offsets{};
};

inline constexpr std::array<bridge_spec::detail::HookKeys, kHookCount> kHookKeys = {
    {
        {.rva = "order_object_rva", .patch = "order_object_patch_len", .prologue = "order_object_prologue"},
        {.rva = "order_garrison_rva", .patch = "order_garrison_patch_len", .prologue = "order_garrison_prologue"},
        {.rva = "order_ungarrison_rva", .patch = "order_ungarrison_patch_len", .prologue = "order_ungarrison_prologue"},
        {.rva = "order_target_obj_rva", .patch = "order_target_obj_patch_len", .prologue = "order_target_obj_prologue"},
        {.rva = "order_target_pos_rva", .patch = "order_target_pos_patch_len", .prologue = "order_target_pos_prologue"},
        {.rva = "order_no_target_rva", .patch = "order_no_target_patch_len", .prologue = "order_no_target_prologue"},
        {.rva = "set_formation_rva", .patch = "set_formation_patch_len", .prologue = "set_formation_prologue"},
        {.rva = "retreat_company_rva", .patch = "retreat_company_patch_len", .prologue = "retreat_company_prologue"},
        {.rva = "ability_target_obj_rva",
         .patch = "ability_target_obj_patch_len",
         .prologue = "ability_target_obj_prologue"},
        {.rva = "ability_target_pos_rva",
         .patch = "ability_target_pos_patch_len",
         .prologue = "ability_target_pos_prologue"},
        {.rva = "ability_no_target_rva",
         .patch = "ability_no_target_patch_len",
         .prologue = "ability_no_target_prologue"},
        {.rva = "ability_lead_target_rva",
         .patch = "ability_lead_target_patch_len",
         .prologue = "ability_lead_target_prologue"},
        {.rva = "create_structure_rva", .patch = "create_structure_patch_len", .prologue = "create_structure_prologue"},
        {.rva = "call_reinforcement_rva",
         .patch = "call_reinforcement_patch_len",
         .prologue = "call_reinforcement_prologue"},
        {.rva = "prebattle_arty_rva", .patch = "prebattle_arty_patch_len", .prologue = "prebattle_arty_prologue"},
        {.rva = "strategic_event_rva", .patch = "strategic_event_patch_len", .prologue = "strategic_event_prologue"},
        {.rva = "auto_acquire_rva", .patch = "auto_acquire_patch_len", .prologue = "auto_acquire_prologue"},
    },
};

inline constexpr std::array<std::string_view, kHelperCount> kHelperKeys = {
    "fn_get_current_instance", "fn_get_comp_by_type_id", "fn_is_object_in_state",
    "fn_add_object_state",     "fn_remove_object_state", "fn_set_ai_player_enabled",
};

inline constexpr std::array<std::string_view, kAddrCount> kAddrKeys = {
    "rva_rtti_player",
    "rva_rtti_ai_player",
    "rva_comp_id_position",
    "rva_comp_id_damageable",
};

inline constexpr std::array<std::string_view, kOffsetCount> kOffsetKeys = {
    "off_inst_obj_mgr",    "off_obj_mgr_find_vslot", "off_inst_can_see_pos_vslot",
    "off_go_id",           "off_go_flags",           "off_go_get_owner_vslot",
    "off_player_is_human", "off_comp_owner",         "off_pos_x",
    "off_pos_y",           "off_dmg_cur_hp",
};

namespace detail {

constexpr bool parse_header(std::string_view& text, AiHooksSpec& out) {
    bridge_spec::detail::CommonHeader hdr{};
    if (!bridge_spec::detail::parse_common_header(text, 1UL, hdr)) {
        return false;
    }
    out.schema = hdr.schema;
    out.build = hdr.build;
    out.image_size = hdr.image_size;
    out.log_only = hdr.log_only;
    return true;
}

constexpr bool valid_ai_hook(unsigned long image_size, const bridge_spec::HookSpec& h) {
    return h.rva != 0UL && h.rva < image_size && h.patch_len >= 5UL && h.patch_len <= 9UL &&
           h.patch_len <= h.prologue_len && h.prologue_len <= image_size - h.rva;
}

constexpr bool aligned_offsets(const AiHooksSpec& out) {
    constexpr std::array<OffId, 6> kAlign8 = {
        OffId::kInstObjMgr, OffId::kObjMgrFindVslot, OffId::kInstCanSeePosVslot,
        OffId::kGoFlags,    OffId::kGoGetOwnerVslot, OffId::kCompOwner,
    };
    constexpr std::array<OffId, 4> kAlign4 = {
        OffId::kGoId,
        OffId::kPosX,
        OffId::kPosY,
        OffId::kDmgCurHp,
    };
    const auto off = [&out](OffId id) { return out.offsets[static_cast<std::size_t>(id)]; };
    return std::ranges::all_of(kAlign8, [&](OffId id) { return (off(id) % 8UL) == 0UL; }) &&
           std::ranges::all_of(kAlign4, [&](OffId id) { return (off(id) % 4UL) == 0UL; });
}

constexpr bool bounded_offsets(const AiHooksSpec& out) {
    constexpr std::array<std::pair<OffId, unsigned long>, kOffsetCount> kLimits = {
        {
            {OffId::kInstObjMgr, 0x1000UL},
            {OffId::kObjMgrFindVslot, 0x400UL},
            {OffId::kInstCanSeePosVslot, 0x400UL},
            {OffId::kGoId, 0x200UL},
            {OffId::kGoFlags, 0x200UL},
            {OffId::kGoGetOwnerVslot, 0x400UL},
            {OffId::kPlayerIsHuman, 0x400UL},
            {OffId::kCompOwner, 0x100UL},
            {OffId::kPosX, 0x400UL},
            {OffId::kPosY, 0x400UL},
            {OffId::kDmgCurHp, 0x400UL},
        },
    };
    return std::ranges::all_of(
        kLimits, [&out](const auto& pair) { return out.offsets[static_cast<std::size_t>(pair.first)] < pair.second; });
}

constexpr bool distinct_hooks(const AiHooksSpec& out) {
    for (std::size_t i = 0; i < kHookCount; ++i) {
        for (std::size_t j = i + 1U; j < kHookCount; ++j) {
            if (out.hooks[i].rva == out.hooks[j].rva) {
                return false;
            }
        }
    }
    return true;
}

} // namespace detail

constexpr bool parse(std::string_view text, AiHooksSpec& out) {
    out = {};
    if (text.empty() || text.size() >= kMaxSpecBytes || !detail::parse_header(text, out)) {
        return false;
    }
    for (std::size_t i = 0; i < kHookCount; ++i) {
        if (!bridge_spec::detail::parse_hook(text, kHookKeys[i], out.hooks[i])) {
            return false;
        }
    }
    for (std::size_t i = 0; i < kHelperCount; ++i) {
        if (!bridge_spec::detail::parse_api_entry(text, kHelperKeys[i], out.helpers[i])) {
            return false;
        }
    }
    for (std::size_t i = 0; i < kAddrCount; ++i) {
        std::string_view val;
        if (!spec::detail::take_line(text, kAddrKeys[i], val) || !spec::detail::parse_hex32(val, out.addrs[i])) {
            return false;
        }
    }
    for (std::size_t i = 0; i < kOffsetCount; ++i) {
        std::string_view val;
        if (!spec::detail::take_line(text, kOffsetKeys[i], val) || !spec::detail::parse_hex32(val, out.offsets[i])) {
            return false;
        }
    }
    if (!text.empty() || !detail::distinct_hooks(out) || !detail::aligned_offsets(out) ||
        !detail::bounded_offsets(out)) {
        return false;
    }
    const bool hooks_ok = std::ranges::all_of(out.hooks, [limit = out.image_size](const bridge_spec::HookSpec& h) {
        return detail::valid_ai_hook(limit, h);
    });
    const bool helpers_ok = std::ranges::all_of(out.helpers, [limit = out.image_size](const bridge_spec::ApiSpec& a) {
        return bridge_spec::detail::valid_api(limit, a);
    });
    const bool addrs_ok =
        std::ranges::all_of(out.addrs, [limit = out.image_size](unsigned long a) { return a != 0UL && a < limit; });
    return hooks_ok && helpers_ok && addrs_ok;
}

} // namespace tgwv2::ai_hooks_spec

#endif
