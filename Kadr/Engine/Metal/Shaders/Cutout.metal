#include "ShaderFunctions.h"

/// Hue and saturation of a display colour, independent of its brightness: a shadow on the screen stays screen.
static float2 chromaDirection(float3 rgb) {
    float y = dot(rgb, float3(0.299, 0.587, 0.114));
    return float2((rgb.b - y) * 0.564, (rgb.r - y) * 0.713) / max(y, 0.1);
}

/// Multiplies the picture by a matte: person mask (mode 1) or distance from the key colour (mode 2).
kernel void cutoutMatte(texture2d<float, access::read> input [[texture(0)]],
                        texture2d<float, access::sample> mask [[texture(1)]],
                        texture2d<float, access::write> output [[texture(2)]],
                        constant KadrCutoutUniforms &u [[buffer(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
    float4 color = input.read(gid);
    float matte = 1.0;
    if (u.mode == 1) {
        float2 position = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
        float person = mask.sample(linearSampler, mirrorToEdge(applyAffine(u.maskMatrix, u.maskOffset, position))).r;
        float middle = 0.5 - u.edge * 0.35;
        float width = 0.08 + u.softness * 0.34;
        matte = smoothstep(middle - width, middle + width, person);
    } else if (u.mode == 2 && color.a > 0.0) {
        float3 display = linearToSrgb(saturate(color.rgb / color.a));
        float2 key = chromaDirection(u.key);
        float distance = length(chromaDirection(display) - key) / max(length(key), 0.02);
        float start = max(u.tolerance - u.edge * 0.2, 0.02);
        matte = smoothstep(start, start + 0.04 + u.softness * 0.7, distance);
        // Light reflected by the screen: its colour never exceeds the stronger of the other two.
        if (u.key.g >= u.key.b) { display.g = min(display.g, max(display.r, display.b)); }
        else { display.b = min(display.b, max(display.r, display.g)); }
        color.rgb = srgbToLinear(display) * color.a;
    }
    output.write(color * matte, gid);
}

/// Puts the picture on a blurred copy, another picture or a colour.
kernel void compositeBackdrop(texture2d<float, access::read> input [[texture(0)]],
                              texture2d<float, access::sample> backdrop [[texture(1)]],
                              texture2d<float, access::write> output [[texture(2)]],
                              constant KadrBackdropUniforms &u [[buffer(0)]],
                              uint2 gid [[thread_position_in_grid]]) {
    float4 color = input.read(gid);
    float2 uv = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
    float3 behind = u.usesTexture != 0 ? backdrop.sample(linearSampler, uv).rgb * u.dim : srgbToLinear(u.color.rgb);
    output.write(float4(color.rgb + behind * (1.0 - color.a), 1.0), gid);
}
