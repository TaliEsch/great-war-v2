// Clean-room authored HLSL (ps_5_0) HDR tone-mapping replacements for both
// selectable looks (Mode C: Corrected Neutral Daylight, Mode B: Stock Warm Film Enhanced).
// Matches stock root signature slots (t0, s4, b1), samples TEXCOORD1 (uv1)
// matching the stock vertex shader output, writes linear Rec.709 to the
// sRGB post-FX render target, and preserves out.a = sqrt(luma) for FXAA.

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

// Smooth Khronos PBR Neutral highlight compression (Apache-2.0) without shadow
// toe crush so dark woods, trenches, and Fog of War stay crisp and readable.
float3 pbr_neutral_shoulder(float3 color, float start_compression, float desaturation) {
    float peak = max(color.r, max(color.g, color.b));
    if (peak < start_compression) {
        return saturate(color);
    }
    float d = 1.0f - start_compression;
    float new_peak = 1.0f - (d * d) / max(peak + d - start_compression, 1e-6f);
    color *= (new_peak / max(peak, 1e-6f));

    float g = 1.0f - 1.0f / (desaturation * (peak - new_peak) + 1.0f);
    return saturate(lerp(color, float3(new_peak, new_peak, new_peak), g));
}

float safe_pow_pos(float x, float exponent) {
    return exp2(log2(max(x, 1e-6f)) * exponent);
}

float3 safe_pow3_pos(float3 v, float exponent) {
    return exp2(log2(max(v, 1e-6f)) * exponent);
}

// Mode C (Corrected Neutral Daylight): applies the map's Exposure/MaxBright
// contrast curve to luminance so scene contrast matches stock without
// per-channel blue crush, then compresses highlights with PBR Neutral.
float4 ps_main_c(PsInput input) : SV_TARGET0 {
    float3 hdr = max(g_hdr_input.Sample(g_clamp_linear, input.uv1).rgb, 0.0f);
    float safe_exp = clamp(g_exposure, 0.35f, 2.5f);
    float safe_maxb = clamp(g_max_bright, 0.1f, 8.0f);
    float inv_exp = 1.0f / safe_exp;

    float y = dot(hdr, float3(0.2126f, 0.7152f, 0.0722f));
    float3 mapped = float3(0.0f, 0.0f, 0.0f);
    if (y > 1e-6f) {
        float y_mapped = safe_pow_pos(y, inv_exp) * safe_maxb;
        mapped = pbr_neutral_shoulder(hdr * (y_mapped / y), 0.80f, 0.15f);
    }
    float luma = dot(mapped, float3(0.299f, 0.587f, 0.114f));
    return float4(mapped, sqrt(max(luma, 0.0f)));
}

// Mode B (Stock Warm Film Enhanced): keeps the stock per-channel warm curve
// and hues intact while adding localized deep-shadow clarity (<6% linear),
// gentle warm sunlit contrast, and smooth PBR Neutral highlight roll-off.
float4 ps_main_b(PsInput input) : SV_TARGET0 {
    float3 hdr = max(g_hdr_input.Sample(g_clamp_linear, input.uv1).rgb, 0.0f);
    float safe_exp = clamp(g_exposure, 0.35f, 2.5f);
    float safe_maxb = clamp(g_max_bright, 0.1f, 8.0f);
    float inv_exp = 1.0f / safe_exp;

    float3 stock = safe_pow3_pos(hdr, inv_exp) * safe_maxb;
    float y = dot(stock, float3(0.2126f, 0.7152f, 0.0722f));
    float3 mapped = float3(0.0f, 0.0f, 0.0f);
    if (y > 1e-6f) {
        float shdw_ratio = min(safe_pow_pos(y / 0.050f, 1.5f), 30.0f);
        float shdw_lift = 0.0080f * exp(-shdw_ratio) * (1.0f - exp(-min(y / 0.0025f, 30.0f)));
        float y_mid = max(y + shdw_lift, 1e-6f);
        // Anchor gentle sunlit contrast around mid-grey 0.14 (~104 sRGB).
        const float kMidAnchor = 1.158927f; // pow(0.14, -0.075)
        float y_enh = safe_pow_pos(y_mid, 1.075f) * kMidAnchor * 1.035f;
        mapped = pbr_neutral_shoulder(stock * (y_enh / y), 0.80f, 0.12f);
    }
    float luma = dot(mapped, float3(0.299f, 0.587f, 0.114f));
    return float4(mapped, sqrt(max(luma, 0.0f)));
}
