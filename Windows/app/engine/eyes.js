// Looks at pictures with small models that lie next to the program: who stands in front, what a photo shows, where a face is. Nothing leaves this computer.
import * as ort from 'onnxruntime-web/webgpu';
import { withoutSpots } from './spots.js';

const PERSON = 256, OBJECT = 320, FACE = 128, PEOPLE = 416, MASK = 640;
/** Drivers that only calculate on the processor are slower than the processor itself. */
export const SLOW = /swiftshader|basic render|warp|llvmpipe|microsoft/i;

const board = (width, height) => { const canvas = new OffscreenCanvas(width, height), context = canvas.getContext('2d', { willReadFrequently: true }); context.imageSmoothingQuality = 'high'; return context; };

export class Eyes {
  constructor(gpu) { Object.assign(this, { gpu, sessions: new Map(), work: Promise.resolve(), times: [], count: 0 }); }

  /** The runtime does one thing at a time. */
  alone(work) { const result = this.work.then(work); this.work = result.catch(() => {}); return result; }

  async load(name, providers) {
    if (!this.isReady) {
      this.isReady = true;
      ort.env.wasm.numThreads = 1;
      ort.env.wasm.wasmPaths = new URL('/ml/', self.location).href;
      ort.env.logLevel = 'error';
    }
    const answer = await fetch(`/ml/${name}.onnx`);
    if (!answer.ok) throw new Error(`Brakuje pliku ${name}.onnx. Zainstaluj Kadr jeszcze raz.`);
    return ort.InferenceSession.create(new Uint8Array(await answer.arrayBuffer()), { executionProviders: providers, graphOptimizationLevel: 'all' });
  }
  /** Loaded once; a model that could not be loaded is tried again the next time. */
  session(name) {
    if (!this.sessions.has(name)) {
      const made = name === 'person' ? this.quickest(name) : this.load(name, ['wasm']);
      this.sessions.set(name, made);
      made.catch(() => this.sessions.delete(name));
    }
    return this.sessions.get(name);
  }

  /** The graphics processor when it is quicker, otherwise the processor. Both give the same picture. */
  async quickest(name) {
    const input = new Float32Array(PERSON * PERSON * 3).fill(0.5), take = async (session) => {
      const run = () => session.run({ [session.inputNames[0]]: new ort.Tensor('float32', input, [1, PERSON, PERSON, 3]) });
      await run();
      const from = performance.now();
      for (let turn = 0; turn < 2; turn++) (await run())[session.outputNames[0]].dispose?.();
      return (performance.now() - from) / 2;
    };
    const { info } = this.gpu.device.adapterInfo ? { info: this.gpu.device.adapterInfo } : {}, title = `${this.gpu.name} ${info?.vendor ?? ''} ${info?.description ?? ''}`;
    if (!info?.isFallbackAdapter && !SLOW.test(title)) {
      try {
        const session = await this.load(name, [{ name: 'webgpu', device: this.gpu.device }]), time = await take(session);
        // Nobody has to wait for the comparison when it is quick enough for a film.
        if (time < 25) { this.provider = 'webgpu'; return session; }
        const other = await this.load(name, ['wasm']);
        if (await take(other) > time) { this.provider = 'webgpu'; await other.release(); return session; }
        await session.release();
        this.provider = 'wasm';
        return other;
      } catch (error) { console.log(`eyes: ${error.message}`); }
    }
    this.provider = 'wasm';
    return this.load(name, ['wasm']);
  }

  // MARK: People

  /** Draws a part of the upright picture on the small square the model looks at. -> how much every point belongs to a person */
  async see(source, width, height, turn, [x, y, w, h]) {
    const context = this.small ??= board(PERSON, PERSON), session = await this.session('person');
    context.setTransform(PERSON / w, 0, 0, PERSON / h, -x * PERSON / w, -y * PERSON / h);
    if (turn > 0) context.transform(0, 1, -1, 0, height, 0); else if (turn < 0) context.transform(0, -1, 1, 0, 0, width);
    context.drawImage(source, 0, 0, width, height);
    context.resetTransform();
    const { data } = context.getImageData(0, 0, PERSON, PERSON), input = this.input ??= new Float32Array(PERSON * PERSON * 3);
    for (let from = 0, to = 0; from < data.length; from += 4) { input[to++] = data[from] / 255; input[to++] = data[from + 1] / 255; input[to++] = data[from + 2] / 255; }
    const output = (await session.run({ [session.inputNames[0]]: new ort.Tensor('float32', input, [1, PERSON, PERSON, 3]) }))[session.outputNames[0]], result = await output.getData();
    return withoutSpots(result, PERSON);
  }

  /**
   * The silhouette of the people in a frame, lying like the frame itself.
   * It depends on nothing but the frame, so a film that stands still looks the same as in the finished file.
   * @param turn quarter turns that make the frame stand upright
   * @param hint only while the preview plays: { near } where the person was a moment ago. One look there is half of the work. It is given back for the next frame.
   * @returns a canvas with the mask, or null when nobody is there
   */
  person(source, width, height, turn = 0, hint = null) {
    return this.alone(async () => {
      const from = performance.now(), W = turn ? height : width, H = turn ? width : height, whole = [0, 0, W, H];
      let quick = null, [near, share] = [hint?.near, 0], values;
      if (near) {
        quick = await this.see(source, width, height, turn, near);
        const box = Eyes.box(quick), [x, y, w, h] = near;
        // Whoever reaches the edge of what is looked at goes on behind it: then the whole picture is worth its time.
        if (!box || (box[0] < 0.02 && x > 0) || (box[1] < 0.02 && y > 0) || (box[2] > 0.98 && x + w < W - 1) || (box[3] > 0.98 && y + h < H - 1)) quick = null;
      }
      if (!quick) {
        values = await this.see(source, width, height, turn, whole);
        const box = Eyes.box(values);
        if (!box) return null;
        [near, share] = Eyes.closer(box, W, H);
      }
      if (hint) hint.near = quick || share === 1 ? near : null;
      const scale = Math.min(1, MASK / Math.max(width, height)), canvas = board(Math.max(1, Math.round(width * scale)), Math.max(1, Math.round(height * scale)));
      canvas.fillStyle = '#000';
      canvas.fillRect(0, 0, canvas.canvas.width, canvas.canvas.height);
      canvas.setTransform(canvas.canvas.width / width, 0, 0, canvas.canvas.height / height, 0, 0);
      if (turn > 0) canvas.transform(0, -1, 1, 0, 0, height); else if (turn < 0) canvas.transform(0, 1, -1, 0, width, 0);
      const put = (values, place) => {
        const small = this.mask ??= board(PERSON, PERSON), image = this.image ??= new ImageData(PERSON, PERSON), bytes = image.data;
        for (let index = 0; index < values.length; index++) { const at = index * 4; bytes[at] = bytes[at + 1] = bytes[at + 2] = values[index] * 255; bytes[at + 3] = 255; }
        small.putImageData(image, 0, 0);
        canvas.drawImage(small.canvas, ...place);
      };
      if (quick) put(quick, near); else put(values, whole);
      if (share > 0) {
        // The closer look replaces the first one little by little, so that nothing jumps when somebody walks away.
        const closer = await this.see(source, width, height, turn, near);
        canvas.globalAlpha = share;
        canvas.fillRect(0, 0, W, H);
        canvas.globalCompositeOperation = 'lighter';
        put(closer, near);
      }
      this.note(performance.now() - from);
      return canvas.canvas;
    });
  }
  note(time) { this.count++; this.times.push(time); if (this.times.length > 200) this.times.shift(); }

  /** Where the person is, 0…1 */
  static box(values) {
    let [left, top, right, bottom, count] = [PERSON, PERSON, -1, -1, 0];
    for (let y = 0, at = 0; y < PERSON; y++) for (let x = 0; x < PERSON; x++, at++) if (values[at] > 0.5) { count++; if (x < left) left = x; if (x > right) right = x; if (y < top) top = y; bottom = y; }
    return count < 40 ? null : [left, top, right + 1, bottom + 1].map((value) => value / PERSON);
  }
  /** The part of the picture around a person that is worth a second, closer look, and how much this look counts. Its edges move in steps, so that they do not tremble. */
  static closer([left, top, right, bottom], W, H) {
    const margin = 0.12 * Math.max((right - left) * W, (bottom - top) * H), wide = (right - left) * W + 2 * margin, high = (bottom - top) * H + 2 * margin, side = Math.max(wide, high);
    const w = Math.min(W, Math.max(wide, side * 0.75)), h = Math.min(H, Math.max(high, side * 0.75));
    const x = Math.min(Math.max((left + right) / 2 * W - w / 2, 0), W - w), y = Math.min(Math.max((top + bottom) / 2 * H - h / 2, 0), H - h), STEP = 16;
    const x0 = Math.floor(x / W * STEP + 1e-6) / STEP, y0 = Math.floor(y / H * STEP + 1e-6) / STEP, x1 = Math.min(1, Math.ceil((x + w) / W * STEP - 1e-6) / STEP), y1 = Math.min(1, Math.ceil((y + h) / H * STEP - 1e-6) / STEP);
    return [[x0 * W, y0 * H, (x1 - x0) * W, (y1 - y0) * H], Math.min(1, Math.max(0, (0.5 - w * h / W / H) / 0.2))];
  }

  // MARK: Photos

  /** The main thing on a photo; null when there is none */
  object(picture) {
    return this.alone(async () => {
      const session = await this.session('object'), { width, height } = picture, context = board(OBJECT, OBJECT), area = OBJECT * OBJECT, input = new Float32Array(area * 3);
      context.drawImage(picture, 0, 0, OBJECT, OBJECT);
      const { data } = context.getImageData(0, 0, OBJECT, OBJECT);
      let most = 1;
      for (let at = 0; at < data.length; at += 4) most = Math.max(most, data[at], data[at + 1], data[at + 2]);
      [0.485, 0.456, 0.406].forEach((middle, channel) => { const width = [0.229, 0.224, 0.225][channel]; for (let index = 0; index < area; index++) input[channel * area + index] = (data[index * 4 + channel] / most - middle) / width; });
      const values = (await session.run({ [session.inputNames[0]]: new ort.Tensor('float32', input, [1, 3, OBJECT, OBJECT]) }))[session.outputNames[0]].data;
      let high = 0;
      for (const value of values) if (value > high) high = value;
      if (high < 0.5) return null;
      const image = new ImageData(OBJECT, OBJECT);
      for (let index = 0; index < area; index++) { const at = index * 4; image.data[at] = image.data[at + 1] = image.data[at + 2] = values[index] / high * 255; image.data[at + 3] = 255; }
      context.putImageData(image, 0, 0);
      const scale = Math.min(1, MASK / Math.max(width, height)), result = board(Math.max(1, Math.round(width * scale)), Math.max(1, Math.round(height * scale)));
      result.drawImage(context.canvas, 0, 0, result.canvas.width, result.canvas.height);
      return result.canvas;
    });
  }

  // MARK: Where to look

  /** The middle of the biggest face, or of the biggest person when no face is seen; null when nobody is there */
  subject(picture) {
    return this.alone(async () => {
      const biggest = (boxes) => boxes.sort((a, b) => b.w * b.h - a.w * a.h)[0], { width, height } = picture;
      let face = biggest(await this.faces(picture, [0, 0, width, height]));
      const person = face && face.h > height * 0.12 ? null : biggest(await this.people(picture));
      // Somebody far away: their face is looked for once more from nearer.
      if (!face && person) { const side = Math.min(person.w * 1.3, person.h * 0.6); face = biggest(await this.faces(picture, [person.x + person.w / 2 - side / 2, person.y - side * 0.1, side, side])); }
      const found = face ?? person;
      return found ? { x: Math.min(1, Math.max(0, (found.x + found.w / 2) / width)), y: Math.min(1, Math.max(0, (found.y + found.h / 2) / height)), isFace: !!face } : null;
    });
  }

  /** A part of a picture on a square without stretching it -> [context, points of the picture for one point of the square, left, top] */
  static fit(picture, [x, y, w, h], side, color) {
    const context = board(side, side), step = Math.max(w, h) / side;
    context.fillStyle = color;
    context.fillRect(0, 0, side, side);
    context.drawImage(picture, -x / step, -y / step, picture.width / step, picture.height / step);
    return [context.getImageData(0, 0, side, side).data, step];
  }

  async faces(picture, place) {
    const session = await this.session('face'), [data, step] = Eyes.fit(picture, place, FACE, '#000'), input = new Float32Array(FACE * FACE * 3);
    for (let from = 0, to = 0; from < data.length; from += 4) for (let channel = 0; channel < 3; channel++) input[to++] = data[from + channel] / 127.5 - 1;
    const result = await session.run({ [session.inputNames[0]]: new ort.Tensor('float32', input, [1, FACE, FACE, 3]) }), boxes = result.regressors.data, scores = result.classificators.data, found = [];
    let index = 0;
    for (const [grid, count] of [[16, 2], [8, 6]]) for (let y = 0; y < grid; y++) for (let x = 0; x < grid; x++) for (let anchor = 0; anchor < count; anchor++, index++) {
      if (scores[index] < 0.7) continue; // about 67 % sure
      const w = boxes[index * 16 + 2] * step, h = boxes[index * 16 + 3] * step;
      found.push({ x: place[0] + ((x + 0.5) / grid * FACE + boxes[index * 16]) * step - w / 2, y: place[1] + ((y + 0.5) / grid * FACE + boxes[index * 16 + 1]) * step - h / 2, w, h });
    }
    return found;
  }

  async people(picture) {
    const session = await this.session('people'), [data, step] = Eyes.fit(picture, [0, 0, picture.width, picture.height], PEOPLE, '#727272'), area = PEOPLE * PEOPLE, input = new Float32Array(area * 3);
    for (let index = 0; index < area; index++) for (let channel = 0; channel < 3; channel++) input[channel * area + index] = data[index * 4 + 2 - channel];
    const { data: values } = (await session.run({ [session.inputNames[0]]: new ort.Tensor('float32', input, [1, 3, PEOPLE, PEOPLE]) }))[session.outputNames[0]], found = [];
    let at = 0;
    for (const size of [8, 16, 32]) for (let y = 0; y < PEOPLE / size; y++) for (let x = 0; x < PEOPLE / size; x++, at += 85) {
      if (values[at + 4] * values[at + 5] < 0.4) continue;
      const w = Math.exp(values[at + 2]) * size * step, h = Math.exp(values[at + 3]) * size * step;
      found.push({ x: (values[at] + x) * size * step - w / 2, y: (values[at + 1] + y) * size * step - h / 2, w, h });
    }
    return found;
  }
}
