#include "ShaderFunctions.h"

// Same order as FilmEffect.Kind.
enum EffectIndex : uint { blurKind = 0, darkenKind = 1, brightenKind = 2, mosaicKind = 3, monoKind = 4, magnifyKind = 5 };

/// Changes a part of the finished film: all of it, inside or outside of a shape, with or without the person.
kernel void filmEffect(texture2d<float, access::sample> base [[texture(0)]],
                       texture2d<float, access::sample> softened [[texture(1)]],
                       texture2d<float, access::sample> person [[texture(2)]],
                       texture2d<float, access::write> output [[texture(3)]],
                       constant KadrEffectUniforms &u [[buffer(0)]],
                       uint2 gid [[thread_position_in_grid]]) {
    float2 size = float2(output.get_width(), output.get_height());
    float2 pixel = float2(gid) + 0.5;
    float2 uv = pixel / size;
    float3 color = base.read(gid).rgb;

    float2 halfSize = u.rect.zw * 0.5;
    float2 center = u.rect.xy + halfSize;
    float2x2 turn = float2x2(float2(u.axis.x, -u.axis.y), float2(u.axis.y, u.axis.x));
    float2 local = turn * (pixel - center);
    float shorter = max(min(halfSize.x, halfSize.y), 1.0);
    float distance = -1e6;
    if (u.area == 1) {
        // Close to the true distance from an ellipse near its edge, which is all that is needed.
        float2 p = local / max(halfSize, 1.0);
        float k = length(p);
        distance = k < 1e-4 ? -shorter : (k - 1.0) * k / max(length(p / max(halfSize, 1.0)), 1e-6);
    } else if (u.area == 2) {
        float radius = shorter * 0.12;
        float2 q = abs(local) - halfSize + radius;
        distance = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    }
    float feather = max(u.softness * shorter, 0.75);
    float inside = 1.0 - smoothstep(-feather, feather, distance);
    float coverage = u.isOutside != 0 ? 1.0 - inside : inside;
    if (u.sparesPerson != 0) { coverage *= 1.0 - saturate(person.sample(linearSampler, applyAffine(u.maskMatrix, u.maskOffset, uv)).r); }

    float3 changed = color;
    switch (u.kind) {
        case blurKind:
            changed = softened.sample(linearSampler, uv).rgb;
            break;
        case brightenKind:
            changed = color * exp2(u.amount * 1.6);
            break;
        case mosaicKind: {
            float2 cell = (floor(pixel / u.cell) + 0.5) * u.cell;
            changed = softened.sample(linearSampler, min(cell, size - 0.5) / size).rgb;
            break;
        }
        case monoKind:
            changed = mix(color, float3(luminance(color)), u.amount);
            break;
        case magnifyKind:
            changed = base.sample(linearSampler, (center + (pixel - center) / max(u.zoom, 1.0)) / size).rgb;
            break;
        default:
            break;
    }
    // Shades are meant as the eye sees them.
    float shade = u.kind == darkenKind ? u.amount : u.kind == magnifyKind ? 0.0 : u.dim;
    changed *= pow(1.0 - saturate(shade), 2.2);
    float3 result = mix(color, changed, coverage);
    if (u.kind == magnifyKind) {
        result *= mix(pow(1.0 - saturate(u.dim), 2.2), 1.0, inside);
        // A thin rim says that this is a glass and not a jump in the picture.
        float rim = saturate(1.0 - abs(distance) / max(shorter * 0.012, 1.5));
        result = mix(result, float3(0.88), rim * 0.8 * u.presence);
    }
    output.write(float4(result, 1.0), gid);
}
