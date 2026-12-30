#include "graphics/dx12_motion_vectors.hpp"

#include <array>
#include <cstring>

namespace tgwv2::gfx {
namespace {

constexpr std::size_t kDxbcHeaderBytes = 32U;
constexpr std::size_t kDxbcSizeOffset = 24U;
constexpr std::uint32_t kThreadGroupSize = 8U;
constexpr std::uint32_t kMinDispatchDim = 64U;
constexpr std::uint32_t kMaxDispatchDim = 16384U;
constexpr std::array<unsigned char, 4U> kDxbcMagic = {'D', 'X', 'B', 'C'};

std::uint32_t read_le32(const unsigned char* p) {
    return static_cast<std::uint32_t>(p[0]) | (static_cast<std::uint32_t>(p[1]) << 8U) |
           (static_cast<std::uint32_t>(p[2]) << 16U) | (static_cast<std::uint32_t>(p[3]) << 24U);
}

using SerializeRootSigApiFn = HRESULT(WINAPI*)(const d3d12::RootSignatureDesc*, std::uint32_t, d3d12::ComObject**,
                                               d3d12::ComObject**);

SerializeRootSigApiFn resolve_d3d12_serialize_root_sig() {
    HMODULE d3d12_mod = GetModuleHandleW(L"d3d12.dll");
    if (d3d12_mod == nullptr) {
        return nullptr;
    }
    FARPROC proc = GetProcAddress(d3d12_mod, "D3D12SerializeRootSignature");
    SerializeRootSigApiFn fn = nullptr;
    if (proc != nullptr) {
        std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&proc), sizeof(fn));
    }
    return fn;
}

} // namespace

bool validate_dxbc_compute_blob(EmbeddedDxbc blob) {
    if (blob.data == nullptr || blob.size < kDxbcHeaderBytes) {
        return false;
    }
    if (std::memcmp(blob.data, kDxbcMagic.data(), kDxbcMagic.size()) != 0) {
        return false;
    }
    return read_le32(blob.data + kDxbcSizeOffset) == blob.size;
}

bool serialize_default_mv_root_sig(void* /*user*/, RootSigBlob& out_blob) {
    out_blob = {};
    SerializeRootSigApiFn serialize_fn = resolve_d3d12_serialize_root_sig();
    if (serialize_fn == nullptr) {
        return false;
    }
    const d3d12::DescriptorRange srv_range{
        .range_type = d3d12::kDescriptorRangeTypeSrv,
        .num_descriptors = 5U,
        .base_shader_register = 0U,
        .register_space = 0U,
        .offset_from_table_start = d3d12::kDescriptorRangeOffsetAppend,
    };
    const d3d12::DescriptorRange uav_range{
        .range_type = d3d12::kDescriptorRangeTypeUav,
        .num_descriptors = 3U,
        .base_shader_register = 0U,
        .register_space = 0U,
        .offset_from_table_start = d3d12::kDescriptorRangeOffsetAppend,
    };
    const std::array<d3d12::RootParameter, 3U> params = {
        d3d12::make_root_cbv_param({.shader_register = 0U, .register_space = 0U}),
        d3d12::make_root_table_param(&srv_range, 1U),
        d3d12::make_root_table_param(&uav_range, 1U),
    };
    const d3d12::RootSignatureDesc desc{
        .num_parameters = static_cast<std::uint32_t>(params.size()),
        .parameters = params.data(),
        .num_static_samplers = 0U,
        .static_samplers = nullptr,
        .flags = 0U,
    };
    d3d12::ComObject* blob = nullptr;
    d3d12::ComObject* err_blob = nullptr;
    const HRESULT hr = serialize_fn(&desc, d3d12::kRootSigVersion10, &blob, &err_blob);
    static_cast<void>(d3d12::com_release(err_blob));
    if (d3d12::hr_failed(hr) || blob == nullptr) {
        static_cast<void>(d3d12::com_release(blob));
        return false;
    }
    const void* ptr = d3d12::blob_data(blob);
    const std::size_t sz = d3d12::blob_size(blob);
    if (ptr == nullptr || sz == 0U) {
        static_cast<void>(d3d12::com_release(blob));
        return false;
    }
    out_blob = {.data = ptr, .size = sz, .owner = blob};
    return true;
}

bool MotionVectorPipeline::init(const d3d12::ComObject* device, EmbeddedDxbc cs_blob,
                                MotionVectorSerializer serializer) {
    release();
    if (device == nullptr || serializer.fn == nullptr || !validate_dxbc_compute_blob(cs_blob)) {
        return false;
    }
    RootSigBlob rs_blob{};
    if (!serializer.fn(serializer.user, rs_blob) || rs_blob.data == nullptr || rs_blob.size == 0U) {
        static_cast<void>(d3d12::com_release(rs_blob.owner));
        return false;
    }
    const HRESULT rs_hr = d3d12::device_create_root_signature(device, 0U, rs_blob.data, rs_blob.size, root_sig_);
    static_cast<void>(d3d12::com_release(rs_blob.owner));
    if (d3d12::hr_failed(rs_hr) || root_sig_ == nullptr) {
        release();
        return false;
    }
    const d3d12::ComputePipelineStateDesc pso_desc{
        .root_signature = root_sig_,
        .cs = {.bytecode = cs_blob.data, .length = cs_blob.size},
        .node_mask = 0U,
        .cached_pso = {},
        .flags = 0U,
    };
    const HRESULT pso_hr = d3d12::device_create_compute_pso(device, &pso_desc, pso_);
    if (d3d12::hr_failed(pso_hr) || pso_ == nullptr) {
        release();
        return false;
    }
    return true;
}

bool MotionVectorPipeline::dispatch(const MotionVectorDispatchInputs& in) {
    if (!ready() || in.cmd_list == nullptr || in.cb_gpu_va == 0ULL || in.srv_table_gpu.ptr == 0ULL ||
        in.uav_table_gpu.ptr == 0ULL || in.render_w < kMinDispatchDim || in.render_h < kMinDispatchDim ||
        in.render_w > kMaxDispatchDim || in.render_h > kMaxDispatchDim) {
        return false;
    }
    d3d12::cmd_set_compute_root_signature(in.cmd_list, root_sig_);
    d3d12::cmd_set_pipeline_state(in.cmd_list, pso_);
    d3d12::cmd_set_compute_root_cbv(in.cmd_list, 0U, in.cb_gpu_va);
    d3d12::cmd_set_compute_root_desc_table(in.cmd_list, 1U, in.srv_table_gpu);
    d3d12::cmd_set_compute_root_desc_table(in.cmd_list, 2U, in.uav_table_gpu);
    const std::uint32_t groups_x = (in.render_w + kThreadGroupSize - 1U) / kThreadGroupSize;
    const std::uint32_t groups_y = (in.render_h + kThreadGroupSize - 1U) / kThreadGroupSize;
    d3d12::cmd_dispatch(in.cmd_list, {.x = groups_x, .y = groups_y, .z = 1U});
    const std::array<d3d12::ComObject*, 3U> uavs = {in.mv_uav_res, in.reactive_uav_res, in.trans_comp_uav_res};
    std::array<d3d12::ResourceBarrier, 3U> barriers{};
    std::uint32_t barrier_count = 0U;
    for (d3d12::ComObject* const res : uavs) {
        if (res != nullptr) {
            barriers[barrier_count] = d3d12::make_uav_barrier(res);
            barrier_count += 1U;
        }
    }
    if (barrier_count > 0U) {
        d3d12::cmd_resource_barrier(in.cmd_list, barrier_count, barriers.data());
    }
    dispatch_count_ += 1ULL;
    return true;
}

void MotionVectorPipeline::on_resize() {
    resize_count_ += 1ULL;
}

void MotionVectorPipeline::release() {
    static_cast<void>(d3d12::com_release(pso_));
    static_cast<void>(d3d12::com_release(root_sig_));
}

} // namespace tgwv2::gfx
