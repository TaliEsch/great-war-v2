// Clean-room authored HLSL (ps_5_0) neutral pass-through replacing colour-tint
// and corner-vignette post-processing (zero Kelvin cast, zero orange Colorize,
// zero corner darkening). Uses exact stock root signature slots (t0, s10) and
// vertex shader TEXCOORD0 output.

Texture2D<float4> g_sdr_input : register(t0);
SamplerState g_clamp_srgb : register(s10);

struct PsInput {
    float4 position : SV_POSITION;
    float2 uv0 : TEXCOORD0;
};

float4 ps_main(PsInput input) : SV_TARGET0 {
    return g_sdr_input.Sample(g_clamp_srgb, input.uv0);
}
