#ifndef TGWV2_D3D12_ABI_HPP
#define TGWV2_D3D12_ABI_HPP

#include <windows.h>

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace tgwv2::d3d12 {

// Minimal C-ABI DirectX 12 / DXGI definitions for -nostdlib builds.
// All struct layouts and COM vtable slot indices match Win64 x86_64 MSVC ABI.
// Methods returning structs use MSVC COM hidden out-pointer in the second parameter.

struct Guid {
    std::uint32_t data1 = 0;
    std::uint16_t data2 = 0;
    std::uint16_t data3 = 0;
    std::array<std::uint8_t, 8> data4{};
};

inline constexpr Guid kIidId3d12Device5 = {
    .data1 = 0x8B4F173BU,
    .data2 = 0x2FEAU,
    .data3 = 0x4B80U,
    .data4 = {0x8FU, 0x58U, 0x43U, 0x07U, 0x19U, 0x1AU, 0xB9U, 0x5DU},
};
inline constexpr Guid kIidId3d12Resource = {
    .data1 = 0x696442BEU,
    .data2 = 0xA72EU,
    .data3 = 0x4059U,
    .data4 = {0xBCU, 0x79U, 0x5BU, 0x5CU, 0x98U, 0x04U, 0x0FU, 0xADU},
};
inline constexpr Guid kIidId3d12QueryHeap = {
    .data1 = 0x0D9658AEU,
    .data2 = 0xED45U,
    .data3 = 0x469EU,
    .data4 = {0xA6U, 0x1DU, 0x97U, 0x0EU, 0xC5U, 0x83U, 0xCAU, 0xB4U},
};
inline constexpr Guid kIidId3d12PipelineState = {
    .data1 = 0x765A30F3U,
    .data2 = 0xF624U,
    .data3 = 0x4C6FU,
    .data4 = {0xA8U, 0x28U, 0xACU, 0xE9U, 0x48U, 0x62U, 0x24U, 0x45U},
};
inline constexpr Guid kIidId3d12RootSignature = {
    .data1 = 0xC54A6B66U,
    .data2 = 0x72DFU,
    .data3 = 0x4EE8U,
    .data4 = {0x8BU, 0xE5U, 0xA9U, 0x46U, 0xA1U, 0x42U, 0x92U, 0x14U},
};
inline constexpr Guid kIidId3d12DescriptorHeap = {
    .data1 = 0x8EFB471DU,
    .data2 = 0x616CU,
    .data3 = 0x4F49U,
    .data4 = {0x90U, 0xF7U, 0x12U, 0x7BU, 0xB7U, 0x63U, 0xFAU, 0x51U},
};
inline constexpr Guid kIidId3d12Fence = {
    .data1 = 0x0A753DCFU,
    .data2 = 0xC4D8U,
    .data3 = 0x4B91U,
    .data4 = {0xADU, 0xF6U, 0xBEU, 0x5AU, 0x60U, 0xD9U, 0x5AU, 0x76U},
};
inline constexpr Guid kIidId3d12CommandAllocator = {
    .data1 = 0x6102DEE4U,
    .data2 = 0xAF59U,
    .data3 = 0x4B09U,
    .data4 = {0xB9U, 0x99U, 0xB4U, 0x4DU, 0x73U, 0xF0U, 0x9BU, 0x24U},
};
inline constexpr Guid kIidId3d12GraphicsCommandList = {
    .data1 = 0x5B160D0FU,
    .data2 = 0xAC1BU,
    .data3 = 0x4185U,
    .data4 = {0x8BU, 0xA8U, 0xB3U, 0xAEU, 0x42U, 0xA5U, 0xA4U, 0x55U},
};

inline constexpr std::uint32_t kFilterAnisotropic = 0x55U;
inline constexpr std::uint32_t kCommandListTypeDirect = 0U;
inline constexpr std::uint32_t kTextureCopyTypeSubresourceIndex = 0U;
inline constexpr std::uint32_t kTextureCopyTypePlacedFootprint = 1U;
inline constexpr std::uint32_t kDxgiFormatR16G16B16A16Float = 10U;
inline constexpr std::uint32_t kDxgiFormatR16G16Float = 34U;
inline constexpr std::uint32_t kDxgiFormatR32Typeless = 39U;
inline constexpr std::uint32_t kDxgiFormatR32Float = 41U;
inline constexpr std::uint32_t kDxgiFormatR8Unorm = 61U;
inline constexpr std::uint32_t kDxgiFormatR8Uint = 62U;
inline constexpr std::uint32_t kResourceBarrierTypeTransition = 0U;
inline constexpr std::uint32_t kResourceBarrierTypeUav = 2U;
inline constexpr std::uint32_t kResourceBarrierAllSubresources = 0xFFFFFFFFU;
inline constexpr std::uint32_t kResourceStateCommon = 0U;
inline constexpr std::uint32_t kResourceStateRenderTarget = 0x4U;
inline constexpr std::uint32_t kResourceStateUnorderedAccess = 0x8U;
inline constexpr std::uint32_t kResourceStateNonPixelShaderResource = 0x40U;
inline constexpr std::uint32_t kResourceStatePixelShaderResource = 0x80U;
inline constexpr std::uint32_t kResourceStateCopyDest = 0x400U;
inline constexpr std::uint32_t kResourceStateCopySource = 0x800U;
inline constexpr std::uint32_t kResourceStateGenericRead = 0xAC3U;
inline constexpr std::uint64_t kFenceValueDeviceLost = 0xFFFFFFFFFFFFFFFFULL;
inline constexpr std::uint32_t kHeapTypeDefault = 1U;
inline constexpr std::uint32_t kHeapTypeUpload = 2U;
inline constexpr std::uint32_t kHeapTypeReadback = 3U;
inline constexpr std::uint32_t kResourceDimensionBuffer = 1U;
inline constexpr std::uint32_t kResourceDimensionTexture2d = 3U;
inline constexpr std::uint32_t kTextureLayoutRowMajor = 1U;
inline constexpr std::uint32_t kResourceFlagAllowUnorderedAccess = 0x4U;
inline constexpr std::uint32_t kQueryHeapTypeTimestamp = 1U;
inline constexpr std::uint32_t kQueryTypeTimestamp = 2U;
inline constexpr std::uint32_t kDescriptorHeapTypeCbvSrvUav = 0U;
inline constexpr std::uint32_t kDescriptorHeapTypeSampler = 1U;
inline constexpr std::uint32_t kDescriptorHeapFlagShaderVisible = 1U;
inline constexpr std::uint32_t kFeatureD3d12Options5 = 27U;
inline constexpr std::uint32_t kRaytracingTier11 = 11U;
inline constexpr std::uint32_t kSrvDimensionTexture2d = 4U;
inline constexpr std::uint32_t kUavDimensionTexture2d = 4U;
inline constexpr std::uint32_t kDefaultShader4ComponentMapping = 0x1688U;

inline constexpr HRESULT kDxgiErrorDeviceRemoved = static_cast<HRESULT>(0x887A0005UL);
inline constexpr HRESULT kDxgiErrorDeviceReset = static_cast<HRESULT>(0x887A0007UL);

inline constexpr std::size_t kSlotQueryInterface = 0U;
inline constexpr std::size_t kSlotAddRef = 1U;
inline constexpr std::size_t kSlotRelease = 2U;
inline constexpr std::size_t kSlotBlobGetBufferPointer = 3U;
inline constexpr std::size_t kSlotBlobGetBufferSize = 4U;

inline constexpr std::size_t kSlotDeviceCreateCommandAllocator = 9U;
inline constexpr std::size_t kSlotDeviceCreateComputePso = 11U;
inline constexpr std::size_t kSlotDeviceCreateCommandList = 12U;
inline constexpr std::size_t kSlotDeviceCheckFeatureSupport = 13U;
inline constexpr std::size_t kSlotDeviceCreateDescriptorHeap = 14U;
inline constexpr std::size_t kSlotDeviceGetDescIncSize = 15U;
inline constexpr std::size_t kSlotDeviceCreateRootSignature = 16U;
inline constexpr std::size_t kSlotDeviceCreateSrv = 18U;
inline constexpr std::size_t kSlotDeviceCreateUav = 19U;
inline constexpr std::size_t kSlotDeviceCreateSampler = 22U;
inline constexpr std::size_t kSlotDeviceCreateCommittedResource = 27U;
inline constexpr std::size_t kSlotDeviceCreateFence = 36U;
inline constexpr std::size_t kSlotDeviceGetDeviceRemovedReason = 37U;
inline constexpr std::size_t kSlotDeviceGetCopyableFootprints = 38U;
inline constexpr std::size_t kSlotDeviceCreateQueryHeap = 39U;

inline constexpr std::size_t kSlotAllocatorReset = 8U;

inline constexpr std::size_t kSlotResourceMap = 8U;
inline constexpr std::size_t kSlotResourceUnmap = 9U;
inline constexpr std::size_t kSlotResourceGetDesc = 10U;
inline constexpr std::size_t kSlotResourceGetGpuVirtualAddress = 11U;

inline constexpr std::size_t kSlotQueueExecuteCommandLists = 10U;
inline constexpr std::size_t kSlotQueueSignal = 14U;
inline constexpr std::size_t kSlotQueueGetTimestampFrequency = 16U;

inline constexpr std::size_t kSlotFenceGetCompletedValue = 8U;
inline constexpr std::size_t kSlotFenceSetEventOnCompletion = 9U;

inline constexpr std::size_t kSlotCmdClose = 9U;
inline constexpr std::size_t kSlotCmdReset = 10U;
inline constexpr std::size_t kSlotCmdDispatch = 14U;
inline constexpr std::size_t kSlotCmdCopyTextureRegion = 16U;
inline constexpr std::size_t kSlotCmdCopyResource = 17U;
inline constexpr std::size_t kSlotCmdSetPipelineState = 25U;
inline constexpr std::size_t kSlotCmdResourceBarrier = 26U;
inline constexpr std::size_t kSlotCmdSetDescriptorHeaps = 28U;
inline constexpr std::size_t kSlotCmdSetComputeRootSignature = 29U;
inline constexpr std::size_t kSlotCmdSetComputeRootDescTable = 31U;
inline constexpr std::size_t kSlotCmdSetComputeRoot32BitConsts = 35U;
inline constexpr std::size_t kSlotCmdSetComputeRootCbv = 37U;
inline constexpr std::size_t kSlotCmdEndQuery = 53U;
inline constexpr std::size_t kSlotCmdResolveQueryData = 54U;

inline constexpr std::size_t kSlotHeapGetCpuStart = 9U;
inline constexpr std::size_t kSlotHeapGetGpuStart = 10U;

struct ComObject {
    const void* const* vtbl = nullptr;
};

struct CpuDescriptorHandle {
    std::size_t ptr = 0;
};

struct GpuDescriptorHandle {
    std::uint64_t ptr = 0;
};

struct ShaderBytecode {
    const void* bytecode = nullptr;
    std::size_t length = 0;
};

struct SamplerDesc {
    std::uint32_t filter = 0;
    std::uint32_t address_u = 0;
    std::uint32_t address_v = 0;
    std::uint32_t address_w = 0;
    float mip_lod_bias = 0.0F;
    std::uint32_t max_anisotropy = 1;
    std::uint32_t comparison_func = 0;
    std::array<float, 4> border_color{};
    float min_lod = 0.0F;
    float max_lod = 0.0F;
};

struct HeapProperties {
    std::uint32_t type = 0;
    std::uint32_t cpu_page_property = 0;
    std::uint32_t memory_pool_preference = 0;
    std::uint32_t creation_node_mask = 0;
    std::uint32_t visible_node_mask = 0;
};

struct SampleDesc {
    std::uint32_t count = 1;
    std::uint32_t quality = 0;
};

struct ResourceDesc {
    std::uint32_t dimension = 0;
    std::uint64_t alignment = 0;
    std::uint64_t width = 0;
    std::uint32_t height = 0;
    std::uint16_t depth_or_array_size = 1;
    std::uint16_t mip_levels = 1;
    std::uint32_t format = 0;
    SampleDesc sample_desc{};
    std::uint32_t layout = 0;
    std::uint32_t flags = 0;
};

struct ResourceTransitionBarrier {
    ComObject* resource = nullptr;
    std::uint32_t subresource = kResourceBarrierAllSubresources;
    std::uint32_t state_before = 0;
    std::uint32_t state_after = 0;
};

struct ResourceUavBarrier {
    ComObject* resource = nullptr;
    std::uint64_t pad0 = 0;
    std::uint64_t pad1 = 0;
};

struct ResourceBarrier {
    std::uint32_t type = kResourceBarrierTypeTransition;
    std::uint32_t flags = 0;
    alignas(8) std::array<unsigned char, sizeof(ResourceTransitionBarrier)> payload{};
};

inline ResourceBarrier make_transition_barrier(const ResourceTransitionBarrier& transition) {
    ResourceBarrier out{};
    out.type = kResourceBarrierTypeTransition;
    std::memcpy(out.payload.data(), &transition, sizeof(transition));
    return out;
}

inline ResourceBarrier make_uav_barrier(ComObject* resource) {
    ResourceBarrier out{};
    out.type = kResourceBarrierTypeUav;
    const ResourceUavBarrier uav{.resource = resource};
    std::memcpy(out.payload.data(), &uav, sizeof(uav));
    return out;
}

struct Range {
    std::size_t begin = 0;
    std::size_t end = 0;
};

struct QueryHeapDesc {
    std::uint32_t type = 0;
    std::uint32_t count = 0;
    std::uint32_t node_mask = 0;
};

struct DescriptorHeapDesc {
    std::uint32_t type = 0;
    std::uint32_t num_descriptors = 0;
    std::uint32_t flags = 0;
    std::uint32_t node_mask = 0;
};

inline constexpr std::uint32_t kDescriptorRangeTypeSrv = 0U;
inline constexpr std::uint32_t kDescriptorRangeTypeUav = 1U;
inline constexpr std::uint32_t kDescriptorRangeOffsetAppend = 0xFFFFFFFFU;
inline constexpr std::uint32_t kRootParamTypeDescTable = 0U;
inline constexpr std::uint32_t kRootParamTypeCbv = 2U;
inline constexpr std::uint32_t kShaderVisibilityAll = 0U;
inline constexpr std::uint32_t kRootSigVersion10 = 1U;

struct DescriptorRange {
    std::uint32_t range_type = 0U;
    std::uint32_t num_descriptors = 0U;
    std::uint32_t base_shader_register = 0U;
    std::uint32_t register_space = 0U;
    std::uint32_t offset_from_table_start = kDescriptorRangeOffsetAppend;
};

struct RootDescriptorTable {
    std::uint32_t num_descriptor_ranges = 0U;
    std::uint32_t pad0 = 0U;
    const DescriptorRange* ranges = nullptr;
};

struct RootDescriptor {
    std::uint32_t shader_register = 0U;
    std::uint32_t register_space = 0U;
};

struct RootParameter {
    std::uint32_t parameter_type = 0U;
    std::uint32_t pad0 = 0U;
    alignas(8) std::array<unsigned char, sizeof(RootDescriptorTable)> payload{};
    std::uint32_t shader_visibility = kShaderVisibilityAll;
    std::uint32_t pad1 = 0U;
};

inline RootParameter make_root_cbv_param(const RootDescriptor& desc) {
    RootParameter out{};
    out.parameter_type = kRootParamTypeCbv;
    std::memcpy(out.payload.data(), &desc, sizeof(desc));
    return out;
}

inline RootParameter make_root_table_param(const DescriptorRange* ranges, std::uint32_t count) {
    RootParameter out{};
    out.parameter_type = kRootParamTypeDescTable;
    const RootDescriptorTable tbl{.num_descriptor_ranges = count, .ranges = ranges};
    std::memcpy(out.payload.data(), &tbl, sizeof(tbl));
    return out;
}

struct RootSignatureDesc {
    std::uint32_t num_parameters = 0U;
    std::uint32_t pad0 = 0U;
    const RootParameter* parameters = nullptr;
    std::uint32_t num_static_samplers = 0U;
    std::uint32_t pad1 = 0U;
    const void* static_samplers = nullptr;
    std::uint32_t flags = 0U;
    std::uint32_t pad2 = 0U;
};

struct CachedPipelineState {
    const void* blob = nullptr;
    std::size_t blob_size = 0;
};

struct ComputePipelineStateDesc {
    ComObject* root_signature = nullptr;
    ShaderBytecode cs{};
    std::uint32_t node_mask = 0;
    CachedPipelineState cached_pso{};
    std::uint32_t flags = 0;
};

struct FeatureDataOptions5 {
    BOOL srv_only_tiled_resource_tier3 = FALSE;
    std::uint32_t render_passes_tier = 0;
    std::uint32_t raytracing_tier = 0;
};

struct Tex2dSrv {
    std::uint32_t most_detailed_mip = 0;
    std::uint32_t mip_levels = 1;
    std::uint32_t plane_slice = 0;
    float resource_min_lod_clamp = 0.0F;
    std::uint64_t union_pad = 0;
};

struct ShaderResourceViewDesc {
    std::uint32_t format = 0;
    std::uint32_t view_dimension = kSrvDimensionTexture2d;
    std::uint32_t shader_4_component_mapping = kDefaultShader4ComponentMapping;
    std::uint32_t align_pad = 0;
    Tex2dSrv tex2d{};
};

struct Tex2dUav {
    std::uint32_t mip_slice = 0;
    std::uint32_t plane_slice = 0;
    std::uint64_t union_pad0 = 0;
    std::uint64_t union_pad1 = 0;
    std::uint64_t union_pad2 = 0;
};

struct UnorderedAccessViewDesc {
    std::uint32_t format = 0;
    std::uint32_t view_dimension = kUavDimensionTexture2d;
    Tex2dUav tex2d{};
};

struct SubresourceFootprint {
    std::uint32_t format = 0U;
    std::uint32_t width = 0U;
    std::uint32_t height = 0U;
    std::uint32_t depth = 1U;
    std::uint32_t row_pitch = 0U;
};

struct PlacedSubresourceFootprint {
    std::uint64_t offset = 0ULL;
    SubresourceFootprint footprint{};
    std::uint32_t pad0 = 0U;
};

struct TextureCopyLocation {
    ComObject* resource = nullptr;
    std::uint32_t type = kTextureCopyTypeSubresourceIndex;
    std::uint32_t pad0 = 0U;
    alignas(8) std::array<unsigned char, sizeof(PlacedSubresourceFootprint)> payload{};
};

inline TextureCopyLocation make_copy_loc_subresource(ComObject* resource, std::uint32_t subresource) {
    TextureCopyLocation out{};
    out.resource = resource;
    out.type = kTextureCopyTypeSubresourceIndex;
    std::memcpy(out.payload.data(), &subresource, sizeof(subresource));
    return out;
}

inline TextureCopyLocation make_copy_loc_footprint(ComObject* resource, const PlacedSubresourceFootprint& fp) {
    TextureCopyLocation out{};
    out.resource = resource;
    out.type = kTextureCopyTypePlacedFootprint;
    std::memcpy(out.payload.data(), &fp, sizeof(fp));
    return out;
}

struct Box {
    std::uint32_t left = 0U;
    std::uint32_t top = 0U;
    std::uint32_t front = 0U;
    std::uint32_t right = 0U;
    std::uint32_t bottom = 0U;
    std::uint32_t back = 1U;
};

struct CommittedResourceRequest {
    HeapProperties heap_props{};
    std::uint32_t heap_flags = 0U;
    ResourceDesc desc{};
    std::uint32_t initial_state = kResourceStateCommon;
};

struct CopyTextureRegionArgs {
    const TextureCopyLocation* dst = nullptr;
    std::uint32_t dst_x = 0U;
    std::uint32_t dst_y = 0U;
    const TextureCopyLocation* src = nullptr;
    const Box* src_box = nullptr;
};

static_assert(sizeof(Guid) == 16U);
static_assert(sizeof(CpuDescriptorHandle) == 8U);
static_assert(sizeof(GpuDescriptorHandle) == 8U);
static_assert(sizeof(ShaderBytecode) == 16U);
static_assert(sizeof(SamplerDesc) == 52U);
static_assert(sizeof(HeapProperties) == 20U);
static_assert(sizeof(ResourceDesc) == 56U);
static_assert(sizeof(ResourceTransitionBarrier) == 24U);
static_assert(sizeof(ResourceUavBarrier) == 24U);
static_assert(sizeof(ResourceBarrier) == 32U);
static_assert(sizeof(Range) == 16U);
static_assert(sizeof(QueryHeapDesc) == 12U);
static_assert(sizeof(DescriptorHeapDesc) == 16U);
static_assert(sizeof(DescriptorRange) == 20U);
static_assert(sizeof(RootDescriptorTable) == 16U);
static_assert(sizeof(RootDescriptor) == 8U);
static_assert(sizeof(RootParameter) == 32U);
static_assert(sizeof(RootSignatureDesc) == 40U);
static_assert(sizeof(ComputePipelineStateDesc) == 56U);
static_assert(sizeof(FeatureDataOptions5) == 12U);
static_assert(sizeof(ShaderResourceViewDesc) == 40U);
static_assert(sizeof(UnorderedAccessViewDesc) == 40U);
static_assert(sizeof(SubresourceFootprint) == 20U);
static_assert(sizeof(PlacedSubresourceFootprint) == 32U);
static_assert(sizeof(TextureCopyLocation) == 48U);
static_assert(sizeof(Box) == 24U);

inline bool hr_failed(HRESULT hr) {
    return hr < 0L;
}

inline bool hr_ok(HRESULT hr) {
    return hr >= 0L;
}

template <typename Fn> inline Fn vtbl_fn(const ComObject* obj, std::size_t slot) {
    const void* entry = obj->vtbl[slot];
    Fn fn = nullptr;
    std::memcpy(static_cast<void*>(&fn), static_cast<const void*>(&entry), sizeof(fn));
    return fn;
}

inline ULONG com_release(ComObject*& obj) {
    if (obj == nullptr || obj->vtbl == nullptr) {
        obj = nullptr;
        return 0UL;
    }
    using ReleaseFn = ULONG(WINAPI*)(ComObject*);
    const ULONG refs = vtbl_fn<ReleaseFn>(obj, kSlotRelease)(obj);
    obj = nullptr;
    return refs;
}

inline HRESULT com_query_interface(const ComObject* obj, const Guid& iid, ComObject*& out) {
    out = nullptr;
    if (obj == nullptr || obj->vtbl == nullptr) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using QiFn = HRESULT(WINAPI*)(const ComObject*, const Guid*, void**);
    const HRESULT hr = vtbl_fn<QiFn>(obj, kSlotQueryInterface)(obj, &iid, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline const void* blob_data(const ComObject* blob) {
    if (blob == nullptr || blob->vtbl == nullptr) {
        return nullptr;
    }
    using PtrFn = void*(WINAPI*)(const ComObject*);
    return vtbl_fn<PtrFn>(blob, kSlotBlobGetBufferPointer)(blob);
}

inline std::size_t blob_size(const ComObject* blob) {
    if (blob == nullptr || blob->vtbl == nullptr) {
        return 0U;
    }
    using SizeFn = std::size_t(WINAPI*)(const ComObject*);
    return vtbl_fn<SizeFn>(blob, kSlotBlobGetBufferSize)(blob);
}

inline ResourceDesc resource_get_desc(const ComObject* resource) {
    ResourceDesc out{};
    if (resource != nullptr && resource->vtbl != nullptr) {
        using GetDescFn = ResourceDesc*(WINAPI*)(const ComObject*, ResourceDesc*);
        static_cast<void>(vtbl_fn<GetDescFn>(resource, kSlotResourceGetDesc)(resource, &out));
    }
    return out;
}

inline CpuDescriptorHandle heap_cpu_start(const ComObject* heap) {
    CpuDescriptorHandle out{};
    if (heap != nullptr && heap->vtbl != nullptr) {
        using CpuStartFn = CpuDescriptorHandle*(WINAPI*)(const ComObject*, CpuDescriptorHandle*);
        static_cast<void>(vtbl_fn<CpuStartFn>(heap, kSlotHeapGetCpuStart)(heap, &out));
    }
    return out;
}

inline GpuDescriptorHandle heap_gpu_start(const ComObject* heap) {
    GpuDescriptorHandle out{};
    if (heap != nullptr && heap->vtbl != nullptr) {
        using GpuStartFn = GpuDescriptorHandle*(WINAPI*)(const ComObject*, GpuDescriptorHandle*);
        static_cast<void>(vtbl_fn<GpuStartFn>(heap, kSlotHeapGetGpuStart)(heap, &out));
    }
    return out;
}

inline HRESULT queue_get_timestamp_frequency(const ComObject* queue, std::uint64_t* out_freq) {
    if (queue == nullptr || queue->vtbl == nullptr || out_freq == nullptr) {
        return E_POINTER;
    }
    using FreqFn = HRESULT(WINAPI*)(const ComObject*, std::uint64_t*);
    return vtbl_fn<FreqFn>(queue, kSlotQueueGetTimestampFrequency)(queue, out_freq);
}

inline HRESULT device_get_removed_reason(const ComObject* device) {
    if (device == nullptr || device->vtbl == nullptr) {
        return E_POINTER;
    }
    using ReasonFn = HRESULT(WINAPI*)(const ComObject*);
    return vtbl_fn<ReasonFn>(device, kSlotDeviceGetDeviceRemovedReason)(device);
}

inline void device_create_sampler(const ComObject* device, const SamplerDesc* desc, CpuDescriptorHandle dest) {
    if (device == nullptr || device->vtbl == nullptr || desc == nullptr) {
        return;
    }
    using CreateSamplerFn = void(WINAPI*)(const ComObject*, const SamplerDesc*, CpuDescriptorHandle);
    vtbl_fn<CreateSamplerFn>(device, kSlotDeviceCreateSampler)(device, desc, dest);
}

inline HRESULT device_create_fence(const ComObject* device, std::uint64_t initial_value, std::uint32_t flags,
                                   ComObject*& out) {
    out = nullptr;
    if (device == nullptr || device->vtbl == nullptr) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using CreateFenceFn = HRESULT(WINAPI*)(const ComObject*, std::uint64_t, std::uint32_t, const Guid*, void**);
    const HRESULT hr =
        vtbl_fn<CreateFenceFn>(device, kSlotDeviceCreateFence)(device, initial_value, flags, &kIidId3d12Fence, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline HRESULT queue_signal(const ComObject* queue, const ComObject* fence, std::uint64_t value) {
    if (queue == nullptr || queue->vtbl == nullptr || fence == nullptr) {
        return E_POINTER;
    }
    using SignalFn = HRESULT(WINAPI*)(const ComObject*, const ComObject*, std::uint64_t);
    return vtbl_fn<SignalFn>(queue, kSlotQueueSignal)(queue, fence, value);
}

inline std::uint64_t fence_get_completed_value(const ComObject* fence) {
    if (fence == nullptr || fence->vtbl == nullptr) {
        return 0ULL;
    }
    using ValFn = std::uint64_t(WINAPI*)(const ComObject*);
    return vtbl_fn<ValFn>(fence, kSlotFenceGetCompletedValue)(fence);
}

inline HRESULT fence_set_event(const ComObject* fence, std::uint64_t value, HANDLE event_handle) {
    if (fence == nullptr || fence->vtbl == nullptr) {
        return E_POINTER;
    }
    using SetEvtFn = HRESULT(WINAPI*)(const ComObject*, std::uint64_t, HANDLE);
    return vtbl_fn<SetEvtFn>(fence, kSlotFenceSetEventOnCompletion)(fence, value, event_handle);
}

inline HRESULT device_create_root_signature(const ComObject* device, std::uint32_t node_mask, const void* blob,
                                            std::size_t blob_bytes, ComObject*& out) {
    out = nullptr;
    if (device == nullptr || device->vtbl == nullptr || blob == nullptr || blob_bytes == 0U) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using CreateRsFn = HRESULT(WINAPI*)(const ComObject*, std::uint32_t, const void*, std::size_t, const Guid*, void**);
    const HRESULT hr = vtbl_fn<CreateRsFn>(device, kSlotDeviceCreateRootSignature)(device, node_mask, blob, blob_bytes,
                                                                                   &kIidId3d12RootSignature, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline HRESULT device_create_compute_pso(const ComObject* device, const ComputePipelineStateDesc* desc,
                                         ComObject*& out) {
    out = nullptr;
    if (device == nullptr || device->vtbl == nullptr || desc == nullptr) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using CreatePsoFn = HRESULT(WINAPI*)(const ComObject*, const ComputePipelineStateDesc*, const Guid*, void**);
    const HRESULT hr =
        vtbl_fn<CreatePsoFn>(device, kSlotDeviceCreateComputePso)(device, desc, &kIidId3d12PipelineState, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline void cmd_set_compute_root_signature(const ComObject* cmd, const ComObject* root_sig) {
    if (cmd == nullptr || cmd->vtbl == nullptr || root_sig == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, const ComObject*);
    vtbl_fn<Fn>(cmd, kSlotCmdSetComputeRootSignature)(cmd, root_sig);
}

inline void cmd_set_pipeline_state(const ComObject* cmd, const ComObject* pso) {
    if (cmd == nullptr || cmd->vtbl == nullptr || pso == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, const ComObject*);
    vtbl_fn<Fn>(cmd, kSlotCmdSetPipelineState)(cmd, pso);
}

inline void cmd_set_compute_root_cbv(const ComObject* cmd, std::uint32_t root_index, std::uint64_t gpu_va) {
    if (cmd == nullptr || cmd->vtbl == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, std::uint32_t, std::uint64_t);
    vtbl_fn<Fn>(cmd, kSlotCmdSetComputeRootCbv)(cmd, root_index, gpu_va);
}

inline void cmd_set_compute_root_desc_table(const ComObject* cmd, std::uint32_t root_index, GpuDescriptorHandle base) {
    if (cmd == nullptr || cmd->vtbl == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, std::uint32_t, GpuDescriptorHandle);
    vtbl_fn<Fn>(cmd, kSlotCmdSetComputeRootDescTable)(cmd, root_index, base);
}

struct DispatchGrid {
    std::uint32_t x = 1U;
    std::uint32_t y = 1U;
    std::uint32_t z = 1U;
};

inline void cmd_dispatch(const ComObject* cmd, const DispatchGrid& grid) {
    if (cmd == nullptr || cmd->vtbl == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, std::uint32_t, std::uint32_t, std::uint32_t);
    vtbl_fn<Fn>(cmd, kSlotCmdDispatch)(cmd, grid.x, grid.y, grid.z);
}

inline void cmd_resource_barrier(const ComObject* cmd, std::uint32_t count, const ResourceBarrier* barriers) {
    if (cmd == nullptr || cmd->vtbl == nullptr || barriers == nullptr || count == 0U) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, std::uint32_t, const ResourceBarrier*);
    vtbl_fn<Fn>(cmd, kSlotCmdResourceBarrier)(cmd, count, barriers);
}

inline HRESULT device_create_command_allocator(const ComObject* device, std::uint32_t type, ComObject*& out) {
    out = nullptr;
    if (device == nullptr || device->vtbl == nullptr) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using Fn = HRESULT(WINAPI*)(const ComObject*, std::uint32_t, const Guid*, void**);
    const HRESULT hr = vtbl_fn<Fn>(device, kSlotDeviceCreateCommandAllocator)(device, type,
                                                                              &kIidId3d12CommandAllocator, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline HRESULT device_create_command_list(const ComObject* device, std::uint32_t type, const ComObject* allocator,
                                          ComObject*& out) {
    out = nullptr;
    if (device == nullptr || device->vtbl == nullptr || allocator == nullptr) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using Fn = HRESULT(WINAPI*)(const ComObject*, std::uint32_t, std::uint32_t, const ComObject*, const ComObject*,
                                const Guid*, void**);
    const HRESULT hr = vtbl_fn<Fn>(device, kSlotDeviceCreateCommandList)(device, 0U, type, allocator, nullptr,
                                                                         &kIidId3d12GraphicsCommandList, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline HRESULT device_create_descriptor_heap(const ComObject* device, const DescriptorHeapDesc* desc, ComObject*& out) {
    out = nullptr;
    if (device == nullptr || device->vtbl == nullptr || desc == nullptr) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using Fn = HRESULT(WINAPI*)(const ComObject*, const DescriptorHeapDesc*, const Guid*, void**);
    const HRESULT hr =
        vtbl_fn<Fn>(device, kSlotDeviceCreateDescriptorHeap)(device, desc, &kIidId3d12DescriptorHeap, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline std::uint32_t device_get_desc_inc_size(const ComObject* device, std::uint32_t heap_type) {
    if (device == nullptr || device->vtbl == nullptr) {
        return 0U;
    }
    using Fn = std::uint32_t(WINAPI*)(const ComObject*, std::uint32_t);
    return vtbl_fn<Fn>(device, kSlotDeviceGetDescIncSize)(device, heap_type);
}

inline void device_create_srv(const ComObject* device, const ComObject* resource, const ShaderResourceViewDesc* desc,
                              CpuDescriptorHandle dest) {
    if (device == nullptr || device->vtbl == nullptr || resource == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, const ComObject*, const ShaderResourceViewDesc*, CpuDescriptorHandle);
    vtbl_fn<Fn>(device, kSlotDeviceCreateSrv)(device, resource, desc, dest);
}

inline void device_create_uav(const ComObject* device, const ComObject* resource, const UnorderedAccessViewDesc* desc,
                              CpuDescriptorHandle dest) {
    if (device == nullptr || device->vtbl == nullptr || resource == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, const ComObject*, const ComObject*, const UnorderedAccessViewDesc*,
                             CpuDescriptorHandle);
    vtbl_fn<Fn>(device, kSlotDeviceCreateUav)(device, resource, nullptr, desc, dest);
}

inline HRESULT device_create_committed_resource(const ComObject* device, const CommittedResourceRequest& req,
                                                ComObject*& out) {
    out = nullptr;
    if (device == nullptr || device->vtbl == nullptr) {
        return E_POINTER;
    }
    void* raw = nullptr;
    using Fn = HRESULT(WINAPI*)(const ComObject*, const HeapProperties*, std::uint32_t, const ResourceDesc*,
                                std::uint32_t, const void*, const Guid*, void**);
    const HRESULT hr = vtbl_fn<Fn>(device, kSlotDeviceCreateCommittedResource)(
        device, &req.heap_props, req.heap_flags, &req.desc, req.initial_state, nullptr, &kIidId3d12Resource, &raw);
    if (hr_ok(hr)) {
        out = static_cast<ComObject*>(raw);
    }
    return hr;
}

inline void device_get_copyable_footprints(const ComObject* device, const ResourceDesc* desc,
                                           PlacedSubresourceFootprint* out_fp, std::uint64_t* out_total_bytes) {
    if (device == nullptr || device->vtbl == nullptr || desc == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, const ResourceDesc*, std::uint32_t, std::uint32_t, std::uint64_t,
                             PlacedSubresourceFootprint*, std::uint32_t*, std::uint64_t*, std::uint64_t*);
    vtbl_fn<Fn>(device, kSlotDeviceGetCopyableFootprints)(device, desc, 0U, 1U, 0ULL, out_fp, nullptr, nullptr,
                                                          out_total_bytes);
}

inline HRESULT resource_map(const ComObject* resource, const Range* read_range, void** out_ptr) {
    if (out_ptr != nullptr) {
        *out_ptr = nullptr;
    }
    if (resource == nullptr || resource->vtbl == nullptr || out_ptr == nullptr) {
        return E_POINTER;
    }
    using Fn = HRESULT(WINAPI*)(const ComObject*, std::uint32_t, const Range*, void**);
    return vtbl_fn<Fn>(resource, kSlotResourceMap)(resource, 0U, read_range, out_ptr);
}

inline void resource_unmap(const ComObject* resource, const Range* written_range) {
    if (resource == nullptr || resource->vtbl == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, std::uint32_t, const Range*);
    vtbl_fn<Fn>(resource, kSlotResourceUnmap)(resource, 0U, written_range);
}

inline std::uint64_t resource_get_gpu_va(const ComObject* resource) {
    if (resource == nullptr || resource->vtbl == nullptr) {
        return 0ULL;
    }
    using Fn = std::uint64_t(WINAPI*)(const ComObject*);
    return vtbl_fn<Fn>(resource, kSlotResourceGetGpuVirtualAddress)(resource);
}

inline HRESULT allocator_reset(const ComObject* allocator) {
    if (allocator == nullptr || allocator->vtbl == nullptr) {
        return E_POINTER;
    }
    using Fn = HRESULT(WINAPI*)(const ComObject*);
    return vtbl_fn<Fn>(allocator, kSlotAllocatorReset)(allocator);
}

inline HRESULT cmd_close(const ComObject* cmd) {
    if (cmd == nullptr || cmd->vtbl == nullptr) {
        return E_POINTER;
    }
    using Fn = HRESULT(WINAPI*)(const ComObject*);
    return vtbl_fn<Fn>(cmd, kSlotCmdClose)(cmd);
}

inline HRESULT cmd_reset(const ComObject* cmd, const ComObject* allocator) {
    if (cmd == nullptr || cmd->vtbl == nullptr || allocator == nullptr) {
        return E_POINTER;
    }
    using Fn = HRESULT(WINAPI*)(const ComObject*, const ComObject*, const ComObject*);
    return vtbl_fn<Fn>(cmd, kSlotCmdReset)(cmd, allocator, nullptr);
}

inline void cmd_set_descriptor_heaps(const ComObject* cmd, std::uint32_t count, const ComObject* const* heaps) {
    if (cmd == nullptr || cmd->vtbl == nullptr || heaps == nullptr || count == 0U) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, std::uint32_t, const ComObject* const*);
    vtbl_fn<Fn>(cmd, kSlotCmdSetDescriptorHeaps)(cmd, count, heaps);
}

inline void cmd_copy_resource(const ComObject* cmd, const ComObject* dst, const ComObject* src) {
    if (cmd == nullptr || cmd->vtbl == nullptr || dst == nullptr || src == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, const ComObject*, const ComObject*);
    vtbl_fn<Fn>(cmd, kSlotCmdCopyResource)(cmd, dst, src);
}

inline void cmd_copy_texture_region(const ComObject* cmd, const CopyTextureRegionArgs& args) {
    if (cmd == nullptr || cmd->vtbl == nullptr || args.dst == nullptr || args.src == nullptr) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, const TextureCopyLocation*, std::uint32_t, std::uint32_t, std::uint32_t,
                             const TextureCopyLocation*, const Box*);
    vtbl_fn<Fn>(cmd, kSlotCmdCopyTextureRegion)(cmd, args.dst, args.dst_x, args.dst_y, 0U, args.src, args.src_box);
}

inline void queue_execute_command_lists(const ComObject* queue, std::uint32_t count, const ComObject* const* lists) {
    if (queue == nullptr || queue->vtbl == nullptr || lists == nullptr || count == 0U) {
        return;
    }
    using Fn = void(WINAPI*)(const ComObject*, std::uint32_t, const ComObject* const*);
    vtbl_fn<Fn>(queue, kSlotQueueExecuteCommandLists)(queue, count, lists);
}

inline bool is_device_lost(HRESULT hr) {
    return hr == kDxgiErrorDeviceRemoved || hr == kDxgiErrorDeviceReset;
}

bool abi_layout_verified();

} // namespace tgwv2::d3d12

#endif
