#include <windows.h>

#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "step.hpp"

namespace tgwv2 {
namespace {

using GetInstanceDataFn = const void*(__fastcall*)(std::uint32_t, std::uint32_t, std::int32_t*);
using FindObjectFn = const void* (*)(const void*, std::uint32_t);
using FindInstanceByCrcFn = const void*(__fastcall*)(const void*, std::uint32_t);

// Engine 15-bit GameObject handle sentinel when no region object is assigned.
constexpr std::uint32_t kInvalidObjectId = 0x7FFFU;
constexpr std::uint16_t kInvalidSlot = 0xFFFFU;
constexpr std::size_t kMaxRbSteps = 64U;
constexpr std::size_t kMaxMapNodes = 4096U;
constexpr std::size_t kMaxFronts = 64U;
constexpr std::int32_t kMaxStars = 16;
constexpr std::size_t kMaxInstanceName = 128U;

struct ObserveState {
    ObserveHost host{};
    spec::Step1Spec layout{};
    maps::MapTable table{};
    bool swap_mode = false;
    void* original_raw = nullptr;
    std::atomic<unsigned long> seq{0};
};

ObserveState& observe_state() {
    static ObserveState state{};
    return state;
}

struct MsvcVecRaw {
    std::uint64_t first = 0;
    std::uint64_t last = 0;
    std::uint64_t end = 0;
};

struct MsvcMapRaw {
    std::uint64_t head = 0;
    std::uint64_t size = 0;
};

struct MsvcStrRaw {
    std::array<char, 16> bx{};
    std::uint64_t size = 0;
    std::uint64_t res = 0;
};

struct BattleRead {
    const char* status = "ok";
    std::int32_t rida = -1;
    std::int32_t region = -1;
    const char* faction = "UNKNOWN";
    maps::FactionKey faction_key = maps::FactionKey::kAny;
    std::int32_t cur_stars = -1;
    std::int32_t max_stars = -1;
    std::int32_t depth = -1;
    std::int32_t front_age = -1;
    std::int32_t battle_count = -1;
};

struct InstanceRead {
    std::array<char, kMaxInstanceName + 1U> name{};
    std::size_t name_len = 0;
    std::uint32_t crc = 0;
    bool is_strategic = true;
    DWORD valid = 0;
};

struct OffsetRead {
    const void* base = nullptr;
    std::size_t offset = 0;
};

const void* u64_to_ptr(std::uint64_t raw) {
    const void* ptr = nullptr;
    std::memcpy(static_cast<void*>(&ptr), &raw, sizeof(ptr));
    return ptr;
}

template <typename T> bool read_pod(const void* addr, T& out) {
    if (!readable_range(addr, sizeof(T))) {
        return false;
    }
    std::memcpy(&out, addr, sizeof(T));
    return true;
}

template <typename T> bool read_at(OffsetRead loc, T& out) {
    if (loc.base == nullptr) {
        return false;
    }
    return read_pod(static_cast<const unsigned char*>(loc.base) + loc.offset, out);
}

bool safe_name_char(char c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '-' ||
           c == '.';
}

char to_upper_ascii(char c) {
    return (c >= 'a' && c <= 'z') ? static_cast<char>(c - 'a' + 'A') : c;
}

bool ascii_ieq(std::string_view lhs, std::string_view rhs) {
    if (lhs.size() != rhs.size()) {
        return false;
    }
    for (std::size_t i = 0; i < lhs.size(); ++i) {
        if (to_upper_ascii(lhs[i]) != to_upper_ascii(rhs[i])) {
            return false;
        }
    }
    return true;
}

bool in_image(const ObserveHost& host, std::uint64_t raw, std::size_t len) {
    const auto base = reinterpret_cast<std::uint64_t>(host.image_base);
    return base != 0U && raw >= base && raw - base < host.image_size && len <= host.image_size - (raw - base);
}

const void* find_game_object(const ObserveState& s, std::uint32_t obj_id) {
    if (obj_id == kInvalidObjectId) {
        return nullptr;
    }
    std::uint64_t mgr_raw = 0;
    if (!read_pod(s.host.image_base + s.layout.obj_mgr_ptr_rva, mgr_raw) || mgr_raw == 0U) {
        return nullptr;
    }
    const void* mgr = u64_to_ptr(mgr_raw);
    std::uint64_t vt_raw = 0;
    std::uint64_t fn_raw = 0;
    if (!read_pod(mgr, vt_raw) || !in_image(s.host, vt_raw, s.layout.obj_mgr_find_slot + sizeof(std::uint64_t)) ||
        !read_at({.base = u64_to_ptr(vt_raw), .offset = s.layout.obj_mgr_find_slot}, fn_raw) ||
        !in_image(s.host, fn_raw, 1U) || !executable_addr(u64_to_ptr(fn_raw))) {
        return nullptr;
    }
    FindObjectFn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), &fn_raw, sizeof(fn));
    return fn(mgr, obj_id);
}

bool read_comp_type_id(const ObserveState& s, std::uint16_t& out) {
    // Double-dereference: global holds const uint16_t* pointing to the component ID.
    std::uint64_t ptr_raw = 0;
    std::uint16_t comp_id = kInvalidSlot;
    if (!read_pod(s.host.image_base + s.layout.comp_id_ptr_rva, ptr_raw) || ptr_raw == 0U ||
        !read_pod(u64_to_ptr(ptr_raw), comp_id) || comp_id == kInvalidSlot) {
        return false;
    }
    out = comp_id;
    return true;
}

const void* find_component_readonly(const ObserveState& s, const void* obj, std::uint16_t comp_id) {
    std::uint64_t type_raw = 0;
    MsvcVecRaw comps{};
    if (!read_at({.base = obj, .offset = s.layout.off_go_type}, type_raw) || type_raw == 0U ||
        !read_at({.base = obj, .offset = s.layout.off_go_comps}, comps) || comps.first == 0U ||
        comps.last < comps.first) {
        return nullptr;
    }
    MsvcVecRaw slots{};
    if (!read_at({.base = u64_to_ptr(type_raw), .offset = s.layout.off_type_slots}, slots) || slots.first == 0U ||
        slots.last < slots.first) {
        return nullptr;
    }
    const std::uint64_t slot_count = (slots.last - slots.first) / sizeof(std::uint16_t);
    std::uint16_t slot = kInvalidSlot;
    if (comp_id >= slot_count ||
        !read_at({.base = u64_to_ptr(slots.first), .offset = static_cast<std::size_t>(comp_id) * 2U}, slot) ||
        slot == kInvalidSlot) {
        return nullptr;
    }
    const std::uint64_t comp_count = (comps.last - comps.first) / sizeof(std::uint64_t);
    std::uint64_t comp_raw = 0;
    if (slot >= comp_count ||
        !read_at({.base = u64_to_ptr(comps.first), .offset = static_cast<std::size_t>(slot) * 8U}, comp_raw) ||
        comp_raw == 0U) {
        return nullptr;
    }
    return u64_to_ptr(comp_raw);
}

bool valid_region_vtables(const ObserveState& s, const void* comp) {
    if (!readable_range(comp, s.layout.off_reg_size)) {
        return false;
    }
    std::uint64_t vt1 = 0;
    std::uint64_t vt2 = 0;
    const auto base_u64 = reinterpret_cast<std::uint64_t>(s.host.image_base);
    return read_at({.base = comp, .offset = 0U}, vt1) && read_at({.base = comp, .offset = s.layout.off_reg_vt2}, vt2) &&
           vt1 == base_u64 + s.layout.region_vt_rva && vt2 == base_u64 + s.layout.region_vt2_rva;
}

std::int32_t read_vec_i32(OffsetRead vec_loc, std::uint32_t index) {
    MsvcVecRaw vec{};
    if (!read_at(vec_loc, vec) || vec.first == 0U || vec.last < vec.first) {
        return -1;
    }
    const std::uint64_t count = (vec.last - vec.first) / sizeof(std::int32_t);
    std::int32_t val = -1;
    if (index >= count ||
        !read_at({.base = u64_to_ptr(vec.first), .offset = static_cast<std::size_t>(index) * 4U}, val)) {
        return -1;
    }
    return val;
}

void decode_owner_faction(std::uint32_t owner_id, BattleRead& out) {
    // Engine uses slot indices 0/1 or campaign faction IDs 11/12 for Allies and Germany.
    if (owner_id == 0U || owner_id == 11U) {
        out.faction = "ALLIED";
        out.faction_key = maps::FactionKey::kAllied;
        return;
    }
    if (owner_id == 1U || owner_id == 12U) {
        out.faction = "GERMAN";
        out.faction_key = maps::FactionKey::kGerman;
        return;
    }
    out.faction = "UNKNOWN";
    out.faction_key = maps::FactionKey::kAny;
}

bool read_attacker_fields(const ObserveState& s, const void* comp_a, std::uint32_t front_index, BattleRead& out) {
    std::uint64_t type_raw = 0;
    std::uint32_t owner = 0xFFFFFFFFU;
    if (!read_at({.base = comp_a, .offset = s.layout.off_reg_type}, type_raw) || type_raw == 0U ||
        !read_at({.base = comp_a, .offset = s.layout.off_reg_owner}, owner)) {
        out.status = "attacker_type";
        return false;
    }
    decode_owner_faction(owner, out);
    std::uint32_t rida = 0;
    MsvcVecRaw fronts{};
    if (!read_at({.base = u64_to_ptr(type_raw), .offset = s.layout.off_rtype_id}, rida) ||
        !read_at({.base = u64_to_ptr(type_raw), .offset = s.layout.off_rtype_fronts}, fronts) || fronts.first == 0U ||
        fronts.last < fronts.first) {
        out.status = "fronts_vec";
        return false;
    }
    out.rida = static_cast<std::int32_t>(rida);
    const std::uint64_t span = fronts.last - fronts.first;
    const std::uint64_t count = span / s.layout.off_front_stride;
    if ((span % s.layout.off_front_stride) != 0U || count > kMaxFronts || front_index >= count) {
        out.status = "fronts_oob";
        return false;
    }
    std::uint32_t ridb = 0;
    const std::size_t entry_off = static_cast<std::size_t>(front_index) * s.layout.off_front_stride;
    if (!read_at({.base = u64_to_ptr(fronts.first), .offset = entry_off}, ridb) || ridb == 0U) {
        out.status = "front_rid";
        return false;
    }
    out.region = static_cast<std::int32_t>(ridb);
    out.front_age = read_vec_i32({.base = comp_a, .offset = s.layout.off_reg_front_ages}, front_index);
    out.battle_count = read_vec_i32({.base = comp_a, .offset = s.layout.off_reg_battle_counts}, front_index);
    return true;
}

bool read_rb_node_links(const void* node, std::array<std::uint64_t, 3>& links, std::uint8_t& is_nil,
                        std::size_t off_is_nil) {
    return read_pod(node, links) && read_at({.base = node, .offset = off_is_nil}, is_nil);
}

struct RbWalkState {
    std::uint64_t cur = 0;
    std::uint64_t best = 0;
    std::uint32_t best_key = 0;
    bool done = false;
};

bool step_rb_walk(const ObserveState& s, std::uint32_t target_rid, RbWalkState& walk) {
    std::array<std::uint64_t, 3> links{};
    std::uint8_t is_nil = 1;
    std::uint32_t key = 0;
    const void* node = u64_to_ptr(walk.cur);
    if (!read_rb_node_links(node, links, is_nil, s.layout.off_map_is_nil)) {
        return false;
    }
    if (is_nil != 0U) {
        walk.done = true;
        return true;
    }
    if (!read_at({.base = node, .offset = s.layout.off_map_key}, key)) {
        return false;
    }
    if (key < target_rid) {
        walk.cur = links[2];
    } else {
        walk.best = walk.cur;
        walk.best_key = key;
        walk.cur = links[0];
    }
    return true;
}

bool lookup_defender_obj_id(const ObserveState& s, std::uint32_t target_rid, std::uint32_t& out_obj_id) {
    // Embedded 16-byte MSVC RB-tree head/size map.
    MsvcMapRaw hdr{};
    std::array<std::uint64_t, 3> head_links{};
    std::uint8_t head_nil = 0;
    if (!read_pod(s.host.image_base + s.layout.region_map_rva, hdr) || hdr.head == 0U || hdr.size == 0U ||
        hdr.size > kMaxMapNodes ||
        !read_rb_node_links(u64_to_ptr(hdr.head), head_links, head_nil, s.layout.off_map_is_nil) || head_nil == 0U) {
        return false;
    }
    RbWalkState walk{.cur = head_links[1], .best = hdr.head};
    for (std::size_t step = 0; step < kMaxRbSteps && !walk.done && walk.cur != 0U && walk.cur != hdr.head; ++step) {
        if (!step_rb_walk(s, target_rid, walk)) {
            return false;
        }
    }
    std::uint32_t val = kInvalidObjectId;
    if (walk.best == hdr.head || walk.best_key != target_rid ||
        !read_at({.base = u64_to_ptr(walk.best), .offset = s.layout.off_map_val}, val) || val == kInvalidObjectId) {
        return false;
    }
    out_obj_id = val;
    return true;
}

bool read_defender_fields(const ObserveState& s, const void* comp_b, BattleRead& out) {
    std::uint64_t type_raw = 0;
    std::uint32_t actual_rid = 0;
    if (!read_at({.base = comp_b, .offset = s.layout.off_reg_type}, type_raw) || type_raw == 0U ||
        !read_at({.base = u64_to_ptr(type_raw), .offset = s.layout.off_rtype_id}, actual_rid)) {
        out.status = "defender_type";
        return false;
    }
    if (std::cmp_not_equal(actual_rid, out.region)) {
        out.status = "defender_rid";
        return false;
    }
    std::int32_t cur_stars = 0;
    std::int32_t max_stars = 0;
    if (!read_at({.base = comp_b, .offset = s.layout.off_reg_stars}, cur_stars) ||
        !read_at({.base = comp_b, .offset = s.layout.off_reg_max_stars}, max_stars)) {
        out.status = "stars_read";
        return false;
    }
    if (max_stars <= 0 || max_stars > kMaxStars || cur_stars < 0 || cur_stars > max_stars) {
        out.status = "stars_range";
        return false;
    }
    out.cur_stars = cur_stars;
    out.max_stars = max_stars;
    const std::int32_t raw_depth = (max_stars - cur_stars) + 1;
    out.depth = raw_depth > max_stars ? max_stars : raw_depth;
    return true;
}

struct CallArgs {
    std::uint32_t region_obj_id = 0;
    std::uint32_t front_index = 0;
};

BattleRead read_battle_context(const ObserveState& s, CallArgs args) {
    BattleRead out{};
    std::uint16_t comp_id = kInvalidSlot;
    if (!read_comp_type_id(s, comp_id)) {
        out.status = "comp_id";
        return out;
    }
    const void* att_obj = find_game_object(s, args.region_obj_id);
    if (att_obj == nullptr) {
        out.status = "attacker_obj";
        return out;
    }
    const void* comp_a = find_component_readonly(s, att_obj, comp_id);
    if (comp_a == nullptr) {
        out.status = "attacker_comp";
        return out;
    }
    if (!valid_region_vtables(s, comp_a)) {
        out.status = "attacker_vt";
        return out;
    }
    if (!read_attacker_fields(s, comp_a, args.front_index, out)) {
        return out;
    }
    std::uint32_t def_obj_id = kInvalidObjectId;
    if (!lookup_defender_obj_id(s, static_cast<std::uint32_t>(out.region), def_obj_id)) {
        out.status = "defender_map";
        return out;
    }
    const void* def_obj = find_game_object(s, def_obj_id);
    if (def_obj == nullptr) {
        out.status = "defender_obj";
        return out;
    }
    const void* comp_b = find_component_readonly(s, def_obj, comp_id);
    if (comp_b == nullptr) {
        out.status = "defender_comp";
        return out;
    }
    if (!valid_region_vtables(s, comp_b)) {
        out.status = "defender_vt";
        return out;
    }
    static_cast<void>(read_defender_fields(s, comp_b, out));
    return out;
}

void copy_token(std::array<char, kMaxInstanceName + 1U>& dst, std::string_view token, std::size_t& out_len) {
    const std::size_t n = token.size() < kMaxInstanceName ? token.size() : kMaxInstanceName;
    std::memcpy(dst.data(), token.data(), n);
    dst[n] = '\0';
    out_len = n;
}

bool decode_instance_name(const MsvcStrRaw& raw, std::array<char, kMaxInstanceName + 1U>& out, std::size_t& out_len) {
    if (raw.size == 0U || raw.size > kMaxInstanceName || raw.res < 15U || raw.size > raw.res) {
        return false;
    }
    const auto len = static_cast<std::size_t>(raw.size);
    if (raw.res < 16U) {
        std::memcpy(out.data(), raw.bx.data(), len);
    } else {
        std::uint64_t heap_raw = 0;
        std::memcpy(&heap_raw, raw.bx.data(), sizeof(heap_raw));
        const void* heap_ptr = u64_to_ptr(heap_raw);
        if (heap_ptr == nullptr || !readable_range(heap_ptr, len)) {
            return false;
        }
        std::memcpy(out.data(), heap_ptr, len);
    }
    for (std::size_t i = 0; i < len; ++i) {
        if (!safe_name_char(out[i])) {
            return false;
        }
    }
    out[len] = '\0';
    out_len = len;
    return true;
}

InstanceRead read_instance_info(const ObserveState& s, const void* inst_ptr) {
    InstanceRead out{};
    if (inst_ptr == nullptr) {
        copy_token(out.name, "null", out.name_len);
        return out;
    }
    if (!readable_range(inst_ptr, s.layout.off_inst_size)) {
        copy_token(out.name, "unreadable", out.name_len);
        return out;
    }
    std::uint64_t vt = 0;
    MsvcStrRaw raw_name{};
    std::uint64_t is_strat = 1;
    if (!read_at({.base = inst_ptr, .offset = 0U}, vt) ||
        !read_at({.base = inst_ptr, .offset = s.layout.off_inst_name}, raw_name) ||
        !read_at({.base = inst_ptr, .offset = s.layout.off_inst_crc}, out.crc) ||
        !read_at({.base = inst_ptr, .offset = s.layout.off_inst_strategic}, is_strat)) {
        copy_token(out.name, "unreadable", out.name_len);
        return out;
    }
    out.is_strategic = is_strat != 0U;
    const auto base_u64 = reinterpret_cast<std::uint64_t>(s.host.image_base);
    const bool vt_ok = vt == base_u64 + s.layout.inst_vt_rva || vt == base_u64 + s.layout.inst_base_vt_rva;
    if (!vt_ok) {
        copy_token(out.name, "invalid", out.name_len);
        return out;
    }
    if (!decode_instance_name(raw_name, out.name, out.name_len)) {
        copy_token(out.name, "invalid", out.name_len);
        return out;
    }
    const bool crc_ok = ieee_crc32_upper({out.name.data(), out.name_len}) == out.crc;
    out.valid = (crc_ok && !out.is_strategic) ? 1UL : 0UL;
    return out;
}

bool valid_find_inst_prologue(const ObserveHost& host, const spec::Step1Spec& layout) {
    if (layout.schema != 2UL || layout.find_inst_rva >= host.image_size ||
        layout.find_inst_prologue_len < spec::kMinPrologueBytes ||
        layout.find_inst_prologue_len > host.image_size - layout.find_inst_rva) {
        return false;
    }
    const unsigned char* fn_ptr = host.image_base + layout.find_inst_rva;
    return executable_addr(fn_ptr) && readable_range(fn_ptr, layout.find_inst_prologue_len) &&
           std::memcmp(fn_ptr, layout.find_inst_prologue.data(), layout.find_inst_prologue_len) == 0;
}

bool valid_instance_manager(const ObserveState& s, const void*& mgr_out) {
    const unsigned char* mgr_ptr = s.host.image_base + s.layout.inst_mgr_rva;
    if (!readable_range(mgr_ptr, s.layout.off_mgr_size)) {
        return false;
    }
    std::uint64_t vt = 0;
    std::uint64_t head = 0;
    std::uint64_t count = 0;
    const auto base_u64 = reinterpret_cast<std::uint64_t>(s.host.image_base);
    if (!read_at({.base = mgr_ptr, .offset = 0U}, vt) ||
        !read_at({.base = mgr_ptr, .offset = s.layout.off_mgr_head}, head) ||
        !read_at({.base = mgr_ptr, .offset = s.layout.off_mgr_count}, count)) {
        return false;
    }
    if (vt != base_u64 + s.layout.inst_mgr_vt_rva || head == 0U || count == 0U) {
        return false;
    }
    mgr_out = mgr_ptr;
    return true;
}

struct SwapOutcome {
    const void* ptr = nullptr;
    std::array<char, kMaxInstanceName + 1U> chosen_name{};
    std::uint32_t chosen_crc = 0;
    std::int32_t final_marker = -1;
    DWORD overridden = 0;
    const char* reason = "keep_stock";
};

struct SwapInput {
    const void* stock_ptr = nullptr;
    const BattleRead* battle = nullptr;
    const InstanceRead* stock_inst = nullptr;
    DWORD reverse = 0;
    std::int32_t stock_marker = -1;
    std::int32_t* out_marker_index = nullptr;
};

const maps::MapEntry* select_swap_entry(const ObserveState& s, const SwapInput& in, const char*& reason_out) {
    if (in.reverse != 0UL) {
        reason_out = "reverse_passthrough";
        return nullptr;
    }
    if (std::string_view(in.battle->status) != "ok") {
        reason_out = "read_failed";
        return nullptr;
    }
    if (in.stock_inst->valid == 0UL) {
        reason_out = "stock_invalid";
        return nullptr;
    }
    if (in.battle->depth < maps::kMinSwapDepth) {
        reason_out = "depth_lt_1";
        return nullptr;
    }
    if (in.battle->faction_key == maps::FactionKey::kAny) {
        reason_out = "unknown_faction";
        return nullptr;
    }
    const maps::MapEntry* entry = maps::lookup(s.table, {
                                                            .region = in.battle->region,
                                                            .depth = in.battle->depth,
                                                            .faction = in.battle->faction_key,
                                                            .front_age = in.battle->front_age,
                                                            .battle_count = in.battle->battle_count,
                                                        });
    if (entry == nullptr) {
        reason_out = "no_entry";
        return nullptr;
    }
    const std::string_view entry_name(entry->name.data(), entry->name_len);
    const std::string_view stock_name(in.stock_inst->name.data(), in.stock_inst->name_len);
    if (entry->crc32 == in.stock_inst->crc && ascii_ieq(entry_name, stock_name)) {
        reason_out = "matches_stock";
        return nullptr;
    }
    return entry;
}

const void* lookup_game_instance(const ObserveState& s, const maps::MapEntry& entry, InstanceRead& cand_out,
                                 const char*& reason_out) {
    const void* mgr = nullptr;
    if (!valid_instance_manager(s, mgr)) {
        reason_out = "mgr_invalid";
        return nullptr;
    }
    if (!valid_find_inst_prologue(s.host, s.layout)) {
        reason_out = "find_fn_prologue";
        return nullptr;
    }
    const unsigned char* fn_addr = s.host.image_base + s.layout.find_inst_rva;
    FindInstanceByCrcFn find_fn = nullptr;
    std::memcpy(static_cast<void*>(&find_fn), static_cast<const void*>(&fn_addr), sizeof(find_fn));
    const void* cand = find_fn(mgr, entry.crc32);
    if (cand == nullptr) {
        reason_out = "map_not_found";
        return nullptr;
    }
    cand_out = read_instance_info(s, cand);
    if (cand_out.is_strategic) {
        reason_out = "strategic_map";
        return nullptr;
    }
    if (cand_out.valid == 0UL) {
        reason_out = "cand_invalid";
        return nullptr;
    }
    const std::string_view entry_name(entry.name.data(), entry.name_len);
    const std::string_view cand_name(cand_out.name.data(), cand_out.name_len);
    if (!ascii_ieq(cand_name, entry_name)) {
        reason_out = "name_mismatch";
        return nullptr;
    }
    return cand;
}

SwapOutcome evaluate_swap(const ObserveState& s, const SwapInput& in) {
    SwapOutcome out{};
    out.ptr = in.stock_ptr;
    out.chosen_name = in.stock_inst->name;
    out.chosen_crc = in.stock_inst->crc;
    out.final_marker = in.stock_marker;
    const maps::MapEntry* entry = select_swap_entry(s, in, out.reason);
    if (entry == nullptr) {
        return out;
    }
    InstanceRead cand_info{};
    const void* cand = lookup_game_instance(s, *entry, cand_info, out.reason);
    if (cand == nullptr) {
        return out;
    }
    out.ptr = cand;
    out.chosen_name = cand_info.name;
    out.chosen_crc = cand_info.crc;
    if (entry->marker >= 0 && in.out_marker_index != nullptr &&
        writable_range(in.out_marker_index, sizeof(std::int32_t))) {
        *in.out_marker_index = static_cast<std::int32_t>(entry->marker);
        out.final_marker = static_cast<std::int32_t>(entry->marker);
    }
    out.overridden = 1UL;
    out.reason = "override_applied";
    return out;
}

const char* classify_stage(const spec::Step1Spec& layout, unsigned long caller_rva, DWORD& reverse_out) {
    reverse_out = 0UL;
    if (caller_rva == 0UL) {
        return "other";
    }
    if (caller_rva == layout.call_reverse_rva) {
        reverse_out = 1UL;
        return "reverse";
    }
    if (caller_rva == layout.call_preview_rva) {
        return "preview";
    }
    if (caller_rva == layout.call_bind_rva) {
        return "bind";
    }
    if (caller_rva == layout.call_launch_rva) {
        return "launch";
    }
    if (caller_rva == layout.call_autoresolve_rva) {
        return "autoresolve";
    }
    return "other";
}

unsigned long caller_rva_from(const ObserveHost& host, const void* ret_addr) {
    const auto base = reinterpret_cast<std::uintptr_t>(host.image_base);
    const auto addr = reinterpret_cast<std::uintptr_t>(ret_addr);
    if (base != 0U && addr >= base && addr - base < host.image_size) {
        return static_cast<unsigned long>(addr - base);
    }
    return 0UL;
}

struct ObserveRecord {
    unsigned long seq = 0;
    const char* stage = "other";
    unsigned long caller_rva = 0;
    DWORD reverse = 0;
    std::uint32_t obj_id = 0;
    std::uint32_t front = 0;
    std::int32_t marker = -1;
    const BattleRead* battle = nullptr;
    const InstanceRead* inst = nullptr;
    const SwapOutcome* swap = nullptr;
};

int format_event_prefix(std::array<char, 768>& line, const ObserveRecord& rec, const char* kind) {
    SYSTEMTIME time{};
    GetSystemTime(&time);
    return _snprintf(line.data(), line.size(),
                     "utc=%04d-%02d-%02dT%02d:%02d:%02dZ event=%s seq=%lu stage=%s caller_rva=0x%lx reverse=%lu "
                     "obj_id=%lu front=%lu read=%s rida=%ld region=%ld faction=%s cur_stars=%ld max_stars=%ld "
                     "depth=%ld front_age=%ld battle_count=%ld ",
                     time.wYear, time.wMonth, time.wDay, time.wHour, time.wMinute, time.wSecond, kind, rec.seq,
                     rec.stage, rec.caller_rva, rec.reverse, static_cast<unsigned long>(rec.obj_id),
                     static_cast<unsigned long>(rec.front), rec.battle->status, static_cast<long>(rec.battle->rida),
                     static_cast<long>(rec.battle->region), rec.battle->faction,
                     static_cast<long>(rec.battle->cur_stars), static_cast<long>(rec.battle->max_stars),
                     static_cast<long>(rec.battle->depth), static_cast<long>(rec.battle->front_age),
                     static_cast<long>(rec.battle->battle_count));
}

void emit_event_line(const ObserveHost& host, const ObserveRecord& rec) {
    std::array<char, 768> line{};
    const int head = format_event_prefix(line, rec, rec.swap != nullptr ? "swap" : "observe");
    if (head <= 0 || static_cast<std::size_t>(head) >= line.size()) {
        return;
    }
    const std::size_t rem = line.size() - static_cast<std::size_t>(head);
    int tail = 0;
    if (rec.swap != nullptr) {
        tail =
            _snprintf(line.data() + head, rem,
                      "stock_marker=%ld final_marker=%ld stock_map=%s stock_crc=0x%08lx inst_valid=%lu "
                      "chosen_map=%s chosen_crc=0x%08lx override=%lu reason=%s\n",
                      static_cast<long>(rec.marker), static_cast<long>(rec.swap->final_marker), rec.inst->name.data(),
                      static_cast<unsigned long>(rec.inst->crc), rec.inst->valid, rec.swap->chosen_name.data(),
                      static_cast<unsigned long>(rec.swap->chosen_crc), rec.swap->overridden, rec.swap->reason);
    } else {
        tail =
            _snprintf(line.data() + head, rem, "marker=%ld stock_map=%s stock_crc=0x%08lx inst_valid=%lu override=0\n",
                      static_cast<long>(rec.marker), rec.inst->name.data(), static_cast<unsigned long>(rec.inst->crc),
                      rec.inst->valid);
    }
    if (tail > 0 && std::cmp_less(tail, rem) && host.write_log != nullptr) {
        const DWORD total = static_cast<DWORD>(head) + static_cast<DWORD>(tail);
        static_cast<void>(host.write_log(line.data(), total));
    }
}

const void* __fastcall detour_get_instance_data(std::uint32_t region_obj_id, std::uint32_t front_index,
                                                std::int32_t* out_marker_index) {
    ObserveState& state = observe_state();
    // Always execute stock first so *out_marker_index and fail-closed fallback remain intact.
    auto* original = reinterpret_cast<GetInstanceDataFn>(state.original_raw);
    const void* const stock_ptr =
        original != nullptr ? original(region_obj_id, front_index, out_marker_index) : nullptr;
    const DWORD saved_error = GetLastError();
    const unsigned long caller_rva = caller_rva_from(state.host, __builtin_return_address(0));
    DWORD reverse = 0UL;
    const char* const stage = classify_stage(state.layout, caller_rva, reverse);
    const BattleRead battle = read_battle_context(state, {.region_obj_id = region_obj_id, .front_index = front_index});
    const InstanceRead inst = read_instance_info(state, stock_ptr);
    const std::int32_t marker =
        out_marker_index != nullptr && readable_range(out_marker_index, sizeof(std::int32_t)) ? *out_marker_index : -1;
    const unsigned long seq = state.seq.fetch_add(1UL, std::memory_order_relaxed) + 1UL;
    ObserveRecord rec{
        .seq = seq,
        .stage = stage,
        .caller_rva = caller_rva,
        .reverse = reverse,
        .obj_id = region_obj_id,
        .front = front_index,
        .marker = marker,
        .battle = &battle,
        .inst = &inst,
    };
    const void* result_ptr = stock_ptr;
    SwapOutcome outcome{};
    if (state.swap_mode) {
        outcome = evaluate_swap(state, {
                                           .stock_ptr = stock_ptr,
                                           .battle = &battle,
                                           .stock_inst = &inst,
                                           .reverse = reverse,
                                           .stock_marker = marker,
                                           .out_marker_index = out_marker_index,
                                       });
        rec.swap = &outcome;
        result_ptr = outcome.ptr;
        if (reverse == 0UL && std::string_view(stage) == "launch") {
            TacticalLaunchInfo launch{
                .valid = std::string_view(battle.status) == "ok",
                .overridden = outcome.overridden != 0UL,
                .faction = battle.faction_key,
                .region = battle.region,
                .depth = battle.depth,
                .battle_count = battle.battle_count,
            };
            const std::string_view chosen_sv(outcome.chosen_name.data());
            if (maps::copy_leaf_name(chosen_sv, launch.leaf)) {
                const bool stock_tactical = outcome.overridden == 0UL && inst.valid != 0UL && !inst.is_strategic &&
                                            inst.crc != 0U && launch.leaf.crc32 == inst.crc &&
                                            launch.leaf.crc32 == outcome.chosen_crc;
                launch.leaf_valid = stock_tactical;
            }
            record_tactical_launch(launch);
        }
    }
    emit_event_line(state.host, rec);
    SetLastError(saved_error);
    return result_ptr;
}

bool valid_host_iface(const ObserveHost* host) {
    return host != nullptr && host->abi == kAbi && host->size == sizeof(ObserveHost) && host->revision != nullptr &&
           kRevision == host->revision && host->install_hook != nullptr && host->write_log != nullptr &&
           host->image_base != nullptr && host->image_size != 0UL;
}

DWORD install_detour(const ObserveHost* host, const spec::Step1Spec* layout, HookErr* hook_err) {
    ObserveState& state = observe_state();
    const HookRequest req{
        .rva = layout->hook_rva,
        .patch_len = layout->patch_len,
        .prologue_len = layout->prologue_len,
        .prologue = layout->prologue.data(),
        .detour = reinterpret_cast<void*>(&detour_get_instance_data),
        .trampoline_out = &state.original_raw,
    };
    const HookInstallResult res = host->install_hook(&req);
    if (hook_err != nullptr) {
        *hook_err = res.error;
    }
    return (res.ok != 0UL && state.original_raw != nullptr) ? 1UL : 0UL;
}

} // namespace

DWORD arm_observer(const ObserveHost* host, const spec::Step1Spec* layout, HookErr* hook_err) {
    if (hook_err != nullptr) {
        *hook_err = HookErr::kSkipped;
    }
    if (!valid_host_iface(host) || layout == nullptr) {
        return 0UL;
    }
    ObserveState& state = observe_state();
    if (state.original_raw != nullptr) {
        return 0UL;
    }
    state.host = *host;
    state.layout = *layout;
    state.swap_mode = false;
    state.table.count = 0U;
    state.seq.store(0UL, std::memory_order_relaxed);
    return install_detour(host, layout, hook_err);
}

DWORD arm_swapper(const ObserveHost* host, const spec::Step1Spec* layout, const maps::MapTable* table,
                  HookErr* hook_err) {
    if (hook_err != nullptr) {
        *hook_err = HookErr::kSkipped;
    }
    if (!valid_host_iface(host) || layout == nullptr || table == nullptr || table->count == 0U ||
        layout->schema != 2UL) {
        return 0UL;
    }
    if (!valid_find_inst_prologue(*host, *layout)) {
        if (hook_err != nullptr) {
            *hook_err = HookErr::kFindFnPrologue;
        }
        return 0UL;
    }
    ObserveState& state = observe_state();
    if (state.original_raw != nullptr) {
        return 0UL;
    }
    state.host = *host;
    state.layout = *layout;
    state.table = *table;
    state.swap_mode = true;
    state.seq.store(0UL, std::memory_order_relaxed);
    return install_detour(host, layout, hook_err);
}

CarryErr query_region_state(DWORD region_id, RegionStateOut* out) {
    if (out == nullptr) {
        return CarryErr::kUnavailable;
    }
    *out = {};
    const ObserveState& s = observe_state();
    if (s.original_raw == nullptr || s.host.image_base == nullptr) {
        return CarryErr::kUnavailable;
    }
    if (region_id == 0UL || region_id >= kInvalidObjectId) {
        return CarryErr::kBadRange;
    }
    std::uint16_t comp_id = kInvalidSlot;
    if (!read_comp_type_id(s, comp_id)) {
        return CarryErr::kUnavailable;
    }
    std::uint32_t obj_id = kInvalidObjectId;
    if (!lookup_defender_obj_id(s, static_cast<std::uint32_t>(region_id), obj_id)) {
        return CarryErr::kBadObject;
    }
    const void* obj = find_game_object(s, obj_id);
    if (obj == nullptr) {
        return CarryErr::kBadObject;
    }
    const void* comp = find_component_readonly(s, obj, comp_id);
    if (comp == nullptr || !valid_region_vtables(s, comp)) {
        return CarryErr::kBadComponent;
    }
    BattleRead probe{};
    probe.region = static_cast<std::int32_t>(region_id);
    if (!read_defender_fields(s, comp, probe)) {
        return CarryErr::kBadComponent;
    }
    std::uint32_t owner_raw = 0xFFFFFFFFU;
    if (!read_at({.base = comp, .offset = s.layout.off_reg_owner}, owner_raw)) {
        return CarryErr::kBadComponent;
    }
    decode_owner_faction(owner_raw, probe);
    *out = {
        .region = region_id,
        .cur_stars = probe.cur_stars,
        .max_stars = probe.max_stars,
        .depth = probe.depth,
        .owner = probe.faction_key,
    };
    return CarryErr::kOk;
}

} // namespace tgwv2
