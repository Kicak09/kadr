#ifndef KADR_SHADER_FUNCTIONS_H
#define KADR_SHADER_FUNCTIONS_H

#include <metal_stdlib>
#include "ShaderTypes.h"

using namespace metal;

// MARK: Transfer functions

static inline float3 srgbToLinear(float3 c) {
    c = max(c, 0.0);
    return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
}

static inline float3 linearToSrgb(float3 c) {
    c = max(c, 0.0);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}

/// Rec.709 luma of linear light.
static inline float luminance(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

static inline float3 shadowsAndHighlights(float3 c, float shadows, float highlights) {
    float y = sqrt(saturate(luminance(c)));  // roughly perceptual
    float shadowMask = 1.0 - smoothstep(0.0, 0.55, y);
    float highlightMask = smoothstep(0.45, 1.0, y);
    return c * pow(2.0, shadows * 1.6 * shadowMask + highlights * 1.2 * highlightMask);
}

/// Published curve of Apple Log: code value to scene reflectance, middle grey = 0.18.
static inline float3 appleLogToLinear(float3 v) {
    const float r0 = -0.05641088, rt = 0.01, c = 47.28711236, beta = 0.00964052, gamma = 0.08550479, delta = 0.69336945;
    const float pt = c * (rt - r0) * (rt - r0);
    float3 bright = exp2((v - delta) / gamma) - beta;
    float3 dark = sqrt(max(v, 0.0) / c) + r0;
    return select(dark, bright, v >= pt);
}

/// ARIB STD-B67 inverse OETF: signal to scene light.
static inline float3 hlgToScene(float3 e) {
    e = saturate(e);
    const float a = 0.17883277, b = 0.28466892, c = 0.55991073;
    return select((exp((e - c) / a) + b) / 12.0, e * e / 3.0, e <= 0.5);
}

/// SMPTE ST 2084 EOTF, result in nits.
static inline float3 pqToNits(float3 e) {
    const float m1 = 0.1593017578125, m2 = 78.84375, c1 = 0.8359375, c2 = 18.8515625, c3 = 18.6875;
    float3 p = pow(saturate(e), 1.0 / m2);
    return 10000.0 * pow(max(p - c1, 0.0) / (c2 - c3 * p), 1.0 / m1);
}

// MARK: Tone curves

/// Leaves everything below the knee untouched. The brightest channel drives the scale, so skin and skies
/// keep their hue instead of turning white. Paper white stays white: 1.0 becomes 250 of 255.
static inline float3 rollOffHighlights(float3 c) {
    const float knee = 0.88, room = 1.0 - knee;
    float peak = max(c.r, max(c.g, c.b));
    if (peak <= knee) { return c; }
    float mapped = knee + room * (1.0 - exp(-(peak - knee) / room));
    float3 scaled = c * (mapped / peak);
    // Extreme highlights lose a little colour, like film does.
    return mix(scaled, float3(mapped), smoothstep(2.0, 6.0, peak) * 0.35);
}

/// Fits the light of HDR recordings into 0...1 with one long shoulder.
/// `top` is the brightest value of the format: 4.93 for 1000 nits, 12 for Apple Log.
static inline float3 compressHDR(float3 c, float top) {
    const float knee = 0.7, room = 1.0 - knee;
    float white = (top - knee) / room;
    float peak = max(c.r, max(c.g, c.b));
    if (peak <= knee) { return c; }
    float t = min((peak - knee) / room, white);
    float mapped = knee + room * t * (1.0 + t / (white * white)) / (1.0 + t);
    return mix(c * (mapped / peak), float3(mapped), smoothstep(2.0, 6.0, peak) * 0.35);
}

/// ACES filmic approximation (Narkowicz 2015).
static inline float3 acesFilmic(float3 x) {
    return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
}

// MARK: Correction

static inline float3 whiteBalance(float3 c, float temperature, float tint) {
    // Gains in stops per channel, then the original luminance is restored.
    float3 gain = pow(float3(2.0), float3(0.55 * temperature + 0.18 * tint, -0.35 * tint, -0.70 * temperature + 0.18 * tint));
    float3 balanced = c * gain;
    float before = luminance(c);
    return balanced * (before / max(luminance(balanced), 1e-5));
}

static inline float3 contrastAroundGrey(float3 c, float contrast) {
    // A power around 0.18 keeps black at black and does not shift mid grey.
    float y = max(luminance(c), 1e-5);
    float target = 0.18 * pow(y / 0.18, contrast);
    return c * (target / y);
}

// MARK: Sampling

/// Reflects coordinates at the border: zooms and motion never show black edges.
static inline float2 mirrorToEdge(float2 uv) {
    float2 t = fract(uv * 0.5) * 2.0;
    return 1.0 - abs(1.0 - t);
}

constexpr metal::sampler linearSampler(metal::coord::normalized, metal::address::clamp_to_edge, metal::filter::linear);

static inline float2 applyAffine(float4 m, float2 offset, float2 p) {
    return float2(m.x * p.x + m.z * p.y, m.y * p.x + m.w * p.y) + offset;
}

// MARK: Noise

static inline uint hashU(uint x) {
    x ^= x >> 16; x *= 0x7feb352du;
    x ^= x >> 15; x *= 0x846ca68bu;
    return x ^ (x >> 16);
}

/// Uniform noise in -1...1 that changes with every frame.
static inline float cellNoise(int2 cell, uint frame, uint channel) {
    uint h = hashU(uint(cell.x) + hashU(uint(cell.y) + hashU(frame * 4u + channel)));
    return float(h) * (2.0 / 4294967295.0) - 1.0;
}

/// Smooth noise: neighbouring cells blend, so grain has size instead of looking like digital static.
static inline float grainNoise(float2 p, uint frame, uint channel) {
    float2 base = floor(p);
    float2 f = p - base;
    f = f * f * (3.0 - 2.0 * f);
    int2 cell = int2(base);
    float top = mix(cellNoise(cell, frame, channel), cellNoise(cell + int2(1, 0), frame, channel), f.x);
    float bottom = mix(cellNoise(cell + int2(0, 1), frame, channel), cellNoise(cell + int2(1, 1), frame, channel), f.x);
    return mix(top, bottom, f.y);
}

#endif
