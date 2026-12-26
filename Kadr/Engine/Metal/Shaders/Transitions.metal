#include "ShaderFunctions.h"

// Same order as TransitionKind in TimelineModels.swift.
enum TransitionIndex : uint { cutKind = 0, filmDissolve = 1, lumaFade = 2, softFilmFlash = 3, gentleZoom = 4, whipPan = 5, throughBlack = 6, throughBlur = 7, pushLeft = 8, pushUp = 9, softWipe = 10 };

/// All transitions mix light, not gamma-encoded values: a dissolve never dips into muddy grey.
kernel void transitionBlend(texture2d<float, access::sample> outgoing [[texture(0)]],
                            texture2d<float, access::sample> incoming [[texture(1)]],
                            texture2d<float, access::write> output [[texture(2)]],
                            constant KadrTransitionUniforms &u [[buffer(0)]],
                            uint2 gid [[thread_position_in_grid]]) {
    float2 uv = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
    float p = saturate(u.progress);
    float3 result;

    if (u.kind == whipPan) {
        // Both frames travel together as one long picture, and the streak is taken from it: no seam, no mirrored edge.
        const int taps = 32;
        // A little noise hides the steps between the samples.
        float jitter = fract(sin(dot(float2(gid), float2(12.9898, 78.233))) * 43758.5453) - 0.5;
        float3 sum = float3(0.0);
        for (int i = 0; i < taps; i++) {
            float along = ((float(i) + 0.5 + jitter) / float(taps) - 0.5) * u.blur;
            float x = clamp(uv.x + p + along, 0.0005, 1.9995);
            sum += x < 1.0 ? outgoing.sample(linearSampler, float2(x, uv.y)).rgb
                           : incoming.sample(linearSampler, float2(x - 1.0, uv.y)).rgb;
        }
        result = sum / float(taps);
    } else if (u.kind == pushLeft || u.kind == pushUp) {
        // The new shot pushes the old one out; a thin shadow lies on the one that leaves.
        float2 way = u.kind == pushLeft ? float2(p, 0.0) : float2(0.0, p);
        float2 place = uv + way;
        float along = u.kind == pushLeft ? place.x : place.y;
        float2 other = u.kind == pushLeft ? float2(place.x - 1.0, place.y) : float2(place.x, place.y - 1.0);
        result = along < 1.0 ? outgoing.sample(linearSampler, place).rgb * (1.0 - 0.35 * p * smoothstep(0.9, 1.0, along))
                             : incoming.sample(linearSampler, other).rgb;
    } else {
        float3 a = outgoing.sample(linearSampler, uv).rgb;
        float3 b = incoming.sample(linearSampler, uv).rgb;
        switch (u.kind) {
            case filmDissolve:
                result = mix(a, b, p);
                break;
            case lumaFade: {
                // The new image arrives through its own highlights first, with a wide feather.
                float key = saturate(linearToSrgb(float3(luminance(b))).r);
                const float feather = 0.45;
                float edge = (1.0 - key) * (1.0 - feather);
                result = mix(a, b, smoothstep(edge, edge + feather, p));
                break;
            }
            case softFilmFlash: {
                // Warm additive light, strongest at the cut, spreading from the brighter parts.
                float3 base = mix(a, b, smoothstep(0.35, 0.65, p));
                float flash = pow(sin(p * M_PI_F), 3.0);
                float vignette = 1.0 - 0.45 * length((uv - 0.5) * float2(min(u.aspect, 1.0), min(1.0 / u.aspect, 1.0)));
                result = base * (1.0 + flash * 1.1) + float3(1.0, 0.78, 0.48) * flash * 0.55 * vignette;
                if (u.isGraded > 0.5) { result = mix(result, rollOffHighlights(result), saturate(flash * 4.0)); }
                break;
            }
            case throughBlack: {
                // Down and up as the eye sees it, with a short rest in the dark.
                float light = saturate(abs(p - 0.5) * 2.0 * 1.12 - 0.12);
                result = (p < 0.5 ? a : b) * pow(light, 2.2);
                break;
            }
            case softWipe: {
                // A wide soft edge travels from left to right.
                float edge = p * 1.36 - 0.18;
                result = mix(b, a, smoothstep(edge - 0.18, edge + 0.18, uv.x));
                break;
            }
            default:  // cut and gentleZoom and throughBlur, whose scale and blur are applied before this pass
                result = mix(a, b, smoothstep(0.2, 0.8, p));
                break;
        }
    }
    output.write(float4(result, 1.0), gid);
}
