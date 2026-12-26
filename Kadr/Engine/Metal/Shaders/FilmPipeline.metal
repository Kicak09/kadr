#include "ShaderFunctions.h"

// MARK: Primary correction

static float3 splitTone(float3 c, float shadowWarmth, float highlightWarmth) {
    float y = sqrt(saturate(luminance(c)));
    float amount = shadowWarmth * (1.0 - smoothstep(0.0, 0.6, y)) + highlightWarmth * smoothstep(0.4, 1.0, y);
    return whiteBalance(c, amount * 0.6, 0.0);
}

/// Lift, gamma and gain on perceptual values, the way grading panels work.
static float3 colorWheels(float3 c, constant KadrLookUniforms &u) {
    float3 v = pow(max(c, 0.0), 1.0 / 2.2);
    v = v * u.gain + u.lift * (1.0 - saturate(v));
    v = pow(max(v, 0.0), 1.0 / u.gamma);
    return pow(v, 2.2);
}

static float3 sampleLUT(texture3d<float, access::sample> lut, float3 color, constant KadrLookUniforms &u) {
    float size = float(lut.get_width());
    float3 position = saturate((color - u.lutMin) / (u.lutMax - u.lutMin));
    // Texel centres: without this the outer half texel is clamped and black and white shift.
    return lut.sample(linearSampler, (position * (size - 1.0) + 0.5) / size).rgb;
}

// MARK: Bloom and halation sources (quarter resolution)

kernel void extractGlow(texture2d<float, access::sample> input [[texture(0)]],
                        texture2d<float, access::write> bloom [[texture(1)]],
                        texture2d<float, access::write> halation [[texture(2)]],
                        constant KadrLookUniforms &u [[buffer(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
    float2 size = float2(bloom.get_width(), bloom.get_height());
    float2 uv = (float2(gid) + 0.5) / size;
    float2 texel = 1.0 / float2(input.get_width(), input.get_height());
    float gain = pow(2.0, u.exposureEV);
    float3 taps[4];
    taps[0] = input.sample(linearSampler, uv + texel * float2(-1, -1)).rgb * gain;
    taps[1] = input.sample(linearSampler, uv + texel * float2(1, -1)).rgb * gain;
    taps[2] = input.sample(linearSampler, uv + texel * float2(-1, 1)).rgb * gain;
    taps[3] = input.sample(linearSampler, uv + texel * float2(1, 1)).rgb * gain;
    float3 color = (taps[0] + taps[1] + taps[2] + taps[3]) * 0.25;

    // Soft knee: light fades into the bloom instead of switching on.
    const float threshold = 0.55, knee = 0.35;
    float peak = max(color.r, max(color.g, color.b));
    float soft = clamp(peak - threshold + knee, 0.0, 2.0 * knee);
    soft = soft * soft / (4.0 * knee);
    bloom.write(float4(color * max(soft, peak - threshold) / max(peak, 1e-4), 1.0), gid);

    // Halation: light that passed the emulsion and came back from the film base. Only bright areas next
    // to dark ones show it.
    float2 reach = 3.0 / size;
    float left = luminance(input.sample(linearSampler, uv - float2(reach.x, 0)).rgb);
    float right = luminance(input.sample(linearSampler, uv + float2(reach.x, 0)).rgb);
    float up = luminance(input.sample(linearSampler, uv - float2(0, reach.y)).rgb);
    float down = luminance(input.sample(linearSampler, uv + float2(0, reach.y)).rgb);
    float y = luminance(color);
    float edge = smoothstep(0.08, 0.45, y - gain * min(min(left, right), min(up, down)));
    float bright = smoothstep(0.45, 0.95, y);
    halation.write(float4(float3(y * bright * edge), 1.0), gid);
}

// MARK: Grade

/// Every range of colour by itself. The hue is turned around the grey axis, so grey stays grey and nothing jumps at the borders.
static float3 singleColours(float3 c, constant float4 *ranges) {
    float top = max(c.r, max(c.g, c.b));
    float low = min(c.r, min(c.g, c.b));
    float chroma = top - low;
    if (chroma < 1e-5 || top < 1e-5) { return c; }
    float sector = top == c.r ? (c.g - c.b) / chroma : top == c.g ? (c.b - c.r) / chroma + 2.0 : (c.r - c.g) / chroma + 4.0;
    // In light the steps between the colours are uneven; the eye sees them as on a display.
    float3 seen = linearToSrgb(saturate(c / max(top, 1.0)));
    float seenTop = max(seen.r, max(seen.g, seen.b));
    float seenChroma = seenTop - min(seen.r, min(seen.g, seen.b));
    if (seenChroma > 1e-5) {
        sector = seenTop == seen.r ? (seen.g - seen.b) / seenChroma : seenTop == seen.g ? (seen.b - seen.r) / seenChroma + 2.0 : (seen.r - seen.g) / seenChroma + 4.0;
    }
    float hue = fmod(sector * 60.0 + 360.0, 360.0);
    // Between two middles both ranges take part.
    float3 change = float3(0.0);
    for (int i = 0; i < 8; i++) {
        float from = ranges[i].x;
        float to = i < 7 ? ranges[i + 1].x : 360.0;
        if (hue >= from && hue < to) {
            float t = smoothstep(0.0, 1.0, (hue - from) / (to - from));
            change = mix(ranges[i].yzw, ranges[(i + 1) % 8].yzw, t);
            break;
        }
    }
    // Almost grey: noise must not get coloured patches.
    float weight = smoothstep(0.04, 0.20, seenChroma / max(seenTop, 1e-4));
    float angle = change.x * weight * M_PI_F / 180.0;
    float3 axis = float3(0.57735);
    float before = luminance(c);
    c = c * cos(angle) + cross(axis, c) * sin(angle) + axis * dot(axis, c) * (1.0 - cos(angle));
    c *= before / max(luminance(max(c, 0.0)), 1e-5);
    float grey = luminance(c);
    c = mix(float3(grey), c, 1.0 + change.y * weight);
    return max(c * pow(2.0, change.z * weight * 1.2), 0.0);
}

kernel void filmGrade(texture2d<float, access::read> input [[texture(0)]],
                      texture2d<float, access::sample> bloom [[texture(1)]],
                      texture2d<float, access::sample> halation [[texture(2)]],
                      texture3d<float, access::sample> lut [[texture(3)]],
                      texture2d<float, access::write> output [[texture(4)]],
                      constant KadrLookUniforms &u [[buffer(0)]],
                      constant float4 *hues [[buffer(1)]],
                      uint2 gid [[thread_position_in_grid]]) {
    float2 uv = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
    float4 pixel = input.read(gid);
    if (pixel.a <= 0.0) {
        output.write(float4(0.0), gid);
        return;
    }
    float3 original = pixel.rgb / pixel.a;
    if (uv.x < u.compareSplit) {
        output.write(pixel, gid);
        return;
    }

    float3 c = original * pow(2.0, u.exposureEV);
    c = whiteBalance(c, u.temperature, u.tint);
    c = shadowsAndHighlights(c, u.shadows, u.highlights);
    c = contrastAroundGrey(c, u.contrast);
    c = splitTone(c, u.shadowWarmth, u.highlightWarmth);
    c = max(mix(float3(luminance(c)), c, u.saturation), 0.0);
    if (u.usesHues > 0) { c = singleColours(c, hues); }
    if (u.usesWheels > 0) { c = colorWheels(c, u); }

    // Unused glow buffers are uninitialised, so they must not be read. Black and white keeps a neutral glow.
    if (u.bloom > 0.0) {
        float3 light = bloom.sample(linearSampler, uv).rgb;
        c += mix(float3(luminance(light)), light, saturate(u.saturation)) * u.bloom * 0.9;
    }
    if (u.halation > 0.0) {
        float3 tint = mix(float3(0.42), float3(1.0, 0.30, 0.10), saturate(u.saturation));
        c += halation.sample(linearSampler, uv).r * tint * u.halation * 1.3;
    }

    // Optical falloff of a lens (cos^4 shape), never pure black corners.
    float2 fromCenter = (uv - 0.5) * float2(u.aspect, 1.0) / length(float2(u.aspect, 1.0) * 0.5);
    float cosine = 1.0 / (1.0 + dot(fromCenter, fromCenter) * 0.75);
    c *= mix(1.0, cosine * cosine, u.vignette);

    // Values above 1 must roll off before the display limits them.
    c = mix(rollOffHighlights(c), acesFilmic(c * 0.8), u.acesMix);

    float3 display = linearToSrgb(saturate(c));
    if (u.lutMix > 0.0) {
        display = saturate(mix(display, sampleLUT(lut, display, u), u.lutMix));
    }

    if (u.grain > 0.0) {
        float luma = dot(display, float3(0.2126, 0.7152, 0.0722));
        float response = clamp(4.0 * luma * (1.0 - luma) + 0.15, 0.0, 1.0);
        float2 p = float2(gid) / u.grainScale;
        float mono = grainNoise(p, u.frameIndex, 0) * 0.7 + grainNoise(p * 0.53 + 17.0, u.frameIndex, 1) * 0.5;
        float3 chroma = float3(grainNoise(p + 31.0, u.frameIndex, 1), grainNoise(p + 57.0, u.frameIndex, 2),
                               grainNoise(p + 83.0, u.frameIndex, 3));
        display = saturate(display + mix(float3(mono), chroma, u.grainChroma) * u.grain * response * 0.16);
    }

    // Thin line at the before/after border.
    float lineWidth = 1.5 / float(output.get_width());
    if (u.compareSplit > 0.0 && uv.x - u.compareSplit < lineWidth) { display = float3(0.96, 0.92, 0.85); }
    output.write(float4(srgbToLinear(display) * pixel.a, pixel.a), gid);
}
