#ifndef TGWV2_FAKE_AI_HOOKS_HPP
#define TGWV2_FAKE_AI_HOOKS_HPP

#include <windows.h>

#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "../ai_hooks_spec.hpp"
#include "../step.hpp"
#include "fake_client_hg.hpp"
#include "fake_step1.hpp"
#include "fake_step3.hpp"
#include "fake_step4.hpp"

namespace tgwv2::fake_ai_hooks {

struct AiRttiNode {
    const char* name = "";
    const AiRttiNode* parent = nullptr;
};

struct AiWorld;
inline AiWorld& ai_world();

struct FakePosComp {
    std::array<unsigned char, 0x160> pad{};
    float x = 0.0F;
    float y = 0.0F;
};

struct FakeDmgComp {
    std::array<unsigned char, 0x20> pad{};
    float cur_hp = 100.0F;
};

struct FakeWeaponComp {
    void* vtable = nullptr;
    void* type_ptr = nullptr;
    void* owner_obj = nullptr;
};

struct FakeGameObj {
    void* const* vtable = nullptr;
    std::array<unsigned char, 0x10> pad0{};
    std::uint32_t id = 0U;
    std::array<unsigned char, 0x2c> pad1{};
    std::uint64_t flags = 0ULL;
    std::array<unsigned char, 0xdc> pad2{};
    std::uint8_t is_human = 0U;
    // Test-only tail metadata (outside game offsets).
    AiRttiNode* rtti = nullptr;
    FakeGameObj* owner = nullptr;
    FakePosComp pos{};
    FakeDmgComp dmg{};
    bool in_brush = false;
    bool is_stealth = false;
    bool is_revealed = false;
    bool hold_fire_state = false;
    bool hide_dmg_comp = false;
};

static_assert(offsetof(FakeGameObj, id) == 0x18U);
static_assert(offsetof(FakeGameObj, flags) == 0x48U);
static_assert(offsetof(FakeGameObj, is_human) == 0x12cU);
static_assert(offsetof(FakePosComp, x) == 0x160U);
static_assert(offsetof(FakePosComp, y) == 0x164U);
static_assert(offsetof(FakeDmgComp, cur_hp) == 0x20U);
static_assert(offsetof(FakeWeaponComp, owner_obj) == 0x10U);

struct FakeObjRefInner {
    std::uintptr_t reserved = 0U;
    FakeGameObj* object = nullptr;
};

struct FakeObjRef {
    FakeObjRefInner* inner = nullptr;
};

struct FakeObjMgr {
    void* const* vtable = nullptr;
};

struct FakeInstance {
    void* const* vtable = nullptr;
    std::array<unsigned char, 0x90> pad{};
    FakeObjMgr* obj_mgr = nullptr;
};

static_assert(offsetof(FakeInstance, obj_mgr) == 0x98U);

struct AiWorld {
    AiRttiNode rtti_player{.name = "Player", .parent = nullptr};
    AiRttiNode rtti_ai_player{.name = "ServerAIPlayer", .parent = &rtti_player};
    AiRttiNode rtti_unit{.name = "Unit", .parent = nullptr};

    std::uint16_t comp_id_pos = 11U;
    std::uint16_t comp_id_dmg = 12U;
    std::uint16_t* p_comp_id_pos = &comp_id_pos;
    std::uint16_t* p_comp_id_dmg = &comp_id_dmg;

    std::array<void*, 64> inst_vt{};
    std::array<void*, 32> mgr_vt{};
    std::array<void*, 32> obj_vt{};

    FakeObjMgr obj_mgr{};
    FakeInstance inst{};
    FakeGameObj ai_player{};
    FakeGameObj human_player{};
    FakeGameObj ai_unit{};
    FakeGameObj ai_nohp_unit{};
    FakeGameObj enemy_unit{};
    FakeGameObj human_unit{};
    FakeGameObj recycled_unit{};
    FakeGameObj* unit101_override = nullptr;
    FakeWeaponComp ai_weapon{};
    FakeWeaponComp recycled_weapon{};

    bool ai_enabled = true;
    int order_object_calls = 0;
    int order_garrison_calls = 0;
    int order_ungarrison_calls = 0;
    int order_target_obj_calls = 0;
    int order_target_pos_calls = 0;
    int order_no_target_calls = 0;
    int set_formation_calls = 0;
    int retreat_calls = 0;
    int ability_obj_calls = 0;
    int ability_pos_calls = 0;
    int ability_none_calls = 0;
    int ability_lead_calls = 0;
    int create_struct_calls = 0;
    int call_reinf_calls = 0;
    int prebattle_arty_calls = 0;
    int strategic_event_calls = 0;
    int auto_acquire_calls = 0;
};

inline AiWorld& ai_world() {
    static AiWorld w{};
    return w;
}

inline void* __fastcall vslot_get_rtti(void* self) {
    const auto* obj = static_cast<const FakeGameObj*>(self);
    return obj != nullptr ? obj->rtti : nullptr;
}

inline void* __fastcall vslot_get_owner(void* self) {
    const auto* obj = static_cast<const FakeGameObj*>(self);
    return obj != nullptr ? obj->owner : nullptr;
}

inline void* __fastcall vslot_find_by_id(void* /*mgr*/, std::uint32_t obj_id) {
    AiWorld& w = ai_world();
    if (obj_id == w.ai_player.id) {
        return &w.ai_player;
    }
    if (obj_id == w.human_player.id) {
        return &w.human_player;
    }
    if (obj_id == w.ai_unit.id) {
        return w.unit101_override != nullptr ? w.unit101_override : &w.ai_unit;
    }
    if (obj_id == w.ai_nohp_unit.id) {
        return &w.ai_nohp_unit;
    }
    if (obj_id == w.enemy_unit.id) {
        return &w.enemy_unit;
    }
    if (obj_id == w.human_unit.id) {
        return &w.human_unit;
    }
    return nullptr;
}

struct FakePoint2D {
    float x = 0.0F;
    float y = 0.0F;
};

// Vision rule for synthetic tests: observer sees x >= 0.0f, hidden for x < 0.0f.
inline bool __fastcall vslot_can_see_pos(void* /*inst*/, void* /*player*/, const FakePoint2D* pos, bool /*alt*/) {
    return pos != nullptr && pos->x >= 0.0F;
}

// --- Synthetic engine helpers ---

[[gnu::noinline]] inline void* __fastcall fake_get_current_instance() {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9001U;
    return &ai_world().inst;
}

[[gnu::noinline]] inline void* __fastcall fake_get_comp_by_type_id(void* game_obj, std::uint16_t comp_id) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9002U;
    auto* obj = static_cast<FakeGameObj*>(game_obj);
    if (obj == nullptr) {
        return nullptr;
    }
    const AiWorld& w = ai_world();
    if (comp_id == w.comp_id_pos) {
        return &obj->pos;
    }
    if (comp_id == w.comp_id_dmg) {
        return obj->hide_dmg_comp ? nullptr : &obj->dmg;
    }
    return nullptr;
}

[[gnu::noinline]] inline bool __fastcall fake_is_object_in_state(const FakeObjRef* ref, const char* state_name) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9003U;
    if (ref == nullptr || ref->inner == nullptr || ref->inner->object == nullptr || state_name == nullptr) {
        return false;
    }
    const FakeGameObj* obj = ref->inner->object;
    const std::string_view sv(state_name);
    if (sv == "IsInBrush") {
        return obj->in_brush;
    }
    if (sv == "Stealth") {
        return obj->is_stealth;
    }
    if (sv == "IsRevealed") {
        return obj->is_revealed;
    }
    if (sv == "TemporaryHoldFireAutonomous") {
        return obj->hold_fire_state;
    }
    return false;
}

inline bool toggle_hold_fire_state(const FakeObjRef* ref, const char* state_name, bool enable) {
    if (ref == nullptr || ref->inner == nullptr || ref->inner->object == nullptr || state_name == nullptr) {
        return false;
    }
    if (std::string_view(state_name) != "TemporaryHoldFireAutonomous") {
        return false;
    }
    ref->inner->object->hold_fire_state = enable;
    return true;
}

[[gnu::noinline]] inline bool __fastcall fake_add_object_state(const FakeObjRef* ref, const char* state_name) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9004U;
    return toggle_hold_fire_state(ref, state_name, true);
}

[[gnu::noinline]] inline bool __fastcall fake_remove_object_state(const FakeObjRef* ref, const char* state_name) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9005U;
    return toggle_hold_fire_state(ref, state_name, false);
}

[[gnu::noinline]] inline void __fastcall fake_set_ai_player_enabled(void* ai_player, bool enabled) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9006U;
    if (ai_player == &ai_world().ai_player) {
        ai_world().ai_enabled = enabled;
    }
}

// --- Synthetic hooked order/stance targets (including a real 9-byte `test rcx,rcx; je rel32` function!) ---

[[gnu::noinline]] inline void __fastcall fake_order_object(void* /*ref*/, void* /*ord*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9101U;
    ai_world().order_object_calls += 1;
}

[[gnu::noinline]] inline void __fastcall fake_order_garrison(void* /*ref*/, void* /*tr*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9102U;
    ai_world().order_garrison_calls += 1;
}

[[gnu::noinline]] inline void __fastcall fake_order_ungarrison(void* /*ref*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9103U;
    ai_world().order_ungarrison_calls += 1;
}

[[gnu::noinline]] inline void __fastcall fake_order_target_obj(void* /*ref*/, const char* /*t*/, void* /*tgt*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9104U;
    ai_world().order_target_obj_calls += 1;
}

extern "C" [[gnu::noinline, gnu::used]] inline void __fastcall
fake_reloc_target_pos_body(void* /*ref*/, const char* /*t*/, float /*x*/, float /*y*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9105U;
    ai_world().order_target_pos_calls += 1;
}

// Patched in-place by patch_fake_order_target_pos_prologue() with an exact 9-byte
// `test rcx, rcx; je +12` prologue matching real LuaAPI_Order_Company_With_Target_Position.
[[gnu::noinline]] inline void __fastcall fake_order_target_pos(void* ref, const char* order_type, float x, float y) {
    std::array<volatile std::uint64_t, 8> pad{};
    pad[0] = 9105U;
    pad[1] = 9106U;
    pad[2] = 9107U;
    pad[3] = 9108U;
    pad[4] = 9109U;
    pad[5] = 9110U;
    if (ref != nullptr) {
        fake_reloc_target_pos_body(ref, order_type, x, y);
    }
}

inline void patch_fake_order_target_pos_prologue() {
    static bool patched = false;
    if (patched) {
        return;
    }
    auto* fn = reinterpret_cast<unsigned char*>(&fake_order_target_pos);
    const auto body_addr = reinterpret_cast<std::uintptr_t>(&fake_reloc_target_pos_body);
    std::array<unsigned char, 22> stub = {
        0x48U, 0x85U, 0xc9U,                                                  // test rcx, rcx
        0x0fU, 0x84U, 0x0cU, 0x00U, 0x00U, 0x00U,                             // je +12 (to ret at +21)
        0x48U, 0xb8U,                                                         // movabs rax, imm64
        0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0xffU, 0xe0U, // jmp rax
        0xc3U,                                                                // ret
    };
    std::memcpy(stub.data() + 11U, &body_addr, sizeof(body_addr));
    DWORD old_prot = 0;
    if (VirtualProtect(fn, stub.size(), PAGE_EXECUTE_READWRITE, &old_prot) != 0) {
        std::memcpy(fn, stub.data(), stub.size());
        static_cast<void>(FlushInstructionCache(GetCurrentProcess(), fn, stub.size()));
        DWORD restore_prot = 0;
        static_cast<void>(VirtualProtect(fn, stub.size(), old_prot, &restore_prot));
        patched = true;
    }
}

[[gnu::noinline]] inline void __fastcall fake_order_no_target(void* /*ref*/, const char* /*t*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9106U;
    ai_world().order_no_target_calls += 1;
}

[[gnu::noinline]] inline void __fastcall fake_set_formation(void* /*ref*/, const char* /*f*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9107U;
    ai_world().set_formation_calls += 1;
}

[[gnu::noinline]] inline void __fastcall fake_retreat_company(void* /*ref*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9108U;
    ai_world().retreat_calls += 1;
}

[[gnu::noinline]] inline bool __fastcall fake_ability_target_obj(void* /*ref*/, const char* /*n*/, void* /*t*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9109U;
    ai_world().ability_obj_calls += 1;
    return true;
}

[[gnu::noinline]] inline bool __fastcall fake_ability_target_pos(void* /*ref*/, const char* /*n*/, float /*x*/,
                                                                 float /*y*/, float /*f*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9110U;
    ai_world().ability_pos_calls += 1;
    return true;
}

[[gnu::noinline]] inline bool __fastcall fake_ability_no_target(void* /*ref*/, const char* /*n*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9111U;
    ai_world().ability_none_calls += 1;
    return true;
}

[[gnu::noinline]] inline bool __fastcall fake_ability_lead_target(void* /*ref*/, const char* /*n*/, void* /*t*/,
                                                                  float /*l*/, float /*f*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9112U;
    ai_world().ability_lead_calls += 1;
    return true;
}

template <typename... Args> [[gnu::noinline]] inline void* __fastcall fake_create_structure(Args... /*args*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9113U;
    ai_world().create_struct_calls += 1;
    return &ai_world().ai_unit;
}

template <typename... Args> [[gnu::noinline]] inline void* __fastcall fake_call_reinforcement(Args... /*args*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9114U;
    ai_world().call_reinf_calls += 1;
    return &ai_world().ai_unit;
}

[[gnu::noinline]] inline void __fastcall fake_prebattle_arty(void* /*p*/, float /*d*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9115U;
    ai_world().prebattle_arty_calls += 1;
}

[[gnu::noinline]] inline bool __fastcall fake_strategic_event(const char* /*name*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9116U;
    ai_world().strategic_event_calls += 1;
    return true;
}

[[gnu::noinline]] inline void __fastcall fake_auto_acquire(void* /*comp*/, unsigned char* out_acquired) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 9117U;
    ai_world().auto_acquire_calls += 1;
    if (out_acquired != nullptr) {
        *out_acquired = 1U;
    }
}

struct FakeUnitInit {
    std::uint32_t id = 0U;
    FakeGameObj* owner = nullptr;
    float x = 0.0F;
    float y = 0.0F;
    float hp = 100.0F;
    bool hide_dmg = false;
};

inline void init_fake_unit(FakeGameObj& dst, AiWorld& w, const FakeUnitInit& cfg) {
    dst = {};
    dst.vtable = w.obj_vt.data();
    dst.id = cfg.id;
    dst.rtti = &w.rtti_unit;
    dst.owner = cfg.owner;
    dst.pos.x = cfg.x;
    dst.pos.y = cfg.y;
    dst.dmg.cur_hp = cfg.hp;
    dst.hide_dmg_comp = cfg.hide_dmg;
}

inline void init_ai_world() {
    AiWorld& w = ai_world();
    w.inst_vt.fill(nullptr);
    w.mgr_vt.fill(nullptr);
    w.obj_vt.fill(nullptr);
    w.inst_vt[0x190U / 8U] = reinterpret_cast<void*>(&vslot_can_see_pos);
    w.mgr_vt[0x48U / 8U] = reinterpret_cast<void*>(&vslot_find_by_id);
    w.obj_vt[0x10U / 8U] = reinterpret_cast<void*>(&vslot_get_rtti);
    w.obj_vt[0xa8U / 8U] = reinterpret_cast<void*>(&vslot_get_owner);

    w.obj_mgr.vtable = w.mgr_vt.data();
    w.inst.vtable = w.inst_vt.data();
    w.inst.obj_mgr = &w.obj_mgr;

    w.ai_player = {.vtable = w.obj_vt.data(), .id = 10U, .is_human = 0U, .rtti = &w.rtti_ai_player};
    w.human_player = {.vtable = w.obj_vt.data(), .id = 20U, .is_human = 1U, .rtti = &w.rtti_player};

    init_fake_unit(w.ai_unit, w, {.id = 101U, .owner = &w.ai_player, .x = 50.0F, .y = 10.0F});
    init_fake_unit(w.ai_nohp_unit, w, {.id = 102U, .owner = &w.ai_player, .hide_dmg = true});
    init_fake_unit(w.enemy_unit, w, {.id = 202U, .owner = &w.human_player, .x = 25.0F, .y = 5.0F});
    init_fake_unit(w.human_unit, w, {.id = 203U, .owner = &w.human_player, .x = 40.0F, .y = 8.0F, .hide_dmg = true});
    init_fake_unit(w.recycled_unit, w, {.id = 101U, .owner = &w.human_player});
    w.unit101_override = nullptr;

    w.ai_weapon = {.owner_obj = &w.ai_unit};
    w.recycled_weapon = {.owner_obj = &w.recycled_unit};
    w.ai_enabled = true;
    patch_fake_order_target_pos_prologue();
}

struct AiSpecBuf {
    char* data = nullptr;
    std::size_t cap = 0;
    std::size_t pos = 0;
};

inline unsigned long ai_rva_of(const unsigned char* base, const void* ptr) {
    return static_cast<unsigned long>(reinterpret_cast<const unsigned char*>(ptr) - base);
}

inline int append_ai_spec_hooks(AiSpecBuf& buf, const unsigned char* base) {
    const std::array<const void*, ai_hooks_spec::kHookCount> hook_ptrs = {
        reinterpret_cast<const void*>(&fake_order_object),
        reinterpret_cast<const void*>(&fake_order_garrison),
        reinterpret_cast<const void*>(&fake_order_ungarrison),
        reinterpret_cast<const void*>(&fake_order_target_obj),
        reinterpret_cast<const void*>(&fake_order_target_pos),
        reinterpret_cast<const void*>(&fake_order_no_target),
        reinterpret_cast<const void*>(&fake_set_formation),
        reinterpret_cast<const void*>(&fake_retreat_company),
        reinterpret_cast<const void*>(&fake_ability_target_obj),
        reinterpret_cast<const void*>(&fake_ability_target_pos),
        reinterpret_cast<const void*>(&fake_ability_no_target),
        reinterpret_cast<const void*>(&fake_ability_lead_target),
        reinterpret_cast<const void*>(&fake_create_structure<void*, const char*, float, float, float, bool, bool>),
        reinterpret_cast<const void*>(&fake_call_reinforcement<void*, const char*, float, float, void*, void*>),
        reinterpret_cast<const void*>(&fake_prebattle_arty),
        reinterpret_cast<const void*>(&fake_strategic_event),
        reinterpret_cast<const void*>(&fake_auto_acquire),
    };
    for (std::size_t i = 0; i < ai_hooks_spec::kHookCount; ++i) {
        const auto* fn_bytes = static_cast<const unsigned char*>(hook_ptrs[i]);
        const unsigned long plen = (i == static_cast<std::size_t>(ai_hooks_spec::HookId::kOrderTargetPos))
                                       ? 9UL
                                       : fake_step1::detect_patch_len(fn_bytes);
        if (plen < 5UL || plen > 9UL) {
            return 73;
        }
        std::array<char, 33> pro_hex{};
        fake_step1::encode_hex(fn_bytes, 16U, false, pro_hex.data());
        const auto& k = ai_hooks_spec::kHookKeys[i];
        const int n = _snprintf(buf.data + buf.pos, buf.cap - buf.pos, "%.*s=0x%lx\n%.*s=%lu\n%.*s=%s\n",
                                static_cast<int>(k.rva.size()), k.rva.data(), ai_rva_of(base, fn_bytes),
                                static_cast<int>(k.patch.size()), k.patch.data(), plen,
                                static_cast<int>(k.prologue.size()), k.prologue.data(), pro_hex.data());
        if (n <= 0 || !std::cmp_less(n, buf.cap - buf.pos)) {
            return 74;
        }
        buf.pos += static_cast<std::size_t>(n);
    }
    return 0;
}

inline int append_ai_spec_helpers(AiSpecBuf& buf, const unsigned char* base) {
    const std::array<const void*, ai_hooks_spec::kHelperCount> helper_ptrs = {
        reinterpret_cast<const void*>(&fake_get_current_instance),
        reinterpret_cast<const void*>(&fake_get_comp_by_type_id),
        reinterpret_cast<const void*>(&fake_is_object_in_state),
        reinterpret_cast<const void*>(&fake_add_object_state),
        reinterpret_cast<const void*>(&fake_remove_object_state),
        reinterpret_cast<const void*>(&fake_set_ai_player_enabled),
    };
    for (std::size_t i = 0; i < ai_hooks_spec::kHelperCount; ++i) {
        const auto* fn_bytes = static_cast<const unsigned char*>(helper_ptrs[i]);
        std::array<char, 25> pro_hex{};
        fake_step1::encode_hex(fn_bytes, 12U, false, pro_hex.data());
        const auto k = ai_hooks_spec::kHelperKeys[i];
        const int n = _snprintf(buf.data + buf.pos, buf.cap - buf.pos, "%.*s=0x%lx:%s\n", static_cast<int>(k.size()),
                                k.data(), ai_rva_of(base, fn_bytes), pro_hex.data());
        if (n <= 0 || !std::cmp_less(n, buf.cap - buf.pos)) {
            return 75;
        }
        buf.pos += static_cast<std::size_t>(n);
    }
    return 0;
}

inline int write_ai_hooks_spec_file(const Path& path, unsigned long log_only) {
    init_ai_world();
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    const DWORD image_size = base != nullptr ? fake_client_hg::hg_image_size(base) : 0UL;
    if (image_size == 0UL) {
        return 71;
    }
    const AiWorld& w = ai_world();
    std::array<char, 6144> text{};
    const int head = _snprintf(text.data(), text.size(), "schema=1\nbuild=17044257\nimage_size=0x%lx\nlog_only=%lu\n",
                               static_cast<unsigned long>(image_size), log_only);
    if (head <= 0 || !std::cmp_less(head, text.size())) {
        return 72;
    }
    AiSpecBuf buf{.data = text.data(), .cap = text.size(), .pos = static_cast<std::size_t>(head)};
    if (const int h_rc = append_ai_spec_hooks(buf, base); h_rc != 0) {
        return h_rc;
    }
    if (const int a_rc = append_ai_spec_helpers(buf, base); a_rc != 0) {
        return a_rc;
    }
    const int tail = _snprintf(buf.data + buf.pos, buf.cap - buf.pos,
                               "rva_rtti_player=0x%lx\n"
                               "rva_rtti_ai_player=0x%lx\n"
                               "rva_comp_id_position=0x%lx\n"
                               "rva_comp_id_damageable=0x%lx\n"
                               "off_inst_obj_mgr=0x98\n"
                               "off_obj_mgr_find_vslot=0x48\n"
                               "off_inst_can_see_pos_vslot=0x190\n"
                               "off_go_id=0x18\n"
                               "off_go_flags=0x48\n"
                               "off_go_get_owner_vslot=0xa8\n"
                               "off_go_get_type_vslot=0x10\n"
                               "off_player_is_human=0x12c\n"
                               "off_comp_owner=0x10\n"
                               "off_pos_x=0x160\n"
                               "off_pos_y=0x164\n"
                               "off_dmg_cur_hp=0x20\n",
                               ai_rva_of(base, &w.rtti_player), ai_rva_of(base, &w.rtti_ai_player),
                               ai_rva_of(base, static_cast<const void*>(&w.p_comp_id_pos)),
                               ai_rva_of(base, static_cast<const void*>(&w.p_comp_id_dmg)));
    if (tail <= 0 || !std::cmp_less(tail, buf.cap - buf.pos)) {
        return 76;
    }
    buf.pos += static_cast<std::size_t>(tail);
    HANDLE f = CreateFileW(path.data(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f == INVALID_HANDLE_VALUE) {
        return 77;
    }
    DWORD written = 0;
    const auto len = static_cast<DWORD>(buf.pos);
    const BOOL ok = WriteFile(f, buf.data, len, &written, nullptr);
    static_cast<void>(CloseHandle(f));
    return (ok != 0 && written == len) ? 0 : 78;
}

inline int invoke_v2_ai(fake_step3::FakeVm& vm, const char* fn_name, const fake_step3::FakeVal* args, int nargs,
                        fake_step3::LuaNResults nres) {
    const fake_step3::FakeVal ai_tbl = fake_step3::lookup_global_member(vm, {.global = "V2Engine", .name = "AI"});
    if (ai_tbl.type != fake_step3::kLuaTTable || ai_tbl.table_id < 0) {
        return 1;
    }
    const int mt_id = vm.tables[static_cast<std::size_t>(ai_tbl.table_id)].mt_id;
    const fake_step3::FakeVal idx = fake_step3::table_get_str(&vm, mt_id, "__index");
    if (idx.type != fake_step3::kLuaTTable || idx.table_id < 0) {
        return 1;
    }
    const fake_step3::FakeVal fn = fake_step3::table_get_str(&vm, idx.table_id, fn_name);
    if (fn.type != fake_step3::kLuaTFunction) {
        return 1;
    }
    fake_step3::push_val(&vm, fn);
    for (int i = 0; i < nargs; ++i) {
        fake_step3::push_val(&vm, args[i]);
    }
    return fake_step3::fake_lua_pcall(fake_step3::as_lua(&vm), nargs, nres, 0);
}

inline bool expect_ai_caps(fake_step3::FakeVm& vm, bool want_armed, bool want_log_only) {
    if (invoke_v2_ai(vm, "Get_Capabilities", nullptr, 0, fake_step3::LuaNResults::kOne) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal caps = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    if (caps.type != fake_step3::kLuaTTable || caps.table_id < 0) {
        return false;
    }
    const auto b = [&](const char* k, bool exp) {
        const fake_step3::FakeVal v = fake_step3::table_get_str(&vm, caps.table_id, k);
        return v.type == fake_step3::kLuaTBoolean && (v.bool_val != 0) == exp;
    };
    return b("armed", want_armed) && b("log_only", want_log_only) && b("vision", want_armed) &&
           b("firewall", want_armed) && b("side_script", want_armed) && b("human_seat_vm", false) &&
           b("stance", want_armed);
}

struct VisionExpect {
    bool vis = false;
    bool balloon = false;
    bool brush = false;
};

inline bool check_vision_call(fake_step3::FakeVm& vm, const fake_step3::FakeVal* args, int nargs,
                              const VisionExpect& exp) {
    if (invoke_v2_ai(vm, "Query_Vision", args, nargs, fake_step3::LuaNResults::kThree) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal v = fake_step3::read_slot(&vm, -3);
    const fake_step3::FakeVal b = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal br = fake_step3::read_slot(&vm, -1);
    vm.top -= 3;
    return v.type == fake_step3::kLuaTBoolean && (v.bool_val != 0) == exp.vis && b.type == fake_step3::kLuaTBoolean &&
           (b.bool_val != 0) == exp.balloon && br.type == fake_step3::kLuaTBoolean && (br.bool_val != 0) == exp.brush;
}

inline bool check_vision(fake_step3::FakeVm& vm) {
    AiWorld& w = ai_world();
    const auto q_pos = [&](double obs, double x, double y, bool exp_vis) {
        const std::array<fake_step3::FakeVal, 3> a = {
            fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = obs},
            fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = x},
            fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = y},
        };
        return check_vision_call(vm, a.data(), 3, {.vis = exp_vis});
    };
    const auto q_obj = [&](double obs, double tgt, bool exp_v, bool exp_b, bool exp_br) {
        const std::array<fake_step3::FakeVal, 2> a = {
            fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = obs},
            fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = tgt},
        };
        return check_vision_call(vm, a.data(), 2, {.vis = exp_v, .balloon = exp_b, .brush = exp_br});
    };
    if (!q_pos(10.0, 25.0, 0.0, true) || !q_pos(10.0, -5.0, 0.0, false) || !q_pos(101.0, 25.0, 0.0, true)) {
        return false;
    }
    // Enemy visible in open; hidden in brush; revealed by balloon when IsRevealed is set; friendly always visible.
    w.enemy_unit.in_brush = false;
    w.enemy_unit.is_revealed = false;
    if (!q_obj(10.0, 202.0, true, false, false)) {
        return false;
    }
    w.enemy_unit.in_brush = true;
    if (!q_obj(10.0, 202.0, false, false, true)) {
        return false;
    }
    w.enemy_unit.is_revealed = true;
    if (!q_obj(10.0, 202.0, true, true, true)) {
        return false;
    }
    w.ai_unit.in_brush = true;
    w.ai_unit.pos.x = -100.0F;
    return q_obj(10.0, 101.0, true, false, true);
}

struct NestedFirewallCtx {
    fake_step3::FakeVm* ai_vm = nullptr;
    fake_step3::FakeManagedState* map_managed = nullptr;
    FakeObjRef* ai_ref = nullptr;
    bool ok = true;
};

inline int order_target_pos_delta(FakeObjRef* ref, FakePoint2D pos) {
    const AiWorld& aw = ai_world();
    const int before = aw.order_target_pos_calls;
    fake_order_target_pos(ref, "Move", pos.x, pos.y);
    return aw.order_target_pos_calls - before;
}

inline bool invoke_cmd_bracket(fake_step3::FakeVm& vm, const char* fn_name) {
    const fake_step3::FakeVal p10{.type = fake_step3::kLuaTNumber, .num_val = 10.0};
    if (invoke_v2_ai(vm, fn_name, &p10, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok_v = fake_step3::read_slot(&vm, -2);
    vm.top -= 2;
    return ok_v.type == fake_step3::kLuaTBoolean && ok_v.bool_val != 0;
}

inline void run_bracketed_nested_probe(NestedFirewallCtx& ctx, const char* nested_name, FakePoint2D pos) {
    if (!invoke_cmd_bracket(*ctx.ai_vm, "Begin_Commander_Orders")) {
        ctx.ok = false;
        return;
    }
    fake_step3::fake_call_global_function(ctx.map_managed, nested_name, &ctx);
    if (order_target_pos_delta(ctx.ai_ref, pos) != 1) {
        ctx.ok = false;
    }
}

inline void handle_ai_tick(NestedFirewallCtx& ctx) {
    // Unbracketed call inside AI VM -> lua_stock, BLOCKED.
    if (order_target_pos_delta(ctx.ai_ref, {.x = 20.0F, .y = 30.0F}) != 0) {
        ctx.ok = false;
        return;
    }
    // Enter commander bracket on vm1, fire nested map script on vm2, verify allowed order back in vm1, then leak.
    run_bracketed_nested_probe(ctx, "Map_Callback", {.x = 21.0F, .y = 31.0F});
}

inline void handle_blocked_nested(NestedFirewallCtx& ctx, FakePoint2D pos) {
    if (order_target_pos_delta(ctx.ai_ref, pos) != 0) {
        ctx.ok = false;
    }
}

inline int invoke_set_firewall(fake_step3::FakeVm& vm, double player_id, const char* mode) {
    const std::array<fake_step3::FakeVal, 2> args = {
        fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = player_id},
        fake_step3::make_str(mode),
    };
    return invoke_v2_ai(vm, "Set_Order_Firewall", args.data(), 2, fake_step3::LuaNResults::kTwo);
}

inline bool arm_firewall_in_ctx(NestedFirewallCtx& ctx) {
    if (invoke_set_firewall(*ctx.ai_vm, 10.0, "block_non_commander") != fake_step3::kLuaOk) {
        ctx.ok = false;
        return false;
    }
    ctx.ai_vm->top -= 2;
    return true;
}

inline void handle_first_arm_tick(NestedFirewallCtx& ctx) {
    if (!arm_firewall_in_ctx(ctx)) {
        return;
    }
    run_bracketed_nested_probe(ctx, "First_Arm_Nested", {.x = 24.0F, .y = 34.0F});
}

inline void handle_outer_keep_tick(NestedFirewallCtx& ctx) {
    fake_step3::fake_call_global_function(ctx.map_managed, "Inner_Leak_Tick", &ctx);
    // Inner VM's leaked bracket must already be cleared upon Inner_Leak_Tick exit, so vm1 can bracket cleanly.
    if (!invoke_cmd_bracket(*ctx.ai_vm, "Begin_Commander_Orders") ||
        !invoke_cmd_bracket(*ctx.ai_vm, "End_Commander_Orders")) {
        ctx.ok = false;
    }
}

inline void handle_init_ai_nested_arm(NestedFirewallCtx& ctx) {
    fake_step3::Step3World& w3 = fake_step3::world();
    fake_step3::fake_call_global_function(&w3.managed1, "Init_Arm_Helper", &ctx);
    // Nested non-entered exit must NOT pop InitializeAI's frame: unbracketed order stays lua_stock (blocked).
    if (order_target_pos_delta(ctx.ai_ref, {.x = 27.0F, .y = 37.0F}) != 0 ||
        !invoke_cmd_bracket(*ctx.ai_vm, "Begin_Commander_Orders") ||
        order_target_pos_delta(ctx.ai_ref, {.x = 28.0F, .y = 38.0F}) != 1 ||
        !invoke_cmd_bracket(*ctx.ai_vm, "End_Commander_Orders")) {
        ctx.ok = false;
    }
}

inline double read_fw_stat(fake_step3::FakeVm& vm, const char* key) {
    const fake_step3::FakeVal p10{.type = fake_step3::kLuaTNumber, .num_val = 10.0};
    if (invoke_v2_ai(vm, "Get_Firewall_Stats", &p10, 1, fake_step3::LuaNResults::kOne) != fake_step3::kLuaOk) {
        return -1.0;
    }
    const fake_step3::FakeVal tbl = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    if (tbl.type != fake_step3::kLuaTTable || tbl.table_id < 0) {
        return -1.0;
    }
    const fake_step3::FakeVal v = fake_step3::table_get_str(&vm, tbl.table_id, key);
    return v.type == fake_step3::kLuaTNumber ? v.num_val : -1.0;
}

inline void handle_inner_leak_tick(NestedFirewallCtx& ctx) {
    if (!invoke_cmd_bracket(fake_step3::world().vm2, "Begin_Commander_Orders")) {
        ctx.ok = false;
    }
}

inline void handle_off_leak_tick(NestedFirewallCtx& ctx) {
    if (!invoke_cmd_bracket(*ctx.ai_vm, "Begin_Commander_Orders")) {
        ctx.ok = false;
    }
}

inline void handle_early_ai_order_tick(const NestedFirewallCtx& ctx) {
    fake_order_target_pos(ctx.ai_ref, "Move", 41.0F, 51.0F);
}

inline void f4_f6_call_global_cb(void* /*managed*/, const char* name, void* raw) {
    auto* ctx = static_cast<NestedFirewallCtx*>(raw);
    if (ctx == nullptr || name == nullptr) {
        return;
    }
    const std::string_view fn(name);
    if (fn == "Off_Leak_Tick") {
        handle_off_leak_tick(*ctx);
    } else if (fn == "Early_AI_Order_Tick") {
        handle_early_ai_order_tick(*ctx);
    }
}

inline void firewall_call_global_cb(void* /*managed*/, const char* name, void* raw) {
    auto* ctx = static_cast<NestedFirewallCtx*>(raw);
    if (ctx == nullptr || name == nullptr) {
        return;
    }
    const std::string_view fn(name);
    if (fn == "AI_Tick") {
        handle_ai_tick(*ctx);
    } else if (fn == "Map_Callback") {
        handle_blocked_nested(*ctx, {.x = 22.0F, .y = 32.0F});
    } else if (fn == "First_Arm_Tick") {
        handle_first_arm_tick(*ctx);
    } else if (fn == "First_Arm_Nested") {
        handle_blocked_nested(*ctx, {.x = 25.0F, .y = 35.0F});
    } else if (fn == "Outer_Keep_Tick") {
        handle_outer_keep_tick(*ctx);
    } else if (fn == "Inner_Leak_Tick") {
        handle_inner_leak_tick(*ctx);
    } else if (fn == "InitializeAI") {
        handle_init_ai_nested_arm(*ctx);
    } else if (fn == "Init_Arm_Helper") {
        static_cast<void>(arm_firewall_in_ctx(*ctx));
    }
}

inline bool check_firewall_nested_calls(fake_step3::FakeVm& vm, FakeObjRef& ai_ref) {
    const AiWorld& w = ai_world();
    fake_step3::Step3World& w3 = fake_step3::world();
    fake_step3::fake_call_global_function(&w3.managed2, "PG_Initialize_Sandbox", nullptr);
    fake_step3::fake_call_global_function(&w3.managed1, "InitializeAI", nullptr);
    NestedFirewallCtx nctx{.ai_vm = &vm, .map_managed = &w3.managed2, .ai_ref = &ai_ref};
    fake_step3::call_global_observer() = &firewall_call_global_cb;
    fake_step3::fake_call_global_function(&w3.managed1, "AI_Tick", &nctx);
    fake_step3::call_global_observer() = nullptr;
    if (!nctx.ok) {
        return false;
    }
    // After AI_Tick exit, leaked commander bracket MUST have been auto-reset -> cpp_ai BLOCKED!
    const int after_leak = w.order_target_pos_calls;
    fake_order_target_pos(&ai_ref, "Move", 23.0F, 33.0F);
    if (w.order_target_pos_calls != after_leak) {
        return false;
    }
    const fake_step3::FakeVal p10{.type = fake_step3::kLuaTNumber, .num_val = 10.0};
    if (invoke_v2_ai(vm, "Get_Firewall_Stats", &p10, 1, fake_step3::LuaNResults::kOne) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal st2 = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    if (st2.type != fake_step3::kLuaTTable || st2.table_id < 0) {
        return false;
    }
    const auto num_eq2 = [&](const char* k, double exp) {
        const fake_step3::FakeVal v = fake_step3::table_get_str(&vm, st2.table_id, k);
        return v.type == fake_step3::kLuaTNumber && v.num_val == exp;
    };
    return num_eq2("lua_commander", 2.0) && num_eq2("lua_stock", 1.0) && num_eq2("map_script", 1.0) &&
           num_eq2("cpp_ai", 2.0) && num_eq2("blocked", 4.0);
}

struct FirewallRefs {
    FakeObjRef* ai = nullptr;
    FakeObjRef* human = nullptr;
};

inline bool check_firewall_live_orders(fake_step3::FakeVm& vm, FirewallRefs refs) {
    const AiWorld& w = ai_world();
    const int c0 = w.order_target_pos_calls;
    fake_order_target_pos(refs.ai, "Move", 10.0F, 20.0F);
    fake_order_target_pos(refs.human, "Move", 10.0F, 20.0F);
    if (w.order_target_pos_calls != c0 + 1) {
        return false;
    }
    const fake_step3::FakeVal p10{.type = fake_step3::kLuaTNumber, .num_val = 10.0};
    if (invoke_v2_ai(vm, "Begin_Commander_Orders", &p10, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    vm.top -= 2;
    fake_order_target_pos(refs.ai, "Move", 15.0F, 25.0F);
    if (w.order_target_pos_calls != c0 + 2 ||
        invoke_v2_ai(vm, "End_Commander_Orders", &p10, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    vm.top -= 2;
    if (invoke_v2_ai(vm, "Get_Firewall_Stats", &p10, 1, fake_step3::LuaNResults::kOne) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal st_tbl = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    if (st_tbl.type != fake_step3::kLuaTTable || st_tbl.table_id < 0) {
        return false;
    }
    const auto num_eq = [&](const char* k, double exp) {
        const fake_step3::FakeVal v = fake_step3::table_get_str(&vm, st_tbl.table_id, k);
        return v.type == fake_step3::kLuaTNumber && v.num_val == exp;
    };
    return num_eq("lua_commander", 1.0) && num_eq("cpp_ai", 1.0) && num_eq("blocked", 1.0);
}

inline bool check_firewall_first_arm_and_inner_leak(fake_step3::FakeVm& vm, FakeObjRef& ai_ref) {
    const AiWorld& w = ai_world();
    if (invoke_set_firewall(vm, 10.0, "off") != fake_step3::kLuaOk) {
        return false;
    }
    vm.top -= 2;
    fake_step3::Step3World& w3 = fake_step3::world();
    NestedFirewallCtx fctx{.ai_vm = &vm, .map_managed = &w3.managed2, .ai_ref = &ai_ref};
    fake_step3::call_global_observer() = &firewall_call_global_cb;
    fake_step3::fake_call_global_function(&w3.managed1, "First_Arm_Tick", &fctx);
    const int after_first_arm = w.order_target_pos_calls;
    fake_order_target_pos(&ai_ref, "Move", 26.0F, 36.0F);
    if (!fctx.ok || w.order_target_pos_calls != after_first_arm) {
        fake_step3::call_global_observer() = nullptr;
        return false;
    }
    fake_step3::fake_call_global_function(&w3.managed1, "Outer_Keep_Tick", &fctx);
    if (!fctx.ok || invoke_set_firewall(vm, 10.0, "off") != fake_step3::kLuaOk) {
        fake_step3::call_global_observer() = nullptr;
        return false;
    }
    vm.top -= 2;
    const double stock0 = read_fw_stat(vm, "lua_stock");
    const double cpp0 = read_fw_stat(vm, "cpp_ai");
    fake_step3::fake_call_global_function(&w3.managed1, "InitializeAI", &fctx);
    fake_step3::call_global_observer() = nullptr;
    return fctx.ok && read_fw_stat(vm, "lua_stock") == stock0 + 1.0 && read_fw_stat(vm, "cpp_ai") == cpp0;
}

inline bool check_firewall(fake_step3::FakeVm& vm, bool live_writes) {
    AiWorld& w = ai_world();
    FakeObjRefInner ai_inner{.object = &w.ai_unit};
    FakeObjRef ai_ref{.inner = &ai_inner};
    FakeObjRefInner hu_inner{.object = &w.human_unit};
    FakeObjRef hu_ref{.inner = &hu_inner};

    // Exercise 9-byte relocated `test rcx, rcx; je +5` on nullptr first (must NOT call body!).
    const int before_null = w.order_target_pos_calls;
    fake_order_target_pos(nullptr, "Move", 1.0F, 2.0F);
    if (w.order_target_pos_calls != before_null) {
        return false;
    }
    // Live mode blocks non-commander orders; dry-run rejects block_non_commander with ERR_LOG_ONLY.
    if (invoke_set_firewall(vm, 10.0, "block_non_commander") != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok_v = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal err_v = fake_step3::read_slot(&vm, -1);
    vm.top -= 2;
    if (!live_writes) {
        return ok_v.type == fake_step3::kLuaTBoolean && ok_v.bool_val == 0 && err_v.type == fake_step3::kLuaTString &&
               std::string_view(err_v.str.data(), err_v.str_len) == "ERR_LOG_ONLY";
    }
    if (ok_v.type != fake_step3::kLuaTBoolean || ok_v.bool_val == 0) {
        return false;
    }
    return check_firewall_live_orders(vm, {.ai = &ai_ref, .human = &hu_ref}) &&
           check_firewall_nested_calls(vm, ai_ref) && check_firewall_first_arm_and_inner_leak(vm, ai_ref);
}

struct SideResolveCase {
    bool hist = false;
    bool human = false;
    const char* role = "ATTACKER";
    const char* want_act = "stock";
    const char* want_path = nullptr;
};

inline bool resolve_side_expect(fake_step3::FakeVm& vm, const SideResolveCase& c) {
    const int qt = fake_step3::new_table(&vm);
    fake_step3::table_set_str(&vm, qt, "player_id",
                              fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = 10.0});
    fake_step3::table_set_str(&vm, qt, "role", fake_step3::make_str(c.role));
    fake_step3::table_set_str(&vm, qt, "mode", fake_step3::make_str("SKIRMISH"));
    fake_step3::table_set_str(&vm, qt, "is_historical",
                              fake_step3::FakeVal{.type = fake_step3::kLuaTBoolean, .bool_val = c.hist ? 1 : 0});
    fake_step3::table_set_str(&vm, qt, "is_human_seat",
                              fake_step3::FakeVal{.type = fake_step3::kLuaTBoolean, .bool_val = c.human ? 1 : 0});
    const fake_step3::FakeVal q_arg{.type = fake_step3::kLuaTTable, .table_id = qt};
    if (invoke_v2_ai(vm, "Resolve_Side_Script", &q_arg, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal act = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal path_v = fake_step3::read_slot(&vm, -1);
    vm.top -= 2;
    if (act.type != fake_step3::kLuaTString || std::string_view(act.str.data(), act.str_len) != c.want_act) {
        return false;
    }
    if (c.want_path == nullptr) {
        return path_v.type == fake_step3::kLuaTNil;
    }
    return path_v.type == fake_step3::kLuaTString && std::string_view(path_v.str.data(), path_v.str_len) == c.want_path;
}

inline bool check_side_script_disable(fake_step3::FakeVm& vm, bool live_writes) {
    AiWorld& w = ai_world();
    const int r2 = fake_step3::new_table(&vm);
    fake_step3::table_set_str(&vm, r2, "role", fake_step3::make_str("DEFENDER"));
    fake_step3::table_set_str(&vm, r2, "action", fake_step3::make_str("disable"));
    const fake_step3::FakeVal r2_arg{.type = fake_step3::kLuaTTable, .table_id = r2};
    if (invoke_v2_ai(vm, "Set_Side_Script_Rule", &r2_arg, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    vm.top -= 2;
    w.ai_enabled = true;
    if (!resolve_side_expect(vm, {.role = "DEFENDER", .want_act = "disable"})) {
        return false;
    }
    return live_writes ? !w.ai_enabled : w.ai_enabled;
}

inline bool check_side_script(fake_step3::FakeVm& vm, bool live_writes) {
    const int bad_t = fake_step3::new_table(&vm);
    fake_step3::table_set_str(&vm, bad_t, "action", fake_step3::make_str("replace"));
    fake_step3::table_set_str(&vm, bad_t, "script_path", fake_step3::make_str("../evil.lua"));
    const fake_step3::FakeVal bad_arg{.type = fake_step3::kLuaTTable, .table_id = bad_t};
    if (invoke_v2_ai(vm, "Set_Side_Script_Rule", &bad_arg, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal bad_ok = fake_step3::read_slot(&vm, -2);
    vm.top -= 2;
    if (bad_ok.type != fake_step3::kLuaTBoolean || bad_ok.bool_val != 0) {
        return false;
    }
    const int r1 = fake_step3::new_table(&vm);
    fake_step3::table_set_str(&vm, r1, "role", fake_step3::make_str("ATTACKER"));
    fake_step3::table_set_str(&vm, r1, "mode", fake_step3::make_str("SKIRMISH"));
    fake_step3::table_set_str(&vm, r1, "action", fake_step3::make_str("replace"));
    fake_step3::table_set_str(&vm, r1, "script_path", fake_step3::make_str("AI/V2_BattleCommander.lua"));
    const fake_step3::FakeVal r1_arg{.type = fake_step3::kLuaTTable, .table_id = r1};
    if (invoke_v2_ai(vm, "Set_Side_Script_Rule", &r1_arg, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    vm.top -= 2;
    const bool replace_ok =
        resolve_side_expect(vm, {.want_act = "replace", .want_path = "AI/V2_BattleCommander.lua"}) &&
        resolve_side_expect(vm, {.hist = true, .want_act = "stock"}) &&
        resolve_side_expect(vm, {.human = true, .want_act = "stock"});
    return replace_ok && check_side_script_disable(vm, live_writes);
}

inline bool set_stance_call(fake_step3::FakeVm& vm, double unit_id, const char* stance, bool disable_micro) {
    const std::array<fake_step3::FakeVal, 3> args = {
        fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = unit_id},
        fake_step3::make_str(stance),
        fake_step3::FakeVal{.type = fake_step3::kLuaTBoolean, .bool_val = disable_micro ? 1 : 0},
    };
    if (invoke_v2_ai(vm, "Set_Unit_Stance", args.data(), 3, fake_step3::LuaNResults::kOne) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    return ok.type == fake_step3::kLuaTBoolean && ok.bool_val != 0;
}

inline bool expect_stance_err(fake_step3::FakeVm& vm, double unit_id, const char* stance, std::string_view want_err) {
    const std::array<fake_step3::FakeVal, 3> args = {
        fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = unit_id},
        fake_step3::make_str(stance),
        fake_step3::FakeVal{.type = fake_step3::kLuaTBoolean, .bool_val = 0},
    };
    if (invoke_v2_ai(vm, "Set_Unit_Stance", args.data(), 3, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal err = fake_step3::read_slot(&vm, -1);
    vm.top -= 2;
    return ok.type == fake_step3::kLuaTBoolean && ok.bool_val == 0 && err.type == fake_step3::kLuaTString &&
           std::string_view(err.str.data(), err.str_len) == want_err;
}

inline bool expect_stance_state(fake_step3::FakeVm& vm, double unit_id, std::string_view want_stance, bool want_micro) {
    const fake_step3::FakeVal uid{.type = fake_step3::kLuaTNumber, .num_val = unit_id};
    if (invoke_v2_ai(vm, "Get_Unit_Stance", &uid, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal st_s = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal st_m = fake_step3::read_slot(&vm, -1);
    vm.top -= 2;
    return st_s.type == fake_step3::kLuaTString && std::string_view(st_s.str.data(), st_s.str_len) == want_stance &&
           st_m.type == fake_step3::kLuaTBoolean && (st_m.bool_val != 0) == want_micro;
}

inline bool check_stance_owner_fail_closed(fake_step3::FakeVm& vm) {
    constexpr std::size_t kGuardPageBytes = 4096U;
    constexpr std::uint32_t kTempOwnerId = 11U;
    AiWorld& w = ai_world();
    w.ai_unit.owner = nullptr;
    const bool ownerless_ok = expect_stance_err(vm, 101.0, "hold_fire", "ERR_BAD_TARGET");
    w.ai_unit.owner = &w.ai_player;
    if (!ownerless_ok) {
        return false;
    }
    void* raw_page = VirtualAlloc(nullptr, kGuardPageBytes, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (raw_page == nullptr) {
        return false;
    }
    auto* temp_owner = static_cast<FakeGameObj*>(raw_page);
    temp_owner->vtable = w.obj_vt.data();
    temp_owner->id = kTempOwnerId;
    temp_owner->is_human = 0U;
    temp_owner->rtti = &w.rtti_ai_player;
    w.ai_unit.owner = temp_owner;
    DWORD old_prot = 0U;
    const bool ok = set_stance_call(vm, 101.0, "hold_fire", true) &&
                    VirtualProtect(raw_page, kGuardPageBytes, PAGE_NOACCESS, &old_prot) != 0 &&
                    expect_stance_state(vm, 101.0, "fire_at_will", false) &&
                    expect_stance_err(vm, 101.0, "hold_fire", "ERR_BAD_TARGET") &&
                    VirtualProtect(raw_page, kGuardPageBytes, PAGE_READWRITE, &old_prot) != 0 &&
                    expect_stance_state(vm, 101.0, "fire_at_will", false);
    w.ai_unit.owner = &w.ai_player;
    VirtualFree(raw_page, 0U, MEM_RELEASE);
    return ok;
}

inline bool check_stance_id_reuse(fake_step3::FakeVm& vm) {
    AiWorld& w = ai_world();
    // 1. Arm AI unit 101 on hold_fire, then recycle ID 101 to a distinct human-owned FakeGameObj pointer.
    if (!set_stance_call(vm, 101.0, "hold_fire", true)) {
        return false;
    }
    w.unit101_override = &w.recycled_unit;
    unsigned char acquired = 0U;
    const int before = w.auto_acquire_calls;
    fake_auto_acquire(&w.recycled_weapon, &acquired);
    // Clear override before querying Get_Unit_Stance to prove the original slot was actually evicted.
    w.unit101_override = nullptr;
    if (w.auto_acquire_calls != before + 1 || acquired != 1U ||
        !expect_stance_state(vm, 101.0, "fire_at_will", false)) {
        return false;
    }
    // 2. Pool-reuse case: same pointer & ID 101, but owner flips from AI to human -> Get_Unit_Stance evicts stale slot.
    if (!set_stance_call(vm, 101.0, "hold_fire", true)) {
        return false;
    }
    w.ai_unit.owner = &w.human_player;
    const bool pool_evicted = expect_stance_state(vm, 101.0, "fire_at_will", false);
    w.ai_unit.owner = &w.ai_player;
    // Assert fire_at_will after restoring original owner to prove actual eviction before re-arming.
    if (!pool_evicted || !expect_stance_state(vm, 101.0, "fire_at_will", false) ||
        !check_stance_owner_fail_closed(vm) || !set_stance_call(vm, 101.0, "hold_fire", true)) {
        return false;
    }
    return expect_stance_state(vm, 101.0, "hold_fire", true);
}

inline bool check_stance_return_fire_guard(fake_step3::FakeVm& vm) {
    // Reject both unreadable-HP AI unit (102) on return_fire AND human-owned units (202/203) on any stance.
    return expect_stance_err(vm, 102.0, "return_fire", "ERR_BAD_TARGET") &&
           expect_stance_err(vm, 202.0, "hold_fire", "ERR_BAD_TARGET") &&
           expect_stance_err(vm, 203.0, "return_fire", "ERR_BAD_TARGET") && check_stance_id_reuse(vm);
}

inline bool check_stance_return_fire_flow(fake_step3::FakeVm& vm, int a0) {
    AiWorld& w = ai_world();
    if (!set_stance_call(vm, 101.0, "return_fire", false)) {
        return false;
    }
    unsigned char acquired = 9U;
    fake_auto_acquire(&w.ai_weapon, &acquired);
    if (w.ai_unit.hold_fire_state || w.auto_acquire_calls != a0 || acquired != 0U) {
        return false;
    }
    w.ai_unit.dmg.cur_hp = 85.0F;
    fake_auto_acquire(&w.ai_weapon, &acquired);
    if (w.auto_acquire_calls != a0 + 1 || acquired != 1U) {
        return false;
    }
    return expect_stance_state(vm, 101.0, "return_fire", false) && check_stance_return_fire_guard(vm);
}

inline bool check_stance(fake_step3::FakeVm& vm, bool live_writes) {
    AiWorld& w = ai_world();
    if (!live_writes) {
        return expect_stance_err(vm, 101.0, "hold_fire", "ERR_LOG_ONLY");
    }
    if (!set_stance_call(vm, 101.0, "hold_fire", false)) {
        return false;
    }
    unsigned char acquired = 9U;
    const int a0 = w.auto_acquire_calls;
    fake_auto_acquire(&w.ai_weapon, &acquired);
    if (!w.ai_unit.hold_fire_state || w.auto_acquire_calls != a0 || acquired != 0U) {
        return false;
    }
    return check_stance_return_fire_flow(vm, a0);
}

inline bool register_attacker_replace_rule(fake_step3::FakeVm& vm) {
    const int tbl = fake_step3::new_table(&vm);
    fake_step3::table_set_str(&vm, tbl, "role", fake_step3::make_str("ATTACKER"));
    fake_step3::table_set_str(&vm, tbl, "mode", fake_step3::make_str("SKIRMISH"));
    fake_step3::table_set_str(&vm, tbl, "action", fake_step3::make_str("replace"));
    fake_step3::table_set_str(&vm, tbl, "script_path", fake_step3::make_str("AI/V2_BattleCommander.lua"));
    const fake_step3::FakeVal arg{.type = fake_step3::kLuaTTable, .table_id = tbl};
    if (invoke_v2_ai(vm, "Set_Side_Script_Rule", &arg, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok = fake_step3::read_slot(&vm, -2);
    vm.top -= 2;
    return ok.type == fake_step3::kLuaTBoolean && ok.bool_val != 0;
}

inline bool check_f6c_early_ai_vm(fake_step3::Step3World& w3, FakeObjRef& ai_ref) {
    // F6c: InitializeAI before PG_Initialize_Sandbox must preserve is_ai_vm across wrapping.
    fake_step3::init_vm(w3.vm2);
    fake_step3::fake_call_global_function(&w3.managed2, "InitializeAI", nullptr);
    fake_step3::fake_call_global_function(&w3.managed2, "PG_Initialize_Sandbox", nullptr);
    if (invoke_set_firewall(w3.vm2, 10.0, "block_non_commander") != fake_step3::kLuaOk) {
        return false;
    }
    w3.vm2.top -= 2;
    const double stock0 = read_fw_stat(w3.vm2, "lua_stock");
    const double map0 = read_fw_stat(w3.vm2, "map_script");
    NestedFirewallCtx ectx{.ai_vm = &w3.vm2, .map_managed = &w3.managed2, .ai_ref = &ai_ref};
    fake_step3::call_global_observer() = &f4_f6_call_global_cb;
    fake_step3::fake_call_global_function(&w3.managed2, "Early_AI_Order_Tick", &ectx);
    fake_step3::call_global_observer() = nullptr;
    return read_fw_stat(w3.vm2, "lua_stock") == stock0 + 1.0 && read_fw_stat(w3.vm2, "map_script") == map0;
}

inline bool check_f4_off_bracket_leak(fake_step3::Step3World& w3, FakeObjRef& ai_ref) {
    const AiWorld& w = ai_world();
    // F4: Begin_Commander_Orders leaked while firewall is OFF must auto-clear on Call_Global exit.
    if (invoke_set_firewall(w3.vm2, 10.0, "off") != fake_step3::kLuaOk) {
        return false;
    }
    w3.vm2.top -= 2;
    NestedFirewallCtx ectx{.ai_vm = &w3.vm2, .map_managed = &w3.managed2, .ai_ref = &ai_ref};
    fake_step3::call_global_observer() = &f4_f6_call_global_cb;
    fake_step3::fake_call_global_function(&w3.managed2, "Off_Leak_Tick", &ectx);
    fake_step3::call_global_observer() = nullptr;
    if (!ectx.ok || invoke_set_firewall(w3.vm2, 10.0, "block_non_commander") != fake_step3::kLuaOk) {
        return false;
    }
    w3.vm2.top -= 2;
    const int before_cpp = w.order_target_pos_calls;
    fake_order_target_pos(&ai_ref, "Move", 42.0F, 52.0F);
    const fake_step3::FakeVal p11{.type = fake_step3::kLuaTNumber, .num_val = 11.0};
    if (w.order_target_pos_calls != before_cpp ||
        invoke_v2_ai(w3.vm2, "Begin_Commander_Orders", &p11, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    const bool p11_ok = fake_step3::read_slot(&w3.vm2, -2).bool_val != 0;
    w3.vm2.top -= 2;
    if (!p11_ok ||
        invoke_v2_ai(w3.vm2, "End_Commander_Orders", &p11, 1, fake_step3::LuaNResults::kTwo) != fake_step3::kLuaOk) {
        return false;
    }
    w3.vm2.top -= 2;
    return true;
}

inline bool check_f6_side_rules_lifecycle(fake_step3::Step3World& w3) {
    fake_step4::Step4World& w4 = fake_step4::world4();
    if (invoke_v2_ai(w3.vm2, "Clear_Side_Script_Rules", nullptr, 0, fake_step3::LuaNResults::kOne) !=
        fake_step3::kLuaOk) {
        return false;
    }
    w3.vm2.top -= 1;
    // F6a: side_rules persist across tactical return / Cache_Data, but clear on manual load_save.
    if (!register_attacker_replace_rule(w3.vm2) ||
        !resolve_side_expect(w3.vm2, {.want_act = "replace", .want_path = "AI/V2_BattleCommander.lua"})) {
        return false;
    }
    w4.tactical_region_id = 32U;
    fake_step4::fake_cache_data(&w4.instance);
    if (!fake_step4::call_load_tactical_return(&w4.obj_mgr) ||
        !resolve_side_expect(w3.vm2, {.want_act = "replace", .want_path = "AI/V2_BattleCommander.lua"})) {
        return false;
    }
    if (!fake_step4::call_load_manual(&w4.obj_mgr) || !resolve_side_expect(w3.vm2, {.want_act = "stock"})) {
        return false;
    }
    // F6b: side_rules clear on quit-to-main-menu session_wipe (all VMs closed outside battle launch/return).
    if (!register_attacker_replace_rule(w3.vm2) ||
        !resolve_side_expect(w3.vm2, {.want_act = "replace", .want_path = "AI/V2_BattleCommander.lua"})) {
        return false;
    }
    fake_step3::fake_lua_close(fake_step3::as_lua(&w3.vm2));
    fake_step3::init_vm(w3.vm2);
    fake_step3::fake_call_global_function(&w3.managed2, "PG_Initialize_Sandbox", nullptr);
    const bool wiped_ok = resolve_side_expect(w3.vm2, {.want_act = "stock"});
    fake_step3::fake_lua_close(fake_step3::as_lua(&w3.vm2));
    return wiped_ok;
}

inline bool check_lifecycle_resets(fake_step3::Step3World& w3) {
    AiWorld& w = ai_world();
    FakeObjRefInner ai_inner{.object = &w.ai_unit};
    FakeObjRef ai_ref{.inner = &ai_inner};
    // Closing vm1 while vm2 stays open MUST clear vm1's firewall so base AI is never permanently blocked!
    fake_step3::fake_lua_close(fake_step3::as_lua(&w3.vm1));
    const int c_after_close = w.order_target_pos_calls;
    fake_order_target_pos(&ai_ref, "Move", 30.0F, 40.0F);
    if (w.order_target_pos_calls != c_after_close + 1) {
        return false;
    }
    // Re-arm firewall on vm2 + verify Cache_Data battle reset clears BOTH firewall and unit stance!
    if (invoke_set_firewall(w3.vm2, 10.0, "block_non_commander") != fake_step3::kLuaOk) {
        return false;
    }
    w3.vm2.top -= 2;
    fake_step4::world4().tactical_region_id = 32U;
    fake_step4::fake_cache_data(&fake_step4::world4().instance);
    // After Cache_Data: firewall must be cleared (order ALLOWED) and stance 101 must reset to fire_at_will!
    const int c_after_cache = w.order_target_pos_calls;
    fake_order_target_pos(&ai_ref, "Move", 31.0F, 41.0F);
    if (w.order_target_pos_calls != c_after_cache + 1) {
        return false;
    }
    const bool reset_ok = expect_stance_state(w3.vm2, 101.0, "fire_at_will", false);
    fake_step3::fake_lua_close(fake_step3::as_lua(&w3.vm2));
    return reset_ok && check_f6c_early_ai_vm(w3, ai_ref) && check_f4_off_bracket_leak(w3, ai_ref) &&
           check_f6_side_rules_lifecycle(w3);
}

inline bool is_disarmed_ai_mode(std::string_view mode) {
    return mode == "ai-hooks-absent" || mode == "ai-hooks-log-only-mismatch" || mode == "ai-hooks-corrupt-spec";
}

inline int exercise_ai_hooks(std::string_view mode, unsigned char orig_cg, unsigned char orig_lc) {
    init_ai_world();
    if (!fake_step3::wait_for_bridge_patch(orig_cg, orig_lc)) {
        return 80;
    }
    Sleep(20);
    fake_step3::Step3World& w3 = fake_step3::world();
    fake_step3::fake_call_global_function(&w3.managed1, "PG_Initialize_Sandbox", nullptr);
    if (is_disarmed_ai_mode(mode)) {
        const bool ok = expect_ai_caps(w3.vm1, false, true);
        fake_step3::fake_lua_close(fake_step3::as_lua(&w3.vm1));
        return ok ? 0 : 82;
    }
    const bool live_writes = (mode == "ai-hooks-live");
    if (!expect_ai_caps(w3.vm1, true, !live_writes)) {
        return 83;
    }
    if (!check_vision(w3.vm1)) {
        return 84;
    }
    if (!check_firewall(w3.vm1, live_writes)) {
        return 85;
    }
    if (!check_side_script(w3.vm1, live_writes)) {
        return 86;
    }
    if (!check_stance(w3.vm1, live_writes)) {
        return 87;
    }
    if (live_writes) {
        return check_lifecycle_resets(w3) ? 0 : 88;
    }
    fake_step3::fake_lua_close(fake_step3::as_lua(&w3.vm1));
    return 0;
}

} // namespace tgwv2::fake_ai_hooks

#endif
