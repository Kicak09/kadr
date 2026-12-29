// Follows whatever lies in a box drawn by hand through a film: a correlation filter that learns the look of the thing while it goes on.
// Everything is calculated on small pictures, frame after frame, on the processor.

const N = 64, AREA = N * N, BINS = 9, CHANNELS = BINS + 3, ROOM = 2.4, SHARE = 0.03, CALM = 1e-3;
export const SIDE = 480;
/** Below this likeness the thing is gone, and nothing is learned below the second one. */
const LOST = 0.2, SURE = 0.3;
const SCALES = [1, 0.96, 1.04];

// MARK: Fourier transform of a 64 × 64 picture

const cosines = new Float32Array(N / 2), sines = new Float32Array(N / 2), mirrored = new Uint8Array(N);
for (let index = 0; index < N / 2; index++) { cosines[index] = Math.cos(2 * Math.PI * index / N); sines[index] = Math.sin(2 * Math.PI * index / N); }
for (let index = 0; index < N; index++) { let value = 0; for (let bit = 0; bit < 6; bit++) if (index & (1 << bit)) value |= 32 >> bit; mirrored[index] = value; }
const lineR = new Float32Array(N), lineI = new Float32Array(N);

function line(re, im, start, step, sign) {
  for (let index = 0; index < N; index++) { const from = start + mirrored[index] * step; lineR[index] = re[from]; lineI[index] = im[from]; }
  for (let half = 1; half < N; half *= 2) {
    const jump = N / 2 / half;
    for (let first = 0; first < N; first += half * 2) for (let index = 0; index < half; index++) {
      const a = first + index, b = a + half, c = cosines[index * jump], s = sign * sines[index * jump], r = lineR[b] * c - lineI[b] * s, i = lineR[b] * s + lineI[b] * c;
      lineR[b] = lineR[a] - r; lineI[b] = lineI[a] - i;
      lineR[a] += r; lineI[a] += i;
    }
  }
  for (let index = 0; index < N; index++) { const to = start + index * step; re[to] = lineR[index]; im[to] = lineI[index]; }
}
export function transform(re, im, isBack = false) {
  const sign = isBack ? 1 : -1;
  for (let y = 0; y < N; y++) line(re, im, y * N, 1, sign);
  for (let x = 0; x < N; x++) line(re, im, x, N, sign);
  if (isBack) for (let index = 0; index < AREA; index++) { re[index] /= AREA; im[index] /= AREA; }
}

// MARK: The look of a piece

const cosine = Float32Array.from({ length: N }, (_, index) => 0.5 - 0.5 * Math.cos(2 * Math.PI * (index + 0.5) / N));
const M = N * 2, patch = new Float32Array(M * M * 3), energy = new Float32Array(AREA);

/** Cuts a window out of the frame and describes every one of its 64 × 64 fields: directions of the edges, brightness and two colours. */
function look({ data, width, height }, cx, cy, w, h) {
  for (let y = 0; y < M; y++) {
    const sy = Math.min(Math.max(cy + ((y + 0.5) / M - 0.5) * h - 0.5, 0), height - 1), y0 = Math.floor(sy), y1 = Math.min(y0 + 1, height - 1), fy = sy - y0;
    for (let x = 0; x < M; x++) {
      const sx = Math.min(Math.max(cx + ((x + 0.5) / M - 0.5) * w - 0.5, 0), width - 1), x0 = Math.floor(sx), x1 = Math.min(x0 + 1, width - 1), fx = sx - x0;
      const a = (y0 * width + x0) * 4, b = (y0 * width + x1) * 4, c = (y1 * width + x0) * 4, d = (y1 * width + x1) * 4, at = (y * M + x) * 3;
      for (let channel = 0; channel < 3; channel++) patch[at + channel] = ((data[a + channel] * (1 - fx) + data[b + channel] * fx) * (1 - fy) + (data[c + channel] * (1 - fx) + data[d + channel] * fx) * fy) / 255;
    }
  }
  const layers = Array.from({ length: CHANNELS }, () => new Float32Array(AREA)), light = (at) => patch[at] * 0.3 + patch[at + 1] * 0.59 + patch[at + 2] * 0.11;
  energy.fill(0);
  let [mean, warm, green] = [0, 0, 0];
  for (let y = 0; y < M; y++) for (let x = 0; x < M; x++) {
    const at = (y * M + x) * 3, field = (y >> 1) * N + (x >> 1), left = x ? at - 3 : at, right = x < M - 1 ? at + 3 : at, up = y ? at - M * 3 : at, down = y < M - 1 ? at + M * 3 : at;
    const dx = light(right) - light(left), dy = light(down) - light(up), size = Math.hypot(dx, dy);
    // The direction without its sign: a thing may pass from a dark background to a bright one.
    let angle = Math.atan2(dy, dx) / Math.PI * BINS;
    if (angle < 0) angle += BINS;
    const bin = Math.floor(angle) % BINS, part = angle - Math.floor(angle);
    layers[bin][field] += size * (1 - part);
    layers[(bin + 1) % BINS][field] += size * part;
    energy[field] += size;
    const value = light(at) / 4, r = (patch[at] - patch[at + 1]) / 4, g = (patch[at + 2] - (patch[at] + patch[at + 1]) / 2) / 4;
    layers[BINS][field] += value; layers[BINS + 1][field] += r; layers[BINS + 2][field] += g;
    mean += value; warm += r; green += g;
  }
  [mean, warm, green] = [mean / AREA, warm / AREA, green / AREA];
  const near = new Float32Array(AREA);
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    let sum = 0, count = 0;
    for (let j = Math.max(0, y - 2); j <= Math.min(N - 1, y + 2); j++) for (let i = Math.max(0, x - 2); i <= Math.min(N - 1, x + 2); i++) { sum += energy[j * N + i]; count++; }
    near[y * N + x] = sum / count;
  }
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    const field = y * N + x, window = cosine[y] * cosine[x], scale = window / (near[field] + 0.06);
    for (let bin = 0; bin < BINS; bin++) layers[bin][field] *= scale * 0.6;
    layers[BINS][field] = (layers[BINS][field] - mean) * window;
    layers[BINS + 1][field] = (layers[BINS + 1][field] - warm) * window * 2;
    layers[BINS + 2][field] = (layers[BINS + 2][field] - green) * window * 2;
  }
  return layers.map((re) => { const im = new Float32Array(AREA); transform(re, im); return [re, im]; });
}

// MARK: Following

export class Follower {
  /** @param box [x, y, width, height] in points of the small picture */
  constructor(frame, [x, y, w, h]) {
    Object.assign(this, { x: x + w / 2, y: y + h / 2, w, h, scale: 1 });
    // A very thin box gets some of its surroundings, or there would be nothing to recognise.
    const side = Math.sqrt(w * h);
    [this.roomW, this.roomH] = [Math.max(w * ROOM, side * 1.7), Math.max(h * ROOM, side * 1.7)];
    const re = new Float32Array(AREA), im = new Float32Array(AREA), spreadX = N * w / this.roomW * 0.09, spreadY = N * h / this.roomH * 0.09;
    for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { const dx = i > N / 2 ? i - N : i, dy = j > N / 2 ? j - N : j; re[j * N + i] = Math.exp(-0.5 * ((dx / spreadX) ** 2 + (dy / spreadY) ** 2)); }
    transform(re, im);
    this.goal = [re, im];
    this.learn(frame, 1);
  }

  get box() { const { x, y, w, h, scale } = this; return [x - w * scale / 2, y - h * scale / 2, w * scale, h * scale]; }

  learn(frame, share) {
    const layers = look(frame, this.x, this.y, this.roomW * this.scale, this.roomH * this.scale), [goalR, goalI] = this.goal, below = new Float32Array(AREA);
    const above = layers.map(([re, im]) => {
      const r = new Float32Array(AREA), i = new Float32Array(AREA);
      for (let at = 0; at < AREA; at++) { r[at] = goalR[at] * re[at] + goalI[at] * im[at]; i[at] = goalI[at] * re[at] - goalR[at] * im[at]; below[at] += re[at] * re[at] + im[at] * im[at]; }
      return [r, i];
    });
    if (share === 1) { Object.assign(this, { above, below }); return; }
    const mix = (old, fresh) => { for (let at = 0; at < AREA; at++) old[at] += (fresh[at] - old[at]) * share; };
    above.forEach(([r, i], channel) => { mix(this.above[channel][0], r); mix(this.above[channel][1], i); });
    mix(this.below, below);
  }

  /** How well the thing fits around a place -> [likeness, shift right, shift down] in points of the small picture */
  seek(frame, x, y, scale) {
    const w = this.roomW * scale, h = this.roomH * scale, layers = look(frame, x, y, w, h), re = new Float32Array(AREA), im = new Float32Array(AREA);
    layers.forEach(([r, i], channel) => {
      const [aboveR, aboveI] = this.above[channel];
      for (let at = 0; at < AREA; at++) { re[at] += aboveR[at] * r[at] - aboveI[at] * i[at]; im[at] += aboveR[at] * i[at] + aboveI[at] * r[at]; }
    });
    this.floor ??= this.below.reduce((sum, value) => sum + value, 0) / AREA * CALM * 10;
    for (let at = 0; at < AREA; at++) { const part = this.below[at] + this.floor; re[at] /= part; im[at] /= part; }
    transform(re, im, true);
    let best = 0;
    for (let at = 1; at < AREA; at++) if (re[at] > re[best]) best = at;
    const column = best % N, row = (best - column) / N, value = (i, j) => re[((j + N) % N) * N + (i + N) % N];
    const top = (before, here, after) => { const bend = before - 2 * here + after; return bend < 0 ? Math.min(0.5, Math.max(-0.5, 0.5 * (before - after) / bend)) : 0; };
    const dx = column + top(value(column - 1, row), re[best], value(column + 1, row)), dy = row + top(value(column, row - 1), re[best], value(column, row + 1));
    return [re[best], (dx > N / 2 ? dx - N : dx) * w / N, (dy > N / 2 ? dy - N : dy) * h / N];
  }

  /** Goes on to the next frame. -> likeness 0…1 */
  step(frame) {
    // First where, with a second look from there after a big jump; then how big.
    let [likeness, dx, dy] = this.seek(frame, this.x, this.y, this.scale), { x, y, scale } = this;
    x += dx; y += dy;
    if (Math.abs(dx) > this.roomW * scale * 0.08 || Math.abs(dy) > this.roomH * scale * 0.08) { const [again, right, down] = this.seek(frame, x, y, scale); if (again >= likeness * 0.9) { likeness = Math.max(likeness, again); x += right; y += down; } }
    if (likeness < LOST) return likeness;
    let found = [likeness, x, y, scale];
    for (const part of SCALES.slice(1)) {
      const [other, right, down] = this.seek(frame, x, y, scale * part);
      if (other * 0.985 > found[0]) found = [other, x + right, y + down, scale * part];
    }
    [likeness, this.x, this.y] = found;
    // Growing and shrinking a little slower than measured keeps the size from trembling.
    this.scale = Math.min(6, Math.max(0.15, scale + (found[3] - scale) * 0.6));
    if (likeness > SURE) this.learn(frame, SHARE);
    return likeness;
  }

  /** Whether the thing has left the picture */
  isOutside({ width, height }) { return this.x < 0 || this.y < 0 || this.x > width || this.y > height; }
}

export const isLost = (likeness) => likeness < LOST;
