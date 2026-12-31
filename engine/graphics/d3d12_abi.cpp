#include "graphics/d3d12_abi.hpp"

#include <cstddef>

namespace tgwv2::d3d12 {

// Verify exact Win64 MSVC ABI field offsets for structures shared with the engine and D3D12 runtime.
static_assert(offsetof(SamplerDesc, mip_lod_bias) == 16U);
static_assert(offsetof(SamplerDesc, max_anisotropy) == 20U);
static_assert(offsetof(SamplerDesc, border_color) == 28U);
static_assert(offsetof(SamplerDesc, max_lod) == 48U);

static_assert(offsetof(ResourceDesc, alignment) == 8U);
static_assert(offsetof(ResourceDesc, width) == 16U);
static_assert(offsetof(ResourceDesc, height) == 24U);
static_assert(offsetof(ResourceDesc, depth_or_array_size) == 28U);
static_assert(offsetof(ResourceDesc, mip_levels) == 30U);
static_assert(offsetof(ResourceDesc, format) == 32U);
static_assert(offsetof(ResourceDesc, sample_desc) == 36U);
static_assert(offsetof(ResourceDesc, layout) == 44U);
static_assert(offsetof(ResourceDesc, flags) == 48U);

static_assert(offsetof(ResourceBarrier, payload) == 8U);
static_assert(sizeof(ResourceUavBarrier) == sizeof(ResourceTransitionBarrier));
static_assert(offsetof(ResourceTransitionBarrier, subresource) == 8U);
static_assert(offsetof(ResourceTransitionBarrier, state_before) == 12U);
static_assert(offsetof(ResourceTransitionBarrier, state_after) == 16U);

static_assert(offsetof(RootDescriptorTable, ranges) == 8U);
static_assert(offsetof(RootParameter, payload) == 8U);
static_assert(offsetof(RootParameter, shader_visibility) == 24U);
static_assert(offsetof(RootSignatureDesc, parameters) == 8U);
static_assert(offsetof(RootSignatureDesc, num_static_samplers) == 16U);
static_assert(offsetof(RootSignatureDesc, static_samplers) == 24U);
static_assert(offsetof(RootSignatureDesc, flags) == 32U);

static_assert(offsetof(ComputePipelineStateDesc, cs) == 8U);
static_assert(offsetof(ComputePipelineStateDesc, node_mask) == 24U);
static_assert(offsetof(ComputePipelineStateDesc, cached_pso) == 32U);
static_assert(offsetof(ComputePipelineStateDesc, flags) == 48U);

static_assert(offsetof(ShaderResourceViewDesc, shader_4_component_mapping) == 8U);
static_assert(offsetof(ShaderResourceViewDesc, tex2d) == 16U);
static_assert(offsetof(UnorderedAccessViewDesc, tex2d) == 8U);

static_assert(offsetof(SubresourceFootprint, width) == 4U);
static_assert(offsetof(SubresourceFootprint, height) == 8U);
static_assert(offsetof(SubresourceFootprint, depth) == 12U);
static_assert(offsetof(SubresourceFootprint, row_pitch) == 16U);
static_assert(offsetof(PlacedSubresourceFootprint, offset) == 0U);
static_assert(offsetof(PlacedSubresourceFootprint, footprint) == 8U);
static_assert(offsetof(TextureCopyLocation, resource) == 0U);
static_assert(offsetof(TextureCopyLocation, type) == 8U);
static_assert(offsetof(TextureCopyLocation, payload) == 16U);
static_assert(offsetof(Box, left) == 0U);
static_assert(offsetof(Box, top) == 4U);
static_assert(offsetof(Box, front) == 8U);
static_assert(offsetof(Box, right) == 12U);
static_assert(offsetof(Box, bottom) == 16U);
static_assert(offsetof(Box, back) == 20U);

static_assert(kSlotDeviceCreateCommandAllocator == 9U);
static_assert(kSlotDeviceCreateCommandList == 12U);
static_assert(kSlotDeviceGetCopyableFootprints == 38U);
static_assert(kSlotAllocatorReset == 8U);
static_assert(kSlotCmdClose == 9U);
static_assert(kSlotCmdReset == 10U);
static_assert(kSlotCmdCopyTextureRegion == 16U);
static_assert(kSlotCmdCopyResource == 17U);
static_assert(kSlotCmdSetDescriptorHeaps == 28U);
static_assert(kSlotQueueExecuteCommandLists == 10U);
static_assert(kSlotQueueSignal == 14U);
static_assert(kSlotFenceGetCompletedValue == 8U);

bool abi_layout_verified() {
    return sizeof(ResourceDesc) == 56U && sizeof(SamplerDesc) == 52U && sizeof(ResourceBarrier) == 32U &&
           sizeof(TextureCopyLocation) == 48U && sizeof(PlacedSubresourceFootprint) == 32U &&
           sizeof(SubresourceFootprint) == 20U && sizeof(Box) == 24U;
}

} // namespace tgwv2::d3d12
