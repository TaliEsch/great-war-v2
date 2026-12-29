// Clean-room DX12 compute shader (cs_5_0) generating camera/object motion vectors,
// reactive masks, and transparency/composition masks for shared temporal upscaling
// (AMD FSR SDK 2.4 / NVIDIA DLSS).
//
// Engine depth convention (build 17044257):
//   - Linear scene depth buffer (R32_FLOAT) stores -viewZ / far_z in [0, 1].
//   - Output motion vectors are unjittered UV deltas (prevUV - unjitteredCurrUV);
//     host supplies motionVectorScale = (renderW, renderH).
//   - Reactive mask is strictly clamped <= kReactiveMax (0.90f) per upscaler guidelines.

cbuffer MotionVectorCB : register(b0) {
    row_major float4x4 g_inv_view_proj_curr; // Unjittered inverse(View * Proj) for current frame
    row_major float4x4 g_view_proj_prev;     // Unjittered (View * Proj) from previous frame
    float4 g_viewport_size;                  // xy = (renderW, renderH), zw = (1/renderW, 1/renderH)
    float4 g_jitter_uv;                      // xy = currJitterUV, zw = prevJitterUV
    float4 g_near_far_params;                // x = nearZ, y = farZ, z = particleThresh, w = depthScale
};

Texture2D<float> g_linear_depth : register(t0);
Texture2D<float4> g_pre_particle_hdr : register(t1);
Texture2D<float4> g_post_particle_hdr : register(t2);
Texture2D<float2> g_obj_velocity_opt : register(t3);
Texture2D<uint> g_obj_velocity_mask : register(t4);

RWTexture2D<float2> g_out_motion_vec : register(u0);
RWTexture2D<float> g_out_reactive_mask : register(u1);
RWTexture2D<float> g_out_trans_comp : register(u2);

static const float kMinClipW = 1e-5f;
static const float kLumaFloor = 0.08f;
static const float kReactiveScale = 2.5f;
static const float kReactiveMax = 0.90f;
static const float kReflectiveTransComp = 0.75f;
static const float kReactiveTransWeight = 0.50f;
static const float kSkyDepthThreshold = 0.9999f;

float calc_luma(float3 c) {
    return dot(max(c, 0.0f), float3(0.2126f, 0.7152f, 0.0722f));
}

float linear_depth_to_ndc_z(float lin_depth, float near_p, float far_p) {
    float view_z = -lin_depth * far_p;
    return saturate((far_p / (far_p - near_p)) * (1.0f + near_p / min(view_z, -near_p)));
}

float eval_reactive_mask(float3 pre_col, float3 post_col, float thresh) {
    float pre_luma = calc_luma(pre_col);
    float post_luma = calc_luma(post_col);
    float delta = abs(post_luma - pre_luma) / max(pre_luma + kLumaFloor, kLumaFloor);
    return clamp((delta - thresh) * kReactiveScale, 0.0f, kReactiveMax);
}

[numthreads(8, 8, 1)]
void cs_main(uint3 dtid : SV_DispatchThreadID) {
    uint2 px = dtid.xy;
    if (px.x >= (uint)g_viewport_size.x || px.y >= (uint)g_viewport_size.y) {
        return;
    }

    float2 uv_curr = (float2(px) + 0.5f) * g_viewport_size.zw;
    uint flags = g_obj_velocity_mask.Load(int3(px, 0));
    float2 mv_uv = float2(0.0f, 0.0f);
    bool disoccluded = false;

    if ((flags & 1u) != 0u) {
        mv_uv = g_obj_velocity_opt.Load(int3(px, 0));
    } else {
        float lin_depth = saturate(g_linear_depth.Load(int3(px, 0)) * g_near_far_params.w);
        float near_p = max(g_near_far_params.x, 0.01f);
        float far_p = max(g_near_far_params.y, near_p + 1.0f);
        float ndc_z = (lin_depth >= kSkyDepthThreshold) ? 1.0f : linear_depth_to_ndc_z(lin_depth, near_p, far_p);

        float2 unjittered_uv = uv_curr - g_jitter_uv.xy;
        float2 ndc_xy = float2(unjittered_uv.x * 2.0f - 1.0f, 1.0f - unjittered_uv.y * 2.0f);

        float4 world_h = mul(float4(ndc_xy, ndc_z, 1.0f), g_inv_view_proj_curr);
        if (abs(world_h.w) > kMinClipW) {
            float3 world_pos = world_h.xyz / world_h.w;
            float4 prev_clip = mul(float4(world_pos, 1.0f), g_view_proj_prev);
            if (prev_clip.w > kMinClipW) {
                float2 prev_ndc = prev_clip.xy / prev_clip.w;
                float2 uv_prev = float2(prev_ndc.x * 0.5f + 0.5f, 0.5f - prev_ndc.y * 0.5f);
                mv_uv = uv_prev - unjittered_uv;
            } else {
                disoccluded = true;
            }
        } else {
            disoccluded = true;
        }
    }

    float3 pre_col = g_pre_particle_hdr.Load(int3(px, 0)).rgb;
    float3 post_col = g_post_particle_hdr.Load(int3(px, 0)).rgb;
    float reactive = eval_reactive_mask(pre_col, post_col, g_near_far_params.z);
    if (disoccluded) {
        reactive = kReactiveMax;
    }

    float trans_comp = ((flags & 2u) != 0u) ? kReflectiveTransComp : saturate(reactive * kReactiveTransWeight);

    g_out_motion_vec[px] = mv_uv;
    g_out_reactive_mask[px] = reactive;
    g_out_trans_comp[px] = trans_comp;
}
