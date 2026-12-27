#ifndef TGWV2_FAKE_CLIENT_HG_HPP
#define TGWV2_FAKE_CLIENT_HG_HPP

#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>

#include "../step.hpp"
#include "fake_step1.hpp"

namespace tgwv2::fake_client_hg {

inline constexpr std::uint32_t kBitVillageX = 1U << 23U;
inline constexpr std::uint32_t kBitCrossingY = 1U << 24U;
inline constexpr std::uint32_t kBitHome = 1U << 27U;
inline constexpr std::uint32_t kAllGermanMask = kBitVillageX | kBitCrossingY | kBitHome;

// Synthetic test-only struct layouts and vslot indices (deliberately distinct from any retail binary).
inline constexpr std::size_t kSynthInstPlayerMgrSlot = 2U;
inline constexpr std::size_t kSynthInstTerrainSlot = 4U;
inline constexpr std::size_t kSynthPlayerCpOwnerSlot = 3U;

struct alignas(8) HgObject {
    std::array<unsigned char, 16> pad0{};
    std::uint64_t flags = 0U;
    std::array<float, 2> pos{};
    std::uint32_t sector_bits = 0U;
    bool has_no_build = false;
};

struct alignas(8) HgNode {
    HgNode* left = nullptr;
    HgNode* parent = nullptr;
    HgNode* right = nullptr;
    unsigned char color = 0U;
    unsigned char is_nil = 0U;
    std::array<unsigned char, 6> pad{};
    HgObject* obj = nullptr;
};

struct alignas(8) HgCpOwner {
    std::array<unsigned char, 24> pad{};
    HgNode* head = nullptr;
};

struct alignas(8) HgPlayer {
    void** vtable = nullptr;
    std::array<unsigned char, 32> pad{};
    std::uint8_t is_human = 0U;
};

struct alignas(8) HgPlayerMgr {
    std::uint64_t reserved = 0U;
    HgPlayer** begin = nullptr;
    HgPlayer** end = nullptr;
};

struct alignas(8) HgTerrainRegion {
    std::uint64_t tag = 0x54455252ULL;
};

struct alignas(8) HgInstance {
    void** vtable = nullptr;
};

struct ClientHgWorld {
    HgInstance inst{};
    std::array<void*, 8> inst_vt{};
    HgTerrainRegion terrain{};
    HgPlayerMgr player_mgr{};
    std::array<HgPlayer*, 2> player_ptrs{};
    HgPlayer player_local{};
    HgPlayer player_other{};
    std::array<void*, 8> player_vt{};
    HgCpOwner cp_owner{};
    HgNode head{};
    HgNode node_x{};
    HgNode node_y{};
    HgNode node_home{};
    HgObject obj_x{};
    HgObject obj_y{};
    HgObject obj_home{};
    bool state_string_valid = true;
    int probe_slot = 0;
    const void* ret_grid = nullptr;
    const void* ret_validate = nullptr;
    const void* ret_chain = nullptr;
    const void* ret_place_region = nullptr;
};

inline ClientHgWorld& hg_world() {
    static ClientHgWorld w{};
    return w;
}

[[gnu::noinline]] inline void* __fastcall vt_get_player_mgr(void* /*self*/) {
    return &hg_world().player_mgr;
}

[[gnu::noinline]] inline void* __fastcall vt_get_terrain_region(void* /*self*/) {
    return &hg_world().terrain;
}

[[gnu::noinline]] inline void* __fastcall vt_get_cp_owner(void* /*self*/) {
    return &hg_world().cp_owner;
}

[[gnu::noinline]] inline void* __fastcall fake_get_current_instance() {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 7101U;
    guard[1] = 7102U;
    return &hg_world().inst;
}

[[gnu::noinline]] inline const float* __fastcall fake_get_object_pos(void* obj) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(obj);
    guard[1] = 7103U;
    if (obj == nullptr) {
        return nullptr;
    }
    return static_cast<const HgObject*>(obj)->pos.data();
}

[[gnu::noinline]] inline std::uint64_t __fastcall fake_get_terrain_region_bits(void* /*tr*/, const float* pos) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(pos);
    guard[1] = 7104U;
    if (pos == nullptr) {
        return 0U;
    }
    const float x = pos[0];
    const float y = pos[1];
    if ((x > 300.0F && x < 340.0F && y > 380.0F && y < 420.0F) ||
        (x > 4320.0F && x < 4360.0F && y > 2000.0F && y < 2040.0F)) {
        return kBitVillageX;
    }
    if (x > 4320.0F && x < 4360.0F && y > 5200.0F && y < 5240.0F) {
        return kBitHome;
    }
    if (x > 7680.0F && x < 7720.0F && y > -8400.0F && y < -8360.0F) {
        return kBitCrossingY;
    }
    return 0U;
}

[[gnu::noinline]] inline bool __fastcall fake_lua_is_object_in_state(const void* handle_ptr, const char* state_name) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(handle_ptr);
    guard[1] = 7105U;
    if (handle_ptr == nullptr || state_name == nullptr || std::strcmp(state_name, "V2_HeldGroundNoBuild") != 0) {
        return false;
    }
    if (!hg_world().state_string_valid) {
        return false;
    }
    struct HandleSlot {
        void* reserved;
        HgObject* object;
    };
    const auto* slot = *static_cast<const HandleSlot* const*>(handle_ptr);
    return slot != nullptr && slot->object != nullptr && slot->object->has_no_build;
}

[[gnu::noinline]] inline bool __fastcall fake_lua_is_state_valid(const char* state_name) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(state_name);
    guard[1] = 7106U;
    return state_name != nullptr && std::strcmp(state_name, "V2_HeldGroundNoBuild") == 0 &&
           hg_world().state_string_valid;
}

[[gnu::noinline]] inline void __fastcall fake_lua_get_players(void* /*out*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 7107U;
    guard[1] = 7108U;
}

[[gnu::noinline]] inline bool __fastcall fake_lua_is_player_human(const void* /*p*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 7109U;
    guard[1] = 7110U;
    return true;
}

[[gnu::noinline]] inline std::uint32_t __fastcall fake_get_friendly_bits(void* player) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = reinterpret_cast<std::uintptr_t>(player);
    guard[1] = 7111U;
    ClientHgWorld& w = hg_world();
    if (player == nullptr) {
        const void* const ra = __builtin_return_address(0);
        if (w.probe_slot == 1) {
            w.ret_grid = ra;
        } else if (w.probe_slot == 2) {
            w.ret_validate = ra;
        } else if (w.probe_slot == 3) {
            w.ret_chain = ra;
        }
        return 0U;
    }
    return kAllGermanMask;
}

[[gnu::noinline]] inline bool __fastcall fake_is_loc_in_mask(std::uint32_t mask, const float* pos) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = mask;
    guard[1] = reinterpret_cast<std::uintptr_t>(pos);
    ClientHgWorld& w = hg_world();
    if (pos == nullptr) {
        w.ret_place_region = __builtin_return_address(0);
        return false;
    }
    const std::uint64_t bits = fake_get_terrain_region_bits(&w.terrain, pos);
    return (static_cast<std::uint32_t>(bits) & mask) != 0U;
}

[[gnu::noinline]] inline std::uint32_t call_from_grid(void* player) {
    const volatile std::uint32_t out = fake_get_friendly_bits(player);
    return out;
}

[[gnu::noinline]] inline std::uint32_t call_from_validate(void* player) {
    const volatile std::uint32_t out = fake_get_friendly_bits(player);
    return out;
}

[[gnu::noinline]] inline std::uint32_t call_from_chain(void* player) {
    const volatile std::uint32_t out = fake_get_friendly_bits(player);
    return out;
}

[[gnu::noinline]] inline std::uint32_t call_from_unit_deploy(void* player) {
    const volatile std::uint32_t out = fake_get_friendly_bits(player);
    return out;
}

[[gnu::noinline]] inline bool call_place_region_check(std::uint32_t mask, const float* pos) {
    const volatile bool ok = fake_is_loc_in_mask(mask, pos);
    return ok;
}

inline void init_hg_world(bool state_valid, bool multiplayer) {
    ClientHgWorld& w = hg_world();
    w = {};
    w.state_string_valid = state_valid;
    w.inst_vt[kSynthInstPlayerMgrSlot] = reinterpret_cast<void*>(&vt_get_player_mgr);
    w.inst_vt[kSynthInstTerrainSlot] = reinterpret_cast<void*>(&vt_get_terrain_region);
    w.inst.vtable = w.inst_vt.data();

    w.player_vt[kSynthPlayerCpOwnerSlot] = reinterpret_cast<void*>(&vt_get_cp_owner);
    w.player_local.vtable = w.player_vt.data();
    w.player_local.is_human = 1U;
    w.player_other.vtable = w.player_vt.data();
    w.player_other.is_human = multiplayer ? 1U : 0U;

    w.player_ptrs[0] = &w.player_local;
    w.player_ptrs[1] = &w.player_other;
    w.player_mgr.begin = w.player_ptrs.data();
    w.player_mgr.end = w.player_ptrs.data() + w.player_ptrs.size();

    w.obj_x.pos = {320.0F, 400.0F};
    w.obj_x.sector_bits = kBitVillageX;
    w.obj_x.has_no_build = true;

    w.obj_y.pos = {7700.0F, -8380.0F};
    w.obj_y.sector_bits = kBitCrossingY;
    w.obj_y.has_no_build = false;

    w.obj_home.pos = {4340.0F, 5220.0F};
    w.obj_home.sector_bits = kBitHome;
    w.obj_home.has_no_build = false;

    w.head.is_nil = 1U;
    w.head.left = &w.node_x;
    w.head.parent = &w.node_y;
    w.head.right = &w.node_home;

    w.node_y.parent = &w.head;
    w.node_y.left = &w.node_x;
    w.node_y.right = &w.node_home;
    w.node_y.obj = &w.obj_y;

    w.node_x.parent = &w.node_y;
    w.node_x.left = &w.head;
    w.node_x.right = &w.head;
    w.node_x.obj = &w.obj_x;

    w.node_home.parent = &w.node_y;
    w.node_home.left = &w.head;
    w.node_home.right = &w.head;
    w.node_home.obj = &w.obj_home;

    w.cp_owner.head = &w.head;
}

inline unsigned long fn_rva(const unsigned char* base, const void* ptr) {
    return static_cast<unsigned long>(reinterpret_cast<std::uintptr_t>(ptr) - reinterpret_cast<std::uintptr_t>(base));
}

inline void format_hex_bytes(const unsigned char* src, std::size_t n, char* out) {
    static constexpr std::string_view kHex = "0123456789abcdef";
    for (std::size_t i = 0; i < n; ++i) {
        out[i * 2U] = kHex[src[i] >> 4U];
        out[(i * 2U) + 1U] = kHex[src[i] & 0x0FU];
    }
    out[n * 2U] = '\0';
}

struct HgPrologueHex {
    std::array<char, 64> gf{};
    std::array<char, 64> il{};
    std::array<char, 64> ci{};
    std::array<char, 64> pos{};
    std::array<char, 64> tr{};
    std::array<char, 64> st{};
    std::array<char, 64> sv{};
    std::array<char, 64> gp{};
    std::array<char, 64> ih{};
};

inline void collect_hg_prologues(bool bad_prologue, HgPrologueHex& p) {
    const auto fill = [](const void* fn, std::array<char, 64>& dst) {
        format_hex_bytes(static_cast<const unsigned char*>(fn), 16U, dst.data());
    };
    fill(reinterpret_cast<const void*>(&fake_get_friendly_bits), p.gf);
    fill(reinterpret_cast<const void*>(&fake_is_loc_in_mask), p.il);
    fill(reinterpret_cast<const void*>(&fake_get_current_instance), p.ci);
    fill(reinterpret_cast<const void*>(&fake_get_object_pos), p.pos);
    fill(reinterpret_cast<const void*>(&fake_get_terrain_region_bits), p.tr);
    fill(reinterpret_cast<const void*>(&fake_lua_is_object_in_state), p.st);
    fill(reinterpret_cast<const void*>(&fake_lua_is_state_valid), p.sv);
    fill(reinterpret_cast<const void*>(&fake_lua_get_players), p.gp);
    fill(reinterpret_cast<const void*>(&fake_lua_is_player_human), p.ih);
    if (bad_prologue) {
        p.gf[0] = (p.gf[0] == '0') ? '1' : '0';
    }
}

inline bool probe_hg_return_sites(ClientHgWorld& w) {
    w.probe_slot = 1;
    static_cast<void>(call_from_grid(nullptr));
    w.probe_slot = 2;
    static_cast<void>(call_from_validate(nullptr));
    w.probe_slot = 3;
    static_cast<void>(call_from_chain(nullptr));
    static_cast<void>(call_place_region_check(0U, nullptr));
    return w.ret_grid != nullptr && w.ret_validate != nullptr && w.ret_chain != nullptr &&
           w.ret_place_region != nullptr;
}

inline DWORD hg_image_size(const unsigned char* base) {
    if (base == nullptr) {
        return 0UL;
    }
    IMAGE_DOS_HEADER dos{};
    std::memcpy(&dos, base, sizeof(dos));
    if (dos.e_magic != IMAGE_DOS_SIGNATURE || dos.e_lfanew <= 0) {
        return 0UL;
    }
    IMAGE_NT_HEADERS64 nt{};
    std::memcpy(&nt, base + dos.e_lfanew, sizeof(nt));
    return (nt.Signature == IMAGE_NT_SIGNATURE) ? nt.OptionalHeader.SizeOfImage : 0UL;
}

inline int write_client_hg_spec_file(const Path& path, unsigned long log_only, bool bad_prologue) {
    init_hg_world(true, false);
    ClientHgWorld& w = hg_world();
    if (!probe_hg_return_sites(w)) {
        return 70;
    }
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    const DWORD image_size = hg_image_size(base);
    if (base == nullptr || image_size == 0UL) {
        return 71;
    }
    HgPrologueHex p{};
    collect_hg_prologues(bad_prologue, p);
    const unsigned long gf_patch =
        fake_step1::detect_patch_len(reinterpret_cast<const unsigned char*>(&fake_get_friendly_bits));
    const unsigned long il_patch =
        fake_step1::detect_patch_len(reinterpret_cast<const unsigned char*>(&fake_is_loc_in_mask));
    if (gf_patch == 0UL || il_patch == 0UL) {
        return 75;
    }

    std::array<char, 4096> text{};
    const int len = _snprintf(
        text.data(), text.size(),
        "schema=1\nbuild=17044257\nimage_size=0x%lx\nlog_only=%lu\n"
        "get_friendly_bits_rva=0x%lx\nget_friendly_bits_patch_len=%lu\nget_friendly_bits_prologue=%s\n"
        "is_loc_in_mask_rva=0x%lx\nis_loc_in_mask_patch_len=%lu\nis_loc_in_mask_prologue=%s\n"
        "fn_get_current_instance=0x%lx:%s\nfn_get_object_pos=0x%lx:%s\nfn_get_terrain_region_bits=0x%lx:%s\n"
        "fn_lua_is_object_in_state=0x%lx:%s\nfn_lua_is_state_valid=0x%lx:%s\n"
        "fn_lua_get_players=0x%lx:%s\nfn_lua_is_player_human=0x%lx:%s\n"
        "rva_ret_grid_mask=0x%lx\nrva_ret_validate_place=0x%lx\nrva_ret_validate_chain=0x%lx\n"
        "rva_ret_place_region_check=0x%lx\n"
        "off_player_cp_owner_vslot=0x%lx\noff_cp_owner_tree_head=0x%lx\noff_inst_terrain_vslot=0x%lx\n"
        "off_inst_player_mgr_vslot=0x%lx\noff_pmgr_begin=0x%lx\noff_pmgr_end=0x%lx\n"
        "off_player_is_human=0x%lx\noff_obj_flags=0x%lx\noff_tree_left=0x%lx\noff_tree_parent=0x%lx\n"
        "off_tree_right=0x%lx\noff_tree_is_nil=0x%lx\noff_tree_obj=0x%lx\n",
        static_cast<unsigned long>(image_size), log_only,
        fn_rva(base, reinterpret_cast<const void*>(&fake_get_friendly_bits)), gf_patch, p.gf.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_is_loc_in_mask)), il_patch, p.il.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_get_current_instance)), p.ci.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_get_object_pos)), p.pos.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_get_terrain_region_bits)), p.tr.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_lua_is_object_in_state)), p.st.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_lua_is_state_valid)), p.sv.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_lua_get_players)), p.gp.data(),
        fn_rva(base, reinterpret_cast<const void*>(&fake_lua_is_player_human)), p.ih.data(), fn_rva(base, w.ret_grid),
        fn_rva(base, w.ret_validate), fn_rva(base, w.ret_chain), fn_rva(base, w.ret_place_region),
        static_cast<unsigned long>(kSynthPlayerCpOwnerSlot * 8U), static_cast<unsigned long>(offsetof(HgCpOwner, head)),
        static_cast<unsigned long>(kSynthInstTerrainSlot * 8U),
        static_cast<unsigned long>(kSynthInstPlayerMgrSlot * 8U),
        static_cast<unsigned long>(offsetof(HgPlayerMgr, begin)),
        static_cast<unsigned long>(offsetof(HgPlayerMgr, end)),
        static_cast<unsigned long>(offsetof(HgPlayer, is_human)), static_cast<unsigned long>(offsetof(HgObject, flags)),
        static_cast<unsigned long>(offsetof(HgNode, left)), static_cast<unsigned long>(offsetof(HgNode, parent)),
        static_cast<unsigned long>(offsetof(HgNode, right)), static_cast<unsigned long>(offsetof(HgNode, is_nil)),
        static_cast<unsigned long>(offsetof(HgNode, obj)));
    if (len <= 0 || static_cast<std::size_t>(len) >= text.size()) {
        return 72;
    }
    HANDLE file = CreateFileW(path.data(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        return 73;
    }
    const auto to_write = static_cast<DWORD>(len);
    DWORD written = 0UL;
    const BOOL ok = WriteFile(file, text.data(), to_write, &written, nullptr);
    static_cast<void>(CloseHandle(file));
    return (ok != 0 && written == to_write) ? 0 : 74;
}

inline int verify_hg_previews(std::uint32_t val_mask, bool expect_x_allowed) {
    const std::array<float, 2> site_x{4340.0F, 2020.0F};
    const std::array<float, 2> site_home{4340.0F, 5220.0F};
    const std::array<float, 2> site_y{7700.0F, -8380.0F};
    for (int round = 0; round < 2; ++round) {
        if (call_place_region_check(val_mask, site_x.data()) != expect_x_allowed) {
            return 84;
        }
        if (!call_place_region_check(val_mask, site_home.data())) {
            return 85;
        }
        if (!call_place_region_check(val_mask, site_y.data())) {
            return 86;
        }
    }
    return 0;
}

inline int verify_hg_live_toggle(ClientHgWorld& w, std::uint32_t val_mask) {
    const std::array<float, 2> site_x{4340.0F, 2020.0F};
    // Returning to X after Home/Y settles must emit a fresh preview receipt (never erased by dedup).
    Sleep(300UL);
    if (call_place_region_check(val_mask, site_x.data())) {
        return 89;
    }
    // Clear state: must restore full mask and suppress any stale post-clear preview log.
    w.obj_x.has_no_build = false;
    if (call_from_grid(&w.player_local) != kAllGermanMask) {
        return 87;
    }
    if (!call_place_region_check(kAllGermanMask, site_x.data())) {
        return 90;
    }
    // Re-arm state on reload and verify unreadable player entry fails closed without stale preview.
    w.obj_x.has_no_build = true;
    if (call_from_grid(&w.player_local) != (kBitCrossingY | kBitHome)) {
        return 88;
    }
    HgPlayer* const saved_other = w.player_ptrs[1];
    std::uintptr_t bad_addr = 0x1000U;
    std::memcpy(static_cast<void*>(&w.player_ptrs[1]), &bad_addr, sizeof(bad_addr));
    const bool closed_ok = call_from_grid(&w.player_local) == kAllGermanMask;
    const bool preview_after_fail_closed = call_place_region_check(kAllGermanMask, site_x.data());
    w.player_ptrs[1] = saved_other;
    return (closed_ok && preview_after_fail_closed) ? 0 : 91;
}

struct HgBaseline {
    unsigned char gf = 0U;
    unsigned char il = 0U;
};

inline unsigned char first_code_byte(const void* fn) {
    unsigned char b = 0U;
    std::memcpy(&b, fn, 1U);
    return b;
}

inline HgBaseline capture_hg_baseline() {
    return {
        .gf = first_code_byte(reinterpret_cast<const void*>(&fake_get_friendly_bits)),
        .il = first_code_byte(reinterpret_cast<const void*>(&fake_is_loc_in_mask)),
    };
}

inline bool wait_for_hg_patch(HgBaseline base) {
    for (int i = 0; i < 250; ++i) {
        const bool gf_patched = first_code_byte(reinterpret_cast<const void*>(&fake_get_friendly_bits)) != base.gf;
        const bool il_patched = first_code_byte(reinterpret_cast<const void*>(&fake_is_loc_in_mask)) != base.il;
        if (gf_patched && il_patched) {
            Sleep(20UL);
            return true;
        }
        Sleep(20UL);
    }
    return false;
}

inline int exercise_client_hg(std::string_view mode, HgBaseline base) {
    if (!wait_for_hg_patch(base)) {
        return 79;
    }
    const bool is_unmodded = mode == "client-hg-unmodded";
    const bool is_mp = mode == "client-hg-multiplayer";
    const bool passthrough = is_unmodded || is_mp || (mode == "client-hg-dry-run");
    init_hg_world(!is_unmodded, is_mp);
    ClientHgWorld& w = hg_world();

    const std::uint32_t expected_masked = passthrough ? kAllGermanMask : (kBitCrossingY | kBitHome);
    std::uint32_t val_mask = 0U;
    for (int round = 0; round < 3; ++round) {
        val_mask = call_from_validate(&w.player_local);
        if (call_from_grid(&w.player_local) != expected_masked || val_mask != expected_masked ||
            call_from_chain(&w.player_local) != expected_masked) {
            return 80;
        }
    }
    // Unit deployment MUST NEVER be masked so players can deploy infantry into held-flag trenches.
    if (call_from_unit_deploy(&w.player_local) != kAllGermanMask) {
        return 83;
    }
    const int prev_rc = verify_hg_previews(val_mask, passthrough);
    if (prev_rc != 0) {
        return prev_rc;
    }
    return (mode == "client-hg-live") ? verify_hg_live_toggle(w, val_mask) : 0;
}

} // namespace tgwv2::fake_client_hg

#endif
