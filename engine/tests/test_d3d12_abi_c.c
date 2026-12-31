#include "test_d3d12_abi_c.h"

#include <windows.h>

#include <d3d12.h>
#include <stddef.h>
#include <stdint.h>

// Native C17 compile-time & runtime verification of Win64 d3d12.h COM vtable slot indices and struct layouts.
// Compiled by both tools/lint/check-c and tools/engine/test-graphics so mock vtables cannot mask slot swaps.
_Static_assert(sizeof(D3D12_SUBRESOURCE_FOOTPRINT) == 20U, "D3D12_SUBRESOURCE_FOOTPRINT size mismatch");
_Static_assert(sizeof(D3D12_PLACED_SUBRESOURCE_FOOTPRINT) == 32U, "D3D12_PLACED_SUBRESOURCE_FOOTPRINT size mismatch");
_Static_assert(offsetof(D3D12_PLACED_SUBRESOURCE_FOOTPRINT, Footprint) == 8U,
               "D3D12_PLACED_SUBRESOURCE_FOOTPRINT::Footprint offset mismatch");
_Static_assert(sizeof(D3D12_TEXTURE_COPY_LOCATION) == 48U, "D3D12_TEXTURE_COPY_LOCATION size mismatch");
_Static_assert(offsetof(D3D12_TEXTURE_COPY_LOCATION, PlacedFootprint) == 16U,
               "D3D12_TEXTURE_COPY_LOCATION::PlacedFootprint offset mismatch");
_Static_assert(sizeof(D3D12_BOX) == 24U, "D3D12_BOX size mismatch");

_Static_assert((offsetof(ID3D12DeviceVtbl, CreateCommandAllocator) / sizeof(void*)) == 9U,
               "ID3D12Device::CreateCommandAllocator slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateComputePipelineState) / sizeof(void*)) == 11U,
               "ID3D12Device::CreateComputePipelineState slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateCommandList) / sizeof(void*)) == 12U,
               "ID3D12Device::CreateCommandList slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateDescriptorHeap) / sizeof(void*)) == 14U,
               "ID3D12Device::CreateDescriptorHeap slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, GetDescriptorHandleIncrementSize) / sizeof(void*)) == 15U,
               "ID3D12Device::GetDescriptorHandleIncrementSize slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateRootSignature) / sizeof(void*)) == 16U,
               "ID3D12Device::CreateRootSignature slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateShaderResourceView) / sizeof(void*)) == 18U,
               "ID3D12Device::CreateShaderResourceView slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateUnorderedAccessView) / sizeof(void*)) == 19U,
               "ID3D12Device::CreateUnorderedAccessView slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateSampler) / sizeof(void*)) == 22U,
               "ID3D12Device::CreateSampler slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateCommittedResource) / sizeof(void*)) == 27U,
               "ID3D12Device::CreateCommittedResource slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateFence) / sizeof(void*)) == 36U,
               "ID3D12Device::CreateFence slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, GetDeviceRemovedReason) / sizeof(void*)) == 37U,
               "ID3D12Device::GetDeviceRemovedReason slot mismatch");
_Static_assert((offsetof(ID3D12DeviceVtbl, CreateQueryHeap) / sizeof(void*)) == 39U,
               "ID3D12Device::CreateQueryHeap slot mismatch");

_Static_assert((offsetof(ID3D12CommandAllocatorVtbl, Reset) / sizeof(void*)) == 8U,
               "ID3D12CommandAllocator::Reset slot mismatch");

_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, Close) / sizeof(void*)) == 9U,
               "ID3D12GraphicsCommandList::Close slot mismatch");
_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, Reset) / sizeof(void*)) == 10U,
               "ID3D12GraphicsCommandList::Reset slot mismatch");
_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, Dispatch) / sizeof(void*)) == 14U,
               "ID3D12GraphicsCommandList::Dispatch slot mismatch");
_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, CopyTextureRegion) / sizeof(void*)) == 16U,
               "ID3D12GraphicsCommandList::CopyTextureRegion slot mismatch");
_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, CopyResource) / sizeof(void*)) == 17U,
               "ID3D12GraphicsCommandList::CopyResource slot mismatch");
_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, SetPipelineState) / sizeof(void*)) == 25U,
               "ID3D12GraphicsCommandList::SetPipelineState slot mismatch");
_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, ResourceBarrier) / sizeof(void*)) == 26U,
               "ID3D12GraphicsCommandList::ResourceBarrier slot mismatch");
_Static_assert((offsetof(ID3D12GraphicsCommandListVtbl, SetDescriptorHeaps) / sizeof(void*)) == 28U,
               "ID3D12GraphicsCommandList::SetDescriptorHeaps slot mismatch");

_Static_assert((offsetof(ID3D12CommandQueueVtbl, ExecuteCommandLists) / sizeof(void*)) == 10U,
               "ID3D12CommandQueue::ExecuteCommandLists slot mismatch");
_Static_assert((offsetof(ID3D12CommandQueueVtbl, Signal) / sizeof(void*)) == 14U,
               "ID3D12CommandQueue::Signal slot mismatch");
_Static_assert((offsetof(ID3D12FenceVtbl, GetCompletedValue) / sizeof(void*)) == 8U,
               "ID3D12Fence::GetCompletedValue slot mismatch");

int tgwv2_verify_d3d12_sdk_layout(const size_t* layout, size_t count) {
    const size_t ps = offsetof(D3D12_GRAPHICS_PIPELINE_STATE_DESC, PS);
    const size_t blend =
        offsetof(D3D12_GRAPHICS_PIPELINE_STATE_DESC, BlendState) + offsetof(D3D12_BLEND_DESC, RenderTarget) - ps;
    const size_t expected[] = {
        offsetof(ID3D12DeviceVtbl, CreateCommandAllocator) / sizeof(void*),
        offsetof(ID3D12DeviceVtbl, CreateCommandList) / sizeof(void*),
        offsetof(ID3D12CommandAllocatorVtbl, Reset) / sizeof(void*),
        offsetof(ID3D12GraphicsCommandListVtbl, Close) / sizeof(void*),
        offsetof(ID3D12GraphicsCommandListVtbl, Reset) / sizeof(void*),
        offsetof(ID3D12GraphicsCommandListVtbl, CopyTextureRegion) / sizeof(void*),
        offsetof(ID3D12GraphicsCommandListVtbl, CopyResource) / sizeof(void*),
        offsetof(ID3D12GraphicsCommandListVtbl, SetDescriptorHeaps) / sizeof(void*),
        offsetof(ID3D12CommandQueueVtbl, ExecuteCommandLists) / sizeof(void*),
        offsetof(ID3D12CommandQueueVtbl, Signal) / sizeof(void*),
        offsetof(ID3D12FenceVtbl, GetCompletedValue) / sizeof(void*),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, BlendEnable),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, SrcBlend),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, DestBlend),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, BlendOp),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, SrcBlendAlpha),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, DestBlendAlpha),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, BlendOpAlpha),
        blend + offsetof(D3D12_RENDER_TARGET_BLEND_DESC, RenderTargetWriteMask),
        offsetof(D3D12_GRAPHICS_PIPELINE_STATE_DESC, NumRenderTargets) - ps,
        offsetof(D3D12_GRAPHICS_PIPELINE_STATE_DESC, RTVFormats) - ps,
        offsetof(D3D12_GRAPHICS_PIPELINE_STATE_DESC, SampleDesc) - ps,
        D3D12_SIMULTANEOUS_RENDER_TARGET_COUNT,
        sizeof(DXGI_SAMPLE_DESC),
    };
    if (layout == NULL || count != sizeof(expected) / sizeof(expected[0])) {
        return 0;
    }
    for (size_t i = 0U; i < count; ++i) {
        if (layout[i] != expected[i]) {
            return 0;
        }
    }
    return 1;
}
