#include "graphics/dx12_gpu_timer.hpp"

#include <cstddef>
#include <cstring>

namespace tgwv2::gfx {
namespace {

constexpr std::uint64_t kReadbackBytes = static_cast<std::uint64_t>(kTotalTimestampQueries) * sizeof(std::uint64_t);

bool create_timestamp_heap(const d3d12::ComObject* device, d3d12::ComObject*& out_heap) {
    using CreateQueryHeapFn =
        HRESULT(WINAPI*)(const d3d12::ComObject*, const d3d12::QueryHeapDesc*, const d3d12::Guid*, void**);
    const d3d12::QueryHeapDesc desc{
        .type = d3d12::kQueryHeapTypeTimestamp,
        .count = kTotalTimestampQueries,
        .node_mask = 0U,
    };
    void* raw = nullptr;
    const HRESULT hr = d3d12::vtbl_fn<CreateQueryHeapFn>(device, d3d12::kSlotDeviceCreateQueryHeap)(
        device, &desc, &d3d12::kIidId3d12QueryHeap, &raw);
    if (d3d12::hr_failed(hr) || raw == nullptr) {
        return false;
    }
    out_heap = static_cast<d3d12::ComObject*>(raw);
    return true;
}

bool create_readback_buffer(const d3d12::ComObject* device, d3d12::ComObject*& out_buf) {
    using CreateResourceFn =
        HRESULT(WINAPI*)(const d3d12::ComObject*, const d3d12::HeapProperties*, std::uint32_t,
                         const d3d12::ResourceDesc*, std::uint32_t, const void*, const d3d12::Guid*, void**);
    const d3d12::HeapProperties heap{
        .type = d3d12::kHeapTypeReadback,
        .cpu_page_property = 0U,
        .memory_pool_preference = 0U,
        .creation_node_mask = 1U,
        .visible_node_mask = 1U,
    };
    const d3d12::ResourceDesc desc{
        .dimension = d3d12::kResourceDimensionBuffer,
        .alignment = 0ULL,
        .width = kReadbackBytes,
        .height = 1U,
        .depth_or_array_size = 1U,
        .mip_levels = 1U,
        .format = 0U,
        .sample_desc = {.count = 1U, .quality = 0U},
        .layout = d3d12::kTextureLayoutRowMajor,
        .flags = 0U,
    };
    void* raw = nullptr;
    const HRESULT hr = d3d12::vtbl_fn<CreateResourceFn>(device, d3d12::kSlotDeviceCreateCommittedResource)(
        device, &heap, 0U, &desc, d3d12::kResourceStateCopyDest, nullptr, &d3d12::kIidId3d12Resource, &raw);
    if (d3d12::hr_failed(hr) || raw == nullptr) {
        return false;
    }
    out_buf = static_cast<d3d12::ComObject*>(raw);
    return true;
}

void record_timestamp(const d3d12::ComObject* cmd_list, const d3d12::ComObject* heap, std::uint32_t query_idx) {
    using EndQueryFn = void(WINAPI*)(const d3d12::ComObject*, const d3d12::ComObject*, std::uint32_t, std::uint32_t);
    d3d12::vtbl_fn<EndQueryFn>(cmd_list, d3d12::kSlotCmdEndQuery)(cmd_list, heap, d3d12::kQueryTypeTimestamp,
                                                                  query_idx);
}

} // namespace

bool GpuFrameTimer::init(const d3d12::ComObject* device, const d3d12::ComObject* cmd_queue) {
    release();
    if (device == nullptr || device->vtbl == nullptr || cmd_queue == nullptr || cmd_queue->vtbl == nullptr) {
        return false;
    }
    std::uint64_t freq = 0ULL;
    if (d3d12::hr_failed(d3d12::queue_get_timestamp_frequency(cmd_queue, &freq)) || freq == 0ULL) {
        return false;
    }
    if (!create_timestamp_heap(device, query_heap_) || !create_readback_buffer(device, readback_buf_)) {
        release();
        return false;
    }
    freq_hz_ = freq;
    ready_ = true;
    return true;
}

void GpuFrameTimer::release() {
    static_cast<void>(d3d12::com_release(readback_buf_));
    static_cast<void>(d3d12::com_release(query_heap_));
    freq_hz_ = 0ULL;
    frame_recorded_ = {};
    ready_ = false;
}

void GpuFrameTimer::begin_frame(const d3d12::ComObject* cmd_list, std::uint32_t frame_idx) const {
    if (!ready_ || cmd_list == nullptr || cmd_list->vtbl == nullptr || frame_idx >= kTimerFrames) {
        return;
    }
    record_timestamp(cmd_list, query_heap_, frame_idx * kQueriesPerFrame);
}

void GpuFrameTimer::end_frame(const d3d12::ComObject* cmd_list, std::uint32_t frame_idx) {
    if (!ready_ || cmd_list == nullptr || cmd_list->vtbl == nullptr || frame_idx >= kTimerFrames) {
        return;
    }
    const std::uint32_t base_q = frame_idx * kQueriesPerFrame;
    record_timestamp(cmd_list, query_heap_, base_q + 1U);
    using ResolveFn = void(WINAPI*)(const d3d12::ComObject*, const d3d12::ComObject*, std::uint32_t, std::uint32_t,
                                    std::uint32_t, const d3d12::ComObject*, std::uint64_t);
    const std::uint64_t dst_off = static_cast<std::uint64_t>(base_q) * sizeof(std::uint64_t);
    d3d12::vtbl_fn<ResolveFn>(cmd_list, d3d12::kSlotCmdResolveQueryData)(
        cmd_list, query_heap_, d3d12::kQueryTypeTimestamp, base_q, kQueriesPerFrame, readback_buf_, dst_off);
    frame_recorded_[frame_idx] = true;
}

bool GpuFrameTimer::read_completed_us(std::uint32_t frame_idx, std::uint32_t& out_us) const {
    out_us = 0U;
    if (!ready_ || frame_idx >= kTimerFrames || !frame_recorded_[frame_idx] || freq_hz_ == 0ULL) {
        return false;
    }
    using MapFn = HRESULT(WINAPI*)(const d3d12::ComObject*, std::uint32_t, const d3d12::Range*, const void**);
    using UnmapFn = void(WINAPI*)(const d3d12::ComObject*, std::uint32_t, const d3d12::Range*);
    const std::size_t off = static_cast<std::size_t>(frame_idx * kQueriesPerFrame) * sizeof(std::uint64_t);
    const d3d12::Range read_range{.begin = off, .end = off + (2U * sizeof(std::uint64_t))};
    const void* mapped = nullptr;
    const HRESULT hr =
        d3d12::vtbl_fn<MapFn>(readback_buf_, d3d12::kSlotResourceMap)(readback_buf_, 0U, &read_range, &mapped);
    if (d3d12::hr_failed(hr) || mapped == nullptr) {
        return false;
    }
    std::array<std::uint64_t, 2> stamps{};
    const auto* bytes = static_cast<const unsigned char*>(mapped) + off;
    std::memcpy(stamps.data(), bytes, sizeof(stamps));
    const d3d12::Range empty_write{.begin = 0U, .end = 0U};
    d3d12::vtbl_fn<UnmapFn>(readback_buf_, d3d12::kSlotResourceUnmap)(readback_buf_, 0U, &empty_write);
    if (stamps[1] < stamps[0]) {
        return false;
    }
    const std::uint64_t delta = stamps[1] - stamps[0];
    const std::uint64_t us = (delta * 1000000ULL) / freq_hz_;
    out_us = us > 0xFFFFFFFFULL ? 0xFFFFFFFFU : static_cast<std::uint32_t>(us);
    return true;
}

} // namespace tgwv2::gfx
