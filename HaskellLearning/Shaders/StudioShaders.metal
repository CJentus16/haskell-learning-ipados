#include <metal_stdlib>
using namespace metal;

// MARK: - Deterministic Tactile Noise Primitives (Pure ALU, Zero Texture Fetches)

static inline float studioHash21(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031f);
    p3 += dot(p3, p3.yzx + 33.33f);
    return fract((p3.x + p3.y) * p3.z);
}

static inline float studioValueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0f - 2.0f * f);

    float a = studioHash21(i);
    float b = studioHash21(i + float2(1.0f, 0.0f));
    float c = studioHash21(i + float2(0.0f, 1.0f));
    float d = studioHash21(i + float2(1.0f, 1.0f));

    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// MARK: - 1. Studio Alabaster / Obsidian Micro-Grain Backdrop
// Applied ONCE to static canvas backdrops (never on scrolling list/LazyVStack cells).
// Calibrated strictly for Light (#FAF9F6) museum rag paper & Dark (#0D0F13) matte sumi obsidian.

[[ stitchable ]] half4 studioPaperGrain(
    float2 position,
    half4 color,
    float intensity
) {
    if (color.a <= 0.001h || intensity <= 0.0001f) {
        return color;
    }

    float clamped = clamp(intensity, 0.0f, 0.06f);

    // Dual-scale organic fiber: fine archival tooth + subtle horizontal cotton weave
    float fineTooth = studioHash21(floor(position * 1.15f)) - 0.5f;
    float softFiber = studioValueNoise(position * 0.14f) - 0.5f;
    float directionalWeave = studioValueNoise(float2(position.x * 0.055f, position.y * 0.22f)) - 0.5f;

    float grain = (fineTooth * 0.50f + softFiber * 0.35f + directionalWeave * 0.15f) * clamped;

    // Preserve premultiplied alpha cleanly with pure luminance micro-grain (zero chromatic noise)
    float alpha = float(color.a);
    float3 unpremul = float3(color.rgb) / max(alpha, 0.001f);
    float3 shifted = clamp(unpremul + float3(grain), 0.0f, 1.0f);

    return half4(half3(shifted * alpha), color.a);
}

// MARK: - 2. Clean Architectural Studio Wash (Zero Concentric Circles / Zero Bullseyes)
// Ultra-subtle directional ambient studio tone gradient with anti-banding micro-dither.
// Strictly architectural and flat: zero concentric rings, zero circular radial target spotlights.

[[ stitchable ]] half4 architecturalField(
    float2 position,
    half4 color,
    float2 size,
    float4 accentRGBA,
    float4 secondaryRGBA,
    float isDark
) {
    if (color.a <= 0.001h) {
        return color;
    }

    float2 safeSize = max(size, float2(1.0f, 1.0f));
    float2 uv = clamp(position / safeSize, float2(0.0f), float2(1.0f));

    float darkFactor = clamp(isDark, 0.0f, 1.0f);
    float alpha = float(color.a);
    float3 base = float3(color.rgb) / max(alpha, 0.001f);

    float3 accent = accentRGBA.rgb;
    float3 secondary = secondaryRGBA.rgb;

    // Gentle, linear directional architectural plane wash (top-left to bottom-right)
    float diagPrimary = clamp(1.0f - (uv.x * 0.62f + uv.y * 0.58f), 0.0f, 1.0f);
    float diagCounter = clamp((uv.x * 0.52f + uv.y * 0.68f) - 0.25f, 0.0f, 1.0f);

    float primaryStrength = mix(0.014f, 0.036f, darkFactor);
    float secondaryStrength = mix(0.008f, 0.020f, darkFactor);

    float3 result = base;
    result = mix(result, accent, diagPrimary * primaryStrength);
    result = mix(result, secondary, diagCounter * secondaryStrength);

    // Subtle luminance micro-dither to eliminate 8-bit banding on wide P3 iPad Pro displays
    float dither = (studioHash21(position) - 0.5f) * (1.25f / 255.0f);
    result = clamp(result + float3(dither), 0.0f, 1.0f);

    return half4(half3(result * alpha), color.a);
}

// Backwards-compatible alias delegating strictly to the clean, ring-free architectural wash.
[[ stitchable ]] half4 constellationField(
    float2 position,
    half4 color,
    float2 size,
    float2 focus,
    float4 accentRGBA,
    float4 secondaryRGBA,
    float isDark,
    float phase
) {
    (void)focus;
    (void)phase;
    return architecturalField(position, color, size, accentRGBA, secondaryRGBA, isDark);
}
