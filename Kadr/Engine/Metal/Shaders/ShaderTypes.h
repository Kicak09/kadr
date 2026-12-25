#ifndef KADR_SHADER_TYPES_H
#define KADR_SHADER_TYPES_H

// Shared by Swift (bridging header) and Metal, so both sides always agree on the memory layout.
#include <simd/simd.h>

/// Placement and colour of one source frame.
typedef struct {
    simd_float4 uvMatrix;       // a, b, c, d
    simd_float2 uvOffset;       // tx, ty
    simd_float3x3 yuvToRGB;
    simd_float3 yuvOffset;
    simd_float3x3 toRec709;
    simd_uint1 transfer;        // 0 = sRGB / Rec.709, 1 = HLG, 2 = PQ
    simd_uint1 isRGB;           // 1 = first texture is premultiplied RGBA
    simd_uint1 mirrorEdges;     // 0 = transparent black outside the source
} KadrDecodeUniforms;

typedef struct {
    simd_uint1 kind;            // index of TransitionKind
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
    simd_uint1 frameIndex;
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
    simd_uint1 isBehindSpeaker;
    simd_float4 maskMatrix;     // canvas uv to mask uv
    simd_float2 maskOffset;
} KadrTextUniforms;

#endif
