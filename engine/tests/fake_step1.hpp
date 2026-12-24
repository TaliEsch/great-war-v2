#ifndef TGWV2_FAKE_STEP1_HPP
#define TGWV2_FAKE_STEP1_HPP

#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "spec.hpp"
#include "step.hpp"

namespace tgwv2::fake_step1 {

struct FakeVec {
    std::uint64_t first = 0;
    std::uint64_t last = 0;
    std::uint64_t end = 0;
};

struct FakeMap {
    std::uint64_t head = 0;
    std::uint64_t size = 0;
};

struct alignas(8) FakeMapNode {
    std::uint64_t left = 0;
    std::uint64_t parent = 0;
    std::uint64_t right = 0;
    std::uint8_t color = 0;
    std::uint8_t is_nil = 1;
    std::uint16_t pad = 0;
    std::uint32_t key = 0;
    std::uint32_t val = 0;
};

struct FakeFrontEntry {
    std::uint32_t neighbor_rid = 0;
    std::array<std::uint32_t, 3> extra{};
};

struct FakeRegionType {
    std::uint64_t vtable = 0;
    std::uint32_t region_id = 0;
    std::uint32_t pad = 0;
    FakeVec fronts{};
};

struct FakeRegionComp {
    std::uint64_t vtable = 0;
    std::uint64_t type_data = 0;
    std::uint32_t owner_id = 0;
    std::int32_t cur_stars = 0;
    std::int32_t max_stars = 0;
    std::uint32_t pad = 0;
    FakeVec front_ages{};
    FakeVec battle_counts{};
    std::uint64_t secondary_vtable = 0;
};

struct FakeObjectType {
    std::uint64_t vtable = 0;
    FakeVec slots{};
};

struct FakeGameObject {
    std::uint64_t vtable = 0;
    std::uint64_t type_info = 0;
    FakeVec comps{};
};

struct FakeMsvcStr {
    std::array<char, 16> bx{};
    std::uint64_t size = 0;
    std::uint64_t res = 0;
};

struct FakeInstance {
    std::uint64_t vtable = 0;
    FakeMsvcStr name{};
    std::uint32_t crc = 0;
    std::uint32_t pad = 0;
    std::uint64_t is_strategic = 0;
    std::array<std::uint64_t, 4> tail{};
};

struct FakeInstanceMgr {
    std::uint64_t vtable = 0;
    std::uint64_t pad0 = 0;
    std::uint64_t list_head = 0;
    std::uint64_t list_count = 0;
    std::array<std::uint64_t, 4> tail{};
};

struct FakeObjMgr {
    std::uint64_t vtable = 0;
};

struct FakeWorld {
    std::uint16_t comp_id = 2U;
    std::array<std::uint16_t, 4> slots = {0xFFFFU, 0xFFFFU, 0U, 0xFFFFU};
    FakeObjectType obj_type{};
    FakeGameObject att_obj{};
    FakeGameObject def_obj{};
    FakeGameObject deep_obj{};
    std::uint64_t att_comp_ptr = 0;
    std::uint64_t def_comp_ptr = 0;
    std::uint64_t deep_comp_ptr = 0;
    std::array<FakeFrontEntry, 2> att_fronts{};
    std::array<FakeFrontEntry, 2> def_fronts{};
    std::array<FakeFrontEntry, 2> deep_fronts{};
    std::array<std::int32_t, 2> att_ages = {17, 17};
    std::array<std::int32_t, 2> att_counts = {0, 0};
    std::array<std::int32_t, 2> def_ages = {17, 3};
    std::array<std::int32_t, 2> def_counts = {0, 1};
    std::array<std::int32_t, 2> deep_ages = {17, 4};
    std::array<std::int32_t, 2> deep_counts = {0, 1};
    FakeRegionType att_type{};
    FakeRegionType def_type{};
    FakeRegionType deep_type{};
    FakeRegionComp att_comp{};
    FakeRegionComp def_comp{};
    FakeRegionComp deep_comp{};
    FakeMapNode map_head{};
    FakeMapNode map_node_att{};
    FakeMapNode map_node_def{};
    FakeMapNode map_node_deep{};
    FakeInstance inst_primary{};
    FakeInstance inst_alt{};
    FakeInstance inst_deep{};
    FakeInstance inst_strategic{};
    std::array<char, 64> heap_name_primary{};
    std::array<char, 64> heap_name_alt{};
    std::array<char, 64> heap_name_deep{};
    std::array<char, 64> heap_name_strategic{};
    FakeObjMgr obj_mgr{};
};

struct StaticGlobals {
    std::uint64_t obj_mgr_ptr = 0;
    std::uint64_t comp_id_ptr = 0;
    FakeMap region_map{};
    FakeInstanceMgr inst_mgr{};
    std::array<std::uint64_t, 4> obj_mgr_vt{};
    std::array<std::uint64_t, 2> reg_vt1{};
    std::array<std::uint64_t, 2> reg_vt2{};
    std::array<std::uint64_t, 2> inst_vt{};
    std::array<std::uint64_t, 2> inst_base_vt{};
    std::array<std::uint64_t, 2> inst_mgr_vt{};
    FakeWorld world{};
};

inline StaticGlobals& globals() {
    static StaticGlobals g{};
    return g;
}

inline const void* fake_find_object(const void* /*mgr*/, std::uint32_t obj_id) {
    const FakeWorld& w = globals().world;
    if (obj_id == 101U) {
        return &w.att_obj;
    }
    if (obj_id == 202U) {
        return &w.def_obj;
    }
    if (obj_id == 303U) {
        return &w.deep_obj;
    }
    return nullptr;
}

[[gnu::noinline]] inline const void* __fastcall fake_find_instance_by_crc(const void* mgr, std::uint32_t crc) {
    std::array<volatile std::uint64_t, 4> scratch{};
    scratch[0] = reinterpret_cast<std::uintptr_t>(mgr);
    scratch[1] = crc;
    const StaticGlobals& g = globals();
    if (mgr != &g.inst_mgr || g.inst_mgr.list_count == 0U) {
        return nullptr;
    }
    const FakeWorld& w = g.world;
    if (scratch[1] == w.inst_deep.crc) {
        return &w.inst_deep;
    }
    if (scratch[1] == w.inst_strategic.crc) {
        return &w.inst_strategic;
    }
    if (scratch[1] == w.inst_primary.crc) {
        return &w.inst_primary;
    }
    if (scratch[1] == w.inst_alt.crc) {
        return &w.inst_alt;
    }
    return nullptr;
}

inline void fill_instance(FakeInstance& dst, std::uint64_t vt, std::string_view text, std::array<char, 64>& heap_buf,
                          std::uint64_t is_strategic = 0U) {
    dst = {};
    dst.vtable = vt;
    dst.crc = ieee_crc32_upper(text);
    dst.is_strategic = is_strategic;
    dst.name.size = text.size();
    if (text.size() < 16U) {
        std::memcpy(dst.name.bx.data(), text.data(), text.size());
        dst.name.res = 15U;
    } else {
        std::memcpy(heap_buf.data(), text.data(), text.size());
        heap_buf[text.size()] = '\0';
        const auto ptr_u64 = reinterpret_cast<std::uint64_t>(heap_buf.data());
        std::memcpy(dst.name.bx.data(), &ptr_u64, sizeof(ptr_u64));
        dst.name.res = 63U;
    }
}

inline void set_vec(FakeVec& vec, const void* start, std::size_t bytes) {
    vec.first = reinterpret_cast<std::uint64_t>(start);
    vec.last = vec.first + bytes;
    vec.end = vec.last;
}

inline void init_regions(StaticGlobals& g) {
    FakeWorld& w = g.world;
    w.att_fronts[0].neighbor_rid = 32U;
    w.att_fronts[1].neighbor_rid = 20U;
    w.def_fronts[0].neighbor_rid = 19U;
    w.def_fronts[1].neighbor_rid = 20U;
    w.deep_fronts[0].neighbor_rid = 19U;
    w.deep_fronts[1].neighbor_rid = 32U;
    w.att_type.region_id = 19U;
    w.def_type.region_id = 32U;
    w.deep_type.region_id = 20U;
    set_vec(w.att_type.fronts, w.att_fronts.data(), sizeof(w.att_fronts));
    set_vec(w.def_type.fronts, w.def_fronts.data(), sizeof(w.def_fronts));
    set_vec(w.deep_type.fronts, w.deep_fronts.data(), sizeof(w.deep_fronts));
    const auto vt1 = reinterpret_cast<std::uint64_t>(g.reg_vt1.data());
    const auto vt2 = reinterpret_cast<std::uint64_t>(g.reg_vt2.data());
    w.att_comp = {
        .vtable = vt1,
        .type_data = reinterpret_cast<std::uint64_t>(&w.att_type),
        .owner_id = 0U,
        .cur_stars = 3,
        .max_stars = 4,
        .secondary_vtable = vt2,
    };
    set_vec(w.att_comp.front_ages, w.att_ages.data(), sizeof(w.att_ages));
    set_vec(w.att_comp.battle_counts, w.att_counts.data(), sizeof(w.att_counts));
    w.def_comp = {
        .vtable = vt1,
        .type_data = reinterpret_cast<std::uint64_t>(&w.def_type),
        .owner_id = 1U,
        .cur_stars = 4,
        .max_stars = 4,
        .secondary_vtable = vt2,
    };
    set_vec(w.def_comp.front_ages, w.def_ages.data(), sizeof(w.def_ages));
    set_vec(w.def_comp.battle_counts, w.def_counts.data(), sizeof(w.def_counts));
    w.deep_comp = {
        .vtable = vt1,
        .type_data = reinterpret_cast<std::uint64_t>(&w.deep_type),
        .owner_id = 1U,
        .cur_stars = 3,
        .max_stars = 4,
        .secondary_vtable = vt2,
    };
    set_vec(w.deep_comp.front_ages, w.deep_ages.data(), sizeof(w.deep_ages));
    set_vec(w.deep_comp.battle_counts, w.deep_counts.data(), sizeof(w.deep_counts));
}

inline void init_world() {
    StaticGlobals& g = globals();
    FakeWorld& w = g.world;
    g.obj_mgr_vt[2] = reinterpret_cast<std::uint64_t>(&fake_find_object);
    w.obj_mgr.vtable = reinterpret_cast<std::uint64_t>(g.obj_mgr_vt.data());
    g.obj_mgr_ptr = reinterpret_cast<std::uint64_t>(&w.obj_mgr);
    g.comp_id_ptr = reinterpret_cast<std::uint64_t>(&w.comp_id);
    set_vec(w.obj_type.slots, w.slots.data(), sizeof(w.slots));
    w.att_comp_ptr = reinterpret_cast<std::uint64_t>(&w.att_comp);
    w.def_comp_ptr = reinterpret_cast<std::uint64_t>(&w.def_comp);
    w.deep_comp_ptr = reinterpret_cast<std::uint64_t>(&w.deep_comp);
    w.att_obj.type_info = reinterpret_cast<std::uint64_t>(&w.obj_type);
    w.def_obj.type_info = reinterpret_cast<std::uint64_t>(&w.obj_type);
    w.deep_obj.type_info = reinterpret_cast<std::uint64_t>(&w.obj_type);
    set_vec(w.att_obj.comps, &w.att_comp_ptr, sizeof(w.att_comp_ptr));
    set_vec(w.def_obj.comps, &w.def_comp_ptr, sizeof(w.def_comp_ptr));
    set_vec(w.deep_obj.comps, &w.deep_comp_ptr, sizeof(w.deep_comp_ptr));
    init_regions(g);
    const auto head_addr = reinterpret_cast<std::uint64_t>(&w.map_head);
    const auto att_addr = reinterpret_cast<std::uint64_t>(&w.map_node_att);
    const auto def_addr = reinterpret_cast<std::uint64_t>(&w.map_node_def);
    const auto deep_addr = reinterpret_cast<std::uint64_t>(&w.map_node_deep);
    w.map_head = {
        .left = att_addr,
        .parent = deep_addr,
        .right = def_addr,
        .color = 1U,
        .is_nil = 1U,
    };
    w.map_node_deep = {
        .left = att_addr,
        .parent = head_addr,
        .right = def_addr,
        .is_nil = 0U,
        .key = 20U,
        .val = 303U,
    };
    w.map_node_att = {
        .left = head_addr,
        .parent = deep_addr,
        .right = head_addr,
        .is_nil = 0U,
        .key = 19U,
        .val = 101U,
    };
    w.map_node_def = {
        .left = head_addr,
        .parent = deep_addr,
        .right = head_addr,
        .is_nil = 0U,
        .key = 32U,
        .val = 202U,
    };
    g.region_map = {.head = head_addr, .size = 3U};
    const auto inst_vt = reinterpret_cast<std::uint64_t>(g.inst_vt.data());
    fill_instance(w.inst_primary, inst_vt, "SYNTH_MAP_LONG_NAME_1916", w.heap_name_primary);
    fill_instance(w.inst_alt, reinterpret_cast<std::uint64_t>(g.inst_base_vt.data()), "SYNTH_SHORT", w.heap_name_alt);
    fill_instance(w.inst_deep, inst_vt, "SYNTH_MAP_DEEP_1918", w.heap_name_deep);
    fill_instance(w.inst_strategic, inst_vt, "SYNTH_STRATEGIC_MAP", w.heap_name_strategic, 1U);
    g.inst_mgr = {
        .vtable = reinterpret_cast<std::uint64_t>(g.inst_mgr_vt.data()),
        .list_head = reinterpret_cast<std::uint64_t>(&w.inst_primary),
        .list_count = 4U,
    };
}

[[gnu::noinline]] inline const void* __fastcall fake_get_instance_data(std::uint32_t obj_id, DWORD front_index,
                                                                       std::int32_t* out_marker) {
    std::array<volatile std::uint64_t, 8> guard{};
    guard[0] = obj_id;
    guard[1] = front_index;
    SetLastError(0x1337UL);
    if (out_marker != nullptr) {
        *out_marker = (obj_id == 101U && front_index <= 1UL) ? 0 : 1;
    }
    const FakeWorld& w = globals().world;
    return (guard[0] == 101U && guard[1] <= 1U) ? static_cast<const void*>(&w.inst_primary)
                                                : static_cast<const void*>(&w.inst_alt);
}

struct CallResult {
    const void* ptr = nullptr;
    std::int32_t marker = -99;
    DWORD last_err = 0;
};

struct BaselineBatch {
    std::array<CallResult, 4> calls{};
    unsigned char orig_byte0 = 0;
};

template <int Stage> [[gnu::noinline]] CallResult call_stage(std::uint32_t obj_id, std::uint32_t front) {
    const volatile int tag = Stage;
    std::int32_t marker = -99 - tag;
    const void* ptr = fake_get_instance_data(obj_id, front, &marker);
    return {.ptr = ptr, .marker = marker, .last_err = GetLastError()};
}

inline std::uint32_t rva_of(const void* ptr) {
    const auto base = reinterpret_cast<std::uintptr_t>(GetModuleHandleW(nullptr));
    return static_cast<std::uint32_t>(reinterpret_cast<std::uintptr_t>(ptr) - base);
}

inline unsigned long rex_prologue_len(const unsigned char* code) {
    const unsigned char b0 = code[0];
    if (b0 == 0x41U && code[1] >= 0x50U && code[1] <= 0x57U) {
        return 2UL;
    }
    if (b0 == 0x48U && code[1] == 0x89U && code[2] == 0xE5U) {
        return 3UL;
    }
    if (b0 == 0x48U && code[1] == 0x83U && code[2] == 0xECU) {
        return 4UL;
    }
    if (b0 == 0x48U && code[1] == 0x81U && code[2] == 0xECU) {
        return 7UL;
    }
    if ((b0 == 0x48U || b0 == 0x4CU) && code[1] == 0x89U && code[3] == 0x24U) {
        return 5UL;
    }
    return 0UL;
}

inline unsigned long prologue_insn_len(const unsigned char* code) {
    if (code[0] >= 0x50U && code[0] <= 0x57U) {
        return 1UL;
    }
    return rex_prologue_len(code);
}

inline unsigned long detect_patch_len(const unsigned char* code) {
    unsigned long len = 0;
    while (len < 5UL) {
        const unsigned long insn = prologue_insn_len(code + len);
        if (insn == 0UL || len + insn > 8UL) {
            return 0UL;
        }
        len += insn;
    }
    return len;
}

struct CallSitePair {
    const void* wrapper = nullptr;
    const void* callee = nullptr;
};

inline std::uint32_t find_call_ret_rva(CallSitePair pair) {
    const auto* bytes = reinterpret_cast<const unsigned char*>(pair.wrapper);
    const auto target = reinterpret_cast<std::uintptr_t>(pair.callee);
    for (std::size_t i = 0; i < 64U; ++i) {
        if (bytes[i] == 0xE8U) {
            std::int32_t rel = 0;
            std::memcpy(&rel, bytes + i + 1U, sizeof(rel));
            const auto next_ip = reinterpret_cast<std::uintptr_t>(bytes + i + 5U);
            const std::intptr_t dest = static_cast<std::intptr_t>(next_ip) + rel;
            if (dest > 0 && std::cmp_equal(dest, target)) {
                return rva_of(bytes + i + 5U);
            }
        }
    }
    return 0U;
}

inline void encode_hex(const unsigned char* src, std::size_t count, bool corrupt_first, char* dst) {
    constexpr std::string_view kHex = "0123456789abcdef";
    for (std::size_t i = 0; i < count; ++i) {
        const unsigned char b = (corrupt_first && i == 0U) ? static_cast<unsigned char>(src[i] ^ 0xFFU) : src[i];
        dst[2U * i] = kHex[b >> 4U];
        dst[(2U * i) + 1U] = kHex[b & 15U];
    }
    dst[2U * count] = '\0';
}

struct SpecFormatArgs {
    unsigned long schema = 1UL;
    DWORD img_size = 0;
    unsigned long patch_len = 0;
    const char* pro_hex = "";
    const char* find_hex = "";
};

inline int format_spec_body(char* dst, std::size_t cap, DWORD img_size) {
    const StaticGlobals& g = globals();
    const auto* target = reinterpret_cast<const void*>(&fake_get_instance_data);
    return _snprintf(
        dst, cap,
        "image_size=0x%lx\nhook_rva=0x%lx\n"
        "call_preview_rva=0x%lx\ncall_bind_rva=0x%lx\ncall_reverse_rva=0x%lx\ncall_launch_rva=0x%lx\n"
        "call_autoresolve_rva=0x0\n"
        "obj_mgr_ptr_rva=0x%lx\nobj_mgr_find_slot=0x10\ncomp_id_ptr_rva=0x%lx\nregion_map_rva=0x%lx\n"
        "region_vt_rva=0x%lx\nregion_vt2_rva=0x%lx\ninst_vt_rva=0x%lx\ninst_base_vt_rva=0x%lx\n"
        "off_go_type=0x%zx\noff_go_comps=0x%zx\noff_type_slots=0x%zx\n"
        "off_reg_size=0x%zx\noff_reg_type=0x%zx\noff_reg_owner=0x%zx\noff_reg_stars=0x%zx\noff_reg_max_stars=0x%zx\n"
        "off_reg_front_ages=0x%zx\noff_reg_battle_counts=0x%zx\noff_reg_vt2=0x%zx\n"
        "off_rtype_id=0x%zx\noff_rtype_fronts=0x%zx\noff_front_stride=0x%zx\n"
        "off_map_is_nil=0x%zx\noff_map_key=0x%zx\noff_map_val=0x%zx\n"
        "off_inst_size=0x%zx\noff_inst_name=0x%zx\noff_inst_crc=0x%zx\noff_inst_strategic=0x%zx\n",
        static_cast<unsigned long>(img_size), static_cast<unsigned long>(rva_of(target)),
        static_cast<unsigned long>(
            find_call_ret_rva({.wrapper = reinterpret_cast<const void*>(&call_stage<1>), .callee = target})),
        static_cast<unsigned long>(
            find_call_ret_rva({.wrapper = reinterpret_cast<const void*>(&call_stage<2>), .callee = target})),
        static_cast<unsigned long>(
            find_call_ret_rva({.wrapper = reinterpret_cast<const void*>(&call_stage<3>), .callee = target})),
        static_cast<unsigned long>(
            find_call_ret_rva({.wrapper = reinterpret_cast<const void*>(&call_stage<4>), .callee = target})),
        static_cast<unsigned long>(rva_of(&g.obj_mgr_ptr)), static_cast<unsigned long>(rva_of(&g.comp_id_ptr)),
        static_cast<unsigned long>(rva_of(&g.region_map)), static_cast<unsigned long>(rva_of(g.reg_vt1.data())),
        static_cast<unsigned long>(rva_of(g.reg_vt2.data())), static_cast<unsigned long>(rva_of(g.inst_vt.data())),
        static_cast<unsigned long>(rva_of(g.inst_base_vt.data())), offsetof(FakeGameObject, type_info),
        offsetof(FakeGameObject, comps), offsetof(FakeObjectType, slots), sizeof(FakeRegionComp),
        offsetof(FakeRegionComp, type_data), offsetof(FakeRegionComp, owner_id), offsetof(FakeRegionComp, cur_stars),
        offsetof(FakeRegionComp, max_stars), offsetof(FakeRegionComp, front_ages),
        offsetof(FakeRegionComp, battle_counts), offsetof(FakeRegionComp, secondary_vtable),
        offsetof(FakeRegionType, region_id), offsetof(FakeRegionType, fronts), sizeof(FakeFrontEntry),
        offsetof(FakeMapNode, is_nil), offsetof(FakeMapNode, key), offsetof(FakeMapNode, val), sizeof(FakeInstance),
        offsetof(FakeInstance, name), offsetof(FakeInstance, crc), offsetof(FakeInstance, is_strategic));
}

inline int format_spec_text(std::array<char, spec::kMaxSpecBytes>& buf, const SpecFormatArgs& args) {
    int pos = 0;
    if (args.schema == 2UL) {
        pos = _snprintf(buf.data(), buf.size(),
                        "schema=2\nbuild=17044257\npatch_len=%lu\nprologue=%s\nfind_inst_prologue=%s\n", args.patch_len,
                        args.pro_hex, args.find_hex);
    } else {
        pos = _snprintf(buf.data(), buf.size(), "schema=1\nbuild=17044257\npatch_len=%lu\nprologue=%s\n",
                        args.patch_len, args.pro_hex);
    }
    if (pos <= 0 || static_cast<std::size_t>(pos) >= buf.size()) {
        return -1;
    }
    const int mid = format_spec_body(buf.data() + pos, buf.size() - static_cast<std::size_t>(pos), args.img_size);
    if (mid <= 0 || static_cast<std::size_t>(pos) + static_cast<std::size_t>(mid) >= buf.size()) {
        return -1;
    }
    pos += mid;
    if (args.schema != 2UL) {
        return pos;
    }
    const StaticGlobals& g = globals();
    const auto* find_fn = reinterpret_cast<const void*>(&fake_find_instance_by_crc);
    const int tail =
        _snprintf(buf.data() + pos, buf.size() - static_cast<std::size_t>(pos),
                  "find_inst_rva=0x%lx\ninst_mgr_rva=0x%lx\ninst_mgr_vt_rva=0x%lx\n"
                  "off_mgr_size=0x%zx\noff_mgr_head=0x%zx\noff_mgr_count=0x%zx\n",
                  static_cast<unsigned long>(rva_of(find_fn)), static_cast<unsigned long>(rva_of(&g.inst_mgr)),
                  static_cast<unsigned long>(rva_of(g.inst_mgr_vt.data())), sizeof(FakeInstanceMgr),
                  offsetof(FakeInstanceMgr, list_head), offsetof(FakeInstanceMgr, list_count));
    return (tail > 0 && static_cast<std::size_t>(pos) + static_cast<std::size_t>(tail) < buf.size()) ? (pos + tail)
                                                                                                     : -1;
}

struct WriteSpecOpts {
    unsigned long schema = 1UL;
    DWORD image_size_override = 0;
    bool corrupt_prologue = false;
    bool corrupt_find_prologue = false;
};

inline DWORD current_image_size(DWORD override_size) {
    if (override_size != 0UL) {
        return override_size;
    }
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    IMAGE_DOS_HEADER dos{};
    IMAGE_NT_HEADERS64 nt{};
    std::memcpy(&dos, base, sizeof(dos));
    std::memcpy(&nt, base + dos.e_lfanew, sizeof(nt));
    return nt.OptionalHeader.SizeOfImage;
}

inline bool write_bytes_file(const Path& out_path, const char* data, int len) {
    if (len <= 0) {
        return false;
    }
    HANDLE f = CreateFileW(out_path.data(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f == INVALID_HANDLE_VALUE) {
        return false;
    }
    DWORD written = 0;
    const bool ok = WriteFile(f, data, static_cast<DWORD>(len), &written, nullptr) != 0 && std::cmp_equal(written, len);
    return CloseHandle(f) != 0 && ok;
}

inline bool write_fake_spec(const Path& out_path, WriteSpecOpts opts) {
    init_world();
    const DWORD img_size = current_image_size(opts.image_size_override);
    const auto* fn_bytes = reinterpret_cast<const unsigned char*>(&fake_get_instance_data);
    const unsigned long patch_len = detect_patch_len(fn_bytes);
    if (patch_len < 5UL || patch_len > 8UL) {
        return false;
    }
    std::array<char, 45> pro_hex{};
    encode_hex(fn_bytes, 22U, opts.corrupt_prologue, pro_hex.data());
    std::array<char, 33> find_hex{};
    const auto* find_bytes = reinterpret_cast<const unsigned char*>(&fake_find_instance_by_crc);
    encode_hex(find_bytes, 16U, opts.corrupt_find_prologue, find_hex.data());
    std::array<char, spec::kMaxSpecBytes> buf{};
    const int n = format_spec_text(buf, {
                                            .schema = opts.schema,
                                            .img_size = img_size,
                                            .patch_len = patch_len,
                                            .pro_hex = pro_hex.data(),
                                            .find_hex = find_hex.data(),
                                        });
    if (n <= 0 || static_cast<std::size_t>(n) >= buf.size()) {
        return false;
    }
    return write_bytes_file(out_path, buf.data(), n);
}

inline std::array<CallResult, 4> run_four_stages() {
    return {
        call_stage<1>(101U, 0U),
        call_stage<2>(101U, 0U),
        call_stage<3>(202U, 0U),
        call_stage<4>(101U, 0U),
    };
}

inline BaselineBatch capture_baseline() {
    init_world();
    const auto* fn_bytes = reinterpret_cast<const unsigned char*>(&fake_get_instance_data);
    return {.calls = run_four_stages(), .orig_byte0 = fn_bytes[0]};
}

inline bool wait_for_patch(unsigned char orig_byte0) {
    const auto* fn_bytes = reinterpret_cast<const unsigned char*>(&fake_get_instance_data);
    for (int i = 0; i < 300; ++i) {
        if (fn_bytes[0] != orig_byte0) {
            return true;
        }
        Sleep(10);
    }
    return false;
}

inline std::array<unsigned char, sizeof(FakeWorld)> snapshot_world_bytes() {
    std::array<unsigned char, sizeof(FakeWorld)> bytes{};
    std::memcpy(bytes.data(), &globals().world, bytes.size());
    return bytes;
}

inline int verify_armed_readonly(const BaselineBatch& base, bool corrupt_vtable) {
    if (!wait_for_patch(base.orig_byte0)) {
        return 21;
    }
    Sleep(20);
    if (corrupt_vtable) {
        globals().world.def_comp.vtable ^= 0x100ULL;
    }
    const auto before = snapshot_world_bytes();
    const auto actual = run_four_stages();
    const auto after = snapshot_world_bytes();
    if (before != after) {
        return 22;
    }
    for (std::size_t i = 0; i < actual.size(); ++i) {
        if (actual[i].ptr != base.calls[i].ptr || actual[i].marker != base.calls[i].marker ||
            actual[i].last_err != base.calls[i].last_err) {
            return 23;
        }
    }
    return 0;
}

inline int verify_step2_swap(const BaselineBatch& base, std::string_view mode) {
    if (!wait_for_patch(base.orig_byte0)) {
        return 41;
    }
    Sleep(20);
    if (mode == "step2-bad-mgr") {
        globals().inst_mgr.vtable ^= 0x100ULL;
    }
    const FakeWorld& w = globals().world;
    // Call 1 (depth=1: region 32, 4/4 stars) swaps only when mapped (step2-depth1); otherwise stays stock.
    const CallResult d1 = call_stage<1>(101U, 0U);
    const void* expected_d1_ptr =
        mode == "step2-depth1" ? static_cast<const void*>(&w.inst_deep) : static_cast<const void*>(&w.inst_primary);
    if (d1.ptr != expected_d1_ptr || d1.marker != 0 || d1.last_err != 0x1337UL) {
        return 42;
    }
    // Calls 2, 3 (reverse), 4 target region 20 (3/4 stars -> depth=2).
    const CallResult c_bind = call_stage<2>(101U, 1U);
    const CallResult c_rev = call_stage<3>(303U, 0U);
    const CallResult c_launch = call_stage<4>(101U, 1U);
    if (c_rev.ptr != &w.inst_alt || c_rev.marker != 1 || c_rev.last_err != 0x1337UL) {
        return 43;
    }
    const bool expect_swap = mode == "step2-positive" || mode == "step2-marker-override";
    const void* expected_ptr =
        expect_swap ? static_cast<const void*>(&w.inst_deep) : static_cast<const void*>(&w.inst_primary);
    const std::int32_t expected_marker = mode == "step2-marker-override" ? 1 : 0;
    if (c_bind.ptr != expected_ptr || c_launch.ptr != expected_ptr || c_bind.marker != expected_marker ||
        c_launch.marker != expected_marker || c_bind.last_err != 0x1337UL || c_launch.last_err != 0x1337UL) {
        return 44;
    }
    return 0;
}

} // namespace tgwv2::fake_step1

#endif
