#include "ShaderFunctions.h"

// MARK: Decoding

/// Any source frame (8/10-bit YCbCr or RGB, SDR or HDR) -> linear Rec.709, premultiplied alpha.
kernel void decodeFrame(texture2d<float, access::sample> plane0 [[texture(0)]],
                        texture2d<float, access::sample> plane1 [[texture(1)]],
                        texture2d<float, access::write> output [[texture(2)]],
                        constant KadrDecodeUniforms &u [[buffer(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
    float2 position = (float2(gid) + 0.5) / float2(output.get_width(), output.get_height());
    float2 uv = applyAffine(u.uvMatrix, u.uvOffset, position);
    float coverage = u.opacity;
    if (u.mirrorEdges == 0) {
        // Distance to the border in output pixels gives smooth edges at any angle.
        float2 perPixel = float2(abs(u.uvMatrix.x) / output.get_width() + abs(u.uvMatrix.z) / output.get_height(),
                                 abs(u.uvMatrix.y) / output.get_width() + abs(u.uvMatrix.w) / output.get_height());
        float2 inside = min(uv - u.limits.xy, u.limits.zw - uv) / max(perPixel, 1e-9) + 0.5;
        coverage *= saturate(min(inside.x, inside.y));
        if (coverage <= 0.0) {
            output.write(float4(0.0), gid);
            return;
        }
    }
    uv = mirrorToEdge(applyAffine(u.steadyMatrix, u.steadyOffset, uv));

    float3 rgb;
    float alpha = 1.0;
    if (u.isRGB != 0) {
        float4 texel = plane0.sample(linearSampler, uv);
        alpha = texel.a;
        rgb = alpha > 0.0 ? texel.rgb / alpha : float3(0);
    } else {
        float3 yuv = float3(plane0.sample(linearSampler, uv).r, plane1.sample(linearSampler, uv).rg);
        rgb = u.yuvToRGB * (yuv - u.yuvOffset);
    }

    float3 linear;
    if (u.transfer == 1) {
        // HLG system gamma for a 1000 nit reference display, scaled so that graphics white (203 nits) = 1.
        float3 scene = hlgToScene(rgb);
        float y = dot(scene, float3(0.2627, 0.6780, 0.0593));
        linear = scene * pow(max(y, 1e-6), 0.2) * (1000.0 / 203.0);
        linear = max(u.toRec709 * linear, 0.0);
    } else if (u.transfer == 2) {
        linear = max(u.toRec709 * (pqToNits(rgb) / 203.0), 0.0);
    } else if (u.transfer == 3) {
        linear = max(u.toRec709 * appleLogToLinear(rgb), 0.0);
    } else {
        linear = max(u.toRec709 * srgbToLinear(rgb), 0.0);
    }
    if (u.isCorrected != 0) {
        // Before the highlights are compressed, so darkening an HDR shot brings the sky back.
        linear *= pow(2.0, u.correction.x);
        linear = whiteBalance(linear, u.correction.y, u.correction.z);
        linear = contrastAroundGrey(linear, u.correction.w);
        linear = max(mix(float3(luminance(linear)), linear, u.clipSaturation), 0.0);
    }
    if (u.transfer != 0) { linear = compressHDR(linear, u.transfer == 3 ? 12.0 : 1000.0 / 203.0); }
    output.write(float4(linear * alpha, alpha) * coverage, gid);
}

// MARK: Separable blur

/// 13-tap Gaussian (sigma ~ 3 texels) with 7 bilinear samples. Runs once per axis.
kernel void gaussianBlur(texture2d<float, access::sample> input [[texture(0)]],
                         texture2d<float, access::write> output [[texture(1)]],
                         constant float2 &axis [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    const float offsets[4] = { 0.0, 1.4584, 3.4039, 5.3518 };
    const float weights[4] = { 0.1370, 0.2393, 0.1394, 0.0528 };
    float2 size = float2(output.get_width(), output.get_height());
    float2 uv = (float2(gid) + 0.5) / size;
    float2 stepUV = axis / size;
    float3 sum = input.sample(linearSampler, uv).rgb * weights[0];
    float total = weights[0];
    for (int i = 1; i < 4; i++) {
        sum += (input.sample(linearSampler, uv + stepUV * offsets[i]).rgb
              + input.sample(linearSampler, uv - stepUV * offsets[i]).rgb) * weights[i];
        total += 2.0 * weights[i];
    }
    output.write(float4(sum / total, 1.0), gid);
}

// MARK: Output

/// Linear light -> display values, with triangular dither of half a code value against banding.
kernel void encodeOutput(texture2d<float, access::read> input [[texture(0)]],
                         texture2d<float, access::write> output [[texture(1)]],
                         constant uint &frameIndex [[buffer(0)]],
                         constant float &codeValue [[buffer(1)]],
                         uint2 gid [[thread_position_in_grid]]) {
    float3 color = linearToSrgb(input.read(gid).rgb);
    float noise = 0.5 * (cellNoise(int2(gid), frameIndex, 2) + cellNoise(int2(gid), frameIndex, 3));
    output.write(float4(saturate(color + noise * 0.5 * codeValue), 1.0), gid);
}

// MARK: Preview

struct PreviewVertex {
    float4 position [[position]];
    float2 uv;
};

/// Fullscreen triangle strip, scaled to keep the aspect ratio of the film.
vertex PreviewVertex previewVertex(uint id [[vertex_id]], constant float2 &scale [[buffer(0)]]) {
    float2 corner = float2(id & 1, id >> 1);
    PreviewVertex out;
    out.position = float4((corner * 2.0 - 1.0) * scale, 0, 1);
    out.uv = float2(corner.x, 1.0 - corner.y);
    return out;
}

fragment float4 previewFragment(PreviewVertex in [[stage_in]], texture2d<float> frame [[texture(0)]]) {
    return float4(frame.sample(linearSampler, in.uv).rgb, 1.0);
}
