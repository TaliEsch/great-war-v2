#include <windows.h>

#include <array>
#include <atomic>
#include <bit>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string_view>
#include <utility>

#include "client_scars_spec.hpp"
#include "step.hpp"

namespace tgwv2 {
namespace {

using client_scars_spec::ClientScarsSpec;

using BlobSpawnFn = void(__fastcall*)(void* mgr, const unsigned char* fx, const void* matrix);
using RegisterDeadBodyFn = void(__fastcall*)(void* corpse_obj, const void* mgr, float lifetime);
using StartDeadBodyFadeFn = void(__fastcall*)(void* death_comp, float lifetime);
using RigidBodyInitTimersFn = void(__fastcall*)(unsigned char* rigid_body, void* world_ctx);

constexpr std::size_t kMaxBlobMaterialLen = 64U;
constexpr float kTankWreckMinLifetimeSec = 299.0F;
constexpr float kTankWreckMaxLifetimeSec = 301.0F;
constexpr float kPermanentRigidBodyLifetimeSec = -1.0F;
constexpr std::array<std::string_view, 2> kStockShellCraterMaterials = {
    "Shadowblob_Bump_Crater_01",
    "Shadowblob_Bump_Crater_Mud_00",
};

struct ClientScarsState {
    std::atomic<bool> armed{false};
    std::atomic<std::uint32_t> logged_mask{0U};
    ClientHostApi host{};
    ClientScarsSpec spec{};
    void* orig_blob_spawn = nullptr;
    void* orig_register_dead_body = nullptr;
    void* orig_start_dead_body_fade = nullptr;
    void* orig_rigid_body_init_timers = nullptr;
};

ClientScarsState& scars_state() {
    static ClientScarsState state{};
    return state;
}

struct ScarsLogHit {
    std::uint32_t bit = 0U;
    const char* tag = "";
    bool active = false;
    float orig_v = 0.0F;
    float eff_v = 0.0F;
};

struct TenthsFmt {
    const char* sign = "";
    unsigned long whole = 0UL;
    unsigned long frac = 0UL;
};

TenthsFmt split_tenths(float v) {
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

void maybe_log_once(ClientScarsState& st, const ScarsLogHit& hit) {
    if ((st.logged_mask.fetch_or(hit.bit, std::memory_order_acq_rel) & hit.bit) != 0U) {
        return;
    }
    const TenthsFmt orig_f = split_tenths(hit.orig_v);
    const TenthsFmt eff_f = split_tenths(hit.eff_v);
    std::array<char, 160> body{};
    const int n = _snprintf(body.data(), body.size(), "event=%s active=%u orig=%s%lu.%lu eff=%s%lu.%lu dry_run=%u",
                            hit.tag, hit.active ? 1U : 0U, orig_f.sign, orig_f.whole, orig_f.frac, eff_f.sign,
                            eff_f.whole, eff_f.frac, st.host.is_dry_run ? 1U : 0U);
    if (n > 0 && std::cmp_less(n, body.size())) {
        client_plugin::emit_utc_log(st.host, {body.data(), static_cast<std::size_t>(n)});
    }
}

char ascii_lower(char c) {
    return (c >= 'A' && c <= 'Z') ? static_cast<char>(c - 'A' + 'a') : c;
}

bool read_blob_material(const ClientScarsSpec& spec, const unsigned char* fx, std::string_view& out_name) {
    out_name = {};
    std::uint64_t len = 0U;
    std::uint64_t cap = 0U;
    std::memcpy(&len, fx + spec.off_blob_str_len, sizeof(len));
    std::memcpy(&cap, fx + spec.off_blob_str_cap, sizeof(cap));
    if (len == 0U || len > kMaxBlobMaterialLen || len > cap) {
        return false;
    }
    if (cap < client_scars_spec::kSsoThreshold) {
        out_name = {reinterpret_cast<const char*>(fx), static_cast<std::size_t>(len)};
        return true;
    }
    const char* heap_ptr = nullptr;
    std::memcpy(static_cast<void*>(&heap_ptr), fx, sizeof(heap_ptr));
    if (heap_ptr == nullptr || !readable_range(heap_ptr, static_cast<std::size_t>(len))) {
        return false;
    }
    out_name = {heap_ptr, static_cast<std::size_t>(len)};
    return true;
}

bool is_stock_shell_crater_material(std::string_view name) {
    for (const std::string_view candidate : kStockShellCraterMaterials) {
        if (name.size() != candidate.size()) {
            continue;
        }
        bool match = true;
        for (std::size_t i = 0; i < name.size(); ++i) {
            if (ascii_lower(name[i]) != ascii_lower(candidate[i])) {
                match = false;
                break;
            }
        }
        if (match) {
            return true;
        }
    }
    return false;
}

struct RemainsSnapshot {
    bool active = false;
    float shell_fade = kDefaultPersistShellFadeSec;
    float body_life = kDefaultPersistBodyLifetimeSec;
};

RemainsSnapshot read_remains_snapshot(const ClientScarsState& st) {
    RemainsSnapshot snap{};
    const ScarsBridgeAtomicBlock* const blk = st.host.scars_bridge;
    if (blk == nullptr) {
        return snap;
    }
    snap.active = blk->override_active.load(std::memory_order_acquire) != 0U;
    const auto sf = std::bit_cast<float>(blk->shell_fade_bits.load(std::memory_order_acquire));
    const auto bl = std::bit_cast<float>(blk->body_life_bits.load(std::memory_order_acquire));
    if (std::isfinite(sf) && sf >= 0.0F && sf <= kMaxRemainsLifetimeSec) {
        snap.shell_fade = sf;
    }
    if (std::isfinite(bl) && bl >= kMinBodyLifetimeSec && bl <= kMaxRemainsLifetimeSec) {
        snap.body_life = bl;
    }
    return snap;
}

void __fastcall detour_blob_spawn(void* mgr, const unsigned char* fx, const void* matrix) {
    ClientScarsState& st = scars_state();
    auto* orig = reinterpret_cast<BlobSpawnFn>(st.orig_blob_spawn);
    if (orig == nullptr) {
        return;
    }
    if (!st.armed.load(std::memory_order_acquire) || fx == nullptr || !readable_range(fx, st.spec.blob_struct_size)) {
        orig(mgr, fx, matrix);
        return;
    }
    float orig_fade = 0.0F;
    std::memcpy(&orig_fade, fx + st.spec.off_blob_fade_out, sizeof(orig_fade));
    std::string_view material{};
    if (!std::isfinite(orig_fade) || orig_fade <= 0.0F || !read_blob_material(st.spec, fx, material) ||
        !is_stock_shell_crater_material(material)) {
        orig(mgr, fx, matrix);
        return;
    }
    const RemainsSnapshot snap = read_remains_snapshot(st);
    const bool apply = !st.host.is_dry_run && snap.active;
    const float eff_fade = apply ? snap.shell_fade : orig_fade;
    const std::uint32_t bit = snap.active ? 0x01U : 0x02U;
    maybe_log_once(st, {
                           .bit = bit,
                           .tag = "scars_blob_hit",
                           .active = snap.active,
                           .orig_v = orig_fade,
                           .eff_v = eff_fade,
                       });
    if (!apply) {
        orig(mgr, fx, matrix);
        return;
    }
    alignas(16) std::array<unsigned char, client_scars_spec::kMaxBlobStructSize> copy{};
    std::memcpy(copy.data(), fx, st.spec.blob_struct_size);
    std::memcpy(copy.data() + st.spec.off_blob_fade_out, &eff_fade, sizeof(eff_fade));
    orig(mgr, copy.data(), matrix);
}

struct BodyLogDesc {
    std::uint32_t bit_on = 0U;
    std::uint32_t bit_off = 0U;
    const char* tag = "";
};

float resolve_body_lifetime(ClientScarsState& st, float lifetime, const BodyLogDesc& desc) {
    if (!st.armed.load(std::memory_order_acquire) || !std::isfinite(lifetime) || lifetime <= 0.0F) {
        return lifetime;
    }
    const RemainsSnapshot snap = read_remains_snapshot(st);
    const bool apply = !st.host.is_dry_run && snap.active;
    const float eff_life = apply ? snap.body_life : lifetime;
    maybe_log_once(st, {
                           .bit = snap.active ? desc.bit_on : desc.bit_off,
                           .tag = desc.tag,
                           .active = snap.active,
                           .orig_v = lifetime,
                           .eff_v = eff_life,
                       });
    return eff_life;
}

void __fastcall detour_register_dead_body(void* corpse_obj, const void* mgr, float lifetime) {
    ClientScarsState& st = scars_state();
    auto* orig = reinterpret_cast<RegisterDeadBodyFn>(st.orig_register_dead_body);
    if (orig == nullptr) {
        return;
    }
    const float eff_life =
        resolve_body_lifetime(st, lifetime, {.bit_on = 0x04U, .bit_off = 0x08U, .tag = "scars_body_reg_hit"});
    orig(corpse_obj, mgr, eff_life);
}

void __fastcall detour_start_dead_body_fade(void* death_comp, float lifetime) {
    ClientScarsState& st = scars_state();
    auto* orig = reinterpret_cast<StartDeadBodyFadeFn>(st.orig_start_dead_body_fade);
    if (orig == nullptr) {
        return;
    }
    const float eff_life =
        resolve_body_lifetime(st, lifetime, {.bit_on = 0x10U, .bit_off = 0x20U, .tag = "scars_body_fade_hit"});
    orig(death_comp, eff_life);
}

void __fastcall detour_rigid_body_init_timers(unsigned char* rigid_body, void* world_ctx) {
    ClientScarsState& st = scars_state();
    auto* orig = reinterpret_cast<RigidBodyInitTimersFn>(st.orig_rigid_body_init_timers);
    if (orig == nullptr) {
        return;
    }
    if (!st.armed.load(std::memory_order_acquire) || rigid_body == nullptr ||
        !writable_range(rigid_body + st.spec.off_rb_lifetime, sizeof(float))) {
        orig(rigid_body, world_ctx);
        return;
    }
    float orig_life = 0.0F;
    std::memcpy(&orig_life, rigid_body + st.spec.off_rb_lifetime, sizeof(orig_life));
    if (!std::isfinite(orig_life) || orig_life < kTankWreckMinLifetimeSec || orig_life > kTankWreckMaxLifetimeSec) {
        orig(rigid_body, world_ctx);
        return;
    }
    const RemainsSnapshot snap = read_remains_snapshot(st);
    const bool apply = !st.host.is_dry_run && snap.active;
    const float eff_life = apply ? kPermanentRigidBodyLifetimeSec : orig_life;
    maybe_log_once(st, {
                           .bit = snap.active ? 0x40U : 0x80U,
                           .tag = "scars_wreck_rb_hit",
                           .active = snap.active,
                           .orig_v = orig_life,
                           .eff_v = eff_life,
                       });
    if (apply) {
        std::memcpy(rigid_body + st.spec.off_rb_lifetime, &eff_life, sizeof(eff_life));
    }
    orig(rigid_body, world_ctx);
}

bool preflight_prologues(const ClientHostApi& host, const ClientScarsSpec& sp, HookErr* err) {
    const bool ok =
        host.verify_prologue(sp.blob_spawn.rva, sp.blob_spawn.prologue.data(), sp.blob_spawn.prologue_len) &&
        host.verify_prologue(sp.register_dead_body.rva, sp.register_dead_body.prologue.data(),
                             sp.register_dead_body.prologue_len) &&
        host.verify_prologue(sp.start_dead_body_fade.rva, sp.start_dead_body_fade.prologue.data(),
                             sp.start_dead_body_fade.prologue_len) &&
        host.verify_prologue(sp.rigid_body_init_timers.rva, sp.rigid_body_init_timers.prologue.data(),
                             sp.rigid_body_init_timers.prologue_len);
    if (!ok) {
        client_plugin::set_hook_err(err, HookErr::kPrologueMismatch);
    }
    return ok;
}

bool valid_scars_host(const ClientHostApi* host) {
    return has_client_scars_api(host) && host->size == sizeof(ClientHostApi) && host->revision != nullptr &&
           kRevision == host->revision && host->image_base != nullptr && host->image_size != 0UL &&
           host->write_log != nullptr && host->install_hook != nullptr && host->verify_prologue != nullptr &&
           host->read_spec_key != nullptr && host->workshop_ext == nullptr && host->graphics_bridge == nullptr &&
           host->clear_graphics_latch == nullptr;
}

HookErr install_all_scars_hooks(const ClientHostApi& host, const ClientScarsSpec& spec, ClientScarsState& st) {
    HookErr err = client_plugin::install_hook(host, spec.blob_spawn, reinterpret_cast<void*>(&detour_blob_spawn),
                                              st.orig_blob_spawn);
    if (err != HookErr::kNone) {
        return err;
    }
    err = client_plugin::install_hook(host, spec.register_dead_body,
                                      reinterpret_cast<void*>(&detour_register_dead_body), st.orig_register_dead_body);
    if (err != HookErr::kNone) {
        return err;
    }
    err = client_plugin::install_hook(host, spec.start_dead_body_fade,
                                      reinterpret_cast<void*>(&detour_start_dead_body_fade),
                                      st.orig_start_dead_body_fade);
    if (err != HookErr::kNone) {
        return err;
    }
    return client_plugin::install_hook(host, spec.rigid_body_init_timers,
                                       reinterpret_cast<void*>(&detour_rigid_body_init_timers),
                                       st.orig_rigid_body_init_timers);
}

DWORD arm_scars_impl(const ClientHostApi& host, const ClientScarsSpec& spec, HookErr* err) {
    ClientScarsState& st = scars_state();
    st.host = host;
    st.spec = spec;
    st.logged_mask.store(0U, std::memory_order_relaxed);
    const HookErr step_err = install_all_scars_hooks(host, spec, st);
    if (step_err != HookErr::kNone) {
        client_plugin::set_hook_err(err, step_err);
        return 0UL;
    }
    st.host.scars_bridge->armed.store(1U, std::memory_order_release);
    st.armed.store(true, std::memory_order_release);
    client_plugin::set_hook_err(err, HookErr::kNone);
    return 4UL;
}

constexpr client_plugin::PluginArmOps<ClientScarsSpec> kScarsArmOps{
    .valid_host = &valid_scars_host,
    .load_spec = &client_scars_spec::load_from_host,
    .preflight = &preflight_prologues,
    .do_arm = &arm_scars_impl,
};

} // namespace
} // namespace tgwv2

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_arm(const tgwv2::ClientHostApi* host,
                                                               tgwv2::HookErr* hook_err) {
    return tgwv2::client_plugin::run_plugin_arm(host, hook_err, tgwv2::kScarsArmOps);
}

extern "C" __declspec(dllexport) DWORD tgwv2_client_module_info(DWORD host_abi, const char* revision) {
    return tgwv2::client_plugin::check_abi(host_abi, revision);
}
