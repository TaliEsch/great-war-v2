// Clean-room authored HLSL (ps_5_0) TempChromaLuma replacements for both
// selectable looks (Mode C: Corrected Neutral Daylight, Mode B: Stock Warm Film Enhanced).
// Matches exact stock root signature slots (t0, s10, b1) and TEXCOORD0 output,
// preserving the map's chroma/luma controls while removing corner vignette.

cbuffer TempChromaLumaGlobals : register(b1) {
    float g_dummy;
    float g_temperature;
    float g_chroma_scale;
    float g_chroma_power;
    float g_luma_scale;
    float g_luma_power;
    float g_vignette_radius;
    float g_vignette_falloff;
    float g_vignette_radius_alt;
    float g_vignette_falloff_alt;
    float g_vignette_height;
    float g_vignette_height_alt;
    float3 g_colorize;
    float g_scattering_scale;
    float3 g_scattering_color;
    float g_pad0;
};

Texture2D<float4> g_sdr_input : register(t0);
SamplerState g_clamp_srgb : register(s10);

struct PsInput {
    float4 position : SV_POSITION;
    float2 uv0 : TEXCOORD0;
};

float safe_pow_pos(float x, float exponent) {
    return exp2(log2(max(x, 1e-6f)) * exponent);
}

// Standard Kelvin-to-RGB tint approximation matching stock temperature curve.
float3 kelvin_tint(float kelvin) {
    float k = clamp(kelvin, 1000.0f, 40000.0f);
    float t = k * 0.01f;
    float r = 1.0f;
    float g = 1.0f;
    if (k <= 6600.0f) {
        g = min(0.270384f * log2(max(t, 1.0f)) - 0.631841f, 1.0f);
    } else {
        float tm60 = max(t - 60.0f, 1e-4f);
        r = min(1.29294f * safe_pow_pos(tm60, -0.133205f), 1.0f);
        g = min(1.12989f * safe_pow_pos(tm60, -0.0755148f), 1.0f);
    }
    float b = 1.0f;
    if (k <= 1900.0f) {
        b = 0.0f;
    } else if (k < 6600.0f) {
        b = saturate(0.376522f * log2(max(t - 10.0f, 1e-4f)) - 1.19625f);
    }
    return float3(max(r, 0.0f), max(g, 0.0f), b);
}

float3 hcy_reconstruct(float3 tinted, float chroma_scale, float chroma_power, float luma_out) {
    float cmax = max(tinted.r, max(tinted.g, tinted.b));
    float cmin = min(tinted.r, min(tinted.g, tinted.b));
    float chroma = cmax - cmin;
    float3 base_rgb = float3(0.0f, 0.0f, 0.0f);

    if (chroma > 1e-6f) {
        float h = 0.0f;
        if (tinted.r == cmax) {
            h = (tinted.g - tinted.b) / chroma;
        } else if (tinted.g == cmax) {
            h = ((tinted.b - tinted.r) / chroma) + 2.0f;
        } else {
            h = ((tinted.r - tinted.g) / chroma) + 4.0f;
        }
        h = frac((h / 6.0f) + 1.0f) * 6.0f;

        float c_out = saturate(safe_pow_pos(chroma, chroma_power) * chroma_scale);
        float x = c_out * (1.0f - abs(frac(h * 0.5f) * 2.0f - 1.0f));

        if (h < 1.0f) {
            base_rgb = float3(c_out, x, 0.0f);
        } else if (h < 2.0f) {
            base_rgb = float3(x, c_out, 0.0f);
        } else if (h < 3.0f) {
            base_rgb = float3(0.0f, c_out, x);
        } else if (h < 4.0f) {
            base_rgb = float3(0.0f, x, c_out);
        } else if (h < 5.0f) {
            base_rgb = float3(x, 0.0f, c_out);
        } else {
            base_rgb = float3(c_out, 0.0f, x);
        }
    }
    float base_luma = dot(base_rgb, float3(0.2989f, 0.587f, 0.114f));
    return saturate(base_rgb + (luma_out - base_luma));
}

float4 run_temp_chroma_luma(float2 uv, bool neutralize_warm) {
    float3 src = max(g_sdr_input.Sample(g_clamp_srgb, uv).rgb, 0.0f);
    float luma_in = dot(src, float3(0.2989f, 0.587f, 0.114f));
    float safe_luma_pow = clamp(g_luma_power, 0.25f, 4.0f);
    float safe_luma_scale = clamp(g_luma_scale, 0.1f, 3.0f);
    float luma_out = luma_in > 1e-6f ? saturate(safe_pow_pos(luma_in, safe_luma_pow) * safe_luma_scale) : 0.0f;

    float safe_chroma_pow = clamp(g_chroma_power, 0.25f, 4.0f);
    float safe_chroma_scale = clamp(g_chroma_scale, 0.0f, 2.5f);
    float3 col = max(g_colorize, 0.0f);
    float3 temp_rgb = float3(1.0f, 1.0f, 1.0f);

    if (neutralize_warm) {
        // Keep cool overcast/winter Kelvin (>=6600K) and cool blue Colorize; neutralize
        // warm sepia casts while preserving Colorize's chroma damping so grass stays natural.
        if (g_temperature >= 6600.0f) {
            temp_rgb = kelvin_tint(g_temperature);
        }
        bool warm_col = (col.r > col.b * 1.05f);
        float col_damping = warm_col ? clamp(dot(col, float3(0.2989f, 0.587f, 0.114f)), 0.50f, 1.0f) : 1.0f;
        if (warm_col) {
            col = float3(1.0f, 1.0f, 1.0f);
        }
        safe_chroma_scale = min(safe_chroma_scale, 1.0f) * col_damping;
    } else {
        temp_rgb = kelvin_tint(g_temperature);
    }

    float3 out_rgb = hcy_reconstruct(src * temp_rgb * col, safe_chroma_scale, safe_chroma_pow, luma_out);
    return float4(out_rgb, 0.0f);
}

// Mode C (Corrected Neutral Daylight): neutralizes warm sepia casts & strips vignette.
float4 ps_main_c(PsInput input) : SV_TARGET0 {
    return run_temp_chroma_luma(input.uv0, true);
}

// Mode B (Stock Warm Film Enhanced): keeps exact stock colour/chroma/luma, strips vignette only.
float4 ps_main_b(PsInput input) : SV_TARGET0 {
    return run_temp_chroma_luma(input.uv0, false);
}
