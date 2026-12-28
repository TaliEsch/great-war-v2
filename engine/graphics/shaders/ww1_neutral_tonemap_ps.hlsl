// Clean-room authored HLSL (ps_5_0) replacement for HDR tone mapping.
// Uses Toe-Free Khronos PBR Neutral tone mapping (Apache-2.0) — natural colour
// without film grain, sepia, vignette, or blown-out orange clipping.
// Matches stock root signature slots (t0, s4, b1), samples TEXCOORD1 (uv1)
// matching the stock vertex shader output, writes linear Rec.709 to the
// R8G8B8A8_UNORM_SRGB render target (hardware sRGB encode on write), and
// preserves out.a = sqrt(luma) for downstream FXAA compatibility.

cbuffer ToneMapGlobals : register(b1) {
    float g_reserved;
    float g_exposure;
    float g_max_bright;
    float g_pad;
};

Texture2D<float4> g_hdr_input : register(t0);
SamplerState g_clamp_linear : register(s4);

struct PsInput {
    float4 position : SV_POSITION;
    float2 uv0 : TEXCOORD0;
    float2 uv1 : TEXCOORD1;
};

// Toe-free Khronos PBR Neutral (KhronosGroup/ToneMapping, Apache-2.0) without
// shadow toe crush so dark woods, trenches, and Fog of War stay uncrushed.
float3 pbr_neutral_toe_free(float3 color) {
    const float start_compression = 0.76f;
    const float desaturation = 0.15f;

    float peak = max(color.r, max(color.g, color.b));
    if (peak < start_compression) {
        return saturate(color);
    }
    const float d = 1.0f - start_compression;
    float new_peak = 1.0f - (d * d) / (peak + d - start_compression);
    color *= (new_peak / peak);

    float g = 1.0f - 1.0f / (desaturation * (peak - new_peak) + 1.0f);
    return saturate(lerp(color, float3(new_peak, new_peak, new_peak), g));
}

float4 ps_main(PsInput input) : SV_TARGET0 {
    float3 hdr = max(g_hdr_input.Sample(g_clamp_linear, input.uv1).rgb, 0.0f);
    // Anchor 20% mid-grey linearly to the map's intended Exposure/MaxBright
    // brightness without stock pow(hdr, 1/Exposure) saturation blow-up.
    float safe_exp = clamp(g_exposure, 0.35f, 2.0f);
    float exp_scale = clamp(pow(0.20f, (1.0f / safe_exp) - 1.0f) * max(g_max_bright, 0.1f), 0.35f, 2.0f);
    float3 mapped = pbr_neutral_toe_free(hdr * exp_scale);
    float luma = dot(mapped, float3(0.299f, 0.587f, 0.114f));
    return float4(mapped, sqrt(max(luma, 0.0f)));
}
