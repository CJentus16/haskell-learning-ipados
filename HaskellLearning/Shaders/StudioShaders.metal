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

// MARK: - 1. Studio Paper / Obsidian Micro-Grain Backdrop
// Applied ONCE to static canvas backdrops (never on scrolling list/LazyVStack cells).

[[ stitchable ]] half4 studioPaperGrain(
    float2 position,
    half4 color,
    float intensity
) {
    if (color.a <= 0.001h || intensity <= 0.0001f) {
        return color;
    }

    float clamped = clamp(intensity, 0.0f, 0.08f);

    // Dual-scale organic fiber: crisp fine tooth + broad gentle cotton paper weave
    float fineTooth = studioHash21(floor(position * 1.15f)) - 0.5f;
    float softFiber = studioValueNoise(position * 0.14f) - 0.5f;
    float directionalWeave = studioValueNoise(float2(position.x * 0.055f, position.y * 0.22f)) - 0.5f;

    float grain = (fineTooth * 0.52f + softFiber * 0.34f + directionalWeave * 0.14f) * clamped;

    // Preserve premultiplied alpha cleanly
    float alpha = float(color.a);
    float3 unpremul = float3(color.rgb) / max(alpha, 0.001f);
    // Warm subtle paper luminance shift without hue noise
    float3 shifted = clamp(unpremul + float3(grain, grain * 0.96f, grain * 0.88f), 0.0f, 1.0f);

    return half4(half3(shifted * alpha), color.a);
}

// MARK: - 2. Architectural Constellation & Equational Spotlight Field
// Interactive multi-pole studio lighting + spring-tracked focus spotlight + delicate interference rings.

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
    if (color.a <= 0.001h) {
        return color;
    }

    float2 safeSize = max(size, float2(1.0f, 1.0f));
    float2 uv = position / safeSize;
    float aspect = safeSize.x / safeSize.y;

    float2 focusUV = clamp(focus, float2(0.05f), float2(0.95f));
    float2 delta = uv - focusUV;
    delta.x *= aspect;
    float dist = length(delta);

    float darkFactor = clamp(isDark, 0.0f, 1.0f);
    float alpha = float(color.a);
    float3 base = float3(color.rgb) / max(alpha, 0.001f);

    float3 accent = accentRGBA.rgb;
    float3 secondary = secondaryRGBA.rgb;

    // 1. Soft multi-pole architectural ambient studio wash
    float2 topPole = uv - float2(0.18f, 0.14f);
    topPole.x *= aspect;
    float ambientPrimary = exp(-dot(topPole, topPole) * 1.45f);

    float2 counterPole = uv - float2(0.86f, 0.84f);
    counterPole.x *= aspect;
    float ambientSecondary = exp(-dot(counterPole, counterPole) * 1.85f);

    // 2. Smooth radial spotlight anchored to the active Typeclass node / Redex focus
    float focusCore = exp(-(dist * dist) * 5.8f);
    float focusHalo = exp(-(dist * dist) * 1.65f);

    // 3. Delicate precision interference contour rings radiating softly around focus
    float ringFreq = 30.0f;
    float ringWave = 0.5f + 0.5f * cos(dist * ringFreq - phase * 2.2f);
    float ringLine = smoothstep(0.91f, 0.995f, ringWave);
    float ringEnvelope = smoothstep(0.045f, 0.11f, dist) * exp(-dist * 3.1f);
    float contourRings = ringLine * ringEnvelope;

    // 4. Precision architectural lattice dots revealed subtly inside the focal halo
    float2 latticeCell = fract(position / 28.0f) - 0.5f;
    float latticeDist = length(latticeCell * 28.0f);
    float latticeDot = (1.0f - smoothstep(0.55f, 1.35f, latticeDist)) * focusHalo;

    // Calibrated chromatic restraint: crisp obsidian luminosity in Dark, quiet archival ink-wash in Light/Paper
    float primaryStrength = mix(0.055f, 0.145f, darkFactor);
    float secondaryStrength = mix(0.032f, 0.085f, darkFactor);
    float haloStrength = mix(0.075f, 0.195f, darkFactor);
    float coreStrength = mix(0.085f, 0.245f, darkFactor);
    float ringStrength = mix(0.065f, 0.155f, darkFactor);
    float latticeStrength = mix(0.045f, 0.11f, darkFactor);

    float3 result = base;
    result = mix(result, accent, clamp(ambientPrimary * primaryStrength, 0.0f, 0.25f));
    result = mix(result, secondary, clamp(ambientSecondary * secondaryStrength, 0.0f, 0.18f));
    result = mix(result, accent, clamp(focusHalo * haloStrength, 0.0f, 0.30f));

    // Luminous inner focus bloom
    float3 coreTint = mix(accent, float3(1.0f), mix(0.18f, 0.32f, darkFactor));
    if (darkFactor > 0.5f) {
        result += coreTint * (focusCore * coreStrength * 0.65f);
        result += accent * (contourRings * ringStrength);
        result += mix(accent, float3(1.0f), 0.35f) * (latticeDot * latticeStrength);
    } else {
        result = mix(result, coreTint, clamp(focusCore * coreStrength * 0.60f, 0.0f, 0.16f));
        result = mix(result, accent, clamp(contourRings * ringStrength, 0.0f, 0.14f));
        result = mix(result, accent, clamp(latticeDot * latticeStrength, 0.0f, 0.11f));
    }

    // Subtle organic micro-tooth to eliminate 8-bit gradient banding on wide iPad Pro displays
    float dither = (studioHash21(position) - 0.5f) * (1.4f / 255.0f);
    result = clamp(result + float3(dither), 0.0f, 1.0f);

    return half4(half3(result * alpha), color.a);
}

// MARK: - 3. Tactile Physical Refractive Sheen (Flashcards & Hero Surfaces)
// Pure-GPU 120fps specular sweep driven by flip angle or selection tilt.

[[ stitchable ]] half4 spectralSheen(
    float2 position,
    half4 color,
    float2 size,
    float angle,
    float intensity,
    float isDark
) {
    if (color.a <= 0.001h || intensity <= 0.001f) {
        return color;
    }

    float2 safeSize = max(size, float2(1.0f, 1.0f));
    float2 uv = position / safeSize;
    float darkFactor = clamp(isDark, 0.0f, 1.0f);
    float strength = clamp(intensity, 0.0f, 1.25f);

    float alpha = float(color.a);
    float3 base = float3(color.rgb) / max(alpha, 0.001f);

    // Sweeping angled specular coordinate driven smoothly by flip/tilt angle
    float s = sin(angle);
    float c = cos(angle);
    float2 centered = uv - float2(0.5f);
    float sweepAxis = centered.x * 0.84f + centered.y * 0.54f;
    float sweepCenter = s * 0.62f;

    // Primary soft anodized specular ribbon + tight crystalline highlight core
    float distToBand = abs(sweepAxis - sweepCenter);
    float broadRibbon = exp(-(distToBand * distToBand) * 16.0f);
    float crispCore = exp(-(distToBand * distToBand) * 95.0f);

    // Subtle prismatic dispersion fringe (restrained indigo <-> warm terracotta pearl)
    float fringeOffset = 0.032f;
    float indigoWing = exp(-pow(sweepAxis - (sweepCenter - fringeOffset), 2.0f) * 52.0f);
    float warmWing = exp(-pow(sweepAxis - (sweepCenter + fringeOffset), 2.0f) * 52.0f);

    // Delicate top-edge Fresnel rim lift
    float edgeProximity = max(abs(centered.x), abs(centered.y)) * 2.0f;
    float fresnelRim = smoothstep(0.76f, 1.0f, edgeProximity) * (0.45f + 0.55f * abs(c));

    float3 pearlLight = mix(float3(1.0f, 0.996f, 0.985f), float3(0.92f, 0.95f, 1.0f), darkFactor);
    float3 indigoTint = float3(0.45f, 0.59f, 1.0f);
    float3 warmTint = float3(0.95f, 0.52f, 0.40f);

    float ribbonGain = mix(0.10f, 0.16f, darkFactor) * strength;
    float coreGain = mix(0.14f, 0.22f, darkFactor) * strength;
    float fringeGain = mix(0.065f, 0.075f, darkFactor) * strength;
    float rimGain = mix(0.055f, 0.10f, darkFactor) * strength;

    float3 outColor;
    if (darkFactor > 0.5f) {
        float3 specular =
            pearlLight * (broadRibbon * ribbonGain + crispCore * coreGain + fresnelRim * rimGain) +
            indigoTint * (indigoWing * fringeGain) +
            warmTint * (warmWing * fringeGain);
        outColor = clamp(base + specular, 0.0f, 1.0f);
    } else {
        // Tactile satin archival cardstock sheen visible even on bright alabaster (#FFFFFF / #FAF7F0)
        float3 tinted = mix(base, indigoTint, clamp(indigoWing * fringeGain * 0.95f, 0.0f, 0.10f));
        tinted = mix(tinted, warmTint, clamp(warmWing * fringeGain * 0.72f, 0.0f, 0.08f));
        tinted = mix(tinted, pearlLight, clamp(crispCore * coreGain + broadRibbon * ribbonGain * 0.7f, 0.0f, 0.35f));
        tinted -= float3(0.028f, 0.026f, 0.022f) * (fresnelRim * rimGain * 2.2f);
        outColor = clamp(tinted, 0.0f, 1.0f);
    }

    return half4(half3(outColor * alpha), color.a);
}
