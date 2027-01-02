#ifndef TGWV2_FAKE_STEP4_HPP
#define TGWV2_FAKE_STEP4_HPP

#include <windows.h>

#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <limits>
#include <string_view>
#include <tuple>
#include <utility>

#include "carryover_spec.hpp"
#include "step.hpp"
#include "tests/fake_step1.hpp"
#include "tests/fake_step3.hpp"

namespace tgwv2::fake_step4 {

struct FakeMsvcVec {
    std::uintptr_t first = 0;
    std::uintptr_t last = 0;
    std::uintptr_t end = 0;
};

struct FakeDamageable {
    std::uintptr_t vt0 = 0;
    std::uint64_t pad0 = 0;
    float cur_hp = 800.0F;
    float max_hp = 800.0F;
    std::uintptr_t vt1 = 0;
};

struct FakeGridPt {
    std::int32_t x = 0;
    std::int32_t y = 0;
};

struct FakeGridEdge {
    std::int32_t x = 0;
    std::int32_t y = 0;
    std::int32_t dir = 0;
};

struct FakeTrench {
    std::uintptr_t vt0 = 0;
    std::uint64_t pad0 = 0;
    FakeMsvcVec occ_slots{};
    std::uintptr_t vt1 = 0;
    const FakeGridPt* pts = nullptr;
    std::size_t pt_count = 0;
};

struct FakeStructure {
    std::uint64_t tag = 0;
    std::uint64_t pad0 = 0;
    void* owner = nullptr;
    int sell_count = 0;
};

struct FakePosition {
    std::uint64_t tag = 0;
    std::uint64_t pad0 = 0;
    void* owner = nullptr;
    float x = 0.0F;
    float y = 0.0F;
};

static_assert(offsetof(FakeStructure, owner) == 0x10U);
static_assert(offsetof(FakePosition, owner) == offsetof(FakeStructure, owner));
static_assert(offsetof(FakePosition, y) == offsetof(FakePosition, x) + 4U);

struct FakeGameObjectVtable {
    std::uint64_t slot0 = 0;
    void*(__fastcall* get_owner)(void* self) = nullptr;
    void*(__fastcall* get_type_desc)(void* self) = nullptr;
};

struct FakeTypeDesc {
    std::uint64_t tag = 0;
    const FakeTypeDesc* parent = nullptr;
};

struct FakeSnapCompType {
    std::uint64_t pad0 = 0;
    std::uint8_t required = 0;
};

struct FakeObjectType {
    const char* name = nullptr;
    const void* struct_comp = nullptr;
    const FakeSnapCompType* snap_comp = nullptr;
};

struct FakePlaceEntity {
    const void* player = nullptr;
    const void* obj_type = nullptr;
    const void* existing_obj = nullptr;
    float x = 0.0F;
    float y = 0.0F;
    float rx = 0.0F;
    float ry = 0.0F;
    float rz = 0.0F;
    std::array<std::uint64_t, 2> pad_meta{};
    std::uint64_t ignore_set_tag = 0;
    std::array<std::uint64_t, 12> ignore_set_pad{};
};

static_assert(offsetof(FakePlaceEntity, ignore_set_tag) == 0x40U);
static_assert(sizeof(FakePlaceEntity) >= 0x40U + 0x60U);

struct FakePlaceRawResult {
    FakeMsvcVec eff{};
    std::uint32_t reason = 0U;
};

struct FakeRbTree {
    void* head = nullptr;
    std::size_t size = 0U;
};

struct FakePlayerVtable {
    std::uint64_t slot0 = 0;
    void*(__fastcall* get_grid)(void* self) = nullptr;
};

struct FakePlayer {
    const FakePlayerVtable* vtable = nullptr;
};

struct FakeTriGrid {
    std::uint32_t tag = 0x54524947U;
};

struct FakeGameObject {
    const FakeGameObjectVtable* vtable = nullptr;
    DWORD id = 0;
    DWORD pad_id = 0;
    std::uint64_t flags = 0;
    FakeDamageable* dmg = nullptr;
    FakeTrench* trench = nullptr;
    FakeStructure* structure = nullptr;
    FakePosition* pos = nullptr;
};

struct FakeObjMgrVtable {
    std::uint64_t slot0 = 0;
    void*(__fastcall* find_by_id)(void* mgr, std::uint32_t obj_id) = nullptr;
};

struct FakeObjMgr {
    const FakeObjMgrVtable* vtable = nullptr;
};

struct FakeSettings {
    std::uint64_t pad0 = 0;
    std::uintptr_t strategic_ptr = 0;
};

struct FakeInstance {
    std::uint64_t pad0 = 0;
    FakeObjMgr* obj_mgr = nullptr;
    FakeSettings* settings = nullptr;
};

struct FakeDamageCtx {
    float amount = 0.0F;
    std::uint32_t pad = 0;
    std::uint32_t flags = 0;
    std::uint32_t alive = 0;
};

struct FakeLoadSettings {
    std::uint32_t dummy = 0;
};

struct Step4World {
    std::uint32_t tactical_region_id = 0x7FFFU;
    std::uint16_t comp_id_dmg_val = 11U;
    std::uint16_t comp_id_trench_val = 12U;
    std::uint16_t comp_id_struct_val = 13U;
    std::uint16_t comp_id_pos_val = 14U;
    std::uint16_t type_comp_id_struct = 21U;
    std::uint16_t type_comp_id_snap = 22U;
    const std::uint16_t* comp_id_dmg_ptr = nullptr;
    const std::uint16_t* comp_id_trench_ptr = nullptr;
    const std::uint16_t* comp_id_struct_ptr = nullptr;
    const std::uint16_t* comp_id_pos_ptr = nullptr;
    std::array<std::uintptr_t, 2> vt_dmg_primary{};
    std::array<std::uintptr_t, 2> vt_dmg_secondary{};
    std::array<std::uintptr_t, 2> vt_trench_primary{};
    std::array<std::uintptr_t, 2> vt_trench_secondary{};
    std::array<std::uintptr_t, 2> vt_bad{};
    FakeDamageable dmg10{};
    FakeDamageable dmg20{};
    FakeDamageable dmg30{};
    FakeDamageable dmg40{};
    FakeTrench trench10{};
    FakeTrench trench20{};
    FakeTrench trench30{};
    FakeTrench trench50{};
    FakeTrench trench60{};
    FakeTrench trench70{};
    FakeTrench trench80{};
    FakeStructure struct10{};
    FakeStructure struct20{};
    FakeStructure struct30{};
    FakeStructure struct40{};
    FakePosition pos10{};
    FakePosition pos20{};
    FakePosition pos40{};
    std::array<std::uintptr_t, 1> occ_ref_nonempty{};
    std::array<FakeMsvcVec, 1> occ_slot_empty{};
    std::array<FakeMsvcVec, 1> occ_slot_nonempty{};
    std::array<FakeGridPt, 2> pts10{};
    std::array<FakeGridPt, 2> pts20{};
    std::array<FakeGridPt, 2> pts50{};
    std::array<FakeGridPt, 2> pts60{};
    std::array<FakeGridPt, 2> pts70{};
    std::array<FakeGridPt, 9> pts80{};
    FakeGameObjectVtable go_vt{};
    FakeGameObjectVtable player_go_vt{};
    FakeTypeDesc rtti_player{};
    FakeTypeDesc rtti_human_player{};
    FakeTypeDesc rtti_structure{};
    FakeSnapCompType snap_req_yes{};
    FakeSnapCompType snap_req_no{};
    FakeObjectType type_trench{};
    FakeObjectType type_bunker{};
    FakeObjectType type_unit{};
    std::uint64_t struct_comp_marker = 0x53545254U;
    FakePlayerVtable player_vt{};
    FakePlayer player{};
    FakeTriGrid tri_grid{};
    FakeGameObject obj10{};
    FakeGameObject obj20{};
    FakeGameObject obj30{};
    FakeGameObject obj40{};
    FakeGameObject obj50{};
    FakeGameObject obj60{};
    FakeGameObject obj70{};
    FakeGameObject obj80{};
    FakeGameObject obj155{};
    FakeGameObject obj156{};
    FakeObjMgrVtable mgr_vt{};
    FakeObjMgr obj_mgr{};
    FakeSettings settings{};
    FakeInstance instance{};
    int recreate_calls = 0;
    int cache_data_calls = 0;
    int load_save_calls = 0;
    int before_cache_cb_calls = 0;
    bool before_cache_saw_suppressed = false;
    int damage_ctor_calls = 0;
    int damage_dtor_calls = 0;
    int engine_alloc_balance = 0;
    int place_ent_balance = 0;
    int find_snap_calls = 0;
    int validate_place_calls = 0;
    int upgrade_calls = 0;
    float last_place_rz = 0.0F;
    float last_snap_rad = 0.0F;
    bool last_snap_ignore_null = false;
    std::uint8_t last_place_flag0 = 0U;
    std::uint8_t last_place_flag1 = 0U;
    std::uintptr_t ret_tactical_addr = 0;
    std::uintptr_t ret_sell_setup_occ_addr = 0;
    std::uintptr_t ret_build_impl_addr = 0;
    std::uintptr_t ret_build_ai_addr = 0;
    std::uintptr_t ret_build_alt_addr = 0;
};

inline Step4World& world4() {
    static Step4World w{};
    return w;
}

[[gnu::noinline]] inline void* __fastcall fake_go_get_owner(void* /*self*/) {
    return &world4().player;
}

[[gnu::noinline]] inline void* __fastcall fake_go_get_type_struct(void* /*self*/) {
    return &world4().rtti_structure;
}

[[gnu::noinline]] inline void* __fastcall fake_go_get_type_player(void* /*self*/) {
    return &world4().rtti_human_player;
}

[[gnu::noinline]] inline void* __fastcall fake_player_get_grid(void* /*self*/) {
    return &world4().tri_grid;
}

[[gnu::noinline]] inline void* __fastcall fake_find_obj_by_id(void* /*mgr*/, std::uint32_t obj_id) {
    Step4World& w = world4();
    switch (obj_id) {
    case 10U:
        return &w.obj10;
    case 20U:
        return &w.obj20;
    case 30U:
        return &w.obj30;
    case 40U:
        return &w.obj40;
    case 50U:
        return &w.obj50;
    case 60U:
        return &w.obj60;
    case 70U:
        return &w.obj70;
    case 80U:
        return &w.obj80;
    case 155U:
        return &w.obj155;
    case 156U:
        return &w.obj156;
    default:
        return nullptr;
    }
}

[[gnu::noinline]] inline FakeMsvcVec* __fastcall fake_get_connector_points(const FakeTrench* tr, FakeMsvcVec* vec) {
    const volatile int tag = 4007;
    static_cast<void>(tag);
    *vec = {};
    if (tr == nullptr || tr->pts == nullptr || tr->pt_count == 0U) {
        return vec;
    }
    const std::size_t bytes = tr->pt_count * sizeof(FakeGridPt);
    void* buf = HeapAlloc(GetProcessHeap(), 0, bytes);
    if (buf != nullptr) {
        std::memcpy(buf, tr->pts, bytes);
        world4().engine_alloc_balance += 1;
        const auto addr = reinterpret_cast<std::uintptr_t>(buf);
        vec->first = addr;
        vec->last = addr + bytes;
        vec->end = addr + bytes;
    }
    return vec;
}

[[gnu::noinline]] inline void __fastcall fake_get_adjacent_edges(const FakeGridPt* pt, FakeMsvcVec* vec) {
    const volatile int tag = 4008;
    static_cast<void>(tag);
    *vec = {};
    if (pt == nullptr) {
        return;
    }
    constexpr std::size_t kEdges = 6U;
    constexpr std::size_t kBytes = kEdges * sizeof(FakeGridEdge);
    void* buf = HeapAlloc(GetProcessHeap(), 0, kBytes);
    if (buf == nullptr) {
        return;
    }
    std::array<FakeGridEdge, kEdges> edges{};
    for (std::size_t d = 0; d < kEdges; ++d) {
        edges[d] = {.x = pt->x, .y = pt->y, .dir = static_cast<std::int32_t>(d)};
    }
    std::memcpy(buf, edges.data(), kBytes);
    world4().engine_alloc_balance += 1;
    const auto addr = reinterpret_cast<std::uintptr_t>(buf);
    vec->first = addr;
    vec->last = addr + kBytes;
    vec->end = addr + kBytes;
}

inline void* edge_obj_at_10(Step4World& w, std::int32_t dir) {
    switch (dir) {
    case 0:
        return &w.obj10;
    case 1:
        return &w.obj20;
    case 2:
        return &w.obj50;
    case 3:
        return &w.obj60;
    case 4:
        return &w.obj40;
    case 5:
        return &w.obj70;
    default:
        return nullptr;
    }
}

[[gnu::noinline]] inline void* __fastcall fake_get_object_on_edge(const FakeTriGrid* tri_grid, const FakeGridEdge* e) {
    const volatile int tag = 4009;
    static_cast<void>(tag);
    Step4World& w = world4();
    if (tri_grid != &w.tri_grid || e == nullptr || e->y != 0) {
        return nullptr;
    }
    if (e->x == 10) {
        return edge_obj_at_10(w, e->dir);
    }
    if (e->x == 20 && e->dir == 0) {
        return &w.obj10;
    }
    return (e->x == 50 && e->dir == 1) ? &w.obj30 : nullptr;
}

[[gnu::noinline]] inline void __fastcall fake_engine_free(void* ptr) {
    const volatile int tag = 4010;
    static_cast<void>(tag);
    if (ptr != nullptr) {
        world4().engine_alloc_balance -= 1;
        HeapFree(GetProcessHeap(), 0, ptr);
    }
}

[[gnu::noinline]] inline void* __fastcall fake_engine_alloc(std::size_t bytes) {
    const volatile int tag = 4011;
    static_cast<void>(tag);
    void* ptr = HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, bytes > 0U ? bytes : 16U);
    if (ptr != nullptr) {
        world4().engine_alloc_balance += 1;
    }
    return ptr;
}

[[gnu::noinline]] inline void __fastcall fake_set_clear(FakeRbTree* tree, FakeRbTree* /*tree_copy*/) {
    const volatile int tag = 4012;
    static_cast<void>(tag);
    if (tree != nullptr && tree->head != nullptr) {
        fake_engine_free(tree->head);
        tree->head = nullptr;
        tree->size = 0U;
    }
}

[[gnu::noinline]] inline const void* __fastcall fake_get_object_type(const char* name) {
    const volatile int tag = 4013;
    static_cast<void>(tag);
    if (name == nullptr) {
        return nullptr;
    }
    const Step4World& w = world4();
    if (std::strcmp(name, "TRENCH_BASIC") == 0) {
        return &w.type_trench;
    }
    if (std::strcmp(name, "BUNKER_FREE") == 0) {
        return &w.type_bunker;
    }
    if (std::strcmp(name, "INFANTRY_UNIT") == 0) {
        return &w.type_unit;
    }
    return nullptr;
}

[[gnu::noinline]] inline const void* __fastcall fake_get_type_comp(const FakeObjectType* obj_type,
                                                                   std::uint16_t comp_id) {
    const volatile int tag = 4014;
    static_cast<void>(tag);
    if (obj_type == nullptr) {
        return nullptr;
    }
    const Step4World& w = world4();
    if (comp_id == w.type_comp_id_struct) {
        return obj_type->struct_comp;
    }
    if (comp_id == w.type_comp_id_snap) {
        return obj_type->snap_comp;
    }
    return nullptr;
}

[[gnu::noinline]] inline void* __fastcall fake_place_ent_default(FakePlaceEntity* ent) {
    const volatile int tag = 4015;
    static_cast<void>(tag);
    if (ent != nullptr) {
        *ent = {};
        ent->ignore_set_tag = 0x53455430ULL;
        world4().place_ent_balance += 1;
    }
    return ent;
}

[[gnu::noinline]] inline void* __fastcall fake_place_ent_init(FakePlaceEntity* ent, const FakeGameObject* player,
                                                              const FakeObjectType* obj_type, const float* xy2,
                                                              const float* rot3) {
    const volatile int tag = 4016;
    static_cast<void>(tag);
    if (ent != nullptr && xy2 != nullptr && rot3 != nullptr) {
        *ent = {};
        ent->player = player;
        ent->obj_type = obj_type;
        ent->x = xy2[0];
        ent->y = xy2[1];
        ent->rx = rot3[0];
        ent->ry = rot3[1];
        ent->rz = rot3[2];
        ent->ignore_set_tag = 0x53455431ULL;
        world4().place_ent_balance += 1;
    }
    return ent;
}

[[gnu::noinline]] inline void __fastcall fake_place_ent_dtor(void* ignore_set) {
    const volatile int tag = 4017;
    static_cast<void>(tag);
    if (ignore_set != nullptr) {
        auto* tag_ptr = static_cast<std::uint64_t*>(ignore_set);
        if (*tag_ptr == 0x53455430ULL || *tag_ptr == 0x53455431ULL) {
            *tag_ptr = 0ULL;
            world4().place_ent_balance -= 1;
        }
    }
}

struct FakeSnapCall {
    const FakeObjectType* obj_type = nullptr;
    const FakeGameObject* player = nullptr;
    const float* pos3 = nullptr;
    float angle_rad = 0.0F;
    FakeRbTree* out_set = nullptr;
    const void* ignore_obj = nullptr;
};

inline void fake_find_snap_impl(FakeSnapCall call) {
    Step4World& w = world4();
    w.find_snap_calls += 1;
    w.last_snap_rad = call.angle_rad;
    w.last_snap_ignore_null = call.ignore_obj == nullptr;
    if (call.obj_type == nullptr || call.player != &w.obj155 || call.pos3 == nullptr || call.out_set == nullptr ||
        call.ignore_obj != nullptr || !std::isfinite(call.angle_rad)) {
        return;
    }
    call.out_set->size = call.pos3[0] >= 0.0F ? 1U : 0U;
}

template <typename... Tail>
[[gnu::noinline]] inline void __fastcall fake_find_snap(const FakeObjectType* obj_type, const FakeGameObject* player,
                                                        const float* pos3, float angle_rad, Tail... tail) {
    const volatile int tag = 4018;
    static_cast<void>(tag);
    const auto rest = std::make_tuple(tail...);
    fake_find_snap_impl({
        .obj_type = obj_type,
        .player = player,
        .pos3 = pos3,
        .angle_rad = angle_rad,
        .out_set = std::get<0>(rest),
        .ignore_obj = std::get<1>(rest),
    });
}

inline std::uint32_t synth_place_reason(float x, std::uint8_t has_snap) {
    if (x == -100.0F && has_snap == 0U) {
        return 2U;
    }
    if (x == 100.0F || x == 520.0F || x == -1800.0F || x == -4280.0F) {
        return 0U;
    }
    if (x == 200.0F) {
        return 6U;
    }
    if (x == 300.0F) {
        return 9U;
    }
    if (x == 400.0F) {
        return 5U;
    }
    if (x == 500.0F) {
        return 13U;
    }
    if (x == 600.0F) {
        return 99U;
    }
    return 1U;
}

[[gnu::noinline]] inline bool __fastcall fake_validate_place(const unsigned char* query_buf,
                                                             FakePlaceRawResult* result) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(query_buf);
    guard[1] = reinterpret_cast<std::uintptr_t>(result);
    guard[2] = 4019U;
    Step4World& w = world4();
    if (query_buf == nullptr) {
        if (result != nullptr) {
            const auto ra = reinterpret_cast<std::uintptr_t>(__builtin_return_address(0));
            if (result->reason == 1U) {
                w.ret_build_impl_addr = ra;
            } else if (result->reason == 2U) {
                w.ret_build_ai_addr = ra;
            } else if (result->reason == 3U) {
                w.ret_build_alt_addr = ra;
            }
        }
        return false;
    }
    w.validate_place_calls += 1;
    if (result == nullptr) {
        return false;
    }
    const auto* slot0 = reinterpret_cast<const FakePlaceEntity*>(query_buf);
    const std::size_t flags_off = 4U * sizeof(FakePlaceEntity);
    w.last_place_rz = slot0->rz;
    w.last_place_flag0 = query_buf[flags_off];
    w.last_place_flag1 = query_buf[flags_off + 1U];
    const void* eff_buf = fake_engine_alloc(12U);
    if (eff_buf != nullptr) {
        const auto addr = reinterpret_cast<std::uintptr_t>(eff_buf);
        result->eff = {.first = addr, .last = addr + 12U, .end = addr + 12U};
    }
    if (slot0->player != &w.obj155 || slot0->existing_obj != nullptr || query_buf[flags_off] != 1U ||
        query_buf[flags_off + 2U] != 0U || query_buf[flags_off + 3U] != 0U) {
        result->reason = 1U;
        return false;
    }
    result->reason = synth_place_reason(slot0->x, query_buf[flags_off + 1U]);
    return result->reason == 0U;
}

[[gnu::noinline]] inline bool call_validate_build_impl(const unsigned char* query_buf, FakePlaceRawResult* result) {
    const volatile int anchor = 11;
    const bool ok = fake_validate_place(query_buf, result);
    return ok && anchor == 11;
}

[[gnu::noinline]] inline bool call_validate_build_ai(const unsigned char* query_buf, FakePlaceRawResult* result) {
    const volatile int anchor = 12;
    const bool ok = fake_validate_place(query_buf, result);
    return ok && anchor == 12;
}

[[gnu::noinline]] inline bool call_validate_build_alt(const unsigned char* query_buf, FakePlaceRawResult* result) {
    const volatile int anchor = 13;
    const bool ok = fake_validate_place(query_buf, result);
    return ok && anchor == 13;
}

[[gnu::noinline]] inline bool call_validate_non_build(const unsigned char* query_buf, FakePlaceRawResult* result) {
    const volatile int anchor = 14;
    const bool ok = fake_validate_place(query_buf, result);
    return ok && anchor == 14;
}

[[gnu::noinline]] inline void* __fastcall fake_get_current_instance() {
    const volatile int tag = 4001;
    static_cast<void>(tag);
    return &world4().instance;
}

[[gnu::noinline]] inline void* __fastcall fake_get_comp_by_type_id(void* game_obj, std::uint16_t comp_id) {
    const volatile int tag = 4002;
    static_cast<void>(tag);
    const auto* obj = static_cast<const FakeGameObject*>(game_obj);
    if (obj == nullptr) {
        return nullptr;
    }
    const Step4World& w = world4();
    if (comp_id == w.comp_id_dmg_val) {
        return obj->dmg;
    }
    if (comp_id == w.comp_id_trench_val) {
        return obj->trench;
    }
    if (comp_id == w.comp_id_struct_val) {
        return obj->structure;
    }
    if (comp_id == w.comp_id_pos_val) {
        return obj->pos;
    }
    return nullptr;
}

[[gnu::noinline]] inline void* __fastcall fake_damage_ctx_ctor(void* raw) {
    const volatile int tag = 4003;
    static_cast<void>(tag);
    auto* ctx = static_cast<FakeDamageCtx*>(raw);
    *ctx = {.amount = 0.0F, .pad = 0U, .flags = 0xFFFFFFFFU, .alive = 1U};
    world4().damage_ctor_calls += 1;
    return ctx;
}

[[gnu::noinline]] inline void* __fastcall fake_damage_ctx_dtor(void* raw) {
    const volatile int tag = 4004;
    static_cast<void>(tag);
    auto* ctx = static_cast<FakeDamageCtx*>(raw);
    ctx->alive = 0U;
    world4().damage_dtor_calls += 1;
    return ctx;
}

template <typename... Args>
[[gnu::noinline]] inline std::uint32_t __fastcall fake_get_terrain_region_bits(Args... args) {
    const volatile int tag = 4017;
    static_cast<void>(tag);
    const auto tup = std::make_tuple(args...);
    const float x = std::get<0>(tup);
    const float y = std::get<1>(tup);
    // Synthetic Château-Thierry d2 seam:
    // G1 bit 23: (-1800, -5320) flag & (-4280, -5320) sector-only
    // G2 bit 24: (+360, -5320) circle-only & (+520, -5320) adjacent legal
    // German_Home bit 27: (-1800, -5920)
    if (y < -5600.0F) {
        return 1U << 27U;
    }
    if (y < -4500.0F) {
        return x < 0.0F ? (1U << 23U) : (1U << 24U);
    }
    return 0U;
}

[[gnu::noinline]] inline float __fastcall fake_apply_damage(FakeDamageable* comp, const FakeDamageCtx* ctx) {
    const volatile int tag = 4005;
    static_cast<void>(tag);
    if (comp == nullptr || ctx == nullptr || ctx->alive != 1U || ctx->flags != 8U) {
        return 0.0F;
    }
    comp->cur_hp -= ctx->amount;
    return ctx->amount;
}

[[gnu::noinline]] inline bool __fastcall fake_sell_structure(FakeStructure* comp, bool force_sell) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(comp);
    guard[1] = force_sell ? 1U : 0U;
    guard[2] = 4006U;
    if (comp == nullptr) {
        world4().ret_sell_setup_occ_addr = reinterpret_cast<std::uintptr_t>(__builtin_return_address(0));
        return false;
    }
    comp->sell_count += 1;
    return true;
}

[[gnu::noinline]] inline bool call_sell_setup_occ(FakeStructure* comp, bool force_sell) {
    const volatile int anchor = 21;
    const bool ok = fake_sell_structure(comp, force_sell);
    return ok && anchor == 21;
}

[[gnu::noinline]] inline bool call_sell_user(FakeStructure* comp, bool force_sell) {
    const volatile int anchor = 22;
    const bool ok = fake_sell_structure(comp, force_sell);
    return ok && anchor == 22;
}

template <typename... Args> [[gnu::noinline]] inline std::uint32_t __fastcall fake_upgrade_structure(Args... args) {
    const auto tup = std::make_tuple(args...);
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(std::get<0>(tup));
    guard[1] = reinterpret_cast<std::uintptr_t>(std::get<1>(tup));
    guard[2] = reinterpret_cast<std::uintptr_t>(std::get<2>(tup));
    guard[3] = reinterpret_cast<std::uintptr_t>(std::get<3>(tup));
    if (std::get<3>(tup) == nullptr) {
        return 0U;
    }
    world4().upgrade_calls += 1;
    return 777U;
}

inline std::uint32_t call_fake_upgrade(void* old_struct_obj) {
    return fake_upgrade_structure<void*, const void*, void*, void*, void*, std::uint8_t, float>(
        nullptr, nullptr, nullptr, old_struct_obj, nullptr, 1U, 0.0F);
}

[[gnu::noinline]] inline void __fastcall fake_recreate_front_state(void* self) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(self);
    if (self != nullptr) {
        world4().recreate_calls += 1;
    }
}

[[gnu::noinline]] inline void __fastcall fake_cache_data(void* self) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(self);
    world4().cache_data_calls += 1;
}

[[gnu::noinline]] inline float __fastcall fake_get_object_remains_lifetime(void* death_comp, bool flag) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(death_comp);
    guard[1] = flag ? 1U : 0U;
    guard[2] = 4018U;
    if (death_comp == nullptr) {
        return 0.0F;
    }
    return *static_cast<const float*>(death_comp);
}

[[gnu::noinline]] inline bool __fastcall fake_load_save(FakeObjMgr* mgr, const FakeLoadSettings* settings,
                                                        FakeInstance* inst) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(mgr);
    guard[1] = reinterpret_cast<std::uintptr_t>(settings);
    guard[2] = reinterpret_cast<std::uintptr_t>(inst);
    Step4World& w = world4();
    if (mgr == nullptr) {
        w.ret_tactical_addr = reinterpret_cast<std::uintptr_t>(__builtin_return_address(0));
        return false;
    }
    w.load_save_calls += 1;
    return true;
}

[[gnu::noinline]] inline bool call_load_tactical_return(FakeObjMgr* mgr) {
    const volatile int anchor = 1;
    const bool ok = fake_load_save(mgr, nullptr, &world4().instance);
    return ok && anchor == 1;
}

[[gnu::noinline]] inline bool call_load_manual(FakeObjMgr* mgr) {
    const volatile int anchor = 2;
    const bool ok = fake_load_save(mgr, nullptr, &world4().instance);
    return ok && anchor == 2;
}

inline FakeMsvcVec make_vec1(const auto* elem) {
    return FakeMsvcVec{
        .first = reinterpret_cast<std::uintptr_t>(elem),
        .last = reinterpret_cast<std::uintptr_t>(elem + 1U),
        .end = reinterpret_cast<std::uintptr_t>(elem + 1U),
    };
}

inline void init_world4_objs(Step4World& w) {
    w.struct10 = {.owner = &w.obj10};
    w.struct20 = {.owner = &w.obj20};
    w.struct30 = {.owner = &w.obj30};
    w.struct40 = {.owner = &w.obj40};
    w.pos10 = {.owner = &w.obj10, .x = 100.0F, .y = 200.0F};
    w.pos20 = {.owner = &w.obj20, .x = 500.0F, .y = 500.0F};
    w.pos40 = {.owner = &w.obj40, .x = 120.0F, .y = 200.0F};
    w.obj10 = {
        .vtable = &w.go_vt,
        .id = 10UL,
        .dmg = &w.dmg10,
        .trench = &w.trench10,
        .structure = &w.struct10,
        .pos = &w.pos10,
    };
    w.obj20 = {
        .vtable = &w.go_vt,
        .id = 20UL,
        .dmg = &w.dmg20,
        .trench = &w.trench20,
        .structure = &w.struct20,
        .pos = &w.pos20,
    };
    w.obj30 = {.vtable = &w.go_vt, .id = 30UL, .dmg = &w.dmg30, .trench = &w.trench30, .structure = &w.struct30};
    w.obj40 = {
        .vtable = &w.go_vt,
        .id = 40UL,
        .dmg = &w.dmg40,
        .trench = nullptr,
        .structure = &w.struct40,
        .pos = &w.pos40,
    };
    w.obj50 = {.vtable = &w.go_vt, .id = 50UL, .trench = &w.trench50};
    w.obj60 = {.vtable = &w.go_vt, .id = 60UL, .flags = 1ULL << 59U, .trench = &w.trench60};
    w.obj70 = {.vtable = &w.go_vt, .id = 70UL, .trench = &w.trench70};
    w.obj80 = {.vtable = &w.go_vt, .id = 80UL, .trench = &w.trench80};
    w.obj155 = {.vtable = &w.player_go_vt, .id = 155UL};
    w.obj156 = {.vtable = &w.player_go_vt, .id = 156UL, .flags = 1ULL << 59U};
}

inline void init_world4_grid_and_objs(Step4World& w) {
    const auto vt_tp = reinterpret_cast<std::uintptr_t>(w.vt_trench_primary.data());
    const auto vt_ts = reinterpret_cast<std::uintptr_t>(w.vt_trench_secondary.data());
    const auto vt_bad = reinterpret_cast<std::uintptr_t>(w.vt_bad.data());
    w.pts10 = {{{.x = 10, .y = 0}, {.x = 20, .y = 0}}};
    w.pts20 = {{{.x = 0, .y = 0}, {.x = 10, .y = 0}}};
    w.pts50 = {{{.x = 10, .y = 0}, {.x = 10, .y = 5}}};
    w.pts60 = {{{.x = 10, .y = 0}, {.x = 10, .y = -5}}};
    w.pts70 = {{{.x = 50, .y = 0}, {.x = 60, .y = 0}}};
    for (std::size_t i = 0; i < w.pts80.size(); ++i) {
        w.pts80[i] = {.x = 100 + static_cast<std::int32_t>(i), .y = 0};
    }
    w.go_vt = {.slot0 = 0U, .get_owner = &fake_go_get_owner, .get_type_desc = &fake_go_get_type_struct};
    w.player_go_vt = {.slot0 = 0U, .get_owner = &fake_go_get_owner, .get_type_desc = &fake_go_get_type_player};
    w.rtti_player = {.tag = 1U, .parent = nullptr};
    w.rtti_human_player = {.tag = 2U, .parent = &w.rtti_player};
    w.rtti_structure = {.tag = 3U, .parent = nullptr};
    w.snap_req_yes = {.pad0 = 0U, .required = 1U};
    w.snap_req_no = {.pad0 = 0U, .required = 0U};
    w.type_trench = {.name = "TRENCH_BASIC", .struct_comp = &w.struct_comp_marker, .snap_comp = &w.snap_req_yes};
    w.type_bunker = {.name = "BUNKER_FREE", .struct_comp = &w.struct_comp_marker, .snap_comp = &w.snap_req_no};
    w.type_unit = {.name = "INFANTRY_UNIT", .struct_comp = nullptr, .snap_comp = nullptr};
    w.player_vt = {.slot0 = 0U, .get_grid = &fake_player_get_grid};
    w.player = {.vtable = &w.player_vt};
    const FakeMsvcVec empty_occ = make_vec1(w.occ_slot_empty.data());
    const FakeMsvcVec full_occ = make_vec1(w.occ_slot_nonempty.data());
    w.trench10 = {
        .vt0 = vt_tp,
        .occ_slots = empty_occ,
        .vt1 = vt_ts,
        .pts = w.pts10.data(),
        .pt_count = w.pts10.size(),
    };
    w.trench20 = {.vt0 = vt_tp, .occ_slots = full_occ, .vt1 = vt_ts, .pts = w.pts20.data(), .pt_count = w.pts20.size()};
    w.trench30 = {.vt0 = vt_tp, .occ_slots = empty_occ, .vt1 = vt_bad};
    w.trench50 = {
        .vt0 = vt_tp,
        .occ_slots = empty_occ,
        .vt1 = vt_ts,
        .pts = w.pts50.data(),
        .pt_count = w.pts50.size(),
    };
    w.trench60 = {
        .vt0 = vt_tp,
        .occ_slots = empty_occ,
        .vt1 = vt_ts,
        .pts = w.pts60.data(),
        .pt_count = w.pts60.size(),
    };
    w.trench70 = {
        .vt0 = vt_tp,
        .occ_slots = empty_occ,
        .vt1 = vt_ts,
        .pts = w.pts70.data(),
        .pt_count = w.pts70.size(),
    };
    w.trench80 = {
        .vt0 = vt_tp,
        .occ_slots = empty_occ,
        .vt1 = vt_ts,
        .pts = w.pts80.data(),
        .pt_count = w.pts80.size(),
    };
    init_world4_objs(w);
}

inline void init_world4() {
    Step4World& w = world4();
    w = {};
    w.comp_id_dmg_ptr = &w.comp_id_dmg_val;
    w.comp_id_trench_ptr = &w.comp_id_trench_val;
    w.comp_id_struct_ptr = &w.comp_id_struct_val;
    w.comp_id_pos_ptr = &w.comp_id_pos_val;
    const auto vt_dp = reinterpret_cast<std::uintptr_t>(w.vt_dmg_primary.data());
    const auto vt_ds = reinterpret_cast<std::uintptr_t>(w.vt_dmg_secondary.data());
    const auto vt_bad = reinterpret_cast<std::uintptr_t>(w.vt_bad.data());
    w.dmg10 = {.vt0 = vt_dp, .cur_hp = 800.0F, .max_hp = 800.0F, .vt1 = vt_ds};
    w.dmg20 = {.vt0 = vt_dp, .cur_hp = 800.0F, .max_hp = 800.0F, .vt1 = vt_ds};
    w.dmg30 = {.vt0 = vt_dp, .cur_hp = 800.0F, .max_hp = 800.0F, .vt1 = vt_bad};
    w.dmg40 = {.vt0 = vt_dp, .cur_hp = 500.0F, .max_hp = 800.0F, .vt1 = vt_ds};
    w.occ_ref_nonempty[0] = 0x1234U;
    w.occ_slot_empty[0] = {};
    w.occ_slot_nonempty[0] = make_vec1(w.occ_ref_nonempty.data());
    init_world4_grid_and_objs(w);
    w.mgr_vt = {.slot0 = 0U, .find_by_id = &fake_find_obj_by_id};
    w.obj_mgr = {.vtable = &w.mgr_vt};
    w.settings = {.pad0 = 0U, .strategic_ptr = 0U};
    w.instance = {.pad0 = 0U, .obj_mgr = &w.obj_mgr, .settings = &w.settings};
    static_cast<void>(call_load_tactical_return(nullptr));
    static_cast<void>(call_sell_setup_occ(nullptr, false));
    FakePlaceRawResult probe_impl{.reason = 1U};
    FakePlaceRawResult probe_ai{.reason = 2U};
    FakePlaceRawResult probe_alt{.reason = 3U};
    static_cast<void>(call_validate_build_impl(nullptr, &probe_impl));
    static_cast<void>(call_validate_build_ai(nullptr, &probe_ai));
    static_cast<void>(call_validate_build_alt(nullptr, &probe_alt));
}

struct SpecBuf {
    char* data = nullptr;
    std::size_t cap = 0;
    std::size_t pos = 0;
};

inline bool append_hex_kv(SpecBuf& buf, std::string_view key, unsigned long val) {
    if (buf.pos >= buf.cap) {
        return false;
    }
    const int add =
        _snprintf(buf.data + buf.pos, buf.cap - buf.pos, "%.*s=0x%lx\n", static_cast<int>(key.size()), key.data(), val);
    if (add <= 0 || !std::cmp_less(add, buf.cap - buf.pos)) {
        return false;
    }
    buf.pos += static_cast<std::size_t>(add);
    return true;
}

inline bool append_helpers(SpecBuf& buf, bool bad_helper) {
    const std::array<const void*, carryover_spec::kHelperCount> helpers = {
        reinterpret_cast<const void*>(&fake_get_current_instance),
        reinterpret_cast<const void*>(&fake_get_comp_by_type_id),
        reinterpret_cast<const void*>(&fake_apply_damage),
        reinterpret_cast<const void*>(&fake_damage_ctx_ctor),
        reinterpret_cast<const void*>(&fake_damage_ctx_dtor),
        reinterpret_cast<const void*>(&fake_get_connector_points),
        reinterpret_cast<const void*>(&fake_get_adjacent_edges),
        reinterpret_cast<const void*>(&fake_get_object_on_edge),
        reinterpret_cast<const void*>(&fake_engine_free),
        reinterpret_cast<const void*>(&fake_get_object_type),
        reinterpret_cast<const void*>(&fake_get_type_comp),
        reinterpret_cast<const void*>(&fake_place_ent_default),
        reinterpret_cast<const void*>(&fake_place_ent_init),
        reinterpret_cast<const void*>(&fake_place_ent_dtor),
        reinterpret_cast<const void*>(&fake_find_snap<FakeRbTree*, const void*>),
        reinterpret_cast<const void*>(&fake_engine_alloc),
        reinterpret_cast<const void*>(&fake_set_clear),
        reinterpret_cast<const void*>(&fake_get_terrain_region_bits<float, float>),
    };
    for (std::size_t i = 0; i < helpers.size(); ++i) {
        std::array<char, 25> hex{};
        fake_step1::encode_hex(static_cast<const unsigned char*>(helpers[i]), 12U, bad_helper && i == 0U, hex.data());
        const std::string_view key = carryover_spec::kHelperKeys[i];
        const int add =
            _snprintf(buf.data + buf.pos, buf.cap - buf.pos, "%.*s=0x%lx:%s\n", static_cast<int>(key.size()),
                      key.data(), static_cast<unsigned long>(fake_step1::rva_of(helpers[i])), hex.data());
        if (add <= 0 || !std::cmp_less(add, buf.cap - buf.pos)) {
            return false;
        }
        buf.pos += static_cast<std::size_t>(add);
    }
    return true;
}

inline bool append_addrs_and_offsets(SpecBuf& buf) {
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    const Step4World& w = world4();
    const auto base_uptr = reinterpret_cast<std::uintptr_t>(base);
    const std::array<unsigned long, carryover_spec::kAddrCount> addrs = {
        fake_step1::rva_of(&w.tactical_region_id),
        fake_step1::rva_of(static_cast<const void*>(&w.comp_id_dmg_ptr)),
        fake_step1::rva_of(static_cast<const void*>(&w.comp_id_trench_ptr)),
        fake_step1::rva_of(static_cast<const void*>(&w.comp_id_struct_ptr)),
        fake_step1::rva_of(w.vt_dmg_primary.data()),
        fake_step1::rva_of(w.vt_dmg_secondary.data()),
        fake_step1::rva_of(w.vt_trench_primary.data()),
        fake_step1::rva_of(w.vt_trench_secondary.data()),
        static_cast<unsigned long>(w.ret_tactical_addr - base_uptr),
        fake_step1::rva_of(&w.rtti_player),
        fake_step1::rva_of(&w.type_comp_id_struct),
        fake_step1::rva_of(&w.type_comp_id_snap),
        fake_step1::rva_of(static_cast<const void*>(&w.comp_id_pos_ptr)),
        static_cast<unsigned long>(w.ret_sell_setup_occ_addr - base_uptr),
        static_cast<unsigned long>(w.ret_build_impl_addr - base_uptr),
        static_cast<unsigned long>(w.ret_build_ai_addr - base_uptr),
        static_cast<unsigned long>(w.ret_build_alt_addr - base_uptr),
    };
    for (std::size_t i = 0; i < addrs.size(); ++i) {
        if (!append_hex_kv(buf, carryover_spec::kAddrKeys[i], addrs[i])) {
            return false;
        }
    }
    const std::array<unsigned long, carryover_spec::kOffsetCount> offs = {
        static_cast<unsigned long>(offsetof(FakeInstance, obj_mgr)),
        static_cast<unsigned long>(offsetof(FakeObjMgrVtable, find_by_id)),
        static_cast<unsigned long>(offsetof(FakeDamageable, cur_hp)),
        static_cast<unsigned long>(offsetof(FakeDamageable, max_hp)),
        static_cast<unsigned long>(offsetof(FakeDamageable, vt1)),
        static_cast<unsigned long>(offsetof(FakeDamageCtx, flags)),
        static_cast<unsigned long>(offsetof(FakeTrench, occ_slots)),
        static_cast<unsigned long>(offsetof(FakeTrench, vt1)),
        static_cast<unsigned long>(offsetof(FakeInstance, settings)),
        static_cast<unsigned long>(offsetof(FakeSettings, strategic_ptr)),
        static_cast<unsigned long>(offsetof(FakeGameObject, id)),
        static_cast<unsigned long>(offsetof(FakeGameObject, flags)),
        static_cast<unsigned long>(offsetof(FakeGameObjectVtable, get_owner)),
        static_cast<unsigned long>(offsetof(FakePlayerVtable, get_grid)),
        static_cast<unsigned long>(offsetof(FakeGameObjectVtable, get_type_desc)),
        static_cast<unsigned long>(offsetof(FakeSnapCompType, required)),
        static_cast<unsigned long>(offsetof(FakePlaceEntity, ignore_set_tag)),
        static_cast<unsigned long>(sizeof(FakePlaceEntity)),
        static_cast<unsigned long>(4U * sizeof(FakePlaceEntity)),
        static_cast<unsigned long>(offsetof(FakeStructure, owner)),
        static_cast<unsigned long>(offsetof(FakePosition, x)),
        static_cast<unsigned long>(offsetof(FakePosition, y)),
        static_cast<unsigned long>(offsetof(FakePlaceEntity, x)),
        static_cast<unsigned long>(offsetof(FakePlaceEntity, y)),
        static_cast<unsigned long>(offsetof(FakePlaceRawResult, reason)),
    };
    for (std::size_t i = 0; i < offs.size(); ++i) {
        if (!append_hex_kv(buf, carryover_spec::kOffsetKeys[i], offs[i])) {
            return false;
        }
    }
    return true;
}

struct CarryoverSpecOpts {
    DWORD log_only = 1UL;
    bool bad_helper = false;
    bool bad_hook = false;
    bool with_remains = false;
    bool bad_remains = false;
};

inline int append_optional_remains_hook(SpecBuf& buf, bool bad_remains) {
    std::array<char, 33> rem_hex{};
    const auto* rem_fn = reinterpret_cast<const unsigned char*>(&fake_get_object_remains_lifetime);
    const unsigned long rem_patch = fake_step1::detect_patch_len(rem_fn);
    if (rem_patch < 5UL) {
        return 25;
    }
    fake_step1::encode_hex(rem_fn, 16U, bad_remains, rem_hex.data());
    const int add =
        _snprintf(buf.data + buf.pos, buf.cap - buf.pos,
                  "remains_lifetime_rva=0x%lx\nremains_lifetime_patch_len=%lu\nremains_lifetime_prologue=%s\n",
                  static_cast<unsigned long>(fake_step1::rva_of(rem_fn)), rem_patch, rem_hex.data());
    if (add <= 0 || !std::cmp_less(add, buf.cap - buf.pos)) {
        return 21;
    }
    buf.pos += static_cast<std::size_t>(add);
    return 0;
}

inline int append_core_carryover_hooks(SpecBuf& buf, DWORD image_size, CarryoverSpecOpts opts) {
    std::array<char, 33> rec_hex{};
    std::array<char, 33> cache_hex{};
    std::array<char, 33> load_hex{};
    std::array<char, 33> sell_hex{};
    std::array<char, 33> upg_hex{};
    std::array<char, 33> val_hex{};
    const auto* rec_fn = reinterpret_cast<const unsigned char*>(&fake_recreate_front_state);
    const auto* cache_fn = reinterpret_cast<const unsigned char*>(&fake_cache_data);
    const auto* load_fn = reinterpret_cast<const unsigned char*>(&fake_load_save);
    const auto* sell_fn = reinterpret_cast<const unsigned char*>(&fake_sell_structure);
    const auto* upg_fn = reinterpret_cast<const unsigned char*>(
        &fake_upgrade_structure<void*, const void*, void*, void*, void*, std::uint8_t, float>);
    const auto* val_fn = reinterpret_cast<const unsigned char*>(&fake_validate_place);
    const unsigned long rec_patch = fake_step1::detect_patch_len(rec_fn);
    const unsigned long cache_patch = fake_step1::detect_patch_len(cache_fn);
    const unsigned long load_patch = fake_step1::detect_patch_len(load_fn);
    const unsigned long sell_patch = fake_step1::detect_patch_len(sell_fn);
    const unsigned long upg_patch = fake_step1::detect_patch_len(upg_fn);
    const unsigned long val_patch = fake_step1::detect_patch_len(val_fn);
    if (rec_patch < 5UL || cache_patch < 5UL || load_patch < 5UL || sell_patch < 5UL || upg_patch < 5UL ||
        val_patch < 5UL) {
        return 25;
    }
    fake_step1::encode_hex(rec_fn, 16U, opts.bad_hook, rec_hex.data());
    fake_step1::encode_hex(cache_fn, 16U, false, cache_hex.data());
    fake_step1::encode_hex(load_fn, 16U, false, load_hex.data());
    fake_step1::encode_hex(sell_fn, 16U, false, sell_hex.data());
    fake_step1::encode_hex(upg_fn, 16U, false, upg_hex.data());
    fake_step1::encode_hex(val_fn, 16U, false, val_hex.data());
    const int head = _snprintf(
        buf.data, buf.cap,
        "schema=7\nbuild=17044257\nimage_size=0x%lx\nlog_only=%lu\n"
        "recreate_rva=0x%lx\nrecreate_patch_len=%lu\nrecreate_prologue=%s\n"
        "cache_data_rva=0x%lx\ncache_data_patch_len=%lu\ncache_data_prologue=%s\n"
        "load_save_rva=0x%lx\nload_save_patch_len=%lu\nload_save_prologue=%s\n"
        "sell_structure_rva=0x%lx\nsell_structure_patch_len=%lu\nsell_structure_prologue=%s\n"
        "upgrade_structure_rva=0x%lx\nupgrade_structure_patch_len=%lu\nupgrade_structure_prologue=%s\n"
        "validate_place_rva=0x%lx\nvalidate_place_patch_len=%lu\nvalidate_place_prologue=%s\n",
        static_cast<unsigned long>(image_size), opts.log_only, static_cast<unsigned long>(fake_step1::rva_of(rec_fn)),
        rec_patch, rec_hex.data(), static_cast<unsigned long>(fake_step1::rva_of(cache_fn)), cache_patch,
        cache_hex.data(), static_cast<unsigned long>(fake_step1::rva_of(load_fn)), load_patch, load_hex.data(),
        static_cast<unsigned long>(fake_step1::rva_of(sell_fn)), sell_patch, sell_hex.data(),
        static_cast<unsigned long>(fake_step1::rva_of(upg_fn)), upg_patch, upg_hex.data(),
        static_cast<unsigned long>(fake_step1::rva_of(val_fn)), val_patch, val_hex.data());
    if (head <= 0 || !std::cmp_less(head, buf.cap)) {
        return 21;
    }
    buf.pos = static_cast<std::size_t>(head);
    return 0;
}

inline int write_spec_buf_file(const Path& path, const SpecBuf& buf) {
    HANDLE f = CreateFileW(path.data(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f == INVALID_HANDLE_VALUE) {
        return 22;
    }
    DWORD written = 0;
    const auto len = static_cast<DWORD>(buf.pos);
    const bool ok = WriteFile(f, buf.data, len, &written, nullptr) != 0 && written == len;
    return (CloseHandle(f) != 0 && ok) ? 0 : 23;
}

inline int write_carryover_spec_file(const Path& path, CarryoverSpecOpts opts) {
    init_world4();
    const DWORD image_size = fake_step1::current_image_size(0);
    if (image_size == 0UL) {
        return 21;
    }
    std::array<char, carryover_spec::kMaxSpecBytes> raw{};
    SpecBuf buf{.data = raw.data(), .cap = raw.size(), .pos = 0U};
    if (const int core_rc = append_core_carryover_hooks(buf, image_size, opts); core_rc != 0) {
        return core_rc;
    }
    if (!append_helpers(buf, opts.bad_helper) || !append_addrs_and_offsets(buf)) {
        return 21;
    }
    if (opts.with_remains) {
        if (const int rem_rc = append_optional_remains_hook(buf, opts.bad_remains); rem_rc != 0) {
            return rem_rc;
        }
    }
    return write_spec_buf_file(path, buf);
}

inline int fake_before_cache_lua_cb(bridge::LuaState* state) {
    Step4World& w = world4();
    w.before_cache_cb_calls += 1;
    auto* vm = fake_step3::as_vm(state);
    if (fake_step3::invoke_prim(*vm, "Get_Native_Recreate_Suppressed", nullptr, 0, fake_step3::LuaNResults::kOne) ==
        bridge::kLuaOk) {
        const fake_step3::FakeVal sup = fake_step3::read_slot(vm, -1);
        vm->top -= 1;
        w.before_cache_saw_suppressed = sup.type == bridge::kLuaTBoolean && sup.bool_val == 1;
    }
    std::array<fake_step3::FakeVal, 2> args = {
        fake_step3::make_str("df_battle_out"),
        fake_step3::make_str("handoff=X1;hp=400"),
    };
    static_cast<void>(fake_step3::invoke_prim(*vm, "KV_Set", args.data(), 2, fake_step3::LuaNResults::kTwo));
    vm->top -= 2;
    return 0;
}

inline bool expect_err_prefix(fake_step3::FakeVm& vm, std::string_view name, const fake_step3::FakeVal* args, int nargs,
                              std::string_view prefix) {
    if (fake_step3::invoke_prim(vm, name, args, nargs, fake_step3::LuaNResults::kTwo) != bridge::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal v = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal e = fake_step3::read_slot(&vm, -1);
    vm.top -= 2;
    return v.type == bridge::kLuaTNil && std::string_view(e.str.data(), e.str_len).starts_with(prefix);
}

inline bool expect_bool_res(fake_step3::FakeVm& vm, std::string_view name, const fake_step3::FakeVal* args, int nargs,
                            bool expected) {
    if (fake_step3::invoke_prim(vm, name, args, nargs, fake_step3::LuaNResults::kOne) != bridge::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal v = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    return v.type == bridge::kLuaTBoolean && v.bool_val == (expected ? 1 : 0);
}

struct KvExpect {
    std::string_view key;
    std::string_view expected;
    bool want_nil = false;
};

inline bool expect_kv_value(fake_step3::FakeVm& vm, KvExpect spec) {
    const fake_step3::FakeVal k_arg = fake_step3::make_str(spec.key);
    if (fake_step3::invoke_prim(vm, "KV_Get", &k_arg, 1, fake_step3::LuaNResults::kOne) != bridge::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal got = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    if (spec.want_nil) {
        return got.type == bridge::kLuaTNil;
    }
    return got.type == bridge::kLuaTString && std::string_view(got.str.data(), got.str_len) == spec.expected;
}

struct ExpectedTrenchLink {
    int links_tid = -1;
    int idx = 0;
    double want_id = 0.0;
    double want_pt = 0.0;
};

inline bool check_trench_link(const fake_step3::FakeVm& vm, ExpectedTrenchLink exp) {
    const fake_step3::FakeVal row = fake_step3::table_get_int(&vm, {.tid = exp.links_tid, .index = exp.idx});
    if (row.type != bridge::kLuaTTable) {
        return false;
    }
    const fake_step3::FakeVal id_v = fake_step3::table_get_str(&vm, row.table_id, "id");
    const fake_step3::FakeVal pt_v = fake_step3::table_get_str(&vm, row.table_id, "point");
    return id_v.type == bridge::kLuaTNumber && id_v.num_val == exp.want_id && pt_v.type == bridge::kLuaTNumber &&
           pt_v.num_val == exp.want_pt;
}

inline int verify_step4_trench_links(fake_step3::FakeVm& vm) {
    using fake_step3::FakeVal;
    const FakeVal id10{.type = bridge::kLuaTNumber, .num_val = 10.0};
    if (fake_step3::invoke_prim(vm, "Get_Trench_Links", &id10, 1, fake_step3::LuaNResults::kOne) != bridge::kLuaOk) {
        return 65;
    }
    const FakeVal outer = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    if (outer.type != bridge::kLuaTTable || fake_step3::fake_raw_entry_count(&vm, outer.table_id) != 2) {
        return 65;
    }
    const FakeVal p0 = fake_step3::table_get_int(&vm, {.tid = outer.table_id, .index = 1});
    const FakeVal p1 = fake_step3::table_get_int(&vm, {.tid = outer.table_id, .index = 2});
    if (p0.type != bridge::kLuaTTable || p1.type != bridge::kLuaTTable) {
        return 65;
    }
    const FakeVal l0 = fake_step3::table_get_str(&vm, p0.table_id, "links");
    const FakeVal l1 = fake_step3::table_get_str(&vm, p1.table_id, "links");
    if (fake_step3::table_get_str(&vm, p0.table_id, "point").num_val != 0.0 ||
        fake_step3::table_get_str(&vm, p1.table_id, "point").num_val != 1.0 || l0.type != bridge::kLuaTTable ||
        l1.type != bridge::kLuaTTable || fake_step3::fake_raw_entry_count(&vm, l0.table_id) != 2 ||
        fake_step3::fake_raw_entry_count(&vm, l1.table_id) != 0) {
        return 65;
    }
    if (!check_trench_link(vm, {.links_tid = l0.table_id, .idx = 1, .want_id = 20.0, .want_pt = 1.0}) ||
        !check_trench_link(vm, {.links_tid = l0.table_id, .idx = 2, .want_id = 50.0, .want_pt = 0.0})) {
        return 65;
    }
    const FakeVal id30{.type = bridge::kLuaTNumber, .num_val = 30.0};
    const FakeVal id40{.type = bridge::kLuaTNumber, .num_val = 40.0};
    const FakeVal id70{.type = bridge::kLuaTNumber, .num_val = 70.0};
    const FakeVal id80{.type = bridge::kLuaTNumber, .num_val = 80.0};
    if (!expect_err_prefix(vm, "Get_Trench_Links", &id30, 1, "ERR_BAD_COMPONENT") ||
        !expect_err_prefix(vm, "Get_Trench_Links", &id40, 1, "ERR_BAD_COMPONENT") ||
        !expect_err_prefix(vm, "Get_Trench_Links", &id70, 1, "ERR_INCOMPLETE") ||
        !expect_err_prefix(vm, "Get_Trench_Links", &id80, 1, "ERR_TRUNCATED")) {
        return 65;
    }
    return world4().engine_alloc_balance == 0 ? 0 : 65;
}

struct PlaceArgs {
    std::string_view type_name;
    double owner_id = 155.0;
    double x = 100.0;
    double y = 200.0;
    double facing = 30.0;
};

inline std::array<fake_step3::FakeVal, 5> make_place_args(PlaceArgs p) {
    return {
        {
            fake_step3::make_str(p.type_name),
            {.type = bridge::kLuaTNumber, .num_val = p.owner_id},
            {.type = bridge::kLuaTNumber, .num_val = p.x},
            {.type = bridge::kLuaTNumber, .num_val = p.y},
            {.type = bridge::kLuaTNumber, .num_val = p.facing},
        },
    };
}

struct PlaceExpect {
    bool ok = false;
    std::string_view reason;
    double code = 0.0;
};

inline bool expect_place_res(fake_step3::FakeVm& vm, PlaceArgs p, PlaceExpect exp) {
    const auto args = make_place_args(p);
    if (fake_step3::invoke_prim(vm, "Check_Structure_Placement", args.data(), 5, fake_step3::LuaNResults::kThree) !=
        bridge::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok_v = fake_step3::read_slot(&vm, -3);
    const fake_step3::FakeVal rs_v = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal cd_v = fake_step3::read_slot(&vm, -1);
    vm.top -= 3;
    return ok_v.type == bridge::kLuaTBoolean && ok_v.bool_val == (exp.ok ? 1 : 0) && rs_v.type == bridge::kLuaTString &&
           std::string_view(rs_v.str.data(), rs_v.str_len) == exp.reason && cd_v.type == bridge::kLuaTNumber &&
           cd_v.num_val == exp.code;
}

inline int verify_step4_place_refusals(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    const auto ok_args = make_place_args({.type_name = "TRENCH_BASIC"});
    // Strategic instances (non-null strategic_ptr) must fail closed, while skirmish tactical (0x7FFF) is allowed.
    w.settings.strategic_ptr = 1U;
    if (!expect_err_prefix(vm, "Check_Structure_Placement", ok_args.data(), 5, "ERR_UNAVAILABLE")) {
        return 103;
    }
    w.settings.strategic_ptr = 0U;
    w.tactical_region_id = 0x7FFFU;
    if (!expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 100.0, .y = 200.0, .facing = 30.0},
                          {.ok = true, .reason = "Success", .code = 0.0})) {
        return 102;
    }
    w.tactical_region_id = 32U;
    const auto bad_chars = make_place_args({.type_name = "BAD TYPE!"});
    const auto bad_type = make_place_args({.type_name = "NO_SUCH_TYPE"});
    const auto non_struct = make_place_args({.type_name = "INFANTRY_UNIT"});
    const auto bad_owner = make_place_args({.type_name = "TRENCH_BASIC", .owner_id = 999.0});
    const auto del_owner = make_place_args({.type_name = "TRENCH_BASIC", .owner_id = 156.0});
    const auto non_player = make_place_args({.type_name = "TRENCH_BASIC", .owner_id = 10.0});
    const auto nan_x = make_place_args({.type_name = "TRENCH_BASIC", .x = std::numeric_limits<double>::quiet_NaN()});
    const auto huge_x = make_place_args({.type_name = "TRENCH_BASIC", .x = 2000000.0});
    if (!expect_err_prefix(vm, "Check_Structure_Placement", ok_args.data(), 4, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", bad_chars.data(), 5, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", bad_type.data(), 5, "ERR_BAD_TYPE") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", non_struct.data(), 5, "ERR_BAD_COMPONENT") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", bad_owner.data(), 5, "ERR_BAD_OBJECT") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", del_owner.data(), 5, "ERR_BAD_OBJECT") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", non_player.data(), 5, "ERR_BAD_COMPONENT") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", nan_x.data(), 5, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Check_Structure_Placement", huge_x.data(), 5, "ERR_ARG_RANGE")) {
        return 104;
    }
    return 0;
}

inline int verify_step4_placement_check(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    const float hp_before = w.dmg10.cur_hp;
    const int sell_before = w.struct10.sell_count;
    const int rec_before = w.recreate_calls;
    const int cache_before = w.cache_data_calls;
    if (const int ref_rc = verify_step4_place_refusals(vm); ref_rc != 0) {
        return ref_rc;
    }
    const int snap_before = w.find_snap_calls;
    constexpr float kWantSnapRad = 120.0F * 0.017453292519943295F;
    if (!expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 100.0, .y = 200.0, .facing = 30.0},
                          {.ok = true, .reason = "Success", .code = 0.0}) ||
        w.last_place_rz != 120.0F || w.last_place_flag0 != 1U || w.last_place_flag1 != 1U || !w.last_snap_ignore_null ||
        std::fabs(w.last_snap_rad - kWantSnapRad) > 1e-4F || w.find_snap_calls != snap_before + 1) {
        return 105;
    }
    if (!expect_place_res(vm, {.type_name = "BUNKER_FREE", .x = 100.0, .y = 200.0, .facing = 0.0},
                          {.ok = true, .reason = "Success", .code = 0.0}) ||
        w.last_place_rz != 90.0F || w.last_place_flag1 != 0U || w.find_snap_calls != snap_before + 1) {
        return 106;
    }
    if (!expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = -100.0},
                          {.ok = false, .reason = "Not Snapped", .code = 2.0}) ||
        w.last_place_flag1 != 0U ||
        !expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 200.0},
                          {.ok = false, .reason = "Object Collision", .code = 6.0}) ||
        !expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 300.0},
                          {.ok = false, .reason = "Terrain Collision", .code = 9.0}) ||
        !expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 400.0},
                          {.ok = false, .reason = "In Influence Zone", .code = 5.0}) ||
        !expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 500.0},
                          {.ok = false, .reason = "Failed Additional Constraint", .code = 13.0}) ||
        !expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 600.0},
                          {.ok = false, .reason = "Unknown", .code = 99.0})) {
        return 107;
    }
    w.tactical_region_id = 0x7FFFU;
    // Prove zero world mutations and zero leaked allocations or undestroyed placement entities.
    const bool untouched = w.dmg10.cur_hp == hp_before && w.struct10.sell_count == sell_before &&
                           w.recreate_calls == rec_before && w.cache_data_calls == cache_before &&
                           w.engine_alloc_balance == 0 && w.place_ent_balance == 0;
    return untouched ? 0 : 108;
}

struct RegionExpect {
    double region = 0.0;
    double cur_stars = 0.0;
    double max_stars = 0.0;
    double depth = 0.0;
    std::string_view faction;
    std::string_view holder;
};

inline bool expect_region_state(fake_step3::FakeVm& vm, RegionExpect exp) {
    const fake_step3::FakeVal arg{.type = bridge::kLuaTNumber, .num_val = exp.region};
    if (fake_step3::invoke_prim(vm, "Get_Region_State", &arg, 1, fake_step3::LuaNResults::kOne) != bridge::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal tbl = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    if (tbl.type != bridge::kLuaTTable) {
        return false;
    }
    const auto reg = fake_step3::table_get_str(&vm, tbl.table_id, "region");
    const auto cur = fake_step3::table_get_str(&vm, tbl.table_id, "cur_stars");
    const auto mx = fake_step3::table_get_str(&vm, tbl.table_id, "max_stars");
    const auto dep = fake_step3::table_get_str(&vm, tbl.table_id, "depth");
    const auto fac = fake_step3::table_get_str(&vm, tbl.table_id, "faction");
    const auto hld = fake_step3::table_get_str(&vm, tbl.table_id, "holder");
    return reg.type == bridge::kLuaTNumber && reg.num_val == exp.region && cur.type == bridge::kLuaTNumber &&
           cur.num_val == exp.cur_stars && mx.type == bridge::kLuaTNumber && mx.num_val == exp.max_stars &&
           dep.type == bridge::kLuaTNumber && dep.num_val == exp.depth && fac.type == bridge::kLuaTString &&
           std::string_view(fac.str.data(), fac.str_len) == exp.faction && hld.type == bridge::kLuaTString &&
           std::string_view(hld.str.data(), hld.str_len) == exp.holder;
}

class StrategicScope {
  public:
    explicit StrategicScope(std::uintptr_t& target) : slot_(&target), prev_(target) {
        *slot_ = 1U;
    }
    ~StrategicScope() {
        *slot_ = prev_;
    }
    StrategicScope(const StrategicScope&) = delete;
    StrategicScope& operator=(const StrategicScope&) = delete;
    StrategicScope(StrategicScope&&) = delete;
    StrategicScope& operator=(StrategicScope&&) = delete;

  private:
    std::uintptr_t* slot_;
    std::uintptr_t prev_;
};

inline bool verify_step4_region_state_non_strategic(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    const fake_step3::FakeVal r19{.type = bridge::kLuaTNumber, .num_val = 19.0};
    // Tactical instance (strategic_ptr == 0) and missing settings (menu) must fail closed with ERR_UNAVAILABLE.
    if (!expect_err_prefix(vm, "Get_Region_State", &r19, 1, "ERR_UNAVAILABLE")) {
        return false;
    }
    FakeSettings* const saved_settings = w.instance.settings;
    w.instance.settings = nullptr;
    const bool no_settings_refused = expect_err_prefix(vm, "Get_Region_State", &r19, 1, "ERR_UNAVAILABLE");
    w.instance.settings = saved_settings;
    return no_settings_refused;
}

inline int verify_step4_region_state(fake_step3::FakeVm& vm) {
    using fake_step3::FakeVal;
    if (!verify_step4_region_state_non_strategic(vm)) {
        return 177;
    }
    const StrategicScope strat_guard(world4().settings.strategic_ptr);
    const FakeVal r19{.type = bridge::kLuaTNumber, .num_val = 19.0};
    if (!expect_region_state(
            vm,
            {.region = 19.0, .cur_stars = 3.0, .max_stars = 4.0, .depth = 2.0, .faction = "ALLIED", .holder = "F1"}) ||
        !expect_region_state(
            vm,
            {.region = 32.0, .cur_stars = 4.0, .max_stars = 4.0, .depth = 1.0, .faction = "GERMAN", .holder = "F2"}) ||
        !expect_region_state(
            vm,
            {.region = 20.0, .cur_stars = 3.0, .max_stars = 4.0, .depth = 2.0, .faction = "GERMAN", .holder = "F2"})) {
        return 178;
    }
    // Live owner/star change (e.g. auto-resolve or holder flip) is immediately reflected.
    fake_step1::FakeWorld& w1 = fake_step1::globals().world;
    const std::uint32_t saved_owner = w1.att_comp.owner_id;
    const std::int32_t saved_stars = w1.att_comp.cur_stars;
    w1.att_comp.owner_id = 12U;
    w1.att_comp.cur_stars = 2;
    const bool bounced = expect_region_state(
        vm, {.region = 19.0, .cur_stars = 2.0, .max_stars = 4.0, .depth = 3.0, .faction = "GERMAN", .holder = "F2"});
    w1.att_comp.owner_id = saved_owner;
    w1.att_comp.cur_stars = saved_stars;
    if (!bounced) {
        return 179;
    }
    // Refusals: missing region, out-of-range IDs, wrong arg count/type, and corrupt component vtable.
    const std::array<FakeVal, 2> two_args = {
        FakeVal{.type = bridge::kLuaTNumber, .num_val = 19.0},
        FakeVal{.type = bridge::kLuaTNumber, .num_val = 20.0},
    };
    const FakeVal bad_zero{.type = bridge::kLuaTNumber, .num_val = 0.0};
    const FakeVal bad_hi{.type = bridge::kLuaTNumber, .num_val = 32767.0};
    const FakeVal bad_missing{.type = bridge::kLuaTNumber, .num_val = 999.0};
    const FakeVal bad_str = fake_step3::make_str("19");
    if (!expect_err_prefix(vm, "Get_Region_State", nullptr, 0, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Get_Region_State", two_args.data(), 2, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Get_Region_State", &bad_str, 1, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Get_Region_State", &bad_zero, 1, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Get_Region_State", &bad_hi, 1, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Get_Region_State", &bad_missing, 1, "ERR_BAD_OBJECT")) {
        return 180;
    }
    const std::uint64_t saved_vt = w1.att_comp.vtable;
    w1.att_comp.vtable = 0U;
    const bool bad_vt_refused = expect_err_prefix(vm, "Get_Region_State", &r19, 1, "ERR_BAD_COMPONENT");
    w1.att_comp.vtable = saved_vt;
    return bad_vt_refused ? 0 : 181;
}

inline int verify_step4_reads(fake_step3::FakeVm& vm) {
    using fake_step3::FakeVal;
    if (fake_step3::invoke_prim(vm, "Get_Info", nullptr, 0, fake_step3::LuaNResults::kOne) != bridge::kLuaOk) {
        return 60;
    }
    const int info_tid = fake_step3::read_slot(&vm, -1).table_id;
    vm.top -= 1;
    if (fake_step3::table_get_str(&vm, info_tid, "carryover").bool_val != 1) {
        return 61;
    }
    const FakeVal id10{.type = bridge::kLuaTNumber, .num_val = 10.0};
    if (fake_step3::invoke_prim(vm, "Get_Object_Health", &id10, 1, fake_step3::LuaNResults::kTwo) != bridge::kLuaOk) {
        return 62;
    }
    const FakeVal hp_cur = fake_step3::read_slot(&vm, -2);
    const FakeVal hp_max = fake_step3::read_slot(&vm, -1);
    vm.top -= 2;
    if (hp_cur.num_val != 800.0 || hp_max.num_val != 800.0) {
        return 62;
    }
    const FakeVal id30{.type = bridge::kLuaTNumber, .num_val = 30.0};
    if (!expect_err_prefix(vm, "Get_Object_Health", &id30, 1, "ERR_BAD_COMPONENT")) {
        return 63;
    }
    const FakeVal id20{.type = bridge::kLuaTNumber, .num_val = 20.0};
    if (!expect_bool_res(vm, "Get_Trench_Occupied", &id10, 1, false) ||
        !expect_bool_res(vm, "Get_Trench_Occupied", &id20, 1, true)) {
        return 64;
    }
    if (const int links_rc = verify_step4_trench_links(vm); links_rc != 0) {
        return links_rc;
    }
    if (const int reg_rc = verify_step4_region_state(vm); reg_rc != 0) {
        return reg_rc;
    }
    return verify_step4_placement_check(vm);
}

inline std::array<fake_step3::FakeVal, 2> make_hp_args(double obj_id, double hp) {
    return {
        fake_step3::FakeVal{.type = bridge::kLuaTNumber, .num_val = obj_id},
        fake_step3::FakeVal{.type = bridge::kLuaTNumber, .num_val = hp},
    };
}

inline bool register_before_cache(fake_step3::FakeVm& vm) {
    const fake_step3::FakeVal cb_val{
        .type = bridge::kLuaTFunction,
        .closure_id = fake_step3::new_closure(&vm, &fake_before_cache_lua_cb, 0),
    };
    return expect_bool_res(vm, "On_Before_Cache_Tactical", &cb_val, 1, true);
}

inline bool register_and_trigger_before_cache(fake_step3::FakeVm& vm) {
    if (!register_before_cache(vm)) {
        return false;
    }
    world4().tactical_region_id = 32U;
    fake_cache_data(&world4().instance);
    return true;
}

struct ScopedArgs {
    bool allow = false;
    double region = 0.0;
    double depth = 0.0;
    const char* side = "ALLIED";
};

inline std::array<fake_step3::FakeVal, 4> make_scoped_recreate_args(ScopedArgs a) {
    return {
        {
            {.type = bridge::kLuaTBoolean, .bool_val = a.allow ? 1 : 0},
            {.type = bridge::kLuaTNumber, .num_val = a.region},
            {.type = bridge::kLuaTNumber, .num_val = a.depth},
            fake_step3::make_str(a.side),
        },
    };
}

inline std::array<fake_step3::FakeVal, 5> make_count_recreate_args(ScopedArgs a, double count) {
    const auto base = make_scoped_recreate_args(a);
    return {{base[0], base[1], base[2], base[3], {.type = bridge::kLuaTNumber, .num_val = count}}};
}

struct RuleArgs {
    double region = 32.0;
    double depth = 1.0;
    const char* side = "ALLIED";
    const char* leaf = nullptr;
};

inline std::array<fake_step3::FakeVal, 4> make_rule_args(RuleArgs r) {
    const fake_step3::FakeVal leaf_val =
        r.leaf != nullptr ? fake_step3::make_str(r.leaf) : fake_step3::FakeVal{.type = bridge::kLuaTNil};
    return {
        {
            {.type = bridge::kLuaTNumber, .num_val = r.region},
            {.type = bridge::kLuaTNumber, .num_val = r.depth},
            fake_step3::make_str(r.side),
            leaf_val,
        },
    };
}

inline std::array<fake_step3::FakeVal, 6> make_leaf_recreate_args(ScopedArgs a, double count, const char* leaf) {
    const auto base = make_count_recreate_args(a, count);
    return {{base[0], base[1], base[2], base[3], base[4], fake_step3::make_str(leaf)}};
}

struct SuppressedExpect {
    double region = 0.0;
    double depth = 0.0;
    const char* side = "ALLIED";
    double count = 0.0;
    bool count_nil = false;
    const char* leaf = nullptr;
};

inline bool expect_suppressed_res(fake_step3::FakeVm& vm, SuppressedExpect want) {
    const bool want_leaf = want.leaf != nullptr;
    constexpr int kResCount = 6;
    if (fake_step3::invoke_prim(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, fake_step3::LuaNResults::kSix) !=
        bridge::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok = fake_step3::read_slot(&vm, -kResCount);
    const fake_step3::FakeVal reg = fake_step3::read_slot(&vm, -(kResCount - 1));
    const fake_step3::FakeVal dep = fake_step3::read_slot(&vm, -(kResCount - 2));
    const fake_step3::FakeVal side = fake_step3::read_slot(&vm, -(kResCount - 3));
    const fake_step3::FakeVal cnt = fake_step3::read_slot(&vm, -(kResCount - 4));
    const fake_step3::FakeVal leaf = fake_step3::read_slot(&vm, -1);
    vm.top -= kResCount;
    const bool cnt_ok = want.count_nil ? (cnt.type == bridge::kLuaTNil)
                                       : (cnt.type == bridge::kLuaTNumber && cnt.num_val == want.count);
    const bool leaf_ok =
        want_leaf ? (leaf.type == bridge::kLuaTString && std::string_view(leaf.str.data(), leaf.str_len) == want.leaf)
                  : (leaf.type == bridge::kLuaTNil);
    return ok.type == bridge::kLuaTBoolean && ok.bool_val == 1 && reg.type == bridge::kLuaTNumber &&
           reg.num_val == want.region && dep.type == bridge::kLuaTNumber && dep.num_val == want.depth &&
           side.type == bridge::kLuaTString && std::string_view(side.str.data(), side.str_len) == want.side && cnt_ok &&
           leaf_ok;
}

struct VetoCircleArg {
    double x = 0.0;
    double y = 0.0;
    double r = 0.0;
};

inline std::array<fake_step3::FakeVal, 3> make_veto_args(VetoCircleArg c) {
    return {
        {
            {.type = bridge::kLuaTNumber, .num_val = c.x},
            {.type = bridge::kLuaTNumber, .num_val = c.y},
            {.type = bridge::kLuaTNumber, .num_val = c.r},
        },
    };
}

template <std::size_t N>
inline bool expect_add_veto_arr(fake_step3::FakeVm& vm, const std::array<fake_step3::FakeVal, N>& args,
                                double want_count) {
    if (fake_step3::invoke_prim(vm, "Add_Work_Veto_Circle", args.data(), static_cast<int>(N),
                                fake_step3::LuaNResults::kTwo) != bridge::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal ok = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal cnt = fake_step3::read_slot(&vm, -1);
    vm.top -= 2;
    return ok.type == bridge::kLuaTBoolean && ok.bool_val == 1 && cnt.type == bridge::kLuaTNumber &&
           cnt.num_val == want_count;
}

inline bool expect_add_veto_ok(fake_step3::FakeVm& vm, VetoCircleArg c, double want_count) {
    const auto args = make_veto_args(c);
    return expect_add_veto_arr(vm, args, want_count);
}

struct SynthPos {
    float x = 0.0F;
    float y = 0.0F;
};

inline std::array<unsigned char, (4U * sizeof(FakePlaceEntity)) + 16U> make_synth_place_query(SynthPos pos) {
    std::array<unsigned char, (4U * sizeof(FakePlaceEntity)) + 16U> buf{};
    auto* slot0 = reinterpret_cast<FakePlaceEntity*>(buf.data());
    slot0->player = &world4().obj155;
    slot0->x = pos.x;
    slot0->y = pos.y;
    const std::size_t flags_off = 4U * sizeof(FakePlaceEntity);
    buf[flags_off] = 1U;
    buf[flags_off + 1U] = 1U;
    return buf;
}

inline void free_place_result_eff(FakePlaceRawResult& res) {
    if (res.eff.first != 0U) {
        void* ptr = nullptr;
        std::memcpy(static_cast<void*>(&ptr), &res.eff.first, sizeof(ptr));
        fake_engine_free(ptr);
        res.eff = {};
    }
}

inline void cycle_vm1_sandbox();

inline int verify_step4_work_veto_log_only(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    if (!expect_add_veto_ok(vm, {.x = 100.0, .y = 200.0, .r = 150.0}, 1.0)) {
        return 160;
    }
    // In log_only=1, all three hooks observe and log dry_run=1 refused=0 without blocking the callee.
    const int sell_before = w.struct10.sell_count;
    const int upg_before = w.upgrade_calls;
    const int val_before = w.validate_place_calls;
    if (!call_sell_user(&w.struct10, false) || w.struct10.sell_count != sell_before + 1) {
        return 161;
    }
    if (call_fake_upgrade(&w.obj10) != 777U || w.upgrade_calls != upg_before + 1) {
        return 162;
    }
    const auto q_in = make_synth_place_query({.x = 100.0F, .y = 200.0F});
    FakePlaceRawResult res{};
    const bool build_ok = call_validate_build_impl(q_in.data(), &res);
    free_place_result_eff(res);
    if (!build_ok || res.reason != 0U || w.validate_place_calls != val_before + 1) {
        return 163;
    }
    if (!expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 100.0, .y = 200.0, .facing = 30.0},
                          {.ok = true, .reason = "Success", .code = 0.0})) {
        return 163;
    }
    if (!expect_bool_res(vm, "Clear_Work_Veto_Circles", nullptr, 0, true) || w.engine_alloc_balance != 0) {
        return 164;
    }
    return 0;
}

inline int verify_step4_work_veto_args_and_cap(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    const fake_step3::FakeVal one_arg{.type = bridge::kLuaTNumber, .num_val = 1.0};
    const auto ok_args = make_veto_args({.x = 100.0, .y = 200.0, .r = 150.0});
    std::array<fake_step3::FakeVal, 3> bad_type = ok_args;
    bad_type[0] = fake_step3::make_str("x");
    const auto bad_r0 = make_veto_args({.x = 100.0, .y = 200.0, .r = 0.0});
    const auto bad_rneg = make_veto_args({.x = 100.0, .y = 200.0, .r = -5.0});
    const auto bad_rbig = make_veto_args({.x = 100.0, .y = 200.0, .r = 200000.0});
    const auto bad_nan = make_veto_args({.x = std::numeric_limits<double>::quiet_NaN(), .y = 200.0, .r = 100.0});
    if (!expect_err_prefix(vm, "Clear_Work_Veto_Circles", &one_arg, 1, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", ok_args.data(), 2, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_type.data(), 3, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_nan.data(), 3, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_r0.data(), 3, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_rneg.data(), 3, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_rbig.data(), 3, "ERR_ARG_RANGE")) {
        return 165;
    }
    // Strategic instance must fail closed with ERR_UNAVAILABLE.
    w.settings.strategic_ptr = 1U;
    const bool strat_refused = expect_err_prefix(vm, "Add_Work_Veto_Circle", ok_args.data(), 3, "ERR_UNAVAILABLE");
    w.settings.strategic_ptr = 0U;
    if (!strat_refused || !expect_bool_res(vm, "Clear_Work_Veto_Circles", nullptr, 0, true)) {
        return 166;
    }
    for (std::uint32_t i = 0U; i < kMaxVetoCircles; ++i) {
        if (!expect_add_veto_ok(vm, {.x = static_cast<double>(i * 10U), .y = 0.0, .r = 50.0},
                                static_cast<double>(i + 1U))) {
            return 167;
        }
    }
    if (!expect_err_prefix(vm, "Add_Work_Veto_Circle", ok_args.data(), 3, "ERR_VETO_FULL") ||
        !expect_bool_res(vm, "Clear_Work_Veto_Circles", nullptr, 0, true)) {
        return 168;
    }
    return 0;
}

inline int verify_step4_veto_sell_and_upgrade(Step4World& w) {
    // 1) Sell: user sell inside circle refused; outside allowed; setup-occ caller & force_sell=true exempt.
    const int sell10 = w.struct10.sell_count;
    const int sell20 = w.struct20.sell_count;
    const bool sell_in_refused = !call_sell_user(&w.struct10, false) && w.struct10.sell_count == sell10;
    const bool sell_out_ok = call_sell_user(&w.struct20, false) && w.struct20.sell_count == sell20 + 1;
    const bool sell_occ_ok = call_sell_setup_occ(&w.struct10, false) && w.struct10.sell_count == sell10 + 1;
    const bool sell_force_ok = call_sell_user(&w.struct10, true) && w.struct10.sell_count == sell10 + 2;
    // Unreadable owner pointer on struct_comp must fail closed without faulting and pass through to orig sell.
    FakeStructure bad_owner_struct{};
    constexpr std::uintptr_t kUnreadableAddr = 0x1000U;
    std::memcpy(static_cast<void*>(&bad_owner_struct.owner), &kUnreadableAddr, sizeof(bad_owner_struct.owner));
    const bool sell_bad_owner_ok = call_sell_user(&bad_owner_struct, false) && bad_owner_struct.sell_count == 1;
    if (!sell_in_refused || !sell_out_ok || !sell_occ_ok || !sell_force_ok || !sell_bad_owner_ok) {
        return 170;
    }
    // 2) Upgrade: inside circle refused (returns 0xFFFF invalid sentinel); outside allowed (returns 777).
    const int upg = w.upgrade_calls;
    const bool upg_in_refused = call_fake_upgrade(&w.obj10) == 0xFFFFU && w.upgrade_calls == upg;
    const bool upg_out_ok = call_fake_upgrade(&w.obj20) == 777U && w.upgrade_calls == upg + 1;
    return (upg_in_refused && upg_out_ok) ? 0 : 171;
}

inline int verify_step4_veto_build(fake_step3::FakeVm& vm, const Step4World& w) {
    // 3) Build: all 3 build callers refused inside circle with reason=13; non-build caller, outside circle, and
    // Lua Check_Structure_Placement (which calls orig_validate_place directly) all succeed.
    const auto q_in = make_synth_place_query({.x = 100.0F, .y = 200.0F});
    const auto q_out = make_synth_place_query({.x = 100.0F, .y = 600.0F});
    const int val_calls = w.validate_place_calls;
    FakePlaceRawResult r_impl{};
    FakePlaceRawResult r_ai{};
    FakePlaceRawResult r_alt{};
    if (call_validate_build_impl(q_in.data(), &r_impl) || r_impl.reason != 13U ||
        call_validate_build_ai(q_in.data(), &r_ai) || r_ai.reason != 13U ||
        call_validate_build_alt(q_in.data(), &r_alt) || r_alt.reason != 13U || w.validate_place_calls != val_calls) {
        return 172;
    }
    FakePlaceRawResult r_nonbuild{};
    const bool nb_ok = call_validate_non_build(q_in.data(), &r_nonbuild);
    free_place_result_eff(r_nonbuild);
    FakePlaceRawResult r_outside{};
    const bool out_ok = call_validate_build_impl(q_out.data(), &r_outside);
    free_place_result_eff(r_outside);
    const bool lua_ok = expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 100.0, .y = 200.0, .facing = 30.0},
                                         {.ok = true, .reason = "Success", .code = 0.0});
    if (!nb_ok || r_nonbuild.reason != 0U || !out_ok || r_outside.reason != 0U ||
        w.validate_place_calls != val_calls + 3 || !lua_ok) {
        return 173;
    }
    return 0;
}

inline bool expect_sell10_allowed(Step4World& w) {
    const int before = w.struct10.sell_count;
    return call_sell_user(&w.struct10, false) && w.struct10.sell_count == before + 1;
}

inline int verify_step4_veto_auto_clear(fake_step3::FakeVm& vm, Step4World& w) {
    constexpr VetoCircleArg kCircle{.x = 100.0, .y = 200.0, .r = 150.0};
    // 4) Auto-clear on Cache_Data, Load_Save, Recreate, and all-VMs-closed.
    fake_cache_data(&w.instance);
    if (!expect_sell10_allowed(w)) {
        return 174;
    }
    if (!expect_add_veto_ok(vm, kCircle, 1.0) || !call_load_manual(&w.obj_mgr) || !expect_sell10_allowed(w)) {
        return 175;
    }
    if (!expect_add_veto_ok(vm, kCircle, 1.0)) {
        return 176;
    }
    fake_recreate_front_state(&w.instance);
    if (!expect_sell10_allowed(w)) {
        return 176;
    }
    if (!expect_add_veto_ok(vm, kCircle, 1.0)) {
        return 177;
    }
    cycle_vm1_sandbox();
    return (expect_sell10_allowed(w) && w.engine_alloc_balance == 0) ? 0 : 177;
}

inline std::array<fake_step3::FakeVal, 4> make_veto_args4(VetoCircleArg c, fake_step3::FakeVal fourth) {
    const auto base = make_veto_args(c);
    return {{base[0], base[1], base[2], fourth}};
}

struct VetoMaskExpect {
    VetoCircleArg circle{};
    double mask = 0.0;
    double want_count = 0.0;
};

inline bool expect_add_veto_mask_ok(fake_step3::FakeVm& vm, VetoMaskExpect req) {
    const auto args = make_veto_args4(req.circle, {.type = bridge::kLuaTNumber, .num_val = req.mask});
    return expect_add_veto_arr(vm, args, req.want_count);
}

inline int verify_step4_veto_mask_args(fake_step3::FakeVm& vm) {
    constexpr auto kBit23 = static_cast<double>(1U << 23U);
    constexpr VetoCircleArg kBase{.x = 0.0, .y = 0.0, .r = 100.0};
    const auto a4 = make_veto_args4(kBase, {.type = bridge::kLuaTNumber, .num_val = kBit23});
    const std::array<fake_step3::FakeVal, 5> too_many = {{a4[0], a4[1], a4[2], a4[3], a4[0]}};
    const auto bad_str = make_veto_args4(kBase, fake_step3::make_str("mask"));
    const auto bad_frac = make_veto_args4(kBase, {.type = bridge::kLuaTNumber, .num_val = 1.5});
    const auto bad_neg = make_veto_args4(kBase, {.type = bridge::kLuaTNumber, .num_val = -1.0});
    const auto bad_big = make_veto_args4(kBase, {.type = bridge::kLuaTNumber, .num_val = 4294967296.0});
    const auto nil_mask = make_veto_args4({.x = 100.0, .y = 200.0, .r = 150.0}, {.type = bridge::kLuaTNil});
    if (!expect_err_prefix(vm, "Add_Work_Veto_Circle", too_many.data(), 5, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_str.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_frac.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_neg.data(), 4, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Add_Work_Veto_Circle", bad_big.data(), 4, "ERR_ARG_RANGE") ||
        !expect_add_veto_arr(vm, nil_mask, 1.0)) {
        return 178;
    }
    return expect_bool_res(vm, "Clear_Work_Veto_Circles", nullptr, 0, true) ? 0 : 178;
}

inline bool verify_step4_veto_sector_probes(fake_step3::FakeVm& vm) {
    return expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = -4280.0, .y = -5320.0, .facing = 0.0},
                            {.ok = true, .reason = "Success", .code = 0.0}) &&
           expect_place_res(vm, {.type_name = "TRENCH_BASIC", .x = 520.0, .y = -5320.0, .facing = 0.0},
                            {.ok = true, .reason = "Success", .code = 0.0});
}

inline int verify_step4_veto_sector_seam(fake_step3::FakeVm& vm, Step4World& w) {
    constexpr auto kBit23 = static_cast<double>(1U << 23U);
    if (!expect_add_veto_mask_ok(
            vm, {.circle = {.x = -1800.0, .y = -5320.0, .r = 2200.0}, .mask = kBit23, .want_count = 1.0})) {
        return 179;
    }
    const auto q_sec = make_synth_place_query({.x = -4280.0F, .y = -5320.0F});
    const auto q_ovl = make_synth_place_query({.x = 360.0F, .y = -5320.0F});
    const auto q_leg = make_synth_place_query({.x = 520.0F, .y = -5320.0F});
    const auto q_hom = make_synth_place_query({.x = -1800.0F, .y = -5920.0F});
    const int val_before = w.validate_place_calls;
    FakePlaceRawResult r_sec_i{};
    FakePlaceRawResult r_sec_a{};
    FakePlaceRawResult r_sec_w{};
    FakePlaceRawResult r_ovl{};
    FakePlaceRawResult r_hom_c{};
    if (call_validate_build_impl(q_sec.data(), &r_sec_i) || r_sec_i.reason != 13U ||
        call_validate_build_ai(q_sec.data(), &r_sec_a) || r_sec_a.reason != 13U ||
        call_validate_build_alt(q_sec.data(), &r_sec_w) || r_sec_w.reason != 13U ||
        call_validate_build_impl(q_ovl.data(), &r_ovl) || r_ovl.reason != 13U ||
        call_validate_build_impl(q_hom.data(), &r_hom_c) || r_hom_c.reason != 13U ||
        w.validate_place_calls != val_before) {
        return 180;
    }
    FakePlaceRawResult r_leg{};
    const bool leg_ok = call_validate_build_impl(q_leg.data(), &r_leg);
    free_place_result_eff(r_leg);
    if (!leg_ok || r_leg.reason != 0U || w.validate_place_calls != val_before + 1 ||
        !verify_step4_veto_sector_probes(vm)) {
        return 181;
    }
    const float saved_x = w.pos10.x;
    const float saved_y = w.pos10.y;
    w.pos10.x = -4280.0F;
    w.pos10.y = -5320.0F;
    const int sell_b = w.struct10.sell_count;
    const int upg_b = w.upgrade_calls;
    const bool sec_su_ok = !call_sell_user(&w.struct10, false) && w.struct10.sell_count == sell_b &&
                           call_fake_upgrade(&w.obj10) == 0xFFFFU && w.upgrade_calls == upg_b;
    w.pos10.x = saved_x;
    w.pos10.y = saved_y;
    if (!sec_su_ok || !expect_bool_res(vm, "Clear_Work_Veto_Circles", nullptr, 0, true)) {
        return 182;
    }
    if (!expect_add_veto_mask_ok(vm, {.circle = {.x = 0.0, .y = 0.0, .r = 0.0}, .mask = kBit23, .want_count = 1.0})) {
        return 183;
    }
    FakePlaceRawResult r_hom{};
    const bool hom_ok = call_validate_build_impl(q_hom.data(), &r_hom);
    free_place_result_eff(r_hom);
    FakePlaceRawResult r_sec2{};
    const bool sec2_refused = !call_validate_build_impl(q_sec.data(), &r_sec2) && r_sec2.reason == 13U;
    return (hom_ok && r_hom.reason == 0U && sec2_refused &&
            expect_bool_res(vm, "Clear_Work_Veto_Circles", nullptr, 0, true))
               ? 0
               : 184;
}

inline int verify_step4_veto_sector_mask(fake_step3::FakeVm& vm, Step4World& w) {
    if (const int rc = verify_step4_veto_mask_args(vm); rc != 0) {
        return rc;
    }
    return verify_step4_veto_sector_seam(vm, w);
}

inline int verify_step4_work_veto_live(fake_step3::FakeVm& vm) {
    if (const int arg_rc = verify_step4_work_veto_args_and_cap(vm); arg_rc != 0) {
        return arg_rc;
    }
    Step4World& w = world4();
    if (!expect_add_veto_ok(vm, {.x = 100.0, .y = 200.0, .r = 150.0}, 1.0)) {
        return 169;
    }
    if (const int su_rc = verify_step4_veto_sell_and_upgrade(w); su_rc != 0) {
        return su_rc;
    }
    if (const int b_rc = verify_step4_veto_build(vm, w); b_rc != 0) {
        return b_rc;
    }
    if (const int ac_rc = verify_step4_veto_auto_clear(vm, w); ac_rc != 0) {
        return ac_rc;
    }
    return verify_step4_veto_sector_mask(vm, w);
}

inline int verify_step4_log_only(fake_step3::FakeVm& vm) {
    using fake_step3::FakeVal;
    const FakeVal f_val{.type = bridge::kLuaTBoolean, .bool_val = 0};
    const auto allied_args =
        make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"});
    const auto german_args =
        make_scoped_recreate_args({.allow = false, .region = 19.0, .depth = 2.0, .side = "GERMAN"});
    const auto counted_args =
        make_count_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"}, 0.0);
    const auto depth1_args = make_leaf_recreate_args({.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"},
                                                     0.0, "SYNTH_MAP_LONG_NAME_1916");
    const auto rule_leaf =
        make_rule_args({.region = 32.0, .depth = 1.0, .side = "ALLIED", .leaf = "SYNTH_MAP_LONG_NAME_1916"});
    const auto rule_ovr = make_rule_args({.region = 32.0, .depth = 2.0, .side = "ALLIED"});
    const auto rule_d1_ovr = make_rule_args({.region = 32.0, .depth = 1.0, .side = "ALLIED"});
    if (!expect_err_prefix(vm, "Set_Native_Recreate", &f_val, 1, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", allied_args.data(), 4, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", german_args.data(), 4, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", counted_args.data(), 5, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", depth1_args.data(), 6, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", rule_leaf.data(), 4, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", rule_ovr.data(), 3, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", rule_d1_ovr.data(), 4, "ERR_LOG_ONLY") ||
        !expect_err_prefix(vm, "Clear_Native_Recreate_Rules", nullptr, 0, "ERR_LOG_ONLY") ||
        !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 66;
    }
    const auto hp_args = make_hp_args(10.0, 400.0);
    if (!expect_err_prefix(vm, "Set_Object_Health", hp_args.data(), 2, "ERR_LOG_ONLY") ||
        world4().dmg10.cur_hp != 800.0F) {
        return 67;
    }
    const FakeVal id10{.type = bridge::kLuaTNumber, .num_val = 10.0};
    const FakeVal id20{.type = bridge::kLuaTNumber, .num_val = 20.0};
    if (!expect_err_prefix(vm, "Remove_Structure", &id10, 1, "ERR_LOG_ONLY") || world4().struct10.sell_count != 0 ||
        !expect_err_prefix(vm, "Remove_Structure", &id20, 1, "ERR_OCCUPIED")) {
        return 68;
    }
    if (const int veto_rc = verify_step4_work_veto_log_only(vm); veto_rc != 0) {
        return veto_rc;
    }
    if (!register_and_trigger_before_cache(vm)) {
        return 70;
    }
    return (world4().before_cache_cb_calls == 1 && world4().cache_data_calls == 1) ? 0 : 71;
}

inline int verify_step4_hp_ranges(fake_step3::FakeVm& vm) {
    const std::array<double, 4> bad_hps = {0.0, 900.0, 600.0, std::numeric_limits<double>::quiet_NaN()};
    for (const double hp : bad_hps) {
        const auto args = make_hp_args(40.0, hp);
        if (!expect_err_prefix(vm, "Set_Object_Health", args.data(), 2, "ERR_ARG_RANGE")) {
            return 87;
        }
    }
    return world4().dmg40.cur_hp == 500.0F ? 0 : 88;
}

inline int verify_step4_manual_load_resets(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    // Same-caller manual load after engine persistence reset (region_id == 0x7FFF) must clear KV and not arm return.
    fake_cache_data(&w.instance);
    w.tactical_region_id = 0x7FFFU;
    if (!call_load_tactical_return(&w.obj_mgr) || !expect_bool_res(vm, "Is_Tactical_Return", nullptr, 0, false) ||
        !expect_kv_value(vm, {.key = "df_battle_out", .expected = "", .want_nil = true})) {
        return 83;
    }
    w.tactical_region_id = 32U;
    const fake_step3::FakeVal nil_val{.type = bridge::kLuaTNil};
    if (!expect_bool_res(vm, "On_Before_Cache_Tactical", &nil_val, 1, true)) {
        return 84;
    }
    fake_cache_data(&w.instance);
    if (w.before_cache_cb_calls != 2) {
        return 84;
    }
    // Manual load also resets any pending Set_Native_Recreate(false) so it cannot leak across saves.
    const fake_step3::FakeVal f_val{.type = bridge::kLuaTBoolean, .bool_val = 0};
    const int before_recreate = w.recreate_calls;
    if (!expect_bool_res(vm, "Set_Native_Recreate", &f_val, 1, true) || !call_load_manual(&w.obj_mgr) ||
        !expect_bool_res(vm, "Is_Tactical_Return", nullptr, 0, false) ||
        !expect_kv_value(vm, {.key = "df_battle_out", .expected = "", .want_nil = true})) {
        return 85;
    }
    fake_recreate_front_state(&w.instance);
    return w.recreate_calls == before_recreate + 1 ? 0 : 86;
}

inline int verify_step4_tactical_return(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    if (!register_before_cache(vm)) {
        return 78;
    }
    // Strategic-exit Cache_Data (non-null strategic_ptr) must not fire before-cache or mark battle_cached.
    w.settings.strategic_ptr = 1U;
    w.tactical_region_id = 32U;
    fake_cache_data(&w.instance);
    if (w.before_cache_cb_calls != 0 || !call_load_tactical_return(&w.obj_mgr) ||
        !expect_bool_res(vm, "Is_Tactical_Return", nullptr, 0, false)) {
        return 78;
    }
    w.settings.strategic_ptr = 0U;
    // Arm & suppress once before Cache_Data so the battle-end callback observes true, then Cache_Data clears it.
    const auto a0 = make_count_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"}, 0.0);
    if (!expect_bool_res(vm, "Set_Native_Recreate", a0.data(), 5, true)) {
        return 79;
    }
    static_cast<void>(fake_step1::call_stage<4>(101U, 1U));
    fake_recreate_front_state(&w.instance);
    w.before_cache_saw_suppressed = false;
    fake_cache_data(&w.instance);
    if (w.before_cache_cb_calls != 1 || !w.before_cache_saw_suppressed ||
        !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false) ||
        !call_load_tactical_return(&w.obj_mgr)) {
        return 79;
    }
    if (!expect_bool_res(vm, "Is_Tactical_Return", nullptr, 0, true) ||
        !expect_kv_value(vm, {.key = "df_battle_out", .expected = "handoff=X1;hp=400", .want_nil = false})) {
        return 80;
    }
    if (!expect_bool_res(vm, "Consume_Tactical_Return", nullptr, 0, true) ||
        !expect_bool_res(vm, "Consume_Tactical_Return", nullptr, 0, false)) {
        return 82;
    }
    return verify_step4_manual_load_resets(vm);
}

inline int verify_step4_scoped_args(fake_step3::FakeVm& vm) {
    const auto base = make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"});
    const auto bad_true = make_scoped_recreate_args({.allow = true, .region = 20.0, .depth = 2.0, .side = "ALLIED"});
    const auto bad_depth = make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 1.0, .side = "ALLIED"});
    const auto bad_region = make_scoped_recreate_args({.allow = false, .region = 0.0, .depth = 2.0, .side = "ALLIED"});
    const auto bad_any = make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ANY"});
    const auto bad_case = make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "allied"});
    const auto bad_side = make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "FRENCH"});
    const auto bad_empty = make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = ""});
    std::array<fake_step3::FakeVal, 4> bad_side_type = base;
    bad_side_type[3] = {.type = bridge::kLuaTNumber, .num_val = 1.0};
    const auto bad_true5 = make_count_recreate_args({.allow = true, .region = 20.0, .depth = 2.0, .side = "ALLIED"}, 0);
    const auto bad_neg_cnt =
        make_count_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"}, -1.0);
    const auto bad_frac_cnt =
        make_count_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"}, 1.5);
    const auto bad_hi_cnt =
        make_count_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"}, 65536.0);
    const auto bad_nan_cnt = make_count_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"},
                                                      std::numeric_limits<double>::quiet_NaN());
    std::array<fake_step3::FakeVal, 5> bad_cnt_type = bad_neg_cnt;
    bad_cnt_type[4] = fake_step3::make_str("0");
    const auto bad_depth1_5 =
        make_count_recreate_args({.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"}, 0.0);
    const auto bad_depth2_6 = make_leaf_recreate_args({.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"},
                                                      0.0, "SYNTH_MAP_DEEP_1918");
    const auto bad_true6 = make_leaf_recreate_args({.allow = true, .region = 32.0, .depth = 1.0, .side = "ALLIED"}, 0.0,
                                                   "SYNTH_MAP_LONG_NAME_1916");
    const auto bad_leaf_empty =
        make_leaf_recreate_args({.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"}, 0.0, "");
    const auto bad_leaf_chars =
        make_leaf_recreate_args({.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"}, 0.0, "BAD MAP");
    std::array<fake_step3::FakeVal, 6> bad_leaf_type = bad_leaf_empty;
    bad_leaf_type[5] = {.type = bridge::kLuaTNumber, .num_val = 1.0};
    const std::array<fake_step3::FakeVal, 7> too_many = {
        {
            base[0],
            base[1],
            base[2],
            base[3],
            {.type = bridge::kLuaTNumber, .num_val = 0.0},
            fake_step3::make_str("SYNTH_SHORT"),
            {.type = bridge::kLuaTNumber, .num_val = 1.0},
        },
    };
    const fake_step3::FakeVal one_arg{.type = bridge::kLuaTNumber, .num_val = 1.0};
    if (!expect_err_prefix(vm, "Set_Native_Recreate", base.data(), 2, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", too_many.data(), 7, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_true.data(), 3, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_true.data(), 4, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_true5.data(), 5, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_true6.data(), 6, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_depth.data(), 3, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_depth.data(), 4, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_depth1_5.data(), 5, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_depth2_6.data(), 6, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_region.data(), 3, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_region.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_side_type.data(), 4, "ERR_ARG_TYPE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_any.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_case.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_side.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_empty.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_cnt_type.data(), 5, "ERR_ARG_TYPE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_neg_cnt.data(), 5, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_frac_cnt.data(), 5, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_hi_cnt.data(), 5, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_nan_cnt.data(), 5, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_leaf_type.data(), 6, "ERR_ARG_TYPE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_leaf_empty.data(), 6, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate", bad_leaf_chars.data(), 6, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Get_Native_Recreate_Suppressed", &one_arg, 1, "ERR_ARG_COUNT")) {
        return 89;
    }
    return 0;
}

struct ScopedProbe {
    double region = 0.0;
    double depth = 0.0;
    const char* side = "ALLIED";
    bool do_launch = false;
    std::uint32_t obj_id = 0;
    std::uint32_t front = 0;
};

inline bool arm_and_run_scoped_recreate(fake_step3::FakeVm& vm, ScopedProbe p) {
    const auto args = make_scoped_recreate_args({.allow = false, .region = p.region, .depth = p.depth, .side = p.side});
    if (!expect_bool_res(vm, "Set_Native_Recreate", args.data(), 4, true)) {
        return false;
    }
    if (p.do_launch) {
        static_cast<void>(fake_step1::call_stage<4>(p.obj_id, p.front));
    }
    fake_recreate_front_state(&world4().instance);
    return true;
}

inline int verify_step4_scoped_mismatches(fake_step3::FakeVm& vm, int base_calls) {
    Step4World& w = world4();
    // Each probe must refuse suppression (incrementing recreate_calls) AND consume its request:
    // 1) Wrong side (GERMAN requested, ALLIED launch)
    // 2) Wrong side (ALLIED requested, GERMAN launch)
    // 3) Mismatched region
    // 4) Non-overridden depth=1 Allied launch
    // 5) Non-overridden depth=2 German launch
    const std::array<ScopedProbe, 5> mismatches = {
        {
            {.region = 20.0, .depth = 2.0, .side = "GERMAN", .do_launch = true, .obj_id = 101U, .front = 1U},
            {.region = 19.0, .depth = 2.0, .side = "ALLIED", .do_launch = true, .obj_id = 202U, .front = 0U},
            {.region = 32.0, .depth = 2.0, .side = "ALLIED", .do_launch = true, .obj_id = 101U, .front = 1U},
            {.region = 32.0, .depth = 2.0, .side = "ALLIED", .do_launch = true, .obj_id = 101U, .front = 0U},
            {.region = 20.0, .depth = 2.0, .side = "GERMAN", .do_launch = true, .obj_id = 202U, .front = 1U},
        },
    };
    int expected_calls = base_calls + 2;
    for (std::size_t i = 0; i < mismatches.size(); ++i) {
        ++expected_calls;
        if (!arm_and_run_scoped_recreate(vm, mismatches[i]) || w.recreate_calls != expected_calls) {
            return 93 + static_cast<int>(i);
        }
    }
    // Missing launch record refuses and consumes; subsequent matching launch must not suppress.
    const ScopedProbe stale_req{.region = 20.0, .depth = 2.0, .side = "ALLIED", .do_launch = false};
    ++expected_calls;
    if (!arm_and_run_scoped_recreate(vm, stale_req) || w.recreate_calls != expected_calls) {
        return 98;
    }
    static_cast<void>(fake_step1::call_stage<4>(101U, 1U));
    fake_recreate_front_state(&w.instance);
    return w.recreate_calls == expected_calls + 1 ? 0 : 99;
}

struct CountProbe {
    ScopedArgs scope{};
    double count = 0.0;
    std::uint32_t obj_id = 0;
    std::uint32_t front = 0;
};

inline bool run_count_bound_probe(fake_step3::FakeVm& vm, CountProbe p) {
    const auto args = make_count_recreate_args(p.scope, p.count);
    if (!expect_bool_res(vm, "Set_Native_Recreate", args.data(), 5, true)) {
        return false;
    }
    static_cast<void>(fake_step1::call_stage<4>(p.obj_id, p.front));
    fake_recreate_front_state(&world4().instance);
    return true;
}

inline constexpr CountProbe kAlliedCountProbe = {
    .scope = {.allow = false, .region = 20.0, .depth = 2.0, .side = "ALLIED"},
    .count = 0.0,
    .obj_id = 101U,
    .front = 1U,
};

inline CountProbe german_count_probe(double count) {
    return {
        .scope = {.allow = false, .region = 19.0, .depth = 2.0, .side = "GERMAN"},
        .count = count,
        .obj_id = 202U,
        .front = 0U,
    };
}

inline int verify_step4_count_bound_match(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    if (!expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 108;
    }
    w.settings.strategic_ptr = 1U;
    if (!expect_err_prefix(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, "ERR_UNAVAILABLE")) {
        w.settings.strategic_ptr = 0U;
        return 109;
    }
    w.settings.strategic_ptr = 0U;

    const int expected_calls = w.recreate_calls;
    if (!run_count_bound_probe(vm, kAlliedCountProbe)) {
        return 110;
    }
    if (w.recreate_calls != expected_calls ||
        !expect_suppressed_res(vm, {.region = 20.0, .depth = 2.0, .side = "ALLIED", .count = 0.0}) ||
        !expect_suppressed_res(vm, {.region = 20.0, .depth = 2.0, .side = "ALLIED", .count = 0.0})) {
        return 111;
    }
    w.settings.strategic_ptr = 1U;
    if (!expect_err_prefix(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, "ERR_UNAVAILABLE")) {
        w.settings.strategic_ptr = 0U;
        return 112;
    }
    w.settings.strategic_ptr = 0U;
    fake_cache_data(&w.instance);
    return expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false) ? 0 : 113;
}

struct GermanCountCase {
    std::int32_t actual = 0;
    double target = 0.0;
};

inline bool run_german_count_case(fake_step3::FakeVm& vm, GermanCountCase tc) {
    fake_step1::FakeWorld& w1 = fake_step1::globals().world;
    const std::int32_t saved = w1.def_counts[0];
    w1.def_counts[0] = tc.actual;
    const bool ok = run_count_bound_probe(vm, german_count_probe(tc.target));
    w1.def_counts[0] = saved;
    return ok;
}

inline int verify_step4_count_bound_german(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    int expected_calls = w.recreate_calls;
    if (!run_german_count_case(vm, {.actual = 3, .target = 3.0}) || w.recreate_calls != expected_calls ||
        !expect_suppressed_res(vm, {.region = 19.0, .depth = 2.0, .side = "GERMAN", .count = 3.0})) {
        return 115;
    }
    static_cast<void>(fake_step1::call_stage<4>(202U, 0U));
    if (!expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 116;
    }
    fake_recreate_front_state(&w.instance);
    ++expected_calls;
    return w.recreate_calls == expected_calls ? 0 : 117;
}

inline int verify_step4_count_bound_refusals(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    int expected_calls = w.recreate_calls;
    if (!run_german_count_case(vm, {.actual = 3, .target = 2.0}) || w.recreate_calls != ++expected_calls ||
        !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 119;
    }
    if (!run_german_count_case(vm, {.actual = -1, .target = 0.0}) || w.recreate_calls != ++expected_calls ||
        !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 121;
    }
    if (!run_count_bound_probe(vm, kAlliedCountProbe) || w.recreate_calls != expected_calls ||
        !expect_suppressed_res(vm, {.region = 20.0, .depth = 2.0, .side = "ALLIED", .count = 0.0}) ||
        !call_load_manual(&w.obj_mgr) || !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 123;
    }
    return 0;
}

inline int verify_step4_scoped_recreate(fake_step3::FakeVm& vm) {
    if (const int arg_rc = verify_step4_scoped_args(vm); arg_rc != 0) {
        return arg_rc;
    }
    Step4World& w = world4();
    const int base_calls = w.recreate_calls;
    // Matching Allied override suppresses once, then auto-resets.
    const ScopedProbe match_a = {
        .region = 20.0,
        .depth = 2.0,
        .side = "ALLIED",
        .do_launch = true,
        .obj_id = 101U,
        .front = 1U,
    };
    if (!arm_and_run_scoped_recreate(vm, match_a) || w.recreate_calls != base_calls) {
        return 91;
    }
    static_cast<void>(fake_step1::call_stage<4>(101U, 1U));
    fake_recreate_front_state(&w.instance);
    if (w.recreate_calls != base_calls + 1) {
        return 92;
    }
    // Matching German override suppresses once, then auto-resets.
    const ScopedProbe match_g = {
        .region = 19.0,
        .depth = 2.0,
        .side = "GERMAN",
        .do_launch = true,
        .obj_id = 202U,
        .front = 0U,
    };
    if (!arm_and_run_scoped_recreate(vm, match_g) || w.recreate_calls != base_calls + 1) {
        return 102;
    }
    static_cast<void>(fake_step1::call_stage<4>(202U, 0U));
    fake_recreate_front_state(&w.instance);
    if (w.recreate_calls != base_calls + 2) {
        return 103;
    }
    // Legacy 3-argument form stays strictly Allied-only: suppresses Allied (20,2) once, refuses German (19,2).
    const auto legacy_a = make_scoped_recreate_args({.allow = false, .region = 20.0, .depth = 2.0});
    if (!expect_bool_res(vm, "Set_Native_Recreate", legacy_a.data(), 3, true)) {
        return 104;
    }
    static_cast<void>(fake_step1::call_stage<4>(101U, 1U));
    fake_recreate_front_state(&w.instance);
    if (w.recreate_calls != base_calls + 2) {
        return 105;
    }
    const auto legacy_g = make_scoped_recreate_args({.allow = false, .region = 19.0, .depth = 2.0});
    if (!expect_bool_res(vm, "Set_Native_Recreate", legacy_g.data(), 3, true)) {
        return 106;
    }
    static_cast<void>(fake_step1::call_stage<4>(202U, 0U));
    fake_recreate_front_state(&w.instance);
    if (w.recreate_calls != base_calls + 3) {
        return 107;
    }
    return verify_step4_scoped_mismatches(vm, base_calls + 1);
}

inline void cycle_vm1_sandbox() {
    fake_step3::FakeVm& vm1 = fake_step3::world().vm1;
    fake_step3::fake_lua_close(fake_step3::as_lua(&vm1));
    fake_step3::fake_call_global_function(&fake_step3::world().managed1, "PG_Initialize_Sandbox", nullptr);
}

inline int verify_step4_count_bound_nil_and_vm_close(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    fake_step1::FakeWorld& w1 = fake_step1::globals().world;
    const int expected_calls = w.recreate_calls;
    const std::int32_t saved_cnt = w1.def_counts[0];
    w1.def_counts[0] = -1;
    const auto g4 = make_scoped_recreate_args({.allow = false, .region = 19.0, .depth = 2.0, .side = "GERMAN"});
    const bool armed = expect_bool_res(vm, "Set_Native_Recreate", g4.data(), 4, true);
    if (armed) {
        static_cast<void>(fake_step1::call_stage<4>(202U, 0U));
        fake_recreate_front_state(&w.instance);
    }
    w1.def_counts[0] = saved_cnt;
    if (!armed || w.recreate_calls != expected_calls ||
        !expect_suppressed_res(vm, {.region = 19.0, .depth = 2.0, .side = "GERMAN", .count_nil = true})) {
        return 124;
    }
    // Closing all Lua VMs without Cache_Data or Load_Save (e.g. quit to main menu) must clear confirmation.
    cycle_vm1_sandbox();
    return expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false) ? 0 : 125;
}

struct Depth1Probe {
    ScopedArgs scope{};
    double count = 0.0;
    const char* leaf = "";
    std::uint32_t obj_id = 0;
    std::uint32_t front = 0;
};

inline bool run_depth1_probe(fake_step3::FakeVm& vm, Depth1Probe p) {
    const auto args = make_leaf_recreate_args(p.scope, p.count, p.leaf);
    if (!expect_bool_res(vm, "Set_Native_Recreate", args.data(), 6, true)) {
        return false;
    }
    static_cast<void>(fake_step1::call_stage<4>(p.obj_id, p.front));
    fake_recreate_front_state(&world4().instance);
    return true;
}

inline int verify_step4_depth1_stock_matches(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    int expected_calls = w.recreate_calls;
    // Allied stock depth=1 (case-insensitive input normalizes to uppercase leaf in confirmation).
    const Depth1Probe allied_ok = {
        .scope = {.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"},
        .count = 0.0,
        .leaf = "synth_map_long_name_1916",
        .obj_id = 101U,
        .front = 0U,
    };
    if (!run_depth1_probe(vm, allied_ok) || w.recreate_calls != expected_calls ||
        !expect_suppressed_res(
            vm, {.region = 32.0, .depth = 1.0, .side = "ALLIED", .count = 0.0, .leaf = "SYNTH_MAP_LONG_NAME_1916"})) {
        return 126;
    }
    // Strategic still rejects Get_Native_Recreate_Suppressed even while depth-1 confirmation is latched.
    w.settings.strategic_ptr = 1U;
    if (!expect_err_prefix(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, "ERR_UNAVAILABLE")) {
        w.settings.strategic_ptr = 0U;
        return 127;
    }
    w.settings.strategic_ptr = 0U;
    // One-shot auto-reset: next launch + recreate runs stock recreate and clears confirmation.
    static_cast<void>(fake_step1::call_stage<4>(101U, 0U));
    fake_recreate_front_state(&w.instance);
    if (w.recreate_calls != ++expected_calls ||
        !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 128;
    }
    // German stock depth=1 (deep_obj 303 front 1 -> region 32, depth 1, count 1, leaf SYNTH_SHORT).
    const Depth1Probe german_ok = {
        .scope = {.allow = false, .region = 32.0, .depth = 1.0, .side = "GERMAN"},
        .count = 1.0,
        .leaf = "SYNTH_SHORT",
        .obj_id = 303U,
        .front = 1U,
    };
    if (!run_depth1_probe(vm, german_ok) || w.recreate_calls != expected_calls ||
        !expect_suppressed_res(vm,
                               {.region = 32.0, .depth = 1.0, .side = "GERMAN", .count = 1.0, .leaf = "SYNTH_SHORT"})) {
        return 129;
    }
    fake_cache_data(&w.instance);
    return expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false) ? 0 : 130;
}

inline int verify_step4_depth1_stock_refusals(fake_step3::FakeVm& vm) {
    const Step4World& w = world4();
    fake_step1::FakeWorld& w1 = fake_step1::globals().world;
    int expected_calls = w.recreate_calls;
    const std::array<Depth1Probe, 4> bad_probes = {
        {
            // Wrong leaf name
            {
                .scope = {.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"},
                .count = 0.0,
                .leaf = "SYNTH_SHORT",
                .obj_id = 101U,
                .front = 0U,
            },
            // Wrong battle_count
            {
                .scope = {.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"},
                .count = 1.0,
                .leaf = "SYNTH_MAP_LONG_NAME_1916",
                .obj_id = 101U,
                .front = 0U,
            },
            // Wrong side
            {
                .scope = {.allow = false, .region = 32.0, .depth = 1.0, .side = "GERMAN"},
                .count = 0.0,
                .leaf = "SYNTH_MAP_LONG_NAME_1916",
                .obj_id = 101U,
                .front = 0U,
            },
            // Overridden depth=2 launch must never satisfy depth=1 stock-leaf scope
            {
                .scope = {.allow = false, .region = 20.0, .depth = 1.0, .side = "ALLIED"},
                .count = 0.0,
                .leaf = "SYNTH_MAP_DEEP_1918",
                .obj_id = 101U,
                .front = 1U,
            },
        },
    };
    for (std::size_t i = 0; i < bad_probes.size(); ++i) {
        if (!run_depth1_probe(vm, bad_probes[i]) || w.recreate_calls != ++expected_calls ||
            !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
            return 131 + static_cast<int>(i);
        }
    }
    // Strategic stock instance at depth=1 must fail closed (leaf_valid == false).
    const Depth1Probe exact_allied = {
        .scope = {.allow = false, .region = 32.0, .depth = 1.0, .side = "ALLIED"},
        .count = 0.0,
        .leaf = "SYNTH_MAP_LONG_NAME_1916",
        .obj_id = 101U,
        .front = 0U,
    };
    w1.inst_primary.is_strategic = 1U;
    const bool strat_ran = run_depth1_probe(vm, exact_allied);
    w1.inst_primary.is_strategic = 0U;
    if (!strat_ran || w.recreate_calls != ++expected_calls ||
        !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 135;
    }
    // Corrupt vtable stock instance at depth=1 must fail closed (leaf_valid == false).
    const std::uint64_t saved_vt = w1.inst_primary.vtable;
    w1.inst_primary.vtable = 0U;
    const bool bad_vt_ran = run_depth1_probe(vm, exact_allied);
    w1.inst_primary.vtable = saved_vt;
    if (!bad_vt_ran || w.recreate_calls != ++expected_calls ||
        !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 136;
    }
    return 0;
}

struct RuleLaunch {
    std::int32_t cur_stars = -1;
    std::int32_t max_stars = 4;
    std::int32_t count = 0;
    std::uint32_t obj_id = 101U;
    std::uint32_t front = 0U;
    bool close_vm_before_recreate = false;
};

inline void apply_rule_stars(fake_step1::FakeRegionComp& comp, std::int32_t& count_slot, RuleLaunch t) {
    if (t.cur_stars >= 0) {
        comp.cur_stars = t.cur_stars;
        comp.max_stars = t.max_stars;
    }
    count_slot = t.count;
}

inline void run_rule_launch(RuleLaunch t) {
    fake_step1::FakeWorld& w1 = fake_step1::globals().world;
    const std::int32_t saved_stars = w1.def_comp.cur_stars;
    const std::int32_t saved_max = w1.def_comp.max_stars;
    const std::int32_t saved_att_stars = w1.att_comp.cur_stars;
    const std::int32_t saved_att_max = w1.att_comp.max_stars;
    const std::int32_t saved_att0 = w1.att_counts[0];
    const std::int32_t saved_def0 = w1.def_counts[0];
    const std::int32_t saved_deep1 = w1.deep_counts[1];
    if (t.obj_id == 101U && t.front == 0U) {
        apply_rule_stars(w1.def_comp, w1.att_counts[0], t);
    } else if (t.obj_id == 202U && t.front == 0U) {
        apply_rule_stars(w1.att_comp, w1.def_counts[0], t);
    } else if (t.obj_id == 303U && t.front == 1U) {
        apply_rule_stars(w1.def_comp, w1.deep_counts[1], t);
    }
    static_cast<void>(fake_step1::call_stage<4>(t.obj_id, t.front));
    if (t.close_vm_before_recreate) {
        cycle_vm1_sandbox();
    }
    fake_recreate_front_state(&world4().instance);
    w1.def_comp.cur_stars = saved_stars;
    w1.def_comp.max_stars = saved_max;
    w1.att_comp.cur_stars = saved_att_stars;
    w1.att_comp.max_stars = saved_att_max;
    w1.att_counts[0] = saved_att0;
    w1.def_counts[0] = saved_def0;
    w1.deep_counts[1] = saved_deep1;
}

inline bool set_rule_ok(fake_step3::FakeVm& vm, RuleArgs r, int nargs = 4) {
    const auto args = make_rule_args(r);
    return expect_bool_res(vm, "Set_Native_Recreate_Rule", args.data(), nargs, true);
}

inline bool launch_rule_suppressed(fake_step3::FakeVm& vm, RuleLaunch launch, int expected_calls,
                                   SuppressedExpect want) {
    run_rule_launch(launch);
    return world4().recreate_calls == expected_calls && expect_suppressed_res(vm, want);
}

inline bool launch_rule_unsuppressed(fake_step3::FakeVm& vm, RuleLaunch launch, int& expected_calls) {
    run_rule_launch(launch);
    ++expected_calls;
    return world4().recreate_calls == expected_calls &&
           expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false);
}

inline int verify_step4_standing_rule_args(fake_step3::FakeVm& vm) {
    const fake_step3::FakeVal one_arg{.type = bridge::kLuaTNumber, .num_val = 1.0};
    const auto base = make_rule_args({.region = 32.0, .depth = 2.0, .side = "ALLIED"});
    const auto bad_reg0 = make_rule_args({.region = 0.0, .depth = 2.0, .side = "ALLIED"});
    const auto bad_reg_hi = make_rule_args({.region = 32767.0, .depth = 2.0, .side = "ALLIED"});
    const auto bad_dep0 = make_rule_args({.region = 32.0, .depth = 0.0, .side = "ALLIED"});
    const auto bad_dep_hi = make_rule_args({.region = 32.0, .depth = 17.0, .side = "ALLIED"});
    const auto bad_side = make_rule_args({.region = 32.0, .depth = 2.0, .side = "ANY"});
    const auto bad_leaf_empty = make_rule_args({.region = 32.0, .depth = 1.0, .side = "ALLIED", .leaf = ""});
    const auto bad_leaf_chars = make_rule_args({.region = 32.0, .depth = 1.0, .side = "ALLIED", .leaf = "BAD MAP"});
    std::array<fake_step3::FakeVal, 4> bad_side_type = base;
    bad_side_type[2] = {.type = bridge::kLuaTNumber, .num_val = 1.0};
    std::array<fake_step3::FakeVal, 4> bad_leaf_type = base;
    bad_leaf_type[3] = {.type = bridge::kLuaTNumber, .num_val = 1.0};
    const std::array<fake_step3::FakeVal, 5> too_many = {{base[0], base[1], base[2], base[3], one_arg}};
    if (!expect_err_prefix(vm, "Clear_Native_Recreate_Rules", &one_arg, 1, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", base.data(), 2, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", too_many.data(), 5, "ERR_ARG_COUNT") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_reg0.data(), 3, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_reg_hi.data(), 3, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_dep0.data(), 3, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_dep_hi.data(), 3, "ERR_ARG_RANGE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_side_type.data(), 3, "ERR_ARG_TYPE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_side.data(), 3, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_leaf_type.data(), 4, "ERR_ARG_TYPE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_leaf_empty.data(), 4, "ERR_ARG_VALUE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", bad_leaf_chars.data(), 4, "ERR_ARG_VALUE")) {
        return 137;
    }
    return 0;
}

inline int verify_step4_standing_multi_and_dated(fake_step3::FakeVm& vm) {
    int expected_calls = world4().recreate_calls;
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 1.0, .side = "ALLIED", .leaf = "SYNTH_MAP_LONG_NAME_1916"}) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 1.0, .side = "ALLIED", .leaf = "SYNTH_SHORT"}) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 3.0, .side = "ALLIED"}, 3) ||
        !set_rule_ok(vm, {.region = 20.0, .depth = 2.0, .side = "ALLIED"}, 3) ||
        !set_rule_ok(vm, {.region = 19.0, .depth = 2.0, .side = "GERMAN"}, 3)) {
        return 138;
    }
    // Duplicates rejected (case-insensitive leaf duplicate and override duplicate).
    const auto dup_leaf =
        make_rule_args({.region = 32.0, .depth = 1.0, .side = "ALLIED", .leaf = "synth_map_long_name_1916"});
    const auto dup_ovr = make_rule_args({.region = 32.0, .depth = 3.0, .side = "ALLIED"});
    if (!expect_err_prefix(vm, "Set_Native_Recreate_Rule", dup_leaf.data(), 4, "ERR_DUPLICATE") ||
        !expect_err_prefix(vm, "Set_Native_Recreate_Rule", dup_ovr.data(), 4, "ERR_DUPLICATE")) {
        return 139;
    }
    // Region 20 suppresses without consuming rules; Region 32 leaf 1 and leaf 2 both match and retain actual leaf.
    if (!launch_rule_suppressed(vm, {.obj_id = 101U, .front = 1U}, expected_calls,
                                {.region = 20.0, .depth = 2.0, .side = "ALLIED", .count = 0.0}) ||
        !launch_rule_suppressed(
            vm, {.cur_stars = 4, .count = 0, .obj_id = 101U, .front = 0U}, expected_calls,
            {.region = 32.0, .depth = 1.0, .side = "ALLIED", .count = 0.0, .leaf = "SYNTH_MAP_LONG_NAME_1916"})) {
        return 140;
    }
    fake_step1::FakeWorld& w1 = fake_step1::globals().world;
    const fake_step1::FakeInstance saved_primary = w1.inst_primary;
    w1.inst_primary = w1.inst_alt;
    const bool leaf2_ok =
        launch_rule_suppressed(vm, {.cur_stars = 4, .count = 2, .obj_id = 101U, .front = 0U}, expected_calls,
                               {.region = 32.0, .depth = 1.0, .side = "ALLIED", .count = 2.0, .leaf = "SYNTH_SHORT"});
    w1.inst_primary = saved_primary;
    if (!leaf2_ok) {
        return 141;
    }
    // D2 tie stays native (not in rules); D3 suppresses even with unreadable battle_count=-1; Region 19 still armed.
    if (!launch_rule_unsuppressed(vm, {.cur_stars = 3, .count = 2, .obj_id = 101U, .front = 0U}, expected_calls) ||
        !launch_rule_suppressed(vm, {.cur_stars = 2, .count = -1, .obj_id = 101U, .front = 0U}, expected_calls,
                                {.region = 32.0, .depth = 3.0, .side = "ALLIED", .count_nil = true}) ||
        !launch_rule_suppressed(vm, {.obj_id = 202U, .front = 0U}, expected_calls,
                                {.region = 19.0, .depth = 2.0, .side = "GERMAN", .count = 0.0})) {
        return 142;
    }
    return 0;
}

inline int verify_step4_standing_deep_and_d1(fake_step3::FakeVm& vm) {
    int expected_calls = world4().recreate_calls;
    // D3 -> {D2, D4}: D3 tie unsuppressed, D2 and D4 both suppress; Strategic->Tactical VM close preserves rules.
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 2.0, .side = "ALLIED"}, 3) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 4.0, .side = "ALLIED"}, 3) ||
        !launch_rule_unsuppressed(vm, {.cur_stars = 2, .count = 3, .obj_id = 101U, .front = 0U}, expected_calls) ||
        !launch_rule_suppressed(
            vm, {.cur_stars = 3, .count = 4, .obj_id = 101U, .front = 0U, .close_vm_before_recreate = true},
            expected_calls, {.region = 32.0, .depth = 2.0, .side = "ALLIED", .count = 4.0}) ||
        !launch_rule_suppressed(vm, {.cur_stars = 1, .count = 5, .obj_id = 101U, .front = 0U}, expected_calls,
                                {.region = 32.0, .depth = 4.0, .side = "ALLIED", .count = 5.0})) {
        return 143;
    }
    // Deepest depth (D4 -> D3 only): D4 tie unsuppressed, D3 retreat suppresses.
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 3.0, .side = "ALLIED"}, 3) ||
        !launch_rule_unsuppressed(vm, {.cur_stars = 1, .count = 6, .obj_id = 101U, .front = 0U}, expected_calls) ||
        !launch_rule_suppressed(vm, {.cur_stars = 2, .count = 7, .obj_id = 101U, .front = 0U}, expected_calls,
                                {.region = 32.0, .depth = 3.0, .side = "ALLIED", .count = 7.0})) {
        return 144;
    }
    // D1 override rule rejects non-overridden D1; custom XML D1 leaf matches and retains custom leaf.
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 1.0, .side = "ALLIED"}, 4) ||
        !launch_rule_unsuppressed(vm, {.cur_stars = 4, .count = 8, .obj_id = 101U, .front = 0U}, expected_calls) ||
        !set_rule_ok(vm, {.region = 32.0, .depth = 1.0, .side = "ALLIED", .leaf = "SYNTH_MAP_DEEP_1918"})) {
        return 145;
    }
    fake_step1::FakeWorld& w1 = fake_step1::globals().world;
    const fake_step1::FakeInstance saved_primary = w1.inst_primary;
    w1.inst_primary = w1.inst_deep;
    const bool custom_d1_ok = launch_rule_suppressed(
        vm, {.cur_stars = 4, .count = 9, .obj_id = 101U, .front = 0U}, expected_calls,
        {.region = 32.0, .depth = 1.0, .side = "ALLIED", .count = 9.0, .leaf = "SYNTH_MAP_DEEP_1918"});
    w1.inst_primary = saved_primary;
    if (!custom_d1_ok) {
        return 146;
    }
    // Overridden D1 (19:1 GERMAN mapped in step2.maps): leaf-bound rule rejects; override nil rule suppresses.
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true) ||
        !set_rule_ok(vm, {.region = 19.0, .depth = 1.0, .side = "GERMAN", .leaf = "SYNTH_MAP_DEEP_1918"}) ||
        !launch_rule_unsuppressed(vm, {.cur_stars = 4, .count = 1, .obj_id = 202U, .front = 0U}, expected_calls) ||
        !set_rule_ok(vm, {.region = 19.0, .depth = 1.0, .side = "GERMAN"}, 4) ||
        !launch_rule_suppressed(vm, {.cur_stars = 4, .count = 2, .obj_id = 202U, .front = 0U}, expected_calls,
                                {.region = 19.0, .depth = 1.0, .side = "GERMAN", .count = 2.0})) {
        return 156;
    }
    return 0;
}

inline int verify_step4_standing_precedence_and_cap(fake_step3::FakeVm& vm) {
    int expected_calls = world4().recreate_calls;
    // 1) One-shot Set_Native_Recreate(false, ...) takes precedence over standing rules (even when mismatching),
    // and standing rules resume on the next launch once the one-shot is consumed.
    const auto miss_oneshot =
        make_count_recreate_args({.allow = false, .region = 32.0, .depth = 2.0, .side = "ALLIED"}, 0.0);
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true) ||
        !set_rule_ok(vm, {.region = 20.0, .depth = 2.0, .side = "ALLIED"}, 3) ||
        !expect_bool_res(vm, "Set_Native_Recreate", miss_oneshot.data(), 5, true) ||
        !launch_rule_unsuppressed(vm, {.obj_id = 101U, .front = 1U}, expected_calls) ||
        !launch_rule_suppressed(vm, {.obj_id = 101U, .front = 1U}, expected_calls,
                                {.region = 20.0, .depth = 2.0, .side = "ALLIED", .count = 0.0})) {
        return 150;
    }
    // 2) Capacity saturation: kMaxRecreateRules distinct rules fill the table; next fails closed with ERR_RULES_FULL.
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true)) {
        return 151;
    }
    for (std::size_t i = 0; i < kMaxRecreateRules; ++i) {
        const std::size_t reg_idx = 1U + (i >> 4U);
        const std::size_t dep_idx = 1U + (i & 15U);
        if (!set_rule_ok(
                vm, {.region = static_cast<double>(reg_idx), .depth = static_cast<double>(dep_idx), .side = "ALLIED"},
                3)) {
            return 152;
        }
    }
    const auto overflow_reg = static_cast<double>(1U + (kMaxRecreateRules >> 4U));
    const auto overflow_rule = make_rule_args({.region = overflow_reg, .depth = 1.0, .side = "ALLIED"});
    if (!expect_err_prefix(vm, "Set_Native_Recreate_Rule", overflow_rule.data(), 3, "ERR_RULES_FULL") ||
        !expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true)) {
        return 153;
    }
    return 0;
}

inline int verify_step4_unconsumed_return_launch(fake_step3::FakeVm& vm, int expected_calls) {
    Step4World& w = world4();
    // F3: launching Battle 2 without consuming tactical_return from Battle 1 must clear tactical_return
    // so the Strategic->Tactical VM closure preserves standing rules and KV.
    w.tactical_region_id = 32U;
    fake_cache_data(&w.instance);
    cycle_vm1_sandbox();
    if (!call_load_tactical_return(&w.obj_mgr) || !expect_bool_res(vm, "Is_Tactical_Return", nullptr, 0, true)) {
        return 156;
    }
    if (!launch_rule_suppressed(vm, {.obj_id = 101U, .front = 1U, .close_vm_before_recreate = true}, expected_calls,
                                {.region = 20.0, .depth = 2.0, .side = "ALLIED", .count = 0.0}) ||
        !expect_bool_res(vm, "Is_Tactical_Return", nullptr, 0, false) ||
        !expect_kv_value(vm, {.key = "df.ret_keep", .expected = "alive", .want_nil = false})) {
        return 157;
    }
    return 0;
}

inline int verify_step4_standing_wipes(fake_step3::FakeVm& vm) {
    Step4World& w = world4();
    int expected_calls = w.recreate_calls;
    // 1) Tactical->Strategic VM closure (battle_cached == true) preserves standing rules and KV.
    if (!expect_bool_res(vm, "Clear_Native_Recreate_Rules", nullptr, 0, true) ||
        !set_rule_ok(vm, {.region = 20.0, .depth = 2.0, .side = "ALLIED"}, 3) ||
        !fake_step3::expect_kv_set_ok(vm, "df.ret_keep", fake_step3::make_str("alive"))) {
        return 154;
    }
    w.tactical_region_id = 32U;
    fake_cache_data(&w.instance);
    cycle_vm1_sandbox();
    if (!call_load_tactical_return(&w.obj_mgr) || !expect_bool_res(vm, "Is_Tactical_Return", nullptr, 0, true) ||
        !expect_bool_res(vm, "Consume_Tactical_Return", nullptr, 0, true) ||
        !expect_kv_value(vm, {.key = "df.ret_keep", .expected = "alive", .want_nil = false}) ||
        !launch_rule_suppressed(vm, {.obj_id = 101U, .front = 1U}, expected_calls,
                                {.region = 20.0, .depth = 2.0, .side = "ALLIED", .count = 0.0})) {
        return 155;
    }
    if (const int f3_rc = verify_step4_unconsumed_return_launch(vm, expected_calls); f3_rc != 0) {
        return f3_rc;
    }
    // 2) Quit-to-main-menu (all VMs closed outside battle launch/return) wipes standing rules and KV.
    if (!fake_step3::expect_kv_set_ok(vm, "df.standing", fake_step3::make_str("keep"))) {
        return 147;
    }
    cycle_vm1_sandbox();
    if (!expect_kv_value(vm, {.key = "df.standing", .expected = "", .want_nil = true}) ||
        !launch_rule_unsuppressed(vm, {.obj_id = 101U, .front = 1U}, expected_calls)) {
        return 148;
    }
    // 3) Manual save load wipes standing rules and KV.
    if (!set_rule_ok(vm, {.region = 20.0, .depth = 2.0, .side = "ALLIED"}, 3) ||
        !fake_step3::expect_kv_set_ok(vm, "df.standing2", fake_step3::make_str("keep")) ||
        !call_load_manual(&w.obj_mgr) ||
        !expect_kv_value(vm, {.key = "df.standing2", .expected = "", .want_nil = true}) ||
        !launch_rule_unsuppressed(vm, {.obj_id = 101U, .front = 1U}, expected_calls)) {
        return 149;
    }
    return 0;
}

inline int verify_step4_count_bound(fake_step3::FakeVm& vm) {
    if (const int m_rc = verify_step4_count_bound_match(vm); m_rc != 0) {
        return m_rc;
    }
    if (const int g_rc = verify_step4_count_bound_german(vm); g_rc != 0) {
        return g_rc;
    }
    if (const int r_rc = verify_step4_count_bound_refusals(vm); r_rc != 0) {
        return r_rc;
    }
    if (const int n_rc = verify_step4_count_bound_nil_and_vm_close(vm); n_rc != 0) {
        return n_rc;
    }
    if (const int d1m_rc = verify_step4_depth1_stock_matches(vm); d1m_rc != 0) {
        return d1m_rc;
    }
    if (const int d1r_rc = verify_step4_depth1_stock_refusals(vm); d1r_rc != 0) {
        return d1r_rc;
    }
    if (const int ra_rc = verify_step4_standing_rule_args(vm); ra_rc != 0) {
        return ra_rc;
    }
    if (const int rm_rc = verify_step4_standing_multi_and_dated(vm); rm_rc != 0) {
        return rm_rc;
    }
    if (const int rd_rc = verify_step4_standing_deep_and_d1(vm); rd_rc != 0) {
        return rd_rc;
    }
    if (const int rp_rc = verify_step4_standing_precedence_and_cap(vm); rp_rc != 0) {
        return rp_rc;
    }
    return verify_step4_standing_wipes(vm);
}

inline int verify_step4_mutations_and_return(fake_step3::FakeVm& vm) {
    using fake_step3::FakeVal;
    Step4World& w = world4();
    const FakeVal f_val{.type = bridge::kLuaTBoolean, .bool_val = 0};
    if (!expect_bool_res(vm, "Set_Native_Recreate", &f_val, 1, true)) {
        return 72;
    }
    fake_recreate_front_state(&w.instance);
    if (w.recreate_calls != 0 || !expect_bool_res(vm, "Get_Native_Recreate_Suppressed", nullptr, 0, false)) {
        return 73;
    }
    fake_recreate_front_state(&w.instance);
    if (w.recreate_calls != 1) {
        return 74;
    }
    if (const int sc_rc = verify_step4_scoped_recreate(vm); sc_rc != 0) {
        return sc_rc;
    }
    if (const int cb_rc = verify_step4_count_bound(vm); cb_rc != 0) {
        return cb_rc;
    }
    if (const int rng_rc = verify_step4_hp_ranges(vm); rng_rc != 0) {
        return rng_rc;
    }
    const auto hp_args = make_hp_args(10.0, 400.0);
    if (!expect_bool_res(vm, "Set_Object_Health", hp_args.data(), 2, true) || w.dmg10.cur_hp != 400.0F ||
        w.damage_ctor_calls != 1 || w.damage_dtor_calls != 1) {
        return 75;
    }
    const FakeVal id20{.type = bridge::kLuaTNumber, .num_val = 20.0};
    const FakeVal id30{.type = bridge::kLuaTNumber, .num_val = 30.0};
    const FakeVal id40{.type = bridge::kLuaTNumber, .num_val = 40.0};
    const FakeVal id10{.type = bridge::kLuaTNumber, .num_val = 10.0};
    if (!expect_err_prefix(vm, "Remove_Structure", &id20, 1, "ERR_OCCUPIED") || w.struct20.sell_count != 0 ||
        !expect_err_prefix(vm, "Remove_Structure", &id30, 1, "ERR_BAD_COMPONENT") || w.struct30.sell_count != 0 ||
        !expect_bool_res(vm, "Remove_Structure", &id40, 1, true) || w.struct40.sell_count != 1 ||
        !expect_bool_res(vm, "Remove_Structure", &id10, 1, true) || w.struct10.sell_count != 1) {
        return 76;
    }
    if (const int veto_rc = verify_step4_work_veto_live(vm); veto_rc != 0) {
        return veto_rc;
    }
    return verify_step4_tactical_return(vm);
}

inline bool write_synth_remains_setting(bool keep) {
    const std::string_view payload =
        keep ? "{\"schema\":1,\"mods\":{\"v2_battlefield\":{\"keep_bodies_and_shell_holes\":true}}}\n"
             : "{\"schema\":1,\"mods\":{\"v2_battlefield\":{\"keep_bodies_and_shell_holes\":false}}}\n";
    HANDLE h = CreateFileW(L"store\\mod_settings.json.tmp", GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
                           FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        return false;
    }
    DWORD written = 0;
    const BOOL ok = WriteFile(h, payload.data(), static_cast<DWORD>(payload.size()), &written, nullptr);
    const BOOL closed = CloseHandle(h);
    if (ok == 0 || written != payload.size() || closed == 0) {
        return false;
    }
    return MoveFileExW(L"store\\mod_settings.json.tmp", L"store\\mod_settings.json",
                       MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) != 0;
}

inline int verify_remains_toggle(float& tank_sec) {
    // Mid-session toggle off must take effect immediately, then toggling back on restores -1.0s.
    if (!write_synth_remains_setting(false)) {
        return 163;
    }
    const float got_toggled_off = fake_get_object_remains_lifetime(&tank_sec, false);
    if (std::fabs(got_toggled_off - 300.0F) > 0.01F) {
        return 164;
    }
    if (!write_synth_remains_setting(true)) {
        return 165;
    }
    const float got_toggled_on = fake_get_object_remains_lifetime(&tank_sec, true);
    return std::fabs(got_toggled_on - (-1.0F)) <= 0.01F ? 0 : 166;
}

inline int verify_step4_remains(std::string_view mode) {
    float tank_sec = 300.0F;
    float short_sec = 10.0F;
    float rubble_sec = -1.0F;
    float other_sec = 60.0F;
    const float got_tank = fake_get_object_remains_lifetime(&tank_sec, false);
    const float got_short = fake_get_object_remains_lifetime(&short_sec, false);
    const float got_rubble = fake_get_object_remains_lifetime(&rubble_sec, false);
    const float got_other = fake_get_object_remains_lifetime(&other_sec, false);
    const bool want_live = mode == "step4-remains-live" || mode == "step4-remains-default-toggle";
    const float want_tank = want_live ? -1.0F : 300.0F;
    if (std::fabs(got_tank - want_tank) > 0.01F || std::fabs(got_short - 10.0F) > 0.01F ||
        std::fabs(got_rubble - (-1.0F)) > 0.01F || std::fabs(got_other - 60.0F) > 0.01F) {
        return 161;
    }
    if (mode == "step4-remains-default-toggle") {
        return verify_remains_toggle(tank_sec);
    }
    // Second call must stay consistent without duplicating the one-shot telemetry line.
    const float got_tank2 = fake_get_object_remains_lifetime(&tank_sec, true);
    return std::fabs(got_tank2 - want_tank) <= 0.01F ? 0 : 162;
}

inline int exercise_step4(std::string_view mode, const fake_step1::BaselineBatch& s1_base, unsigned char orig_cg,
                          unsigned char orig_lc) {
    if (!fake_step3::wait_for_bridge_patch(orig_cg, orig_lc)) {
        return 51;
    }
    Sleep(20);
    if (mode == "step4-remains-live" || mode == "step4-remains-off" || mode == "step4-remains-dry" ||
        mode == "step4-remains-default-toggle") {
        return verify_step4_remains(mode);
    }
    if (const int swap_rc = fake_step1::verify_step2_swap(s1_base, "step2-positive"); swap_rc != 0) {
        return swap_rc;
    }
    fake_step3::Step3World& w3 = fake_step3::world();
    fake_step3::fake_call_global_function(&w3.managed1, "PG_Initialize_Sandbox", nullptr);
    if (const int rd_rc = verify_step4_reads(w3.vm1); rd_rc != 0) {
        return rd_rc;
    }
    const int mode_rc =
        mode == "step4-writes" ? verify_step4_mutations_and_return(w3.vm1) : verify_step4_log_only(w3.vm1);
    if (mode_rc != 0) {
        return mode_rc;
    }
    if (mode == "step4-writes") {
        world4().tactical_region_id = 32U;
        fake_cache_data(&world4().instance);
        static_cast<void>(call_load_tactical_return(&world4().obj_mgr));
    }
    fake_step3::fake_lua_close(fake_step3::as_lua(&w3.vm1));
    return 0;
}

} // namespace tgwv2::fake_step4

#endif
