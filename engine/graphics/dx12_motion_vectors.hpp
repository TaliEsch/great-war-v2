#ifndef TGWV2_DX12_MOTION_VECTORS_HPP
#define TGWV2_DX12_MOTION_VECTORS_HPP

#include <cstddef>
#include <cstdint>

#include "graphics/d3d12_abi.hpp"
#include "graphics/embedded_shaders.hpp"

namespace tgwv2::gfx {

struct RootSigBlob {
    const void* data = nullptr;
    std::size_t size = 0U;
    d3d12::ComObject* owner = nullptr;
};

using SerializeRootSigFn = bool (*)(void* user, RootSigBlob& out_blob);

struct MotionVectorSerializer {
    SerializeRootSigFn fn = nullptr;
    void* user = nullptr;
};

struct MotionVectorDispatchInputs {
    const d3d12::ComObject* cmd_list = nullptr;
    std::uint64_t cb_gpu_va = 0ULL;
    d3d12::GpuDescriptorHandle srv_table_gpu{};
    d3d12::GpuDescriptorHandle uav_table_gpu{};
    d3d12::ComObject* mv_uav_res = nullptr;
    d3d12::ComObject* reactive_uav_res = nullptr;
    d3d12::ComObject* trans_comp_uav_res = nullptr;
    std::uint32_t render_w = 0U;
    std::uint32_t render_h = 0U;
};

bool validate_dxbc_compute_blob(EmbeddedDxbc blob);
bool serialize_default_mv_root_sig(void* user, RootSigBlob& out_blob);

// Owns the D3D12 root signature and compute PSO compiled from ww1_motion_vectors_cs.hlsl
// (b0 MotionVectorCB, t0..t4 depth/HDR/velocity SRVs, u0..u2 motion/reactive/transComp UAVs).
class MotionVectorPipeline {
  public:
    bool init(const d3d12::ComObject* device, EmbeddedDxbc cs_blob,
              MotionVectorSerializer serializer = {.fn = &serialize_default_mv_root_sig, .user = nullptr});
    bool dispatch(const MotionVectorDispatchInputs& in);
    void on_resize();
    void release();

    [[nodiscard]] bool ready() const {
        return root_sig_ != nullptr && pso_ != nullptr;
    }
    [[nodiscard]] std::uint64_t dispatch_count() const {
        return dispatch_count_;
    }
    [[nodiscard]] std::uint64_t resize_count() const {
        return resize_count_;
    }

  private:
    d3d12::ComObject* root_sig_ = nullptr;
    d3d12::ComObject* pso_ = nullptr;
    std::uint64_t dispatch_count_ = 0ULL;
    std::uint64_t resize_count_ = 0ULL;
};

} // namespace tgwv2::gfx

#endif
