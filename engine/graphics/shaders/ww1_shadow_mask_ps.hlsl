// Clean-room authored HLSL (ps_5_0) 16-tap rotated Vogel-disk PCF replacement for the DX12 LPP shadow-mask
// pass (SCENE_SHADOW_MASK_LOD_0 / LPP_SCENE_SHADOW_MASKING_LOD_0).
// Matches exact stock root signature slots (t3, t5, t6, s3, b0, b4) and input/output
// semantics (SV_POSITION, TEXCOORD0 view_ray, TEXCOORD1 world_ray, TEXCOORD2 uv -> SV_TARGET0).
// Attenuates direct sunlight only before blending with the map's ambient shadow floor.

cbuffer PerFrameCB : register(b0) {
    float4 g_pf_pad0[3];
    float4 g_light0_vec;
    float4 g_pf_pad4[35];
    float4 g_world_to_shadow0;
    float4 g_world_to_shadow1;
    float4 g_world_to_shadow2;
    float4 g_world_to_shadow3;
    float4 g_pf_pad43[8];
    float4 g_shadowmap_inv_res;
    float4 g_near_far;
    float4 g_fade_time_bias;
};

cbuffer PerDrawCB : register(b4) {
    float4 g_pd_pad0[28];
    float4 g_view_inv0;
    float4 g_view_inv1;
    float4 g_view_inv2;
    float4 g_view_inv3;
    float4 g_pd_pad32[4];
    float4 g_eye_pos;
};

Texture2D<float4> g_shadowmap_tex : register(t3);
Texture2D<float4> g_normal_tex : register(t5);
Texture2D<float4> g_depth_tex : register(t6);

SamplerState g_point_clamp : register(s3);

struct PsInput {
    float4 position : SV_POSITION;
    float3 view_ray : TEXCOORD0;
    float3 world_ray : TEXCOORD1;
    float2 uv : TEXCOORD2;
};

static const float kTwoPi = 6.28318531f;
static const float kGoldenAngle = 2.39996323f;

float interleaved_gradient_noise(float2 pixel_pos) {
    return frac(52.9829189f * frac(dot(pixel_pos, float2(0.06711056f, 0.00583715f))));
}

float2 vogel_disk_offset(int tap_idx, int tap_count, float rot_angle) {
    float r = sqrt((float(tap_idx) + 0.5f) / float(tap_count));
    float theta = float(tap_idx) * kGoldenAngle + rot_angle;
    return float2(cos(theta), sin(theta)) * r;
}

float eval_vogel_pcf_shadow(float3 pos_w, float3 n_w, float3 to_sun_w, float dist_scale, float rot_angle) {
    // Slope- and distance-scaled up-sun world-space bias along +to_sun_w.xy (build 17044257
    // g_Light0Vec points toward the sun, z > 0, verified against forward dp3_sat N*L shaders)
    // to prevent self-shadowing acne under standard-Z (sm_depth >= sm_z) with a 2.25-texel PCF disk.
    float n_dot_l = clamp(dot(n_w, to_sun_w), -1.0f, 1.0f);
    float slope_factor = 1.0f - n_dot_l * n_dot_l;
    float up_weight = 0.5f * cos(n_w.z * 3.14159265f + 3.14159265f) + 0.5f;
    float3 biased_w = pos_w;
    biased_w.xy += to_sun_w.xy * (slope_factor * dist_scale * up_weight * 0.35f);

    float4 pw4 = float4(biased_w, 1.0f);
    float sm_w = dot(pw4, g_world_to_shadow3);
    if (abs(sm_w) < 1e-6f) {
        return 1.0f;
    }
    float inv_w = 1.0f / sm_w;
    float2 sm_uv = float2(dot(pw4, g_world_to_shadow0), dot(pw4, g_world_to_shadow1)) * inv_w;
    float sm_z = saturate(dot(pw4, g_world_to_shadow2) * inv_w);

    if (sm_uv.x <= 0.001f || sm_uv.x >= 0.999f || sm_uv.y <= 0.001f || sm_uv.y >= 0.999f) {
        return 1.0f;
    }

    float2 filter_radius = max(g_shadowmap_inv_res.xy, float2(1e-5f, 1e-5f)) * 2.25f;
    float lit_sum = 0.0f;
    [unroll]
    for (int i = 0; i < 16; ++i) {
        float2 offset_uv = vogel_disk_offset(i, 16, rot_angle) * filter_radius;
        float sm_depth = g_shadowmap_tex.SampleLevel(g_point_clamp, sm_uv + offset_uv, 0.0f).x;
        lit_sum += (sm_depth >= sm_z) ? 1.0f : 0.0f;
    }
    return lit_sum * (1.0f / 16.0f);
}

float4 ps_main(PsInput input) : SV_TARGET0 {
    float d0 = g_depth_tex.SampleLevel(g_point_clamp, input.uv, 0.0f).x;
    if (d0 <= 1e-5f || d0 >= 0.9999f) {
        return float4(1.0f, 1.0f, 1.0f, 1.0f);
    }

    float3 pos_w = input.world_ray * d0 + g_eye_pos.xyz;

    float3 raw_n = g_normal_tex.SampleLevel(g_point_clamp, input.uv, 0.0f).xyz * 2.0f - 1.0f;
    float n_len2 = dot(raw_n, raw_n);
    float3 n_v = (n_len2 > 1e-4f) ? (raw_n * rsqrt(n_len2)) : float3(0.0f, 0.0f, 1.0f);
    float3 nw_raw = float3(dot(n_v, g_view_inv0.xyz), dot(n_v, g_view_inv1.xyz), dot(n_v, g_view_inv2.xyz));
    float nw_len2 = dot(nw_raw, nw_raw);
    float3 n_w = (nw_len2 > 1e-4f) ? (nw_raw * rsqrt(nw_len2)) : float3(0.0f, 0.0f, 1.0f);

    // Use the upward light direction for the PCF slope bias.
    float3 raw_light_w = g_light0_vec.xyz;
    float lw_len2 = dot(raw_light_w, raw_light_w);
    if (lw_len2 < 1e-4f) {
        return float4(1.0f, 1.0f, 1.0f, 1.0f);
    }
    raw_light_w *= rsqrt(lw_len2);
    float3 to_sun_w = (raw_light_w.z >= 0.0f) ? raw_light_w : -raw_light_w;

    // Distance-based bias scale matching stock shadow-mask behavior.
    float3 to_eye = g_eye_pos.xyz - pos_w;
    float inv_eye_dist = rsqrt(max(dot(to_eye, to_eye), 1e-4f));
    float view_slope = max(1.0f - to_eye.z * inv_eye_dist, 0.0f);
    float raw_bias_term = max(abs(d0 * input.world_ray.z) * 3.0f * view_slope + view_slope * 6.0f, 1e-4f);
    float dist_scale = exp2(log2(raw_bias_term) * 0.875f) * 0.0095f + 5.0f;

    float noise = interleaved_gradient_noise(input.position.xy);
    float pcf_vis = eval_vogel_pcf_shadow(pos_w, n_w, to_sun_w, dist_scale, noise * kTwoPi);

    float shadow_floor = saturate(g_fade_time_bias.w);
    float out_vis = lerp(shadow_floor, 1.0f, pcf_vis);
    return float4(out_vis, out_vis, out_vis, out_vis);
}
