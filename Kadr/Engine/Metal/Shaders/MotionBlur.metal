#include "ShaderFunctions.h"

/// Directional blur (180 degree shutter along the velocity) plus radial blur and scale, for transitions.
/// Works in linear light: bright points leave bright streaks, as on film.
kernel void motionBlur(texture2d<float, access::sample> input [[texture(0)]],
                       texture2d<float, access::write> output [[texture(1)]],
                       constant KadrBlurUniforms &u [[buffer(0)]],
                       uint2 gid [[thread_position_in_grid]]) {
    const int count = 16;
    float2 uv = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
    float2 fromCenter = uv - 0.5;
    float jitter = cellNoise(int2(gid), 0, 0) * 0.5;  // turns banding between samples into fine noise
    float3 sum = 0.0;
    for (int i = 0; i < count; i++) {
        float t = (float(i) + 0.5 + jitter) / float(count) - 0.5;
        float scale = (1.0 / u.zoom) * (1.0 + u.radial * t);
        sum += input.sample(linearSampler, mirrorToEdge(0.5 + fromCenter * scale + u.direction * t)).rgb;
    }
    output.write(float4(sum / float(count), 1.0), gid);
}
