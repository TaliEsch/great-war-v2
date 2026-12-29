// Clean-room authored HLSL (ps_5_0) 16-tap rotated Vogel-disk PCF + 8-step
// Sun-Aligned Screen-Space Contact Shadows replacement for the DX12 LPP shadow-mask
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
    float4 g_pd_pad0[4];
    float4 g_view0;
    float4 g_view1;
    float4 g_view2;
    float4 g_view3;
    float4 g_pd_pad8[16];
    float4 g_proj_tex0;
    float4 g_proj_tex1;
    float4 g_proj_tex2;
    float4 g_proj_tex3;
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
// Contact-shadow parameters scaled in GlyphX world units relative to world_per_px
// (terrain cell = 40 world units, stock shadow dist_scale floor = 5.0 world units,
// play camera world_per_px typically 3..12 world units/pixel).
static const float kContactMarchPx = 18.0f;
static const float kContactMarchMinW = 4.0f;
static const float kContactMarchMaxW = 240.0f;
static const float kContactStartBiasPx = 0.55f;
static const float kContactStartBiasMinW = 0.40f;
static const float kContactThicknessRatio = 0.35f;
static const float kContactThicknessMinW = 4.0f;
static const float kContactDepthBiasPx = 0.30f;
static const float kContactDepthBiasStep = 0.04f;
static const float kContactDepthBiasMinW = 0.25f;
static const float kContactRampRatio = 0.15f;
static const float kContactRampMinW = 0.50f;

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

float eval_contact_shadow(float3 pos_v, float3 n_v, float3 to_sun_v, float n_dot_l, float world_per_px, float jitter) {
    if (n_dot_l <= 0.03f) {
        return 1.0f;
    }
    float far_z = max(g_near_far.y, 1.0f);
    float march_len = clamp(world_per_px * kContactMarchPx, kContactMarchMinW, kContactMarchMaxW);
    float step_len = march_len * (1.0f / 8.0f);
    float thickness = max(kContactThicknessMinW, march_len * kContactThicknessRatio);
    float start_bias = max(kContactStartBiasMinW, world_per_px * kContactStartBiasPx);
    float hit_ramp = max(kContactRampMinW, thickness * kContactRampRatio);

    float3 origin_v = pos_v + n_v * start_bias;
    float max_occ = 0.0f;

    [unroll]
    for (int s = 0; s < 8; ++s) {
        float t = (float(s) + 0.35f + 0.5f * jitter) * step_len;
        float3 sample_v = origin_v + to_sun_v * t;
        float4 sv4 = float4(sample_v, 1.0f);
        float proj_w = dot(sv4, g_proj_tex3);
        if (proj_w > 1e-5f) {
            float2 suv = float2(dot(sv4, g_proj_tex0), dot(sv4, g_proj_tex1)) / proj_w;
            if (suv.x > 0.002f && suv.x < 0.998f && suv.y > 0.002f && suv.y < 0.998f) {
                float scene_d = g_depth_tex.SampleLevel(g_point_clamp, suv, 0.0f).x;
                if (scene_d > 1e-5f && scene_d < 0.9999f) {
                    // Right-handed view space: z_view = -far_z * d (more negative = farther).
                    // An occluder in front of the ray has scene_z_v > sample_v.z.
                    float scene_z_v = -far_z * scene_d;
                    float delta_z = scene_z_v - sample_v.z;
                    float depth_bias =
                        max(kContactDepthBiasMinW, t * kContactDepthBiasStep + world_per_px * kContactDepthBiasPx);
                    if (delta_z > depth_bias && delta_z < thickness) {
                        float edge_x = min(suv.x, 1.0f - suv.x);
                        float edge_y = min(suv.y, 1.0f - suv.y);
                        float edge_fade = saturate(min(edge_x, edge_y) * 20.0f);
                        float dist_fade = saturate(1.0f - (t / max(march_len, 1e-4f)));
                        float hit = smoothstep(depth_bias, depth_bias + hit_ramp, delta_z) *
                                    (1.0f - smoothstep(thickness * 0.65f, thickness, delta_z));
                        max_occ = max(max_occ, hit * edge_fade * (0.45f + 0.55f * dist_fade));
                    }
                }
            }
        }
    }

    float grazing_fade = smoothstep(0.03f, 0.18f, n_dot_l);
    return saturate(1.0f - max_occ * grazing_fade * 0.85f);
}

float4 ps_main(PsInput input) : SV_TARGET0 {
    // Compute screen-space derivatives unconditionally before any dynamic early-out.
    float3 ray_dx = ddx(input.view_ray);

    float d0 = g_depth_tex.SampleLevel(g_point_clamp, input.uv, 0.0f).x;
    if (d0 <= 1e-5f || d0 >= 0.9999f) {
        return float4(1.0f, 1.0f, 1.0f, 1.0f);
    }

    float3 pos_v = input.view_ray * d0;
    float3 pos_w = input.world_ray * d0 + g_eye_pos.xyz;

    float3 raw_n = g_normal_tex.SampleLevel(g_point_clamp, input.uv, 0.0f).xyz * 2.0f - 1.0f;
    float n_len2 = dot(raw_n, raw_n);
    float3 n_v = (n_len2 > 1e-4f) ? (raw_n * rsqrt(n_len2)) : float3(0.0f, 0.0f, 1.0f);
    float3 nw_raw = float3(dot(n_v, g_view_inv0.xyz), dot(n_v, g_view_inv1.xyz), dot(n_v, g_view_inv2.xyz));
    float nw_len2 = dot(nw_raw, nw_raw);
    float3 n_w = (nw_len2 > 1e-4f) ? (nw_raw * rsqrt(nw_len2)) : float3(0.0f, 0.0f, 1.0f);

    // Build 17044257 g_Light0Vec points toward the sun (verified by dp3_sat(N, cb0[3]) across
    // forward stock shaders); normalize into a single upward to_sun_w (z >= 0) used consistently
    // for both +to_sun_w.xy PCF bias and +to_sun_v contact-shadow marching/gating.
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

    float contact_vis = 1.0f;
    float n_dot_l = dot(n_w, to_sun_w);
    if (pcf_vis > 0.02f && n_dot_l > 0.03f) {
        float3 lv_raw = float3(dot(to_sun_w, g_view0.xyz), dot(to_sun_w, g_view1.xyz), dot(to_sun_w, g_view2.xyz));
        float lv_len2 = dot(lv_raw, lv_raw);
        if (lv_len2 > 1e-4f) {
            float3 to_sun_v = lv_raw * rsqrt(lv_len2);
            float far_z = max(g_near_far.y, 1.0f);
            float world_per_px = max(length(ray_dx) * d0, far_z * 1e-6f);
            float jitter = interleaved_gradient_noise(input.position.xy + float2(29.0f, 13.0f));
            contact_vis = eval_contact_shadow(pos_v, n_v, to_sun_v, n_dot_l, world_per_px, jitter);
        }
    }

    float direct_vis = min(pcf_vis, contact_vis);
    float shadow_floor = saturate(g_fade_time_bias.w);
    float out_vis = lerp(shadow_floor, 1.0f, direct_vis);
    return float4(out_vis, out_vis, out_vis, out_vis);
}
