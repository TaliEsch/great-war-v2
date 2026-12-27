#include <windows.h>

#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "client_held_ground_spec.hpp"
#include "step.hpp"

namespace tgwv2 {
namespace {

using client_hg_spec::AddrId;
using client_hg_spec::ClientHeldGroundSpec;
using client_hg_spec::HelperId;
using client_hg_spec::OffId;

constexpr const char* kNoBuildStateName = "V2_HeldGroundNoBuild";
constexpr std::uint32_t kSectorBitsMask = 0xFFF00000U;
constexpr std::uint64_t kDestroyedFlagBit = 1ULL << 59U;
constexpr std::size_t kMaxPlayers = 32U;
constexpr std::size_t kMaxTreeNodes = 256U;

using GetFriendlyBitsFn = std::uint32_t(__fastcall*)(void* player);
using IsLocInMaskFn = bool(__fastcall*)(std::uint32_t mask, const float* pos);
using GetCurrentInstanceFn = void*(__fastcall*)();
using GetObjectPosFn = const float*(__fastcall*)(void* obj);
using GetTerrainRegionBitsFn = std::uint64_t(__fastcall*)(void* terrain_region, const float* pos);
using LuaIsObjectInStateFn = bool(__fastcall*)(const void* handle_ptr, const char* state_name);
using LuaIsStateValidFn = bool(__fastcall*)(const char* state_name);
using VtablePtrFn = void*(__fastcall*)(void* self);

struct ResolvedFns {
    GetCurrentInstanceFn get_current_instance = nullptr;
    GetObjectPosFn get_object_pos = nullptr;
    GetTerrainRegionBitsFn get_terrain_region_bits = nullptr;
    LuaIsObjectInStateFn lua_is_object_in_state = nullptr;
    LuaIsStateValidFn lua_is_state_valid = nullptr;
};

struct MaskLogKey {
    bool valid = false;
    std::uint8_t caller = 0;
    std::uint32_t orig = 0;
    std::uint32_t blocked = 0;
    std::uint32_t out = 0;
};

struct PreviewLogKey {
    bool valid = false;
    long x = 0;
    long y = 0;
    std::uint32_t site_bits = 0;
    std::uint32_t mask = 0;
    std::uint32_t blocked = 0;
    bool allowed = false;
};

struct ClientHgState {
    std::atomic<bool> armed{false};
    std::atomic<std::uint32_t> last_blocked_mask{0U};
    SRWLOCK log_lock = SRWLOCK_INIT;
    ClientHostApi host{};
    ClientHeldGroundSpec spec{};
    ResolvedFns fns{};
    void* orig_get_friendly_bits = nullptr;
    void* orig_is_loc_in_mask = nullptr;
    MaskLogKey last_mask_log{};
    PreviewLogKey last_preview_log{};
};

ClientHgState& hg_state() {
    static ClientHgState state{};
    return state;
}

template <typename Fn> Fn resolve_fn(const unsigned char* base, unsigned long rva) {
    const unsigned char* addr = base + rva;
    Fn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&addr), sizeof(fn));
    return fn;
}

template <typename T> bool read_value(const void* base, std::size_t offset, T& out) {
    const auto* ptr = base != nullptr ? (static_cast<const unsigned char*>(base) + offset) : nullptr;
    if (ptr == nullptr || !readable_range(ptr, sizeof(T))) {
        return false;
    }
    std::memcpy(static_cast<void*>(&out), ptr, sizeof(T));
    return true;
}

bool read_u64(const void* base, std::size_t offset, std::uint64_t& out) {
    return read_value<std::uint64_t>(base, offset, out);
}

bool read_u8(const void* base, std::size_t offset, std::uint8_t& out) {
    return read_value<std::uint8_t>(base, offset, out);
}

void* call_vslot_ptr(void* obj, unsigned long vslot_offset) {
    const void* vt = nullptr;
    const void* fn_ptr = nullptr;
    if (!read_value<const void*>(obj, 0U, vt) || vt == nullptr || !read_value<const void*>(vt, vslot_offset, fn_ptr) ||
        fn_ptr == nullptr || !executable_addr(fn_ptr)) {
        return nullptr;
    }
    VtablePtrFn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&fn_ptr), sizeof(fn));
    return fn(obj);
}

unsigned long bounded_caller_rva(const ClientHostApi& host, const void* ret_ptr) {
    const auto base = reinterpret_cast<std::uintptr_t>(host.image_base);
    const auto ret_addr = reinterpret_cast<std::uintptr_t>(ret_ptr);
    if (ret_addr < base || (ret_addr - base) >= host.image_size) {
        return 0UL;
    }
    return static_cast<unsigned long>(ret_addr - base);
}

void emit_hg_log(const ClientHgState& st, std::string_view body) {
    if (st.host.write_log == nullptr || body.empty()) {
        return;
    }
    std::array<char, 768> line{};
    const std::size_t len = format_utc_log_line(line, body);
    if (len != 0U) {
        static_cast<void>(st.host.write_log(line.data(), static_cast<DWORD>(len)));
    }
}

void emit_hg_fmt(const ClientHgState& st, const char* body, int n, std::size_t cap) {
    if (n > 0 && std::cmp_less(n, cap)) {
        emit_hg_log(st, {body, static_cast<std::size_t>(n)});
    }
}

struct MaskLogEntry {
    std::uint8_t caller_id = 0U;
    const char* caller_name = "";
    std::uint32_t orig_mask = 0U;
    std::uint32_t blocked = 0U;
    std::uint32_t out_mask = 0U;
};

void maybe_log_mask(ClientHgState& st, const MaskLogEntry& entry) {
    AcquireSRWLockExclusive(&st.log_lock);
    const MaskLogKey prev = st.last_mask_log;
    const bool same = prev.valid && prev.caller == entry.caller_id && prev.orig == entry.orig_mask &&
                      prev.blocked == entry.blocked && prev.out == entry.out_mask;
    const bool should_emit = !same && (entry.blocked != 0U || (prev.valid && prev.blocked != 0U));
    if (should_emit) {
        st.last_mask_log = {
            .valid = true,
            .caller = entry.caller_id,
            .orig = entry.orig_mask,
            .blocked = entry.blocked,
            .out = entry.out_mask,
        };
    }
    ReleaseSRWLockExclusive(&st.log_lock);
    if (!should_emit) {
        return;
    }
    std::array<char, 192> body{};
    const int n =
        _snprintf(body.data(), body.size(), "event=hg_client_mask caller=%s orig=0x%x blocked=0x%x out=0x%x dry_run=%d",
                  entry.caller_name, static_cast<unsigned>(entry.orig_mask), static_cast<unsigned>(entry.blocked),
                  static_cast<unsigned>(entry.out_mask), st.host.is_dry_run ? 1 : 0);
    emit_hg_fmt(st, body.data(), n, body.size());
}

void maybe_log_preview(ClientHgState& st, const PreviewLogKey& key) {
    AcquireSRWLockExclusive(&st.log_lock);
    const PreviewLogKey prev = st.last_preview_log;
    const bool same = prev.valid && prev.x == key.x && prev.y == key.y && prev.site_bits == key.site_bits &&
                      prev.mask == key.mask && prev.blocked == key.blocked && prev.allowed == key.allowed;
    if (!same) {
        st.last_preview_log = key;
    }
    ReleaseSRWLockExclusive(&st.log_lock);
    if (same) {
        return;
    }
    std::array<char, 224> body{};
    const int n = _snprintf(body.data(), body.size(),
                            "event=hg_client_preview x=%ld y=%ld site_bits=0x%x mask=0x%x blocked=0x%x allowed=%d "
                            "dry_run=%d",
                            key.x, key.y, static_cast<unsigned>(key.site_bits), static_cast<unsigned>(key.mask),
                            static_cast<unsigned>(key.blocked), key.allowed ? 1 : 0, st.host.is_dry_run ? 1 : 0);
    emit_hg_fmt(st, body.data(), n, body.size());
}

std::size_t count_human_players(const ClientHeldGroundSpec& sp, const void* begin_ptr, std::size_t count) {
    const unsigned long human_off = client_hg_spec::off(sp, OffId::kPlayerIsHuman);
    std::size_t humans = 0U;
    for (std::size_t i = 0; i < count; ++i) {
        const void* player_ptr = nullptr;
        if (!read_value<const void*>(begin_ptr, i * sizeof(const void*), player_ptr) || player_ptr == nullptr) {
            continue;
        }
        std::uint8_t is_human = 0U;
        if (read_u8(player_ptr, human_off, is_human) && is_human != 0U) {
            humans += 1U;
        }
    }
    return humans;
}

bool is_single_human_match(const ClientHgState& st, void* inst) {
    const void* const player_mgr = call_vslot_ptr(inst, client_hg_spec::off(st.spec, OffId::kInstPlayerMgrVslot));
    if (player_mgr == nullptr) {
        return false;
    }
    const unsigned char* begin_ptr = nullptr;
    const unsigned char* end_ptr = nullptr;
    if (!read_value<const unsigned char*>(player_mgr, client_hg_spec::off(st.spec, OffId::kPmgrBegin), begin_ptr) ||
        !read_value<const unsigned char*>(player_mgr, client_hg_spec::off(st.spec, OffId::kPmgrEnd), end_ptr) ||
        begin_ptr == nullptr || end_ptr < begin_ptr) {
        return false;
    }
    const auto span = static_cast<std::size_t>(end_ptr - begin_ptr);
    if ((span % sizeof(const void*)) != 0U) {
        return false;
    }
    const std::size_t count = span / sizeof(const void*);
    if (count == 0U || count > kMaxPlayers || !readable_range(begin_ptr, span)) {
        return false;
    }
    return count_human_players(st.spec, begin_ptr, count) == 1U;
}

bool object_has_no_build_state(const ClientHgState& st, void* obj) {
    struct HandleSlot {
        void* reserved = nullptr;
        void* object = nullptr;
    };
    const HandleSlot slot{.reserved = nullptr, .object = obj};
    const HandleSlot* handle = &slot;
    return st.fns.lua_is_object_in_state(static_cast<const void*>(&handle), kNoBuildStateName);
}

bool read_tree_child(const void* node, unsigned long child_off, unsigned long nil_off, const void*& child_out,
                     std::uint8_t& nil_out) {
    child_out = nullptr;
    nil_out = 1U;
    return read_value<const void*>(node, child_off, child_out) && child_out != nullptr &&
           read_u8(child_out, nil_off, nil_out);
}

const void* tree_leftmost(const ClientHeldGroundSpec& sp, const void* start) {
    const unsigned long left_off = client_hg_spec::off(sp, OffId::kTreeLeft);
    const unsigned long nil_off = client_hg_spec::off(sp, OffId::kTreeIsNil);
    const void* cur = start;
    for (std::size_t depth = 0; depth < kMaxTreeNodes; ++depth) {
        const void* left = nullptr;
        std::uint8_t left_nil = 1U;
        if (!read_tree_child(cur, left_off, nil_off, left, left_nil)) {
            return nullptr;
        }
        if (left_nil != 0U) {
            return cur;
        }
        cur = left;
    }
    return nullptr;
}

const void* tree_ascend_parent(const ClientHeldGroundSpec& sp, const void* start) {
    const unsigned long parent_off = client_hg_spec::off(sp, OffId::kTreeParent);
    const unsigned long right_off = client_hg_spec::off(sp, OffId::kTreeRight);
    const unsigned long nil_off = client_hg_spec::off(sp, OffId::kTreeIsNil);
    const void* cur = start;
    for (std::size_t depth = 0; depth < kMaxTreeNodes; ++depth) {
        const void* parent = nullptr;
        std::uint8_t parent_nil = 1U;
        if (!read_tree_child(cur, parent_off, nil_off, parent, parent_nil)) {
            return nullptr;
        }
        if (parent_nil != 0U) {
            return parent;
        }
        const void* p_right = nullptr;
        if (!read_value<const void*>(parent, right_off, p_right)) {
            return nullptr;
        }
        if (cur != p_right) {
            return parent;
        }
        cur = parent;
    }
    return nullptr;
}

const void* tree_next_node(const ClientHeldGroundSpec& sp, const void* node) {
    const void* right = nullptr;
    std::uint8_t right_nil = 1U;
    if (!read_tree_child(node, client_hg_spec::off(sp, OffId::kTreeRight), client_hg_spec::off(sp, OffId::kTreeIsNil),
                         right, right_nil)) {
        return nullptr;
    }
    return right_nil == 0U ? tree_leftmost(sp, right) : tree_ascend_parent(sp, node);
}

struct SectorQuery {
    void* player = nullptr;
    void* terrain_region = nullptr;
    std::uint32_t orig_mask = 0U;
};

std::uint32_t node_blocked_bits(const ClientHgState& st, const void* node, const SectorQuery& query) {
    void* obj = nullptr;
    if (!read_value<void*>(node, client_hg_spec::off(st.spec, OffId::kTreeObj), obj) || obj == nullptr) {
        return 0U;
    }
    std::uint64_t flags = 0U;
    if (!read_u64(obj, client_hg_spec::off(st.spec, OffId::kObjFlags), flags) || (flags & kDestroyedFlagBit) != 0U ||
        !object_has_no_build_state(st, obj)) {
        return 0U;
    }
    const float* pos = st.fns.get_object_pos(obj);
    if (pos == nullptr || !readable_range(pos, 2U * sizeof(float))) {
        return 0U;
    }
    const std::uint64_t bits = st.fns.get_terrain_region_bits(query.terrain_region, pos);
    return static_cast<std::uint32_t>(bits) & kSectorBitsMask & query.orig_mask;
}

std::uint32_t compute_blocked_sector_mask(const ClientHgState& st, const SectorQuery& query) {
    const void* const cp_owner = call_vslot_ptr(query.player, client_hg_spec::off(st.spec, OffId::kPlayerCpOwnerVslot));
    if (cp_owner == nullptr) {
        return 0U;
    }
    const void* head = nullptr;
    if (!read_value<const void*>(cp_owner, client_hg_spec::off(st.spec, OffId::kCpOwnerTreeHead), head) ||
        head == nullptr) {
        return 0U;
    }
    const void* cur = nullptr;
    if (!read_value<const void*>(head, client_hg_spec::off(st.spec, OffId::kTreeLeft), cur) || cur == nullptr) {
        return 0U;
    }
    const unsigned long nil_off = client_hg_spec::off(st.spec, OffId::kTreeIsNil);
    std::uint32_t blocked = 0U;
    for (std::size_t visited = 0; visited < kMaxTreeNodes && cur != nullptr && cur != head; ++visited) {
        std::uint8_t is_nil = 1U;
        if (!read_u8(cur, nil_off, is_nil) || is_nil != 0U) {
            break;
        }
        blocked |= node_blocked_bits(st, cur, query);
        cur = tree_next_node(st.spec, cur);
    }
    return blocked;
}

bool match_mask_caller(const ClientHeldGroundSpec& sp, unsigned long caller_rva, std::uint8_t& caller_id,
                       const char*& caller_name) {
    if (caller_rva == client_hg_spec::addr(sp, AddrId::kRetGridMask)) {
        caller_id = 1U;
        caller_name = "grid";
        return true;
    }
    if (caller_rva == client_hg_spec::addr(sp, AddrId::kRetValidatePlace)) {
        caller_id = 2U;
        caller_name = "validate";
        return true;
    }
    if (caller_rva == client_hg_spec::addr(sp, AddrId::kRetValidateChain)) {
        caller_id = 3U;
        caller_name = "chain";
        return true;
    }
    return false;
}

std::uint32_t __fastcall detour_get_friendly_bits(void* player) {
    ClientHgState& st = hg_state();
    auto* orig = reinterpret_cast<GetFriendlyBitsFn>(st.orig_get_friendly_bits);
    const std::uint32_t orig_mask = orig != nullptr ? orig(player) : 0U;
    if (!st.armed.load(std::memory_order_acquire) || orig_mask == 0U || player == nullptr) {
        return orig_mask;
    }
    const unsigned long caller_rva = bounded_caller_rva(st.host, __builtin_return_address(0));
    std::uint8_t caller_id = 0U;
    const char* caller_name = "";
    if (!match_mask_caller(st.spec, caller_rva, caller_id, caller_name)) {
        return orig_mask;
    }
    if (!st.fns.lua_is_state_valid(kNoBuildStateName)) {
        st.last_blocked_mask.store(0U, std::memory_order_release);
        return orig_mask;
    }
    void* inst = st.fns.get_current_instance();
    if (inst == nullptr || !is_single_human_match(st, inst)) {
        st.last_blocked_mask.store(0U, std::memory_order_release);
        return orig_mask;
    }
    void* terrain_region = call_vslot_ptr(inst, client_hg_spec::off(st.spec, OffId::kInstTerrainVslot));
    if (terrain_region == nullptr) {
        return orig_mask;
    }
    const SectorQuery query{.player = player, .terrain_region = terrain_region, .orig_mask = orig_mask};
    const std::uint32_t blocked = compute_blocked_sector_mask(st, query);
    st.last_blocked_mask.store(blocked, std::memory_order_release);
    const std::uint32_t out_mask = st.host.is_dry_run ? orig_mask : (orig_mask & ~blocked);
    maybe_log_mask(st, {
                           .caller_id = caller_id,
                           .caller_name = caller_name,
                           .orig_mask = orig_mask,
                           .blocked = blocked,
                           .out_mask = out_mask,
                       });
    return out_mask;
}

long round_coord(float coord) {
    const double adjusted = static_cast<double>(coord) + (coord < 0.0F ? -0.5 : 0.5);
    return std::isfinite(coord) ? static_cast<long>(adjusted) : 0L;
}

bool __fastcall detour_is_loc_in_mask(std::uint32_t mask, const float* pos) {
    ClientHgState& st = hg_state();
    auto* orig = reinterpret_cast<IsLocInMaskFn>(st.orig_is_loc_in_mask);
    const bool allowed = orig != nullptr && orig(mask, pos);
    if (!st.armed.load(std::memory_order_acquire) || pos == nullptr) {
        return allowed;
    }
    const unsigned long caller_rva = bounded_caller_rva(st.host, __builtin_return_address(0));
    if (caller_rva != client_hg_spec::addr(st.spec, AddrId::kRetPlaceRegionCheck)) {
        return allowed;
    }
    const std::uint32_t blocked = st.last_blocked_mask.load(std::memory_order_acquire);
    if (blocked == 0U || !readable_range(pos, 2U * sizeof(float))) {
        return allowed;
    }
    const float fx = pos[0];
    const float fy = pos[1];
    if (!std::isfinite(fx) || !std::isfinite(fy)) {
        return allowed;
    }
    void* inst = st.fns.get_current_instance();
    void* terrain_region =
        inst != nullptr ? call_vslot_ptr(inst, client_hg_spec::off(st.spec, OffId::kInstTerrainVslot)) : nullptr;
    if (terrain_region == nullptr) {
        return allowed;
    }
    const std::uint64_t site_bits = st.fns.get_terrain_region_bits(terrain_region, pos);
    const PreviewLogKey key{
        .valid = true,
        .x = round_coord(fx),
        .y = round_coord(fy),
        .site_bits = static_cast<std::uint32_t>(site_bits),
        .mask = mask,
        .blocked = blocked,
        .allowed = allowed,
    };
    maybe_log_preview(st, key);
    return allowed;
}

bool preflight_prologues(const ClientHostApi& host, const ClientHeldGroundSpec& sp, HookErr& err) {
    for (const auto& api : sp.helpers) {
        if (!host.verify_prologue(api.rva, api.prologue.data(), api.prologue_len)) {
            err = HookErr::kApiPrologue;
            return false;
        }
    }
    if (!host.verify_prologue(sp.get_friendly_bits.rva, sp.get_friendly_bits.prologue.data(),
                              sp.get_friendly_bits.prologue_len) ||
        !host.verify_prologue(sp.is_loc_in_mask.rva, sp.is_loc_in_mask.prologue.data(),
                              sp.is_loc_in_mask.prologue_len)) {
        err = HookErr::kPrologueMismatch;
        return false;
    }
    return true;
}

bool valid_client_host(const ClientHostApi* host) {
    return host != nullptr && host->abi == kClientHostAbi && host->size == sizeof(ClientHostApi) &&
           host->revision != nullptr && kRevision == host->revision && host->image_base != nullptr &&
           host->image_size != 0UL && host->write_log != nullptr && host->install_hook != nullptr &&
           host->verify_prologue != nullptr && host->read_spec_key != nullptr && host->workshop_ext == nullptr;
}

void set_hook_err(HookErr* hook_err, HookErr err) {
    if (hook_err != nullptr) {
        *hook_err = err;
    }
}

HookErr install_one_hg_hook(const ClientHostApi& host, const bridge_spec::HookSpec& hs, void* detour,
                            void*& trampoline_out) {
    const HookRequest req{
        .rva = hs.rva,
        .patch_len = hs.patch_len,
        .prologue_len = hs.prologue_len,
        .prologue = hs.prologue.data(),
        .detour = detour,
        .trampoline_out = &trampoline_out,
    };
    const HookInstallResult res = host.install_hook(&req);
    if (res.ok == 0UL || res.trampoline == nullptr) {
        return res.error;
    }
    trampoline_out = res.trampoline;
    return HookErr::kNone;
}

void bind_resolved_fns(const ClientHostApi& host, const ClientHeldGroundSpec& spec, ResolvedFns& fns) {
    fns = {
        .get_current_instance = resolve_fn<GetCurrentInstanceFn>(
            host.image_base, client_hg_spec::helper(spec, HelperId::kGetCurrentInstance).rva),
        .get_object_pos =
            resolve_fn<GetObjectPosFn>(host.image_base, client_hg_spec::helper(spec, HelperId::kGetObjectPos).rva),
        .get_terrain_region_bits = resolve_fn<GetTerrainRegionBitsFn>(
            host.image_base, client_hg_spec::helper(spec, HelperId::kGetTerrainRegionBits).rva),
        .lua_is_object_in_state = resolve_fn<LuaIsObjectInStateFn>(
            host.image_base, client_hg_spec::helper(spec, HelperId::kLuaIsObjectInState).rva),
        .lua_is_state_valid = resolve_fn<LuaIsStateValidFn>(
            host.image_base, client_hg_spec::helper(spec, HelperId::kLuaIsStateValid).rva),
    };
}

DWORD check_client_hg_abi(DWORD host_abi, const char* revision) {
    const bool ok = host_abi == kClientHostAbi && revision != nullptr && kRevision == revision;
    return ok ? kClientHostAbi : 0UL;
}

} // namespace
} // namespace tgwv2

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_info(DWORD host_abi, const char* revision) {
    return tgwv2::check_client_hg_abi(host_abi, revision);
}

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_arm(const tgwv2::ClientHostApi* host,
                                                               tgwv2::HookErr* hook_err) {
    using namespace tgwv2;
    set_hook_err(hook_err, HookErr::kBounds);
    ClientHeldGroundSpec spec{};
    if (!valid_client_host(host) || !client_hg_spec::load_from_host(*host, spec)) {
        return 0UL;
    }
    HookErr err = HookErr::kNone;
    if (!preflight_prologues(*host, spec, err)) {
        set_hook_err(hook_err, err);
        return 0UL;
    }
    ClientHgState& st = hg_state();
    st.host = *host;
    st.spec = spec;
    bind_resolved_fns(*host, spec, st.fns);

    err = install_one_hg_hook(*host, spec.get_friendly_bits, reinterpret_cast<void*>(&detour_get_friendly_bits),
                              st.orig_get_friendly_bits);
    if (err != HookErr::kNone) {
        set_hook_err(hook_err, err);
        return 0UL;
    }
    err = install_one_hg_hook(*host, spec.is_loc_in_mask, reinterpret_cast<void*>(&detour_is_loc_in_mask),
                              st.orig_is_loc_in_mask);
    if (err != HookErr::kNone) {
        set_hook_err(hook_err, err);
        return 0UL;
    }
    st.armed.store(true, std::memory_order_release);
    set_hook_err(hook_err, HookErr::kNone);
    return 2UL;
}
