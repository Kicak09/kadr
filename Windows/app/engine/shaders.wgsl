// The kernels of Kadr/Engine/Metal/Shaders for WebGPU, with the same names, places and numbers.
// The structures repeat ShaderTypes.h: a simd_float3 takes 16 bytes there, so a number behind one needs @size(16).

@group(0) @binding(0) var t0: texture_2d<f32>;
@group(0) @binding(1) var t1: texture_2d<f32>;
@group(0) @binding(2) var t2: texture_2d<f32>;
@group(0) @binding(3) var t3: texture_2d<f32>;
@group(0) @binding(3) var lut: texture_3d<f32>;
@group(0) @binding(1) var o1: texture_storage_2d<rgba16float, write>;
@group(0) @binding(2) var o2: texture_storage_2d<rgba16float, write>;
@group(0) @binding(3) var o3: texture_storage_2d<rgba16float, write>;
@group(0) @binding(4) var o4: texture_storage_2d<rgba16float, write>;
@group(0) @binding(1) var shown: texture_storage_2d<rgba8unorm, write>;
@group(0) @binding(8) var smooth_: sampler;

struct Decode {
  uvMatrix: vec4f, uvOffset: vec2f, steadyMatrix: vec4f, steadyOffset: vec2f, limits: vec4f,
  yuvToRGB: mat3x3f, @size(16) yuvOffset: vec3f, toRec709: mat3x3f,
  transfer: u32, isRGB: u32, mirrorEdges: u32, opacity: f32, isCorrected: u32, clipSaturation: f32, correction: vec4f, clipTones: vec2f,
}
struct Transition { kind: u32, progress: f32, aspect: f32, blur: f32, isGraded: f32 }
struct Blur { direction: vec2f, radial: f32, zoom: f32 }
struct Look {
  exposureEV: f32, temperature: f32, tint: f32, highlights: f32, shadows: f32, contrast: f32, saturation: f32, vignette: f32,
  halation: f32, bloom: f32, grain: f32, grainChroma: f32, acesMix: f32, shadowWarmth: f32, highlightWarmth: f32, lutMix: f32,
  @size(16) lutMin: vec3f, @size(16) lutMax: vec3f, @size(16) lift: vec3f, @size(16) gamma: vec3f, @size(16) gain: vec3f,
  usesWheels: u32, usesHues: u32, frameIndex: u32, compareSplit: f32, aspect: f32, grainScale: f32,
}
struct Overlay {
  rect: vec4f, cornerRadius: f32, shadow: f32, borderWidth: f32, opacity: f32, axis: vec2f, isScreen: u32, reveal: u32, tint: vec4f, drawn: f32, smear: vec2f, isFrosted: u32,
}
struct Words { textMatrix: vec4f, textOffset: vec2f, opacity: f32, isBehindSpeaker: u32, maskMatrix: vec4f, maskOffset: vec2f, shade: f32 }
struct Cut { maskMatrix: vec4f, maskOffset: vec2f, @size(16) key: vec3f, tolerance: f32, softness: f32, edge: f32, mode: u32 }
struct Behind { color: vec4f, dim: f32, usesTexture: u32 }
struct Effect {
  rect: vec4f, maskMatrix: vec4f, maskOffset: vec2f, axis: vec2f, kind: u32, area: u32, isOutside: u32, sparesPerson: u32,
  amount: f32, dim: f32, softness: f32, cell: f32, zoom: f32, presence: f32,
}

@group(0) @binding(5) var<uniform> decode: Decode;
@group(0) @binding(5) var<uniform> transition: Transition;
@group(0) @binding(5) var<uniform> blur: Blur;
@group(0) @binding(5) var<uniform> look: Look;
@group(0) @binding(5) var<uniform> overlay: Overlay;
@group(0) @binding(5) var<uniform> words: Words;
@group(0) @binding(5) var<uniform> cut: Cut;
@group(0) @binding(5) var<uniform> behindIt: Behind;
@group(0) @binding(5) var<uniform> effect: Effect;
@group(0) @binding(5) var<uniform> axis: vec4f;
@group(0) @binding(5) var<uniform> frameIndex: vec4u;
@group(0) @binding(6) var<uniform> codeValue: vec4f;
@group(0) @binding(7) var<uniform> level: vec4f;
@group(0) @binding(6) var<uniform> hues: array<vec4f, 8>;
@group(0) @binding(6) var<uniform> swaps: array<vec4f, 17>;

const pi = 3.14159265;

// MARK: Transfer functions

fn srgbToLinear(color: vec3f) -> vec3f {
  let c = max(color, vec3f(0));
  return select(pow((c + 0.055) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045));
}
fn linearToSrgb(color: vec3f) -> vec3f {
  let c = max(color, vec3f(0));
  return select(1.055 * pow(c, vec3f(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3f(0.0031308));
}
fn luminance(c: vec3f) -> f32 { return dot(c, vec3f(0.2126, 0.7152, 0.0722)); }
fn top3(c: vec3f) -> f32 { return max(c.r, max(c.g, c.b)); }

fn shadowsAndHighlights(c: vec3f, shadows: f32, highlights: f32) -> vec3f {
  let y = sqrt(saturate(luminance(c)));
  let shadowMask = 1.0 - smoothstep(0.0, 0.55, y);
  let highlightMask = smoothstep(0.45, 1.0, y);
  return c * pow(2.0, shadows * 1.6 * shadowMask + highlights * 1.2 * highlightMask);
}
fn appleLogToLinear(v: vec3f) -> vec3f {
  const r0 = -0.05641088; const rt = 0.01; const c = 47.28711236; const beta = 0.00964052; const gamma = 0.08550479; const delta = 0.69336945;
  const pt = c * (rt - r0) * (rt - r0);
  let bright = exp2((v - delta) / gamma) - beta;
  let dark = sqrt(max(v, vec3f(0)) / c) + r0;
  return select(dark, bright, v >= vec3f(pt));
}
fn hlgToScene(signal: vec3f) -> vec3f {
  let e = saturate(signal);
  const a = 0.17883277; const b = 0.28466892; const c = 0.55991073;
  return select((exp((e - c) / a) + b) / 12.0, e * e / 3.0, e <= vec3f(0.5));
}
fn pqToNits(e: vec3f) -> vec3f {
  const m1 = 0.1593017578125; const m2 = 78.84375; const c1 = 0.8359375; const c2 = 18.8515625; const c3 = 18.6875;
  let p = pow(saturate(e), vec3f(1.0 / m2));
  return 10000.0 * pow(max(p - c1, vec3f(0)) / (c2 - c3 * p), vec3f(1.0 / m1));
}

// MARK: Tone curves

fn rollOffHighlights(c: vec3f) -> vec3f {
  const knee = 0.88; const room = 1.0 - knee;
  let peak = top3(c);
  if (peak <= knee) { return c; }
  let mapped = knee + room * (1.0 - exp(-(peak - knee) / room));
  return mix(c * (mapped / peak), vec3f(mapped), smoothstep(2.0, 6.0, peak) * 0.35);
}
fn compressHDR(c: vec3f, top: f32) -> vec3f {
  const knee = 0.7; const room = 1.0 - knee;
  let white = (top - knee) / room;
  let peak = top3(c);
  if (peak <= knee) { return c; }
  let t = min((peak - knee) / room, white);
  let mapped = knee + room * t * (1.0 + t / (white * white)) / (1.0 + t);
  return mix(c * (mapped / peak), vec3f(mapped), smoothstep(2.0, 6.0, peak) * 0.35);
}
fn acesFilmic(x: vec3f) -> vec3f { return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)); }

// MARK: Correction

fn whiteBalance(c: vec3f, temperature: f32, tint: f32) -> vec3f {
  let gain = pow(vec3f(2.0), vec3f(0.55 * temperature + 0.18 * tint, -0.35 * tint, -0.70 * temperature + 0.18 * tint));
  let balanced = c * gain;
  return balanced * (luminance(c) / max(luminance(balanced), 1e-5));
}
fn contrastAroundGrey(c: vec3f, contrast: f32) -> vec3f {
  let y = max(luminance(c), 1e-5);
  return c * (0.18 * pow(y / 0.18, contrast) / y);
}

// MARK: Sampling

fn mirrorToEdge(uv: vec2f) -> vec2f { return 1.0 - abs(1.0 - fract(uv * 0.5) * 2.0); }
fn applyAffine(m: vec4f, offset: vec2f, p: vec2f) -> vec2f { return vec2f(m.x * p.x + m.z * p.y, m.y * p.x + m.w * p.y) + offset; }

// MARK: Noise

fn hashU(value: u32) -> u32 {
  var x = value;
  x ^= x >> 16; x *= 0x7feb352du;
  x ^= x >> 15; x *= 0x846ca68bu;
  return x ^ (x >> 16);
}
fn cellNoise(cell: vec2i, frame: u32, channel: u32) -> f32 {
  let h = hashU(bitcast<u32>(cell.x) + hashU(bitcast<u32>(cell.y) + hashU(frame * 4u + channel)));
  return f32(h) * (2.0 / 4294967295.0) - 1.0;
}
fn grainNoise(p: vec2f, frame: u32, channel: u32) -> f32 {
  let base = floor(p);
  var f = p - base;
  f = f * f * (3.0 - 2.0 * f);
  let cell = vec2i(base);
  let top = mix(cellNoise(cell, frame, channel), cellNoise(cell + vec2i(1, 0), frame, channel), f.x);
  let bottom = mix(cellNoise(cell + vec2i(0, 1), frame, channel), cellNoise(cell + vec2i(1, 1), frame, channel), f.x);
  return mix(top, bottom, f.y);
}

// MARK: Decoding

fn area0(uv: vec2f, count: i32, across: vec2f, down: vec2f) -> vec4f {
  if (count == 1) { return textureSampleLevel(t0, smooth_, uv, 0); }
  var sum = vec4f(0);
  for (var y = 0; y < count; y++) {
    for (var x = 0; x < count; x++) {
      let place = (vec2f(f32(x), f32(y)) + 0.5) / f32(count) - 0.5;
      sum += textureSampleLevel(t0, smooth_, uv + across * place.x + down * place.y, 0);
    }
  }
  return sum / f32(count * count);
}
fn area1(uv: vec2f, count: i32, across: vec2f, down: vec2f) -> vec4f {
  if (count == 1) { return textureSampleLevel(t1, smooth_, uv, 0); }
  var sum = vec4f(0);
  for (var y = 0; y < count; y++) {
    for (var x = 0; x < count; x++) {
      let place = (vec2f(f32(x), f32(y)) + 0.5) / f32(count) - 0.5;
      sum += textureSampleLevel(t1, smooth_, uv + across * place.x + down * place.y, 0);
    }
  }
  return sum / f32(count * count);
}
fn taps(size: vec2f, across: vec2f, down: vec2f) -> i32 {
  let reach = max(length(across * size), length(down * size));
  if (reach <= 2.0) { return 1; }
  return clamp(i32(ceil(reach * 0.5)), 2, 5);
}

@compute @workgroup_size(8, 8) fn decodeFrame(@builtin(global_invocation_id) id: vec3u) {
  let u = decode;
  let gid = id.xy;
  let size = vec2f(textureDimensions(o2));
  if (any(gid >= textureDimensions(o2))) { return; }
  var uv = applyAffine(u.uvMatrix, u.uvOffset, (vec2f(gid) + 0.5) / size);
  var coverage = u.opacity;
  if (u.mirrorEdges == 0) {
    let perPixel = vec2f(abs(u.uvMatrix.x) / size.x + abs(u.uvMatrix.z) / size.y, abs(u.uvMatrix.y) / size.x + abs(u.uvMatrix.w) / size.y);
    let inside = min(uv - u.limits.xy, u.limits.zw - uv) / max(perPixel, vec2f(1e-9)) + 0.5;
    coverage *= saturate(min(inside.x, inside.y));
    if (coverage <= 0.0) { textureStore(o2, gid, vec4f(0)); return; }
  }
  uv = mirrorToEdge(applyAffine(u.steadyMatrix, u.steadyOffset, uv));
  let across = u.uvMatrix.xy / size.x;
  let down = u.uvMatrix.zw / size.y;
  let first = area0(uv, taps(vec2f(textureDimensions(t0)), across, down), across, down);
  var rgb: vec3f;
  var alpha = 1.0;
  if (u.isRGB != 0) {
    alpha = first.a;
    rgb = select(vec3f(0), first.rgb / max(alpha, 1e-6), alpha > 0.0);
  } else {
    let second = area1(uv, taps(vec2f(textureDimensions(t1)), across, down), across, down);
    rgb = u.yuvToRGB * (vec3f(first.r, second.rg) - u.yuvOffset);
  }
  var linear: vec3f;
  if (u.transfer == 1) {
    let scene = hlgToScene(rgb);
    let y = dot(scene, vec3f(0.2627, 0.6780, 0.0593));
    linear = max(u.toRec709 * (scene * pow(max(y, 1e-6), 0.2) * (1000.0 / 203.0)), vec3f(0));
  } else if (u.transfer == 2) {
    linear = max(u.toRec709 * (pqToNits(rgb) / 203.0), vec3f(0));
  } else if (u.transfer == 3) {
    linear = max(u.toRec709 * appleLogToLinear(rgb), vec3f(0));
  } else {
    linear = max(u.toRec709 * srgbToLinear(rgb), vec3f(0));
  }
  if (u.isCorrected != 0) {
    linear *= pow(2.0, u.correction.x);
    linear = whiteBalance(linear, u.correction.y, u.correction.z);
    linear = shadowsAndHighlights(linear, u.clipTones.x, u.clipTones.y);
    linear = contrastAroundGrey(linear, u.correction.w);
    linear = max(mix(vec3f(luminance(linear)), linear, u.clipSaturation), vec3f(0));
  }
  if (u.transfer != 0) { linear = compressHDR(linear, select(1000.0 / 203.0, 12.0, u.transfer == 3)); }
  textureStore(o2, gid, vec4f(linear * alpha, alpha) * coverage);
}

// MARK: Separable blur

@compute @workgroup_size(8, 8) fn gaussianBlur(@builtin(global_invocation_id) id: vec3u) {
  if (any(id.xy >= textureDimensions(o1))) { return; }
  let size = vec2f(textureDimensions(o1));
  let uv = (vec2f(id.xy) + 0.5) / size;
  let stepUV = axis.xy / size;
  var offsets = array<f32, 4>(0.0, 1.4584, 3.4039, 5.3518);
  var weights = array<f32, 4>(0.1370, 0.2393, 0.1394, 0.0528);
  var sum = textureSampleLevel(t0, smooth_, uv, 0).rgb * weights[0];
  var total = weights[0];
  for (var i = 1; i < 4; i++) {
    sum += (textureSampleLevel(t0, smooth_, uv + stepUV * offsets[i], 0).rgb + textureSampleLevel(t0, smooth_, uv - stepUV * offsets[i], 0).rgb) * weights[i];
    total += 2.0 * weights[i];
  }
  textureStore(o1, id.xy, vec4f(sum / total, 1.0));
}

// MARK: Output

@compute @workgroup_size(8, 8) fn encodeOutput(@builtin(global_invocation_id) id: vec3u) {
  if (any(id.xy >= textureDimensions(shown))) { return; }
  let color = linearToSrgb(textureLoad(t0, id.xy, 0).rgb) * level.x;
  let noise = 0.5 * (cellNoise(vec2i(id.xy), frameIndex.x, 2) + cellNoise(vec2i(id.xy), frameIndex.x, 3));
  textureStore(shown, id.xy, vec4f(saturate(color + noise * 0.5 * codeValue.x), 1.0));
}

// MARK: Transitions

@compute @workgroup_size(8, 8) fn motionBlur(@builtin(global_invocation_id) id: vec3u) {
  if (any(id.xy >= textureDimensions(o1))) { return; }
  let uv = (vec2f(id.xy) + 0.5) / vec2f(textureDimensions(o1));
  let fromCenter = uv - 0.5;
  let jitter = cellNoise(vec2i(id.xy), 0, 0) * 0.5;
  var sum = vec3f(0);
  for (var i = 0; i < 16; i++) {
    let t = (f32(i) + 0.5 + jitter) / 16.0 - 0.5;
    let scale = (1.0 / blur.zoom) * (1.0 + blur.radial * t);
    sum += textureSampleLevel(t0, smooth_, mirrorToEdge(0.5 + fromCenter * scale + blur.direction * t), 0).rgb;
  }
  textureStore(o1, id.xy, vec4f(sum / 16.0, 1.0));
}

@compute @workgroup_size(8, 8) fn transitionBlend(@builtin(global_invocation_id) id: vec3u) {
  let u = transition;
  if (any(id.xy >= textureDimensions(o2))) { return; }
  let uv = (vec2f(id.xy) + 0.5) / vec2f(textureDimensions(o2));
  let p = saturate(u.progress);
  var result = vec3f(0);
  if (u.kind == 5) {
    let jitter = fract(sin(dot(vec2f(id.xy), vec2f(12.9898, 78.233))) * 43758.5453) - 0.5;
    var sum = vec3f(0);
    for (var i = 0; i < 32; i++) {
      let along = ((f32(i) + 0.5 + jitter) / 32.0 - 0.5) * u.blur;
      let x = clamp(uv.x + p + along, 0.0005, 1.9995);
      if (x < 1.0) { sum += textureSampleLevel(t0, smooth_, vec2f(x, uv.y), 0).rgb; } else { sum += textureSampleLevel(t1, smooth_, vec2f(x - 1.0, uv.y), 0).rgb; }
    }
    result = sum / 32.0;
  } else if (u.kind == 8 || u.kind == 9) {
    let isLeft = u.kind == 8;
    let place = uv + select(vec2f(0, p), vec2f(p, 0), isLeft);
    let along = select(place.y, place.x, isLeft);
    let other = place - select(vec2f(0, 1), vec2f(1, 0), isLeft);
    if (along < 1.0) { result = textureSampleLevel(t0, smooth_, place, 0).rgb * (1.0 - 0.35 * p * smoothstep(0.9, 1.0, along)); } else { result = textureSampleLevel(t1, smooth_, other, 0).rgb; }
  } else {
    let a = textureSampleLevel(t0, smooth_, uv, 0).rgb;
    let b = textureSampleLevel(t1, smooth_, uv, 0).rgb;
    switch (u.kind) {
      case 1: { result = mix(a, b, p); }
      case 2: {
        let key = saturate(linearToSrgb(vec3f(luminance(b))).r);
        const feather = 0.45;
        let edge = (1.0 - key) * (1.0 - feather);
        result = mix(a, b, smoothstep(edge, edge + feather, p));
      }
      case 3: {
        let base = mix(a, b, smoothstep(0.35, 0.65, p));
        let flash = pow(max(sin(p * pi), 0.0), 3.0);
        let vignette = 1.0 - 0.45 * length((uv - 0.5) * vec2f(min(u.aspect, 1.0), min(1.0 / u.aspect, 1.0)));
        result = base * (1.0 + flash * 1.1) + vec3f(1.0, 0.78, 0.48) * flash * 0.55 * vignette;
        if (u.isGraded > 0.5) { result = mix(result, rollOffHighlights(result), saturate(flash * 4.0)); }
      }
      case 6: {
        let light = saturate(abs(p - 0.5) * 2.0 * 1.12 - 0.12);
        result = select(b, a, p < 0.5) * pow(light, 2.2);
      }
      case 10: {
        let edge = p * 1.36 - 0.18;
        result = mix(b, a, smoothstep(edge - 0.18, edge + 0.18, uv.x));
      }
      default: { result = mix(a, b, smoothstep(0.2, 0.8, p)); }
    }
  }
  textureStore(o2, id.xy, vec4f(result, 1.0));
}

// MARK: Glow

@compute @workgroup_size(8, 8) fn extractGlow(@builtin(global_invocation_id) id: vec3u) {
  if (any(id.xy >= textureDimensions(o1))) { return; }
  let size = vec2f(textureDimensions(o1));
  let uv = (vec2f(id.xy) + 0.5) / size;
  let texel = 1.0 / vec2f(textureDimensions(t0));
  let gain = pow(2.0, look.exposureEV);
  let color = (textureSampleLevel(t0, smooth_, uv + texel * vec2f(-1, -1), 0).rgb + textureSampleLevel(t0, smooth_, uv + texel * vec2f(1, -1), 0).rgb
    + textureSampleLevel(t0, smooth_, uv + texel * vec2f(-1, 1), 0).rgb + textureSampleLevel(t0, smooth_, uv + texel * vec2f(1, 1), 0).rgb) * 0.25 * gain;
  const threshold = 0.55; const knee = 0.35;
  let peak = top3(color);
  var soft = clamp(peak - threshold + knee, 0.0, 2.0 * knee);
  soft = soft * soft / (4.0 * knee);
  textureStore(o1, id.xy, vec4f(color * max(soft, peak - threshold) / max(peak, 1e-4), 1.0));
  let reach = 3.0 / size;
  let left = luminance(textureSampleLevel(t0, smooth_, uv - vec2f(reach.x, 0), 0).rgb);
  let right = luminance(textureSampleLevel(t0, smooth_, uv + vec2f(reach.x, 0), 0).rgb);
  let up = luminance(textureSampleLevel(t0, smooth_, uv - vec2f(0, reach.y), 0).rgb);
  let down = luminance(textureSampleLevel(t0, smooth_, uv + vec2f(0, reach.y), 0).rgb);
  let y = luminance(color);
  let edge = smoothstep(0.08, 0.45, y - gain * min(min(left, right), min(up, down)));
  textureStore(o2, id.xy, vec4f(vec3f(y * smoothstep(0.45, 0.95, y) * edge), 1.0));
}

// MARK: Grade

fn splitTone(c: vec3f, shadowWarmth: f32, highlightWarmth: f32) -> vec3f {
  let y = sqrt(saturate(luminance(c)));
  return whiteBalance(c, (shadowWarmth * (1.0 - smoothstep(0.0, 0.6, y)) + highlightWarmth * smoothstep(0.4, 1.0, y)) * 0.6, 0.0);
}
fn colorWheels(c: vec3f) -> vec3f {
  var v = pow(max(c, vec3f(0)), vec3f(1.0 / 2.2));
  v = v * look.gain + look.lift * (1.0 - saturate(v));
  return pow(pow(max(v, vec3f(0)), 1.0 / look.gamma), vec3f(2.2));
}
fn sectorOf(c: vec3f, top: f32, chroma: f32) -> f32 {
  if (top == c.r) { return (c.g - c.b) / chroma; }
  if (top == c.g) { return (c.b - c.r) / chroma + 2.0; }
  return (c.r - c.g) / chroma + 4.0;
}
fn singleColours(color: vec3f) -> vec3f {
  var c = color;
  let top = top3(c);
  let chroma = top - min(c.r, min(c.g, c.b));
  if (chroma < 1e-5 || top < 1e-5) { return c; }
  var sector = sectorOf(c, top, chroma);
  let seen = linearToSrgb(saturate(c / max(top, 1.0)));
  let seenTop = top3(seen);
  let seenChroma = seenTop - min(seen.r, min(seen.g, seen.b));
  if (seenChroma > 1e-5) { sector = sectorOf(seen, seenTop, seenChroma); }
  let hue = (sector * 60.0 + 360.0) % 360.0;
  var change = vec3f(0);
  for (var i = 0; i < 8; i++) {
    let start = hues[i].x;
    var end = 360.0;
    if (i < 7) { end = hues[i + 1].x; }
    if (hue >= start && hue < end) {
      change = mix(hues[i].yzw, hues[(i + 1) % 8].yzw, smoothstep(0.0, 1.0, (hue - start) / (end - start)));
      break;
    }
  }
  let weight = smoothstep(0.04, 0.20, seenChroma / max(seenTop, 1e-4));
  let angle = change.x * weight * pi / 180.0;
  let grey3 = vec3f(0.57735);
  let before = luminance(c);
  c = c * cos(angle) + cross(grey3, c) * sin(angle) + grey3 * dot(grey3, c) * (1.0 - cos(angle));
  c *= before / max(luminance(max(c, vec3f(0))), 1e-5);
  c = mix(vec3f(luminance(c)), c, 1.0 + change.y * weight);
  return max(c * pow(2.0, change.z * weight * 1.2), vec3f(0));
}

@compute @workgroup_size(8, 8) fn filmGrade(@builtin(global_invocation_id) id: vec3u) {
  let u = look;
  let gid = id.xy;
  if (any(gid >= textureDimensions(o4))) { return; }
  let uv = (vec2f(gid) + 0.5) / vec2f(textureDimensions(o4));
  let pixel = textureLoad(t0, gid, 0);
  if (pixel.a <= 0.0) { textureStore(o4, gid, vec4f(0)); return; }
  if (uv.x < u.compareSplit) { textureStore(o4, gid, pixel); return; }
  var c = pixel.rgb / pixel.a * pow(2.0, u.exposureEV);
  c = whiteBalance(c, u.temperature, u.tint);
  c = shadowsAndHighlights(c, u.shadows, u.highlights);
  c = contrastAroundGrey(c, u.contrast);
  c = splitTone(c, u.shadowWarmth, u.highlightWarmth);
  c = max(mix(vec3f(luminance(c)), c, u.saturation), vec3f(0));
  if (u.usesHues > 0) { c = singleColours(c); }
  if (u.usesWheels > 0) { c = colorWheels(c); }
  if (u.bloom > 0.0) {
    let light = textureSampleLevel(t1, smooth_, uv, 0).rgb;
    c += mix(vec3f(luminance(light)), light, saturate(u.saturation)) * u.bloom * 0.9;
  }
  if (u.halation > 0.0) {
    c += textureSampleLevel(t2, smooth_, uv, 0).r * mix(vec3f(0.42), vec3f(1.0, 0.30, 0.10), saturate(u.saturation)) * u.halation * 1.3;
  }
  let fromCenter = (uv - 0.5) * vec2f(u.aspect, 1.0) / length(vec2f(u.aspect, 1.0) * 0.5);
  let cosine = 1.0 / (1.0 + dot(fromCenter, fromCenter) * 0.75);
  c *= mix(1.0, cosine * cosine, u.vignette);
  c = mix(rollOffHighlights(c), acesFilmic(c * 0.8), u.acesMix);
  var display = linearToSrgb(saturate(c));
  if (u.lutMix > 0.0) {
    let size = f32(textureDimensions(lut).x);
    let position = saturate((display - u.lutMin) / (u.lutMax - u.lutMin));
    display = saturate(mix(display, textureSampleLevel(lut, smooth_, (position * (size - 1.0) + 0.5) / size, 0).rgb, u.lutMix));
  }
  if (u.grain > 0.0) {
    let luma = dot(display, vec3f(0.2126, 0.7152, 0.0722));
    let response = clamp(4.0 * luma * (1.0 - luma) + 0.15, 0.0, 1.0);
    let p = vec2f(gid) / u.grainScale;
    let mono = grainNoise(p, u.frameIndex, 0) * 0.7 + grainNoise(p * 0.53 + 17.0, u.frameIndex, 1) * 0.5;
    let chroma = vec3f(grainNoise(p + 31.0, u.frameIndex, 1), grainNoise(p + 57.0, u.frameIndex, 2), grainNoise(p + 83.0, u.frameIndex, 3));
    display = saturate(display + mix(vec3f(mono), chroma, u.grainChroma) * u.grain * response * 0.16);
  }
  if (u.compareSplit > 0.0 && uv.x - u.compareSplit < 1.5 / f32(textureDimensions(o4).x)) { display = vec3f(0.96, 0.92, 0.85); }
  textureStore(o4, gid, vec4f(srgbToLinear(display) * pixel.a, pixel.a));
}

// MARK: Cutout

fn chromaDirection(rgb: vec3f) -> vec2f {
  let y = dot(rgb, vec3f(0.299, 0.587, 0.114));
  return vec2f((rgb.b - y) * 0.564, (rgb.r - y) * 0.713) / max(y, 0.1);
}

@compute @workgroup_size(8, 8) fn cutoutMatte(@builtin(global_invocation_id) id: vec3u) {
  let u = cut;
  if (any(id.xy >= textureDimensions(o2))) { return; }
  var color = textureLoad(t0, id.xy, 0);
  var matte = 1.0;
  if (u.mode == 1) {
    let position = (vec2f(id.xy) + 0.5) / vec2f(textureDimensions(o2));
    let person = textureSampleLevel(t1, smooth_, mirrorToEdge(applyAffine(u.maskMatrix, u.maskOffset, position)), 0).r;
    let middle = 0.5 - u.edge * 0.35;
    let width = 0.08 + u.softness * 0.34;
    matte = smoothstep(middle - width, middle + width, person);
  } else if (u.mode == 2 && color.a > 0.0) {
    var display = linearToSrgb(saturate(color.rgb / color.a));
    let key = chromaDirection(u.key);
    let distance = length(chromaDirection(display) - key) / max(length(key), 0.02);
    let start = max(u.tolerance - u.edge * 0.2, 0.02);
    matte = smoothstep(start, start + 0.04 + u.softness * 0.7, distance);
    if (u.key.g >= u.key.b) { display.g = min(display.g, max(display.r, display.b)); } else { display.b = min(display.b, max(display.r, display.g)); }
    color = vec4f(srgbToLinear(display) * color.a, color.a);
  }
  textureStore(o2, id.xy, color * matte);
}

@compute @workgroup_size(8, 8) fn compositeBackdrop(@builtin(global_invocation_id) id: vec3u) {
  if (any(id.xy >= textureDimensions(o2))) { return; }
  let color = textureLoad(t0, id.xy, 0);
  let uv = (vec2f(id.xy) + 0.5) / vec2f(textureDimensions(o2));
  var behind = srgbToLinear(behindIt.color.rgb);
  if (behindIt.usesTexture != 0) { behind = textureSampleLevel(t1, smooth_, uv, 0).rgb * behindIt.dim; }
  textureStore(o2, id.xy, vec4f(color.rgb + behind * (1.0 - color.a), 1.0));
}

@compute @workgroup_size(8, 8) fn matteTemporal(@builtin(global_invocation_id) id: vec3u) {
  if (any(id.xy >= textureDimensions(o2))) { return; }
  let texel = 1.0 / vec2f(textureDimensions(o2));
  let uv = (vec2f(id.xy) + 0.5) * texel;
  var now = textureSampleLevel(t0, smooth_, uv, 0).r * 0.4;
  now += textureSampleLevel(t0, smooth_, uv + vec2f(texel.x, 0), 0).r * 0.15;
  now += textureSampleLevel(t0, smooth_, uv - vec2f(texel.x, 0), 0).r * 0.15;
  now += textureSampleLevel(t0, smooth_, uv + vec2f(0, texel.y), 0).r * 0.15;
  now += textureSampleLevel(t0, smooth_, uv - vec2f(0, texel.y), 0).r * 0.15;
  textureStore(o2, id.xy, vec4f(mix(textureSampleLevel(t1, smooth_, uv, 0).r, now, axis.x)));
}

// MARK: Compositing

@compute @workgroup_size(8, 8) fn compositeText(@builtin(global_invocation_id) id: vec3u) {
  let u = words;
  if (any(id.xy >= textureDimensions(o3))) { return; }
  var color = textureLoad(t0, id.xy, 0).rgb;
  let size = vec2f(textureDimensions(t1));
  let position = applyAffine(u.textMatrix, u.textOffset, vec2f(id.xy) + 0.5);
  if (all(position >= vec2f(0)) && all(position <= size)) {
    var ink = textureSampleLevel(t1, smooth_, position / size, 0) * u.opacity;
    if (u.isBehindSpeaker != 0) {
      let uv = (vec2f(id.xy) + 0.5) / vec2f(textureDimensions(o3));
      ink *= 1.0 - smoothstep(0.25, 0.75, textureSampleLevel(t2, smooth_, mirrorToEdge(applyAffine(u.maskMatrix, u.maskOffset, uv)), 0).r);
    }
    if (ink.a > 0.0) {
      let display = linearToSrgb(color);
      if (u.shade != 0.0) {
        let light = dot(display, vec3f(0.30, 0.59, 0.11));
        ink *= select(1.0 - smoothstep(0.30, 0.62, light), smoothstep(0.42, 0.74, light), u.shade > 0.0);
      }
      color = srgbToLinear(display * (1.0 - ink.a) + ink.rgb);
    }
  }
  textureStore(o3, id.xy, vec4f(color, 1.0));
}

fn roundedBox(p: vec2f, halfSize: vec2f, radius: f32) -> f32 {
  let q = abs(p) - halfSize + radius;
  return length(max(q, vec2f(0))) + min(max(q.x, q.y), 0.0) - radius;
}
fn labFromLinear(c: vec3f) -> vec3f {
  var cone = vec3f(dot(c, vec3f(0.4122214708, 0.5363325363, 0.0514459929)), dot(c, vec3f(0.2119034982, 0.6806995451, 0.1073969566)), dot(c, vec3f(0.0883024619, 0.2817188376, 0.6299787005)));
  cone = pow(max(cone, vec3f(0)), vec3f(1.0 / 3.0));
  return vec3f(dot(cone, vec3f(0.2104542553, 0.7936177850, -0.0040720468)), dot(cone, vec3f(1.9779984951, -2.4285922050, 0.4505937099)), dot(cone, vec3f(0.0259040371, 0.7827717662, -0.8086757660)));
}
fn linearFromLab(lab: vec3f) -> vec3f {
  var cone = vec3f(lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z, lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z, lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z);
  cone = cone * cone * cone;
  return saturate(vec3f(dot(cone, vec3f(4.0767416621, -3.3077115913, 0.2309699292)), dot(cone, vec3f(-1.2684380046, 2.6097574011, -0.3413193965)), dot(cone, vec3f(-0.0041960863, -0.7034186147, 1.7076147010))));
}
fn recoloured(color: vec3f) -> vec3f {
  var lab = labFromLinear(color);
  var sum = 0.002;
  var shift = vec3f(0);
  for (var i = 0; i < i32(swaps[0].x); i++) {
    let away = lab - swaps[1 + i].xyz;
    let weight = exp(-dot(away * away, vec3f(0.5, 4.0, 4.0)) / 0.02);
    sum += weight;
    shift += weight * swaps[9 + i].xyz;
  }
  lab += shift / sum;
  lab.x = saturate(lab.x);
  return linearFromLab(lab);
}

@compute @workgroup_size(8, 8) fn compositeOverlay(@builtin(global_invocation_id) id: vec3u) {
  let u = overlay;
  if (any(id.xy >= textureDimensions(o2))) { return; }
  var color = textureLoad(t0, id.xy, 0).rgb;
  let pixel = vec2f(id.xy) + 0.5;
  let halfSize = u.rect.zw * 0.5;
  let center = u.rect.xy + halfSize;
  let turn = mat2x2f(vec2f(u.axis.x, -u.axis.y), vec2f(u.axis.y, u.axis.x));
  let local = turn * (pixel - center);
  let distance = roundedBox(local, halfSize, u.cornerRadius);
  if (u.shadow > 0.0) {
    let unit = min(u.rect.z, u.rect.w);
    var shade = 0.0;
    var spread = array<f32, 3>(0.015, 0.05, 0.14);
    var drop = array<f32, 3>(0.004, 0.018, 0.045);
    var weight = array<f32, 3>(0.30, 0.36, 0.34);
    for (var i = 0; i < 3; i++) {
      let d = roundedBox(turn * (pixel - center - vec2f(0, drop[i] * unit)), halfSize, u.cornerRadius);
      let falloff = 1.0 - smoothstep(-spread[i] * unit, spread[i] * unit, d);
      shade += falloff * falloff * weight[i];
    }
    color = srgbToLinear(linearToSrgb(color) * (1.0 - shade * u.shadow * u.opacity));
  }
  var coverage = saturate(0.5 - distance);
  let way = turn * u.smear;
  let isFast = dot(u.smear, u.smear) > 2.25;
  if (isFast) { coverage = select(0.0, 1.0, distance < length(u.smear)); }
  if (u.reveal != 0) {
    let at = local / u.rect.zw + 0.5;
    var place = at.x;
    if (u.reveal == 2) { place = 1.0 - at.x; }
    if (u.reveal == 3) { place = 1.0 - at.y; }
    if (u.reveal == 4) { place = fract(atan2(at.x - 0.5, 0.5 - at.y) / (2.0 * pi) + 1.0); }
    coverage *= saturate((u.drawn * 1.03 - place) / 0.03);
  }
  if (coverage > 0.0) {
    var texel = vec4f(0);
    if (isFast) {
      for (var i = 0; i < 12; i++) {
        let spot = local + way * ((f32(i) + 0.5) / 12.0 - 0.5);
        texel += textureSampleLevel(t1, smooth_, spot / u.rect.zw + 0.5, 0) * saturate(0.5 - roundedBox(spot, halfSize, u.cornerRadius));
      }
      texel /= 12.0;
    } else { texel = textureSampleLevel(t1, smooth_, local / u.rect.zw + 0.5, 0); }
    if (u.tint.w > 0.0 && texel.a > 0.001) {
      let light = dot(linearToSrgb(saturate(texel.rgb / texel.a)), vec3f(0.30, 0.59, 0.11));
      let tint = linearToSrgb(u.tint.rgb);
      let toned = select(mix(tint, vec3f(1), (light - u.tint.w) / max(1.0 - u.tint.w, 0.01)), tint * (light / u.tint.w), light <= u.tint.w);
      texel = vec4f(srgbToLinear(toned) * texel.a, texel.a);
    } else if (swaps[0].x > 0.0 && texel.a > 0.001) {
      texel = vec4f(recoloured(saturate(texel.rgb / texel.a)) * texel.a, texel.a);
    }
    if (u.isFrosted != 0 && texel.a > 0.001) {
      let glass = smoothstep(0.02, 0.3, texel.a) * coverage * u.opacity;
      color = mix(color, textureSampleLevel(t3, smooth_, pixel / vec2f(textureDimensions(t0)), 0).rgb, glass);
    }
    let alpha = texel.a * coverage * u.opacity;
    if (u.isScreen == 2) {
      let ink = linearToSrgb(saturate(texel.rgb / max(texel.a, 0.001)));
      color = srgbToLinear(linearToSrgb(saturate(color)) * mix(vec3f(1), ink, alpha));
    } else if (u.isScreen != 0) {
      let light = linearToSrgb(saturate(texel.rgb)) * coverage * u.opacity;
      color = srgbToLinear(1.0 - (1.0 - linearToSrgb(saturate(color))) * (1.0 - light));
    } else {
      color = color * (1.0 - alpha) + texel.rgb * coverage * u.opacity;
    }
    if (u.borderWidth > 0.0) {
      let line = saturate(distance + u.borderWidth + 0.5) * saturate(0.5 - distance);
      color = mix(color, vec3f(0.92, 0.88, 0.80), line * 0.55 * u.opacity);
    }
  }
  textureStore(o2, id.xy, vec4f(color, 1.0));
}

// MARK: Effects

@compute @workgroup_size(8, 8) fn filmEffect(@builtin(global_invocation_id) id: vec3u) {
  let u = effect;
  if (any(id.xy >= textureDimensions(o3))) { return; }
  let size = vec2f(textureDimensions(o3));
  let pixel = vec2f(id.xy) + 0.5;
  let uv = pixel / size;
  let color = textureLoad(t0, id.xy, 0).rgb;
  let halfSize = u.rect.zw * 0.5;
  let center = u.rect.xy + halfSize;
  let turn = mat2x2f(vec2f(u.axis.x, -u.axis.y), vec2f(u.axis.y, u.axis.x));
  let local = turn * (pixel - center);
  let shorter = max(min(halfSize.x, halfSize.y), 1.0);
  var distance = -1e6;
  if (u.area == 1) {
    let radii = max(halfSize, vec2f(1));
    let p = local / radii;
    let k = length(p);
    distance = select((k - 1.0) * k / max(length(p / radii), 1e-6), -shorter, k < 1e-4);
  } else if (u.area == 2) {
    distance = roundedBox(local, halfSize, shorter * 0.12);
  }
  let feather = max(u.softness * shorter, 0.75);
  let inside = 1.0 - smoothstep(-feather, feather, distance);
  var coverage = select(inside, 1.0 - inside, u.isOutside != 0);
  if (u.sparesPerson != 0) { coverage *= 1.0 - saturate(textureSampleLevel(t2, smooth_, applyAffine(u.maskMatrix, u.maskOffset, uv), 0).r); }
  var changed = color;
  switch (u.kind) {
    case 0: { changed = textureSampleLevel(t1, smooth_, uv, 0).rgb; }
    case 2: { changed = color * exp2(u.amount * 1.6); }
    case 3: { changed = textureSampleLevel(t1, smooth_, min((floor(pixel / u.cell) + 0.5) * u.cell, size - 0.5) / size, 0).rgb; }
    case 4: { changed = mix(color, vec3f(luminance(color)), u.amount); }
    case 5: { changed = textureSampleLevel(t0, smooth_, (center + (pixel - center) / max(u.zoom, 1.0)) / size, 0).rgb; }
    default: {}
  }
  let shade = select(select(u.dim, 0.0, u.kind == 5), u.amount, u.kind == 1);
  changed *= pow(1.0 - saturate(shade), 2.2);
  var result = mix(color, changed, coverage);
  if (u.kind == 5) {
    result *= mix(pow(1.0 - saturate(u.dim), 2.2), 1.0, inside);
    let rim = saturate(1.0 - abs(distance) / max(shorter * 0.012, 1.5));
    result = mix(result, vec3f(0.88), rim * 0.8 * u.presence);
  }
  textureStore(o3, id.xy, vec4f(result, 1.0));
}

// MARK: Preview

struct Corner { @builtin(position) position: vec4f, @location(0) uv: vec2f }
@group(0) @binding(5) var<uniform> scale: vec4f;
@vertex fn previewVertex(@builtin(vertex_index) id: u32) -> Corner {
  let corner = vec2f(f32(id & 1), f32(id >> 1));
  return Corner(vec4f((corner * 2.0 - 1.0) * scale.xy, 0, 1), vec2f(corner.x, 1.0 - corner.y));
}
@fragment fn previewFragment(corner: Corner) -> @location(0) vec4f { return vec4f(textureSampleLevel(t0, smooth_, corner.uv, 0).rgb, 1.0); }
