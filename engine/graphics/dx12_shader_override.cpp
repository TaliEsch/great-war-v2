#include "graphics/dx12_shader_override.hpp"

#include <cstring>

#include "step.hpp"

namespace tgwv2::gfx {
namespace {

constexpr std::size_t kDxbcMinBytes = 32U;
constexpr std::array<unsigned char, 4> kDxbcMagic = {'D', 'X', 'B', 'C'};

bool valid_dxbc_header(const d3d12::ShaderBytecode& ps) {
    if (ps.bytecode == nullptr || ps.length < kDxbcMinBytes || !readable_range(ps.bytecode, kDxbcMinBytes)) {
        return false;
    }
    return std::memcmp(ps.bytecode, kDxbcMagic.data(), kDxbcMagic.size()) == 0;
}

EmbeddedDxbc select_replacement(LookMode look, EmbeddedDxbc rep_c, EmbeddedDxbc rep_b) {
    if (look == LookMode::kNeutralC) {
        return rep_c;
    }
    if (look == LookMode::kWarmB) {
        return rep_b;
    }
    return {};
}

} // namespace

void PsoOverrideTable::configure(OverrideSlot slot, const std::array<unsigned char, kDxbcDigestLen>& stock_md5,
                                 EmbeddedDxbc replacement_c, EmbeddedDxbc replacement_b) {
    const auto idx = static_cast<std::size_t>(slot);
    if (idx == 0U || idx >= slots_.size()) {
        return;
    }
    slots_[idx] = {
        .configured = true,
        .last_look = LookMode::kOff,
        .stock_md5 = stock_md5,
        .replacement_c = replacement_c,
        .replacement_b = replacement_b,
    };
}

void PsoOverrideTable::configure_passive_dir_light(const std::array<unsigned char, kDxbcDigestLen>& stock_md5) {
    passive_dir_light_configured_ = true;
    passive_dir_light_md5_ = stock_md5;
}

bool PsoOverrideTable::matches_passive_dir_light(const unsigned char* ctx_bytes, unsigned long off_ps) const {
    if (!passive_dir_light_configured_ || ctx_bytes == nullptr ||
        !readable_range(ctx_bytes + off_ps, sizeof(d3d12::ShaderBytecode))) {
        return false;
    }
    d3d12::ShaderBytecode ps{};
    std::memcpy(&ps, ctx_bytes + off_ps, sizeof(ps));
    if (!valid_dxbc_header(ps)) {
        return false;
    }
    const auto* digest = static_cast<const unsigned char*>(ps.bytecode) + 4U;
    return std::memcmp(digest, passive_dir_light_md5_.data(), kDxbcDigestLen) == 0;
}

bool PsoOverrideTable::has_active_override() const {
    for (std::size_t i = 1U; i < slots_.size(); ++i) {
        if (slots_[i].configured && slots_[i].last_look != LookMode::kOff) {
            return true;
        }
    }
    return false;
}

OverrideSlot PsoOverrideTable::match_ps(const d3d12::ShaderBytecode& ps) const {
    if (!valid_dxbc_header(ps)) {
        return OverrideSlot::kNone;
    }
    const auto* digest = static_cast<const unsigned char*>(ps.bytecode) + 4U;
    for (std::size_t i = 1U; i < slots_.size(); ++i) {
        if (slots_[i].configured && std::memcmp(digest, slots_[i].stock_md5.data(), kDxbcDigestLen) == 0) {
            return static_cast<OverrideSlot>(i);
        }
    }
    return OverrideSlot::kNone;
}

PsoSwapGuard PsoOverrideTable::begin_apply_pso(unsigned char* ctx_bytes, const PsoOffsets& offs, LookMode active_look) {
    PsoSwapGuard guard{};
    if (ctx_bytes == nullptr) {
        return guard;
    }
    d3d12::ShaderBytecode current_ps{};
    std::memcpy(&current_ps, ctx_bytes + offs.off_ps, sizeof(current_ps));
    const OverrideSlot slot = match_ps(current_ps);
    if (slot == OverrideSlot::kNone) {
        return guard;
    }
    auto& entry = slots_[static_cast<std::size_t>(slot)];
    guard.slot = slot;
    guard.saved_ps = current_ps;

    const EmbeddedDxbc chosen = select_replacement(active_look, entry.replacement_c, entry.replacement_b);
    const bool want_swap = chosen.data != nullptr && chosen.size >= kDxbcMinBytes;
    if (want_swap) {
        const d3d12::ShaderBytecode custom_ps{
            .bytecode = chosen.data,
            .length = chosen.size,
        };
        std::memcpy(ctx_bytes + offs.off_ps, &custom_ps, sizeof(custom_ps));
        ctx_bytes[offs.off_dirty] = 1U;
        entry.last_look = active_look;
        guard.swapped = true;
    } else if (entry.last_look != LookMode::kOff) {
        // State transitioned back to OFF: force Apply_PSO to re-bind the cached stock PSO immediately.
        ctx_bytes[offs.off_dirty] = 1U;
        entry.last_look = LookMode::kOff;
        guard.restored = true;
    }
    return guard;
}

void PsoOverrideTable::end_apply_pso(unsigned char* ctx_bytes, unsigned long off_ps, const PsoSwapGuard& guard) {
    if (!guard.swapped || ctx_bytes == nullptr) {
        return;
    }
    std::memcpy(ctx_bytes + off_ps, &guard.saved_ps, sizeof(guard.saved_ps));
}

} // namespace tgwv2::gfx
