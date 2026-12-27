#include "ShaderFunctions.h"

// MARK: Person matte

/// alpha_t = k * alpha_now + (1 - k) * alpha_prev. `k` is 1 after a cut, which resets the filter.
kernel void matteTemporal(texture2d<float, access::sample> current [[texture(0)]],
                          texture2d<float, access::sample> previous [[texture(1)]],
                          texture2d<float, access::write> output [[texture(2)]],
                          constant float &k [[buffer(0)]],
                          uint2 gid [[thread_position_in_grid]]) {
    float2 size = float2(output.get_width(), output.get_height());
    float2 uv = (float2(gid) + 0.5) / size;
    // Small cross-shaped blur: feathers the staircase of the low resolution mask.
    float2 texel = 1.0 / size;
    float now = current.sample(linearSampler, uv).r * 0.4;
    now += current.sample(linearSampler, uv + float2(texel.x, 0)).r * 0.15;
    now += current.sample(linearSampler, uv - float2(texel.x, 0)).r * 0.15;
    now += current.sample(linearSampler, uv + float2(0, texel.y)).r * 0.15;
    now += current.sample(linearSampler, uv - float2(0, texel.y)).r * 0.15;
    float before = previous.sample(linearSampler, uv).r;
    output.write(float4(mix(before, now, k)), gid);
}

// MARK: Compositing
// Text and shadows blend in display space: soft edges and low opacity look the way they were designed.

kernel void compositeText(texture2d<float, access::read> base [[texture(0)]],
                          texture2d<float, access::sample> text [[texture(1)]],
                          texture2d<float, access::sample> mask [[texture(2)]],
                          texture2d<float, access::write> output [[texture(3)]],
                          constant KadrTextUniforms &u [[buffer(0)]],
                          uint2 gid [[thread_position_in_grid]]) {
    float3 color = base.read(gid).rgb;
    float2 size = float2(text.get_width(), text.get_height());
    float2 position = applyAffine(u.textMatrix, u.textOffset, float2(gid) + 0.5);
    if (all(position >= 0.0) && all(position <= size)) {
        float4 ink = text.sample(linearSampler, position / size) * u.opacity;
        if (u.isBehindSpeaker != 0) {
            float2 uv = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
            float person = mask.sample(linearSampler, mirrorToEdge(applyAffine(u.maskMatrix, u.maskOffset, uv))).r;
            ink *= 1.0 - smoothstep(0.25, 0.75, person);
        }
        if (ink.a > 0.0) {
            float3 shown = linearToSrgb(color);
            if (u.shade != 0.0) {
                // Where the letters can be read anyway the film stays as it is.
                float light = dot(shown, float3(0.30, 0.59, 0.11));
                ink *= u.shade > 0.0 ? smoothstep(0.42, 0.74, light) : 1.0 - smoothstep(0.30, 0.62, light);
            }
            color = srgbToLinear(shown * (1.0 - ink.a) + ink.rgb);
        }
    }
    output.write(float4(color, 1.0), gid);
}

static float roundedBox(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - halfSize + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

static float3 labFromLinear(float3 c) {
    float3 cone = float3(dot(c, float3(0.4122214708, 0.5363325363, 0.0514459929)), dot(c, float3(0.2119034982, 0.6806995451, 0.1073969566)), dot(c, float3(0.0883024619, 0.2817188376, 0.6299787005)));
    cone = pow(max(cone, 0.0), 1.0 / 3.0);
    return float3(dot(cone, float3(0.2104542553, 0.7936177850, -0.0040720468)), dot(cone, float3(1.9779984951, -2.4285922050, 0.4505937099)), dot(cone, float3(0.0259040371, 0.7827717662, -0.8086757660)));
}

static float3 linearFromLab(float3 lab) {
    float3 cone = float3(lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z, lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z, lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z);
    cone = cone * cone * cone;
    return saturate(float3(dot(cone, float3(4.0767416621, -3.3077115913, 0.2309699292)), dot(cone, float3(-1.2684380046, 2.6097574011, -0.3413193965)), dot(cone, float3(-0.0041960863, -0.7034186147, 1.7076147010))));
}

/// Every main colour of a drawing takes its shades along to its new place; the same rule as `ElementColors.apply`.
static float3 recoloured(float3 color, constant float4 *swaps) {
    float3 lab = labFromLinear(color);
    float sum = 0.002;
    float3 shift = 0.0;
    for (int i = 0; i < int(swaps[0].x); i++) {
        float3 away = lab - swaps[1 + i].xyz;
        float weight = exp(-dot(away * away, float3(0.5, 4.0, 4.0)) / 0.02);
        sum += weight;
        shift += weight * swaps[9 + i].xyz;
    }
    lab += shift / sum;
    lab.x = saturate(lab.x);
    return linearFromLab(lab);
}

/// Screenshot, photo, PiP or split-screen half: rounded SDF frame, layered soft shadow, optional hairline.
kernel void compositeOverlay(texture2d<float, access::read> base [[texture(0)]],
                             texture2d<float, access::sample> content [[texture(1)]],
                             texture2d<float, access::write> output [[texture(2)]],
                             texture2d<float, access::sample> blurred [[texture(3)]],
                             constant KadrOverlayUniforms &u [[buffer(0)]],
                             constant float4 *swaps [[buffer(1)]],
                             uint2 gid [[thread_position_in_grid]]) {
    float3 color = base.read(gid).rgb;
    float2 pixel = float2(gid) + 0.5;
    float2 halfSize = u.rect.zw * 0.5;
    float2 center = u.rect.xy + halfSize;
    // Into the straight coordinates of the frame.
    float2x2 turn = float2x2(float2(u.axis.x, -u.axis.y), float2(u.axis.y, u.axis.x));
    float2 local = turn * (pixel - center);
    float distance = roundedBox(local, halfSize, u.cornerRadius);

    if (u.shadow > 0.0) {
        // Contact, body and ambient layers: each wider, lower and fainter than the one before.
        float unit = min(u.rect.z, u.rect.w);
        float shade = 0.0;
        const float spread[3] = { 0.015, 0.05, 0.14 };
        const float drop[3] = { 0.004, 0.018, 0.045 };
        const float weight[3] = { 0.30, 0.36, 0.34 };
        for (int i = 0; i < 3; i++) {
            float d = roundedBox(turn * (pixel - center - float2(0, drop[i] * unit)), halfSize, u.cornerRadius);
            float falloff = 1.0 - smoothstep(-spread[i] * unit, spread[i] * unit, d);
            shade += falloff * falloff * weight[i];
        }
        color = srgbToLinear(linearToSrgb(color) * (1.0 - shade * u.shadow * u.opacity));
    }

    float coverage = saturate(0.5 - distance);
    // A drawing that flies in is drawn out along its way, as a camera would see it.
    float2 way = turn * u.smear;
    bool isFast = dot(u.smear, u.smear) > 2.25;
    if (isFast) { coverage = distance < length(u.smear) ? 1.0 : 0.0; }
    if (u.reveal != 0) {
        // Drawn little by little, with a soft edge.
        float2 at = local / u.rect.zw + 0.5;
        float place = at.x;
        if (u.reveal == 2) { place = 1.0 - at.x; }
        if (u.reveal == 3) { place = 1.0 - at.y; }
        if (u.reveal == 4) { place = fract(atan2(at.x - 0.5, 0.5 - at.y) / (2.0 * M_PI_F) + 1.0); }
        coverage *= saturate((u.drawn * 1.03 - place) / 0.03);
    }
    if (coverage > 0.0) {
        float2 uv = local / u.rect.zw + 0.5;
        float4 texel = 0.0;
        if (isFast) {
            for (int i = 0; i < 12; i++) {
                float2 spot = local + way * ((float(i) + 0.5) / 12.0 - 0.5);
                texel += content.sample(linearSampler, spot / u.rect.zw + 0.5) * saturate(0.5 - roundedBox(spot, halfSize, u.cornerRadius));
            }
            texel /= 12.0;
        } else { texel = content.sample(linearSampler, uv); }
        if (u.tint.w > 0.0 && texel.a > 0.001) {
            // The main tone of the drawing becomes the colour; darker parts go to black, lighter ones to white.
            float light = dot(linearToSrgb(saturate(texel.rgb / texel.a)), float3(0.30, 0.59, 0.11));
            float3 tint = linearToSrgb(u.tint.rgb);
            float3 toned = light <= u.tint.w ? tint * (light / u.tint.w) : mix(tint, float3(1.0), (light - u.tint.w) / max(1.0 - u.tint.w, 0.01));
            texel.rgb = srgbToLinear(toned) * texel.a;
        } else if (swaps[0].x > 0.0 && texel.a > 0.001) {
            texel.rgb = recoloured(saturate(texel.rgb / texel.a), swaps) * texel.a;
        }
        if (u.isFrosted != 0 && texel.a > 0.001) {
            // Everything but the soft edge is glass, however thin its colour is.
            float glass = smoothstep(0.02, 0.3, texel.a) * coverage * u.opacity;
            float2 spot = pixel / float2(base.get_width(), base.get_height());
            color = mix(color, blurred.sample(linearSampler, spot).rgb, glass);
        }
        float alpha = texel.a * coverage * u.opacity;
        if (u.isScreen == 2) {
            // White paper disappears, ink stays.
            float3 ink = linearToSrgb(saturate(texel.rgb / max(texel.a, 0.001)));
            color = srgbToLinear(linearToSrgb(saturate(color)) * mix(float3(1.0), ink, alpha));
        } else if (u.isScreen != 0) {
            // In display values, as every editor does it: effects are made for that.
            float3 light = linearToSrgb(saturate(texel.rgb)) * coverage * u.opacity;
            color = srgbToLinear(1.0 - (1.0 - linearToSrgb(saturate(color))) * (1.0 - light));
        } else {
            color = color * (1.0 - alpha) + texel.rgb * coverage * u.opacity;
        }
        if (u.borderWidth > 0.0) {
            float line = saturate(distance + u.borderWidth + 0.5) * saturate(0.5 - distance);
            color = mix(color, float3(0.92, 0.88, 0.80), line * 0.55 * u.opacity);
        }
    }
    output.write(float4(color, 1.0), gid);
}
