#ifndef KADR_SHADER_TYPES_H
#define KADR_SHADER_TYPES_H

// Shared by Swift (bridging header) and Metal, so both sides always agree on the memory layout.
#include <simd/simd.h>

// Metal has no `simd_uint1`, and C has no `uint` of a guaranteed size.
#ifdef __METAL_VERSION__
typedef uint KadrUInt;
#else
#include <stdint.h>
typedef uint32_t KadrUInt;
#endif

/// Placement and colour of one source frame.
typedef struct {
    simd_float4 uvMatrix;       // a, b, c, d
    simd_float2 uvOffset;       // tx, ty
    simd_float3x3 yuvToRGB;
    simd_float3 yuvOffset;
    simd_float3x3 toRec709;
    KadrUInt transfer;          // 0 = sRGB / Rec.709, 1 = HLG, 2 = PQ
    KadrUInt isRGB;             // 1 = first texture is premultiplied RGBA
    KadrUInt mirrorEdges;       // 0 = transparent black outside the source
} KadrDecodeUniforms;

typedef struct {
    KadrUInt kind;              // index of TransitionKind
    float progress;             // 0...1, already eased
    float aspect;
} KadrTransitionUniforms;

typedef struct {
    simd_float2 direction;      // uv length of the blur
    float radial;               // radial blur strength
    float zoom;
} KadrBlurUniforms;

typedef struct {
    float exposureEV;
    float temperature;
    float tint;
    float highlights;
    float shadows;
    float contrast;
    float saturation;
    float vignette;
    float halation;
    float bloom;
    float grain;
    float grainChroma;
    float acesMix;
    float shadowWarmth;
    float highlightWarmth;
    float lutMix;
    simd_float3 lutMin;
    simd_float3 lutMax;
    simd_float3 lift;           // colour wheels: shadows, midtones, highlights
    simd_float3 gamma;
    simd_float3 gain;
    KadrUInt usesWheels;
    KadrUInt frameIndex;  
    float compareSplit;         // left of this x the original is shown, < 0 = off
    float aspect;
    float grainScale;           // canvas pixels per grain cell
} KadrLookUniforms;

typedef struct {
    simd_float4 rect;           // x, y, width, height in canvas pixels
    float cornerRadius;         // pixels
    float shadow;
    float borderWidth;          // pixels, 0 = none
    float opacity;
} KadrOverlayUniforms;

typedef struct {
    simd_float2 origin;         // canvas pixels
    float opacity;
    KadrUInt isBehindSpeaker;  
    simd_float4 maskMatrix;     // canvas uv to mask uv
    simd_float2 maskOffset;
} KadrTextUniforms;

#endif
