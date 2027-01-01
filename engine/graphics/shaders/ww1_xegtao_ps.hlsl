// Clean-room authored HLSL (ps_5_0) Ground-Truth Horizon-Integrated Ambient Occlusion
// (GTAO) replacement for the DX12 LPP SSAO pass (SSAO_LOD_0).
// Matches exact stock root signature slots (t0, t5, t6, s3, s10, b0, b1, b4) and
// input/output semantics (SV_POSITION, TEXCOORD0 uv, TEXCOORD1 view_ray -> SV_TARGET0).
// Uses view-space linear depth + R8G8B8A8_UNORM view-space normals, multi-direction
// interleaved-gradient-rotated horizon integration with thickness attenuation (no dark
// foreground halos), exact Fog-of-War alpha masking, and pairs with the engine's
// downstream 3x3 Gaussian blur pass.
// Daylight contacts also read sun direction, diffuse colour and day/night from b0.

cbuffer PerFrameCB : register(b0) {
    float4 g_pf_pad0[3];
    float4 g_light0_vec;
    float4 g_light0_diff;
    float4 g_pf_pad5[27];
    float4 g_day_night;
    float4 g_pf_pad33;
    float4 g_fow_tex_u;
    float4 g_fow_tex_v;
    float4 g_pf_pad36[16];
    float4 g_near_far;
};

cbuffer SsaoGlobals : register(b1) {
    float g_dummy;
    float g_ao_radius;
    float g_ao_intensity;
    float g_ao_max_occlusion;
};

cbuffer PerDrawCB : register(b4) {
    float4 g_pd_pad0[24];
    float4 g_proj_tex0;
    float4 g_proj_tex1;
    float4 g_proj_tex2;
    float4 g_proj_tex3;
    float4 g_view_inv0;
    float4 g_view_inv1;
    float4 g_view_inv2;
    float4 g_view_inv3;
};

Texture2D<float4> g_fow_tex : register(t0);
Texture2D<float4> g_normal_tex : register(t5);
Texture2D<float4> g_depth_tex : register(t6);

SamplerState g_point_clamp : register(s3);
SamplerState g_linear_clamp : register(s10);

struct PsInput {
    float4 position : SV_POSITION;
    float2 uv : TEXCOORD0;
    float3 view_ray : TEXCOORD1;
};

static const float kPi = 3.14159265f;
static const float kHalfPi = 1.57079633f;

// Interleaved Gradient Noise (Jimenez 2014) in [0, 1) — pairs cleanly with the
// engine's downstream 3x3 blur pass without temporal history buffers.
float interleaved_gradient_noise(float2 pixel_pos) {
    return frac(52.9829189f * frac(dot(pixel_pos, float2(0.06711056f, 0.00583715f))));
}

// Analytical cosine-weighted horizon visibility antiderivative:
// g(h, n) = 0.25 * (-cos(2*h - n) + cos(n) + 2*h*sin(n)).
// For h1 <= 0 <= h2 inside [max(n - pi/2, -pi/2), min(n + pi/2, +pi/2)],
// g(h1, n) + g(h2, n) equals the exact visible hemisphere integral on the slice.
float gtao_arc_integral(float h, float n_angle) {
    return 0.25f * (-cos(2.0f * h - n_angle) + cos(n_angle) + 2.0f * h * sin(n_angle));
}

float eval_horizon_slice(float2 uv, float2 uv_dx, float2 uv_dy, float3 pos_v, float3 ray_v, float3 ray_dx,
                         float3 ray_dy, float3 view_dir, float3 n_v, float phi, float radius_px, float radius_w,
                         float step_jitter) {
    float2 dir_px = float2(cos(phi), sin(phi));
    float3 slice_dir_v = dir_px.x * ray_dx + dir_px.y * ray_dy;
    float3 ortho_raw = slice_dir_v - dot(slice_dir_v, view_dir) * view_dir;
    float ortho_len2 = dot(ortho_raw, ortho_raw);
    if (ortho_len2 < 1e-10f) {
        return 1.0f;
    }
    float3 ortho_t = ortho_raw * rsqrt(ortho_len2);
    float3 plane_axis = normalize(cross(ortho_t, view_dir));

    float3 proj_n = n_v - plane_axis * dot(n_v, plane_axis);
    float proj_n_len2 = dot(proj_n, proj_n);
    if (proj_n_len2 < 1e-6f) {
        return 1.0f;
    }
    float3 proj_n_unit = proj_n * rsqrt(proj_n_len2);
    float cos_n = clamp(dot(proj_n_unit, view_dir), -1.0f, 1.0f);
    float sin_n = clamp(dot(proj_n_unit, ortho_t), -1.0f, 1.0f);
    float n_angle = clamp(atan2(sin_n, max(cos_n, 1e-4f)), -kHalfPi + 0.01f, kHalfPi - 0.01f);

    float h1_max = max(n_angle - kHalfPi, -kHalfPi);
    float h2_max = min(n_angle + kHalfPi, kHalfPi);
    float cos_h1_init = cos(h1_max);
    float cos_h2_init = cos(h2_max);
    float cos_h1 = cos_h1_init;
    float cos_h2 = cos_h2_init;

    float falloff_scale = 1.0f / max(radius_w * 0.65f, 1e-4f);

    [unroll]
    for (int s = 0; s < 4; ++s) {
        float frac_step = (float(s) + 0.25f + 0.5f * step_jitter) * 0.25f;
        float r_px = max(1.25f, frac_step * frac_step * radius_px);
        float2 off_px = dir_px * r_px;

        // Positive slice direction (+T)
        float2 uv_pos = uv + off_px.x * uv_dx + off_px.y * uv_dy;
        if (uv_pos.x > 0.001f && uv_pos.x < 0.999f && uv_pos.y > 0.001f && uv_pos.y < 0.999f) {
            float d_pos = g_depth_tex.SampleLevel(g_point_clamp, uv_pos, 0.0f).x;
            if (d_pos > 1e-5f && d_pos < 0.9999f) {
                float3 p_pos = (ray_v + off_px.x * ray_dx + off_px.y * ray_dy) * d_pos;
                float3 delta = p_pos - pos_v;
                float dist2 = dot(delta, delta);
                if (dist2 > 1e-6f) {
                    float inv_dist = rsqrt(dist2);
                    float dist = dist2 * inv_dist;
                    float horiz_c = dot(delta, view_dir) * inv_dist - 0.02f;
                    float falloff = saturate((radius_w - dist) * falloff_scale);
                    cos_h2 = max(cos_h2, lerp(cos_h2_init, horiz_c, falloff));
                }
            }
        }

        // Negative slice direction (-T)
        float2 uv_neg = uv - off_px.x * uv_dx - off_px.y * uv_dy;
        if (uv_neg.x > 0.001f && uv_neg.x < 0.999f && uv_neg.y > 0.001f && uv_neg.y < 0.999f) {
            float d_neg = g_depth_tex.SampleLevel(g_point_clamp, uv_neg, 0.0f).x;
            if (d_neg > 1e-5f && d_neg < 0.9999f) {
                float3 p_neg = (ray_v - off_px.x * ray_dx - off_px.y * ray_dy) * d_neg;
                float3 delta = p_neg - pos_v;
                float dist2 = dot(delta, delta);
                if (dist2 > 1e-6f) {
                    float inv_dist = rsqrt(dist2);
                    float dist = dist2 * inv_dist;
                    float horiz_c = dot(delta, view_dir) * inv_dist - 0.02f;
                    float falloff = saturate((radius_w - dist) * falloff_scale);
                    cos_h1 = max(cos_h1, lerp(cos_h1_init, horiz_c, falloff));
                }
            }
        }
    }

    float h1 = clamp(-acos(clamp(cos_h1, -1.0f, 1.0f)), h1_max, 0.0f);
    float h2 = clamp(acos(clamp(cos_h2, -1.0f, 1.0f)), 0.0f, h2_max);
    float unoccluded = gtao_arc_integral(h1_max, n_angle) + gtao_arc_integral(h2_max, n_angle);
    float visible = gtao_arc_integral(h1, n_angle) + gtao_arc_integral(h2, n_angle);
    return saturate(visible / max(unoccluded, 1e-4f));
}

float fog_visibility(float3 pos_v) {
    float4 p4 = float4(pos_v, 1.0f);
    float4 pos_w = float4(dot(p4, g_view_inv0), dot(p4, g_view_inv1), dot(p4, g_view_inv2), dot(p4, g_view_inv3));
    float2 fow_uv = float2(dot(g_fow_tex_u, pos_w), dot(g_fow_tex_v, pos_w));
    return saturate(g_fow_tex.SampleLevel(g_linear_clamp, fow_uv, 0.0f).a);
}

// The AO pass has no shadow map. Trace toward the daylight
// source against visible linear depth, never extrapolating an off-screen caster.
// Only the extra contact term fades on steep receivers. A wall can still
// cast onto the road, but a fold cannot stripe an upright canvas panel.
// Forty footprints give each of the 20 taps a two-footprint stride; the
// second lane fills the gaps while the far half reaches beyond wheel rims.
static const float kReachPixels = 40.0f;
// Limit the trace to nine 40-unit terrain cells so zooming out cannot
// turn a nearby contact into a shadow across a distant stretch of road.
static const float kReachLimit = 360.0f;
// Keep at least a tenth of the AO result even under a fully blocking wheel.
static const float kContactStrength = 0.90f;

// Gate the extension on depth steps, tolerating a wall on one side of flat ground.
float receiver_slope(float2 uv, float2 step_uv, float center) {
    float before = g_depth_tex.SampleLevel(g_point_clamp, uv - step_uv, 0.0f).x;
    float after = g_depth_tex.SampleLevel(g_point_clamp, uv + step_uv, 0.0f).x;
    return min(abs(before - center), abs(after - center));
}

float contact_response(float blocker) {
    float clear = saturate(1.0f - blocker);
    // Raising clear to 1.5 lifts weak rail hits above a linear response
    // without the heavier midtone darkening of a square.
    return kContactStrength * (1.0f - clear * sqrt(clear));
}

float contact_hit(float3 point_v, float t, float reach, float footprint, float far_z, out float caster_depth) {
    caster_depth = 0.0f;
    float4 point_h = float4(point_v, 1.0f);
    float w = dot(point_h, g_proj_tex3);
    if (w <= 1e-5f) {
        return 0.0f;
    }
    float2 uv = float2(dot(point_h, g_proj_tex0), dot(point_h, g_proj_tex1)) / w;
    float2 border = min(uv, 1.0f - uv);
    // Fade over the outer 1/32 of each axis (~22 px vertically at 720p):
    // the last ray-length can lose its caster beyond the viewport.
    float edge = saturate(min(border.x, border.y) * 32.0f);
    if (edge <= 0.0f) {
        return 0.0f;
    }
    float depth = g_depth_tex.SampleLevel(g_point_clamp, uv, 0.0f).x;
    if (depth <= 1e-5f || depth >= 0.9999f) {
        return 0.0f;
    }
    // Positive gap = a surface between camera and ray. Reject distant foreground
    // silhouettes as well as near-coplanar self hits. The hit fades toward the ray tip.
    caster_depth = far_z * depth;
    float gap = -caster_depth - point_v.z;
    // Start below one sample of point-depth error; allow another footprint
    // at full reach for shallow rays. Ramp over the normal offset instead
    // of switching on at a hard crossing.
    float bias = footprint * 0.40f + t * 0.025f;
    // Keep a three-footprint minimum on capped rays. At normal reach,
    // fade the last 35% of the 7.6-footprint window to reject foreground
    // silhouettes without cutting a sharp edge through a thin rail.
    float thickness = max(footprint * 3.0f, reach * 0.19f);
    float hit = smoothstep(bias, bias + footprint * 0.65f, gap) *
                (1.0f - smoothstep(thickness * 0.65f, thickness, gap));
    if (hit <= 0.0f) {
        return 0.0f;
    }
    float3 caster_v = point_v * (caster_depth / max(-point_v.z, 1e-5f));
    return hit * edge * fog_visibility(caster_v) * (1.0f - smoothstep(0.45f, 1.0f, t / reach));
}

// One independent 20-tap history. Near single hits keep narrow rails;
// far pairs must be neighbours in this lane, never across the two phases.
float contact_lane(float3 origin, float3 light_v, float footprint, float far_z, float reach, float extension, float phase) {
    float blocker = 0.0f;
    float previous_hit = 0.0f;
    float previous_depth = 0.0f;
    [loop]
    for (int i = 0; i < 20; ++i) {
        float t = (float(i) + phase) * (reach * 0.05f);
        float caster_depth;
        float hit = contact_hit(origin + light_v * t, t, reach, footprint, far_z, caster_depth);
        // Preserve single hits for thin rails on the near half. The extension
        // needs adjacent support within three footprints at a two-footprint stride.
        float single_hit = i < 10 ? hit : 0.0f;
        bool continuous = abs(caster_depth - previous_depth) <= 3.0f * footprint;
        float paired_hit = continuous ? min(hit, previous_hit) * extension : 0.0f;
        blocker = max(blocker, max(single_hit, paired_hit));
        previous_hit = hit;
        previous_depth = caster_depth;
    }
    return contact_response(blocker);
}

float contact_visibility(float3 pos_v, float3 n_v, float footprint, float far_z, float slope) {
    float light_len2 = dot(g_light0_vec.xyz, g_light0_vec.xyz);
    float sun = max(g_light0_diff.r, max(g_light0_diff.g, g_light0_diff.b));
    // Neutral can rebalance the uploaded light. Warm uses the original diffuse colour.
    // Suppress near-black fill (<=0.05), reaching full strength at half-scale
    // direct light. Fade over the middle half of twilight (0.25..0.75) so a
    // bright night light cannot suddenly restore a daytime contact shadow.
    float daylight = smoothstep(0.05f, 0.50f, sun) * (1.0f - smoothstep(0.25f, 0.75f, g_day_night.x));
    if (light_len2 < 1e-4f || daylight <= 0.0f || g_light0_vec.z <= 0.0f) {
        return 1.0f;
    }
    // The rigid inverse-view basis already used for fog gives world-to-view by transposition.
    float3 world = g_light0_vec.xyz * rsqrt(light_len2);
    float3 light_v = world.x * g_view_inv0.xyz + world.y * g_view_inv1.xyz + world.z * g_view_inv2.xyz;
    float incidence = dot(n_v, light_v);
    // Ignore grazing cosines below 0.05 where normal error can flip the
    // lit side. Reach full weight at 0.40 so oblique daylight still grounds wheels.
    float facing = smoothstep(0.05f, 0.40f, incidence);
    // World +Z in the same rigid basis as the light. No change on gentle
    // slopes (<=53 degrees from up); no contacts on steep faces (>=76).
    // This is an orientation test, not a terrain or material classifier.
    float receiver = smoothstep(0.25f, 0.60f, dot(n_v, g_view_inv2.xyz));
    float reach = min(kReachPixels * footprint, kReachLimit);
    if (receiver <= 0.0f || facing <= 0.0f || reach < 6.0f * footprint || pos_v.z >= -1e-5f) {
        return 1.0f;
    }
    // Lift just over half a depth sample off the receiver to avoid self-hits.
    float3 origin = pos_v + n_v * (0.65f * footprint);
    float extension = 1.0f - smoothstep(2.0f * footprint, 4.0f * footprint, slope);
    // Interleave at half a stride to reduce repeated teeth along walls.
    // Average the two visibility losses, not depths or peak blockers.
    float early = contact_lane(origin, light_v, footprint, far_z, reach, extension, 0.375f);
    float late = contact_lane(origin, light_v, footprint, far_z, reach, extension, 0.875f);
    float response = 0.5f * (early + late);
    return 1.0f - daylight * facing * receiver * response;
}

float4 ps_main(PsInput input) : SV_TARGET0 {
    // Compute screen-space derivatives unconditionally before any dynamic early-out.
    float2 uv_dx = ddx(input.uv);
    float2 uv_dy = ddy(input.uv);
    float3 ray_dx = ddx(input.view_ray);
    float3 ray_dy = ddy(input.view_ray);

    float d0 = g_depth_tex.SampleLevel(g_point_clamp, input.uv, 0.0f).x;
    if (d0 <= 1e-5f || d0 >= 0.9999f) {
        return float4(1.0f, 1.0f, 1.0f, 0.0f);
    }

    float3 pos_v = input.view_ray * d0;
    float fow_alpha = fog_visibility(pos_v);
    if (fow_alpha <= 1e-3f) {
        return float4(1.0f, 1.0f, 1.0f, 0.0f);
    }

    float3 raw_n = g_normal_tex.SampleLevel(g_point_clamp, input.uv, 0.0f).xyz * 2.0f - 1.0f;
    float n_len2 = dot(raw_n, raw_n);
    if (n_len2 < 1e-4f) {
        return float4(1.0f, 1.0f, 1.0f, 0.0f);
    }
    float3 n_v = raw_n * rsqrt(n_len2);
    float3 view_dir = normalize(-pos_v);

    // Respect map AORadius in GlyphX world units (terrain cell = 40, stock AO fades across
    // 3000..12000 world units) while bounding screen radius to [4, 36] px for cache locality.
    float far_z = max(g_near_far.y, 1.0f);
    float world_per_px = max(length(ray_dx) * d0, far_z * 1e-6f);
    float radius_w = clamp(g_ao_radius, 4.0f, 400.0f);
    float radius_px = clamp(radius_w / world_per_px, 4.0f, 36.0f);
    float effective_radius_w = max(radius_px * world_per_px, 0.25f);

    float noise_rot = interleaved_gradient_noise(input.position.xy);
    float noise_step = interleaved_gradient_noise(input.position.xy + float2(17.0f, 31.0f));
    float base_phi = noise_rot * (kPi / 3.0f);

    float vis_sum = 0.0f;
    [unroll]
    for (int slice = 0; slice < 3; ++slice) {
        float phi = base_phi + float(slice) * (kPi / 3.0f);
        vis_sum += eval_horizon_slice(input.uv, uv_dx, uv_dy, pos_v, input.view_ray, ray_dx, ray_dy, view_dir, n_v, phi,
                                      radius_px, effective_radius_w, noise_step);
    }

    float visibility = saturate(vis_sum * (1.0f / 3.0f));
    float occ = 1.0f - visibility;
    float intensity = clamp(g_ao_intensity, 0.35f, 2.0f);
    float max_occ = clamp(g_ao_max_occlusion, 0.15f, 0.78f);
    float ao = saturate(1.0f - min(occ * intensity, max_occ));

    float slope = far_z * max(receiver_slope(input.uv, uv_dx, d0), receiver_slope(input.uv, uv_dy, d0));
    ao *= contact_visibility(pos_v, n_v, world_per_px, far_z, slope);
    // Keep the ambient pass's worst-case visibility (1 - 0.78) after contact too.
    // Otherwise a sunlit hollow can retain just 2.2% beneath its own rim.
    ao = max(ao, 0.22f);

    // Exact Fog-of-War masking matching stock SSAO_LOD_0 output contract.
    float ao_masked = lerp(1.0f, ao, fow_alpha);
    return float4(ao_masked, ao_masked, ao_masked, 0.0f);
}
