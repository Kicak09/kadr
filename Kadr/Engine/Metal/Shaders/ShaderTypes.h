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
    simd_float4 steadyMatrix;   // texture to stabilized texture
    simd_float2 steadyOffset;
    simd_float4 limits;         // used part of the source: left, top, right, bottom
    simd_float3x3 yuvToRGB;
    simd_float3 yuvOffset;
    simd_float3x3 toRec709;
    KadrUInt transfer;          // 0 = sRGB / Rec.709, 1 = HLG, 2 = PQ, 3 = Apple Log
    KadrUInt isRGB;             // 1 = first texture is premultiplied RGBA
    KadrUInt mirrorEdges;       // 0 = transparent outside the source
    float opacity;
    KadrUInt isCorrected;       // 1 = the next two values are used
    float clipSaturation;
    simd_float4 correction;     // of one shot: stops, temperature, tint, contrast
    simd_float2 clipTones;      // of one shot: shadows, highlights
} KadrDecodeUniforms;

typedef struct {
    KadrUInt kind;              // index of TransitionKind
    float progress;             // 0...1, already eased
    float aspect;
    float blur;                 // uv length of the streak of a whip pan
    float isGraded;             // 1 = both pictures have their look already, nothing rounds the light off later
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
    KadrUInt usesHues;          // 1 = buffer 1 holds eight ranges of colour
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
    simd_float2 axis;           // cosine and sine of the rotation around the centre
    KadrUInt isScreen;          // 1 = adds light instead of covering, 2 = white disappears
    KadrUInt reveal;            // 1 = to the right, 2 = to the left, 3 = upwards, 4 = clockwise
    simd_float4 tint;           // linear colour, w = display brightness that becomes exactly this colour, 0 = off
    float drawn;                // uncovered part, 0...1
    simd_float2 smear;          // way of the element while the shutter is open, in pixels
    KadrUInt isFrosted;         // the film behind it is blurred
} KadrOverlayUniforms;

typedef struct {
    simd_float4 textMatrix;     // canvas pixels to text pixels
    simd_float2 textOffset;
    float opacity;
    KadrUInt isBehindSpeaker;  
    simd_float4 maskMatrix;     // canvas uv to mask uv
    simd_float2 maskOffset;
    float shade;                // a patch behind letters: 1 = darkens only what is bright, -1 = brightens only what is dark, 0 = no patch
} KadrTextUniforms;

typedef struct {
    simd_float4 maskMatrix;     // output uv to mask uv
    simd_float2 maskOffset;
    simd_float3 key;            // display values
    float tolerance;
    float softness;
    float edge;
    KadrUInt mode;              // 1 = person, 2 = coloured screen
} KadrCutoutUniforms;

typedef struct {
    simd_float4 color;
    float dim;
    KadrUInt usesTexture;
} KadrBackdropUniforms;

typedef struct {
    simd_float4 rect;           // x, y, width, height in canvas pixels
    simd_float4 maskMatrix;     // canvas uv to mask uv
    simd_float2 maskOffset;
    simd_float2 axis;           // cosine and sine of the rotation around the centre
    KadrUInt kind;
    KadrUInt area;              // 0 = everything, 1 = oval, 2 = rectangle
    KadrUInt isOutside;
    KadrUInt sparesPerson;
    float amount;
    float dim;
    float softness;             // part of the shorter half side
    float cell;                 // pixels of one square of a mosaic
    float zoom;
    float presence;
} KadrEffectUniforms;

#endif
