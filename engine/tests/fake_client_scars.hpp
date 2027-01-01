#ifndef TGWV2_FAKE_CLIENT_SCARS_HPP
#define TGWV2_FAKE_CLIENT_SCARS_HPP

#include <windows.h>

#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "../step.hpp"
#include "fake_client_hg.hpp"
#include "fake_step1.hpp"
#include "fake_step3.hpp"

namespace tgwv2::fake_client_scars {

// Synthetic client blob descriptor matching the committed client_scars.spec offsets (0x10/0x18/0x2c/0x38).
struct SynthBlobFx {
    std::array<char, 16> storage{};
    std::uint64_t str_len = 0U;
    std::uint64_t str_cap = 15U;
    std::array<unsigned char, 12> pad{};
    float fade_out = 0.0F;
    std::array<unsigned char, 8> tail{};
};

static_assert(offsetof(SynthBlobFx, str_len) == 0x10U);
static_assert(offsetof(SynthBlobFx, str_cap) == 0x18U);
static_assert(offsetof(SynthBlobFx, fade_out) == 0x2cU);
static_assert(sizeof(SynthBlobFx) == 0x38U);

// Places fx at +8 inside a 16-byte-aligned box so &box.fx is always 8-byte-misaligned (proving
// detour_blob_spawn's alignas(16) stack copy aligns the pointer passed to orig when active).
struct alignas(16) MisalignedBlobBox {
    std::uint64_t lead_pad = 0U;
    SynthBlobFx fx{};
};

// Synthetic client rigid-body layout matching client_scars.spec off_rb_lifetime (0x548).
struct SynthRigidBody {
    std::array<unsigned char, 0x548U> head{};
    float lifetime = 0.0F;
    std::array<unsigned char, 0x14U> tail{};
};

static_assert(offsetof(SynthRigidBody, lifetime) == 0x548U);

struct ScarsWorld {
    float last_blob_fade = -999.0F;
    bool last_blob_aligned16 = false;
    int blob_calls = 0;
    float last_reg_life = -999.0F;
    int reg_calls = 0;
    float last_fade_life = -999.0F;
    int fade_calls = 0;
    float last_rb_life = -999.0F;
    int rb_calls = 0;
};

inline ScarsWorld& scars_world() {
    static ScarsWorld w{};
    return w;
}

[[gnu::noinline]] inline void __fastcall fake_blob_spawn(void* /*mgr*/, const unsigned char* fx,
                                                         const void* /*matrix*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 8101U;
    guard[1] = 8102U;
    ScarsWorld& w = scars_world();
    w.blob_calls += 1;
    w.last_blob_aligned16 = (reinterpret_cast<std::uintptr_t>(fx) & 0xFU) == 0U;
    if (fx != nullptr) {
        std::memcpy(&w.last_blob_fade, fx + 0x2cU, sizeof(w.last_blob_fade));
    }
}

[[gnu::noinline]] inline void __fastcall fake_register_dead_body(void* /*corpse*/, const void* /*mgr*/,
                                                                 float lifetime) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 8201U;
    guard[1] = 8202U;
    ScarsWorld& w = scars_world();
    w.reg_calls += 1;
    w.last_reg_life = lifetime;
}

[[gnu::noinline]] inline void __fastcall fake_start_dead_body_fade(void* /*comp*/, float lifetime) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 8301U;
    guard[1] = 8302U;
    ScarsWorld& w = scars_world();
    w.fade_calls += 1;
    w.last_fade_life = lifetime;
}

[[gnu::noinline]] inline void __fastcall fake_rigid_body_init_timers(unsigned char* rb, void* /*world_ctx*/) {
    std::array<volatile std::uint64_t, 4> guard{};
    guard[0] = 8401U;
    guard[1] = 8402U;
    ScarsWorld& w = scars_world();
    w.rb_calls += 1;
    if (rb != nullptr) {
        std::memcpy(&w.last_rb_life, rb + 0x548U, sizeof(w.last_rb_life));
    }
}

struct ScarsBaseline {
    unsigned char blob = 0U;
    unsigned char reg = 0U;
    unsigned char fade = 0U;
    unsigned char rb = 0U;
};

inline ScarsBaseline capture_scars_baseline() {
    return {
        .blob = fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_blob_spawn)),
        .reg = fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_register_dead_body)),
        .fade = fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_start_dead_body_fade)),
        .rb = fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_rigid_body_init_timers)),
    };
}

inline bool wait_for_scars_patch(ScarsBaseline base) {
    for (int i = 0; i < 250; ++i) {
        const bool b_ok = fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_blob_spawn)) != base.blob;
        const bool r_ok =
            fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_register_dead_body)) != base.reg;
        const bool f_ok =
            fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_start_dead_body_fade)) != base.fade;
        const bool w_ok =
            fake_client_hg::first_code_byte(reinterpret_cast<const void*>(&fake_rigid_body_init_timers)) != base.rb;
        if (b_ok && r_ok && f_ok && w_ok) {
            Sleep(20UL);
            return true;
        }
        Sleep(20UL);
    }
    return false;
}

inline int write_client_scars_spec_file(const Path& path, unsigned long log_only, bool bad_prologue) {
    const auto* base = reinterpret_cast<const unsigned char*>(GetModuleHandleW(nullptr));
    const DWORD image_size = fake_client_hg::hg_image_size(base);
    if (base == nullptr || image_size == 0UL) {
        return 71;
    }
    const auto* p_blob = reinterpret_cast<const unsigned char*>(&fake_blob_spawn);
    const auto* p_reg = reinterpret_cast<const unsigned char*>(&fake_register_dead_body);
    const auto* p_fade = reinterpret_cast<const unsigned char*>(&fake_start_dead_body_fade);
    const auto* p_rb = reinterpret_cast<const unsigned char*>(&fake_rigid_body_init_timers);
    const unsigned long l_blob = fake_step1::detect_patch_len(p_blob);
    const unsigned long l_reg = fake_step1::detect_patch_len(p_reg);
    const unsigned long l_fade = fake_step1::detect_patch_len(p_fade);
    const unsigned long l_rb = fake_step1::detect_patch_len(p_rb);
    if (l_blob == 0UL || l_reg == 0UL || l_fade == 0UL || l_rb == 0UL) {
        return 75;
    }
    std::array<char, 64> h_blob{};
    std::array<char, 64> h_reg{};
    std::array<char, 64> h_fade{};
    std::array<char, 64> h_rb{};
    fake_client_hg::format_hex_bytes(p_blob, 16U, h_blob.data());
    fake_client_hg::format_hex_bytes(p_reg, 16U, h_reg.data());
    fake_client_hg::format_hex_bytes(p_fade, 16U, h_fade.data());
    fake_client_hg::format_hex_bytes(p_rb, 16U, h_rb.data());
    if (bad_prologue) {
        h_reg[0] = (h_reg[0] == '0') ? '1' : '0';
    }
    const auto rva = [base](const unsigned char* fn) { return static_cast<unsigned long>(fn - base); };
    std::array<char, 1024> buf{};
    const int n = std::snprintf(
        buf.data(), buf.size(),
        "schema=2\nbuild=17044257\nimage_size=0x%lx\nlog_only=%lu\n"
        "blob_spawn_rva=0x%lx\nblob_spawn_patch_len=%lu\nblob_spawn_prologue=%s\n"
        "register_dead_body_rva=0x%lx\nregister_dead_body_patch_len=%lu\nregister_dead_body_prologue=%s\n"
        "start_dead_body_fade_rva=0x%lx\nstart_dead_body_fade_patch_len=%lu\nstart_dead_body_fade_prologue=%s\n"
        "rigid_body_init_timers_rva=0x%lx\nrigid_body_init_timers_patch_len=%lu\nrigid_body_init_timers_prologue=%s\n"
        "off_blob_str_len=0x10\noff_blob_str_cap=0x18\noff_blob_fade_out=0x2c\nblob_struct_size=0x38\n"
        "off_rb_lifetime=0x548\n",
        static_cast<unsigned long>(image_size), log_only, rva(p_blob), l_blob, h_blob.data(), rva(p_reg), l_reg,
        h_reg.data(), rva(p_fade), l_fade, h_fade.data(), rva(p_rb), l_rb, h_rb.data());
    if (n <= 0 || static_cast<std::size_t>(n) >= buf.size()) {
        return 76;
    }
    HANDLE f = CreateFileW(path.data(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (f == INVALID_HANDLE_VALUE) {
        return 77;
    }
    DWORD wrote = 0;
    const BOOL ok = WriteFile(f, buf.data(), static_cast<DWORD>(n), &wrote, nullptr);
    static_cast<void>(CloseHandle(f));
    return (ok != 0 && std::cmp_equal(wrote, n)) ? 0 : 78;
}

inline SynthBlobFx make_sso_blob(std::string_view mat, float fade) {
    SynthBlobFx fx{};
    std::memcpy(fx.storage.data(), mat.data(), mat.size());
    fx.str_len = mat.size();
    fx.str_cap = 15U;
    fx.fade_out = fade;
    return fx;
}

inline SynthBlobFx make_heap_blob(std::string_view mat, float fade) {
    SynthBlobFx fx{};
    const char* const ptr = mat.data();
    std::memcpy(fx.storage.data(), static_cast<const void*>(&ptr), sizeof(ptr));
    fx.str_len = mat.size();
    fx.str_cap = 63U;
    fx.fade_out = fade;
    return fx;
}

struct DetourExpect {
    bool override_active = false;
    float eff_shell_fade = 0.0F;
    float eff_body_life = 8640000.0F;
};

inline bool near_f(float a, float b) {
    return std::fabs(a - b) < 0.01F;
}

inline bool call_blob_expect(const SynthBlobFx& fx, float want_fade, bool require_aligned16) {
    MisalignedBlobBox box{};
    box.fx = fx;
    fake_blob_spawn(nullptr, reinterpret_cast<const unsigned char*>(&box.fx), nullptr);
    const ScarsWorld& w = scars_world();
    return (!require_aligned16 || w.last_blob_aligned16) && near_f(w.last_blob_fade, want_fade);
}

inline bool verify_scars_blob_detours(const DetourExpect& want) {
    constexpr std::string_view kCraterA = "Shadowblob_Bump_Crater_01";
    constexpr std::string_view kCraterB = "Shadowblob_Bump_Crater_Mud_00";
    constexpr std::string_view kScorch = "Shadowblob_Generic_Scortch_Mark";

    const float exp_a = want.override_active ? want.eff_shell_fade : 30.0F;
    const float exp_b = want.override_active ? want.eff_shell_fade : 45.0F;
    return call_blob_expect(make_heap_blob(kCraterA, 30.0F), exp_a, want.override_active) &&
           call_blob_expect(make_heap_blob(kCraterB, 45.0F), exp_b, want.override_active) &&
           call_blob_expect(make_sso_blob("Shadowblob_Dirt", 30.0F), 30.0F, false) &&
           call_blob_expect(make_heap_blob(kScorch, 30.0F), 30.0F, false) &&
           call_blob_expect(make_heap_blob(kCraterA, 0.0F), 0.0F, false);
}

inline bool verify_scars_body_detours(const DetourExpect& want) {
    const ScarsWorld& w = scars_world();
    const float expected_life = want.override_active ? want.eff_body_life : 60.0F;
    fake_register_dead_body(nullptr, nullptr, 60.0F);
    if (!near_f(w.last_reg_life, expected_life)) {
        return false;
    }
    fake_register_dead_body(nullptr, nullptr, -1.0F);
    if (!near_f(w.last_reg_life, -1.0F)) {
        return false;
    }
    fake_start_dead_body_fade(nullptr, 60.0F);
    if (!near_f(w.last_fade_life, expected_life)) {
        return false;
    }
    fake_start_dead_body_fade(nullptr, 0.0F);
    return near_f(w.last_fade_life, 0.0F);
}

inline bool verify_scars_wreck_detours(const DetourExpect& want) {
    const ScarsWorld& w = scars_world();
    SynthRigidBody hull{};
    hull.lifetime = 300.0F;
    fake_rigid_body_init_timers(reinterpret_cast<unsigned char*>(&hull), nullptr);
    const float expected_hull = want.override_active ? -1.0F : 300.0F;
    if (!near_f(w.last_rb_life, expected_hull) || !near_f(hull.lifetime, expected_hull)) {
        return false;
    }
    SynthRigidBody debris{};
    debris.lifetime = 6.0F;
    fake_rigid_body_init_timers(reinterpret_cast<unsigned char*>(&debris), nullptr);
    if (!near_f(w.last_rb_life, 6.0F) || !near_f(debris.lifetime, 6.0F)) {
        return false;
    }
    SynthRigidBody rubble{};
    rubble.lifetime = -1.0F;
    fake_rigid_body_init_timers(reinterpret_cast<unsigned char*>(&rubble), nullptr);
    return near_f(w.last_rb_life, -1.0F) && near_f(rubble.lifetime, -1.0F);
}

inline bool verify_scars_detours(const DetourExpect& want) {
    return verify_scars_blob_detours(want) && verify_scars_body_detours(want) && verify_scars_wreck_detours(want);
}

struct RemainsCapsExpect {
    bool armed = false;
    bool live_switch = false;
};

struct RemainsCall {
    const char* fn = "";
    const fake_step3::FakeVal* args = nullptr;
    int nargs = 0;
};

inline bool call_remains_one(fake_step3::FakeVm& vm, RemainsCall call, fake_step3::FakeVal& out) {
    if (fake_step3::invoke_tgwv2_sub(vm, {.sub = "Remains", .fn = call.fn}, call.args, call.nargs,
                                     fake_step3::LuaNResults::kOne) != fake_step3::kLuaOk) {
        return false;
    }
    out = fake_step3::read_slot(&vm, -1);
    vm.top -= 1;
    return true;
}

inline bool expect_remains_bool_call(fake_step3::FakeVm& vm, RemainsCall call, bool want) {
    fake_step3::FakeVal got{};
    return call_remains_one(vm, call, got) && got.type == fake_step3::kLuaTBoolean && (got.bool_val != 0) == want;
}

inline bool expect_remains_nil_call(fake_step3::FakeVm& vm, const char* fn) {
    fake_step3::FakeVal got{};
    return call_remains_one(vm, {.fn = fn}, got) && got.type == fake_step3::kLuaTNil;
}

inline bool expect_remains_caps(fake_step3::FakeVm& vm, const RemainsCapsExpect& want) {
    fake_step3::FakeVal caps{};
    if (!call_remains_one(vm, {.fn = "Get_Capabilities"}, caps) || caps.type != fake_step3::kLuaTTable ||
        caps.table_id < 0) {
        return false;
    }
    const auto bool_eq = [&](const char* key, bool expected) {
        const fake_step3::FakeVal v = fake_step3::table_get_str(&vm, caps.table_id, key);
        return v.type == fake_step3::kLuaTBoolean && (v.bool_val != 0) == expected;
    };
    const fake_step3::FakeVal d_sh = fake_step3::table_get_str(&vm, caps.table_id, "default_shell_fade");
    const fake_step3::FakeVal d_bd = fake_step3::table_get_str(&vm, caps.table_id, "default_body_lifetime");
    return bool_eq("armed", want.armed) && bool_eq("live_switch", want.live_switch) &&
           bool_eq("supported", want.live_switch) && d_sh.type == fake_step3::kLuaTNumber &&
           near_f(static_cast<float>(d_sh.num_val), kDefaultPersistShellFadeSec) &&
           d_bd.type == fake_step3::kLuaTNumber &&
           near_f(static_cast<float>(d_bd.num_val), kDefaultPersistBodyLifetimeSec);
}

inline bool expect_remains_lifetime(fake_step3::FakeVm& vm, const DetourExpect& want) {
    if (fake_step3::invoke_tgwv2_sub(vm, {.sub = "Remains", .fn = "Get_Lifetime"}, nullptr, 0,
                                     fake_step3::LuaNResults::kThree) != fake_step3::kLuaOk) {
        return false;
    }
    const fake_step3::FakeVal v_act = fake_step3::read_slot(&vm, -3);
    const fake_step3::FakeVal v_sh = fake_step3::read_slot(&vm, -2);
    const fake_step3::FakeVal v_bd = fake_step3::read_slot(&vm, -1);
    vm.top -= 3;
    return v_act.type == fake_step3::kLuaTBoolean && (v_act.bool_val != 0) == want.override_active &&
           v_sh.type == fake_step3::kLuaTNumber && near_f(static_cast<float>(v_sh.num_val), want.eff_shell_fade) &&
           v_bd.type == fake_step3::kLuaTNumber && near_f(static_cast<float>(v_bd.num_val), want.eff_body_life);
}

inline bool check_scars_live_flow(fake_step3::FakeVm& vm) {
    const DetourExpect def_on{.override_active = true, .eff_shell_fade = 0.0F, .eff_body_life = 8640000.0F};
    if (!expect_remains_caps(vm, {.armed = true, .live_switch = true}) ||
        !expect_remains_bool_call(vm, {.fn = "Get_Keep_Bodies_And_Shell_Holes"}, true) ||
        !expect_remains_lifetime(vm, def_on) || !verify_scars_detours(def_on)) {
        return false;
    }
    // Custom runtime lifetimes + verify unrelated Settings_Write preserves custom lifetimes.
    const std::array<fake_step3::FakeVal, 2> custom{
        fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = 120.0},
        fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = 900.0},
    };
    const DetourExpect custom_on{.override_active = true, .eff_shell_fade = 120.0F, .eff_body_life = 900.0F};
    if (!expect_remains_bool_call(vm, {.fn = "Set_Lifetime", .args = custom.data(), .nargs = 2}, true) ||
        !expect_remains_lifetime(vm, custom_on) || !verify_scars_detours(custom_on)) {
        return false;
    }
    const fake_step3::FakeVal unrelated = fake_step3::make_str(R"({"schema":1,"mods":{"other":{"x":1}}})");
    if (!fake_step3::expect_tgwv2_bool(vm, "Settings_Write", &unrelated, fake_step3::LuaNResults::kOne, 1) ||
        !expect_remains_lifetime(vm, custom_on)) {
        return false;
    }
    // Reject invalid arguments fail-closed.
    const fake_step3::FakeVal bad_str = fake_step3::make_str("yes");
    const std::array<fake_step3::FakeVal, 2> bad_rng{
        fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = -1.0},
        fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = 60.0},
    };
    if (!expect_remains_bool_call(vm, {.fn = "Set_Keep_Bodies_And_Shell_Holes", .args = &bad_str, .nargs = 1}, false) ||
        !expect_remains_bool_call(vm, {.fn = "Set_Lifetime", .args = bad_rng.data(), .nargs = 2}, false)) {
        return false;
    }
    // Persist false -> live detours immediately revert to stock timing.
    const fake_step3::FakeVal v_false{.type = fake_step3::kLuaTBoolean, .bool_val = 0};
    const DetourExpect off_st{.override_active = false, .eff_shell_fade = 120.0F, .eff_body_life = 900.0F};
    return expect_remains_bool_call(vm, {.fn = "Set_Keep_Bodies_And_Shell_Holes", .args = &v_false, .nargs = 1},
                                    true) &&
           expect_remains_bool_call(vm, {.fn = "Get_Keep_Bodies_And_Shell_Holes"}, false) &&
           expect_remains_lifetime(vm, off_st) && verify_scars_detours(off_st);
}

inline bool check_scars_boot_false_flow(fake_step3::FakeVm& vm) {
    const DetourExpect off_def{.override_active = false, .eff_shell_fade = 0.0F, .eff_body_life = 8640000.0F};
    if (!expect_remains_caps(vm, {.armed = true, .live_switch = true}) ||
        !expect_remains_bool_call(vm, {.fn = "Get_Keep_Bodies_And_Shell_Holes"}, false) ||
        !expect_remains_lifetime(vm, off_def) || !verify_scars_detours(off_def)) {
        return false;
    }
    const fake_step3::FakeVal v_true{.type = fake_step3::kLuaTBoolean, .bool_val = 1};
    const DetourExpect on_def{.override_active = true, .eff_shell_fade = 0.0F, .eff_body_life = 8640000.0F};
    return expect_remains_bool_call(vm, {.fn = "Set_Keep_Bodies_And_Shell_Holes", .args = &v_true, .nargs = 1}, true) &&
           expect_remains_bool_call(vm, {.fn = "Get_Keep_Bodies_And_Shell_Holes"}, true) &&
           verify_scars_detours(on_def);
}

inline bool check_scars_dryrun_flow(fake_step3::FakeVm& vm) {
    const fake_step3::FakeVal v_false{.type = fake_step3::kLuaTBoolean, .bool_val = 0};
    const DetourExpect off_def{.override_active = false};
    return expect_remains_caps(vm, {.armed = true, .live_switch = false}) &&
           expect_remains_nil_call(vm, "Get_Keep_Bodies_And_Shell_Holes") &&
           expect_remains_nil_call(vm, "Get_Lifetime") &&
           expect_remains_bool_call(vm, {.fn = "Set_Keep_Bodies_And_Shell_Holes", .args = &v_false, .nargs = 1},
                                    false) &&
           expect_remains_bool_call(vm, {.fn = "Set_Lifetime", .args = &v_false, .nargs = 1}, false) &&
           verify_scars_detours(off_def);
}

struct ScarsRunBases {
    ScarsBaseline scars{};
    unsigned char orig_cg = 0U;
    unsigned char orig_lc = 0U;
};

inline int exercise_client_scars(std::string_view mode, const ScarsRunBases& bases) {
    if (!wait_for_scars_patch(bases.scars) || !fake_step3::wait_for_bridge_patch(bases.orig_cg, bases.orig_lc)) {
        return 95;
    }
    Sleep(20UL);
    fake_step3::Step3World& w = fake_step3::world();
    fake_step3::fake_call_global_function(&w.managed1, "PG_Initialize_Sandbox", nullptr);
    const fake_step3::FakeVal rem = fake_step3::lookup_global_member(w.vm1, {.global = "TGWV2", .name = "Remains"});
    if (rem.type != fake_step3::kLuaTTable || rem.table_id < 0) {
        return 96;
    }
    const int rem_mt = w.vm1.tables[static_cast<std::size_t>(rem.table_id)].mt_id;
    const fake_step3::FakeVal mt_tag = fake_step3::table_get_str(&w.vm1, rem_mt, "__metatable");
    const fake_step3::FakeVal newidx = fake_step3::table_get_str(&w.vm1, rem_mt, "__newindex");
    if (std::string_view(mt_tag.str.data(), mt_tag.str_len) != "TGWV2.Remains" ||
        newidx.type != fake_step3::kLuaTFunction || w.vm1.blacklisted_count < 16) {
        return 97;
    }
    // Verify TGWV2.Remains read-only guard refuses writes without mutating the proxy.
    fake_step3::push_val(&w.vm1, newidx);
    fake_step3::push_val(&w.vm1, rem);
    fake_step3::push_val(&w.vm1, fake_step3::make_str("Injected"));
    fake_step3::push_val(&w.vm1, fake_step3::FakeVal{.type = fake_step3::kLuaTNumber, .num_val = 1.0});
    if (fake_step3::fake_lua_pcall(fake_step3::as_lua(&w.vm1), 3, fake_step3::LuaNResults::kZero, 0) !=
            fake_step3::kLuaOk ||
        fake_step3::table_get_str(&w.vm1, rem.table_id, "Injected").type != fake_step3::kLuaTNil) {
        return 99;
    }
    bool ok = false;
    if (mode == "client-scars-live") {
        ok = check_scars_live_flow(w.vm1);
    } else if (mode == "client-scars-boot-false") {
        ok = check_scars_boot_false_flow(w.vm1);
    } else if (mode == "client-scars-dry-run") {
        ok = check_scars_dryrun_flow(w.vm1);
    }
    fake_step3::fake_lua_close(fake_step3::as_lua(&w.vm1));
    return ok ? 0 : 98;
}

} // namespace tgwv2::fake_client_scars

#endif
