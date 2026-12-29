// Draws the list of commands of Shims/CoreGraphics.swift and holds the pictures that it names.

const CAPS = ['butt', 'round', 'square'], JOINS = ['miter', 'round', 'bevel'];
const BLENDS = ['source-over', 'destination-in', 'source-over', 'destination-out', 'multiply', 'screen'];
const COPY = 2, CLEAR = 3, INSIDE = 1;
const HELD = 260e6;

export class Easel {
  /** @param read (path) -> bytes of a file; @param onLoad a picture has arrived that somebody was waiting for */
  constructor(read, onLoad = () => {}) {
    Object.assign(this, { read, onLoad, pictures: new Map(), waiting: new Map(), decoder: new TextDecoder(), used: 0, held: 0 });
    this.ruler = new OffscreenCanvas(8, 8).getContext('2d');
  }

  // MARK: Pictures

  /** What Swift asks for: { width, height }, 0 = on its way, -1 = cannot be read */
  picture(key, data, limit, isAhead) {
    const known = this.pictures.get(key);
    if (known) {
      if (known.isBroken) return -1;
      if (known.bitmap) { known.used = ++this.used; return known.bitmap; }
      this.load(key, known);
      return 0;
    }
    const entry = { limit, data: data?.slice() };
    this.pictures.set(key, entry);
    this.load(key, entry);
    return 0;
  }

  load(key, entry) {
    if (this.waiting.has(key)) return;
    const work = (async () => {
      try {
        const bytes = entry.data ?? this.read(key.replace(/#\d+$/, ''));
        let bitmap = await createImageBitmap(new Blob([bytes]));
        const scale = entry.limit ? entry.limit / Math.max(bitmap.width, bitmap.height) : 1;
        if (scale < 1) {
          const small = await createImageBitmap(bitmap, { resizeWidth: Math.max(1, Math.round(bitmap.width * scale)), resizeHeight: Math.max(1, Math.round(bitmap.height * scale)), resizeQuality: 'high' });
          bitmap.close();
          bitmap = small;
        }
        Object.assign(entry, { bitmap, used: ++this.used });
        this.held += bitmap.width * bitmap.height * 4;
        this.tidy();
      } catch { entry.isBroken = true; }
      this.waiting.delete(key);
      this.onLoad(key);
    })();
    this.waiting.set(key, work);
  }

  /** Waits for every picture that is on its way. -> whether there was one */
  async settled() {
    if (!this.waiting.size) return false;
    await Promise.all(this.waiting.values());
    return true;
  }

  tidy() {
    if (this.held < HELD) return;
    const list = [...this.pictures.values()].filter((entry) => entry.bitmap && !entry.isOwn).sort((a, b) => a.used - b.used);
    for (const entry of list) {
      if (this.held < HELD / 2) break;
      this.held -= entry.bitmap.width * entry.bitmap.height * 4;
      entry.bitmap.close();
      entry.bitmap = null;
    }
  }

  /** Forgets a file that has changed. */
  forget(path) { for (const key of this.pictures.keys()) if (key === path || key.startsWith(path + '#')) this.pictures.delete(key); }

  /** Pixels of the shared code itself */
  keep(key, pixels, width, height) {
    if (!pixels) { this.pictures.delete(key); return; }
    const canvas = new OffscreenCanvas(width, height), context = canvas.getContext('2d');
    const image = context.createImageData(width, height), out = image.data;
    for (let at = 0; at < pixels.length; at += 4) {
      const alpha = pixels[at + 3], scale = alpha ? 255 / alpha : 0;
      out[at] = pixels[at + 2] * scale; out[at + 1] = pixels[at + 1] * scale; out[at + 2] = pixels[at] * scale; out[at + 3] = alpha;
    }
    context.putImageData(image, 0, 0);
    this.pictures.set(key, { bitmap: canvas, isOwn: true });
  }

  /** Premultiplied BGRA of a picture that has been opened */
  pixels(key) {
    const bitmap = this.pictures.get(key)?.bitmap;
    if (!bitmap) return new Uint8Array();
    const context = new OffscreenCanvas(bitmap.width, bitmap.height).getContext('2d', { willReadFrequently: true });
    context.drawImage(bitmap, 0, 0);
    return Easel.premultiplied(context.getImageData(0, 0, bitmap.width, bitmap.height).data);
  }

  static premultiplied(data) {
    const words = new Uint32Array(data.buffer, data.byteOffset, data.length / 4);
    for (let at = 0; at < words.length; at++) {
      const word = words[at], alpha = word >>> 24;
      if (alpha === 0) { words[at] = 0; continue; }
      let r = word & 255, g = word >>> 8 & 255, b = word >>> 16 & 255;
      if (alpha < 255) { r = (r * alpha + 127) / 255 | 0; g = (g * alpha + 127) / 255 | 0; b = (b * alpha + 127) / 255 | 0; }
      words[at] = alpha << 24 | r << 16 | g << 8 | b;
    }
    return new Uint8Array(data.buffer, data.byteOffset, data.length);
  }

  // MARK: Letters

  static font(style, size) { const [weight, ...name] = style.split(' '); return name.length ? `${weight} ${size}px ${name.join(' ')}` : `${size}px ${style}`; }

  measure(style, text) {
    this.ruler.font = Easel.font(style, 100);
    return this.ruler.measureText(text).width;
  }

  // MARK: Drawing

  /** -> 0 when a picture is not there yet; what could be drawn is given all the same. */
  draw(words, texts, width, height, give) {
    const text = (start, length) => this.decoder.decode(texts.subarray(start, start + length));
    const first = new OffscreenCanvas(width, height).getContext('2d', { willReadFrequently: true });
    let context = first, isWhole = 1, path = null;
    const color = (at) => `rgba(${words[at] * 255},${words[at + 1] * 255},${words[at + 2] * 255},${words[at + 3]})`;
    const start = (target) => { target.imageSmoothingQuality = 'high'; target.fillStyle = target.strokeStyle = '#000'; };
    start(first);
    // The shared code counts upwards from the bottom.
    first.setTransform(1, 0, 0, -1, 0, height);
    let mode = 0;
    const modes = [], layers = [];
    /** Some modes of Core Graphics only touch what lies under the shape. */
    const paint = (shape, work) => {
      if (mode === 0 || mode >= 4) { work(); return; }
      context.save();
      context.clip(shape);
      if (mode === COPY) {
        context.save();
        context.setTransform(1, 0, 0, 1, 0, 0);
        context.globalAlpha = 1;
        context.clearRect(0, 0, width, height);
        context.restore();
      }
      work();
      context.restore();
    };
    const everything = new Path2D();
    everything.rect(-1e6, -1e6, 2e6, 2e6);
    for (let at = 0; at < words.length;) {
      const command = words[at++];
      switch (command) {
        case 1: context.save(); modes.push(mode); break;
        case 2: context.restore(); mode = modes.pop() ?? 0; break;
        case 3: context.translate(words[at], words[at + 1]); at += 2; break;
        case 4: context.scale(words[at], words[at + 1]); at += 2; break;
        case 5: context.fillStyle = color(at); at += 4; break;
        case 6: context.strokeStyle = color(at); at += 4; break;
        case 7: context.lineWidth = words[at++]; break;
        case 8: context.lineCap = CAPS[words[at++]]; break;
        case 9: context.lineJoin = JOINS[words[at++]]; break;
        case 10: context.globalAlpha = words[at++]; break;
        case 11:
          context.shadowOffsetX = words[at];
          context.shadowOffsetY = -words[at + 1];
          context.shadowBlur = words[at + 2];
          context.shadowColor = color(at + 3);
          at += 7;
          break;
        case 12: {
          const end = at + 1 + words[at];
          at++;
          path = new Path2D();
          while (at < end) {
            const step = words[at++];
            if (step === 0) { path.moveTo(words[at], words[at + 1]); at += 2; }
            else if (step === 1) { path.lineTo(words[at], words[at + 1]); at += 2; }
            else if (step === 2) { path.quadraticCurveTo(words[at], words[at + 1], words[at + 2], words[at + 3]); at += 4; }
            else if (step === 3) { path.bezierCurveTo(words[at], words[at + 1], words[at + 2], words[at + 3], words[at + 4], words[at + 5]); at += 6; }
            else path.closePath();
          }
          break;
        }
        case 13: { const shape = path; paint(shape, () => context.fill(shape)); break; }
        case 14: context.stroke(path); break;
        case 15: context.clip(path); break;
        case 16: {
          const [font, fontLength, from, length, x, y, size, kern, slant, , , , , stroke] = words.subarray(at, at + 14);
          context.save();
          // Always written as large as it is measured and then made smaller: at small sizes Windows rounds
          // the width of every letter, and words would run into each other.
          const small = size / 100;
          context.font = Easel.font(text(font, fontLength), 100);
          context.letterSpacing = `${kern / small}px`;
          context.textBaseline = 'alphabetic';
          context.translate(x, y);
          context.transform(1, 0, slant, 1, 0, 0);
          context.scale(small, -small);
          if (stroke > 0) { context.strokeStyle = color(at + 9); context.lineWidth = stroke / small; context.lineJoin = 'round'; context.strokeText(text(from, length), 0, 0); }
          else { context.fillStyle = color(at + 9); context.fillText(text(from, length), 0, 0); }
          context.restore();
          at += 14;
          break;
        }
        case 17: mode = words[at++]; context.globalCompositeOperation = BLENDS[mode]; break;
        case 18: {
          const layer = new OffscreenCanvas(width, height).getContext('2d');
          start(layer);
          layer.setTransform(context.getTransform());
          for (const name of ['fillStyle', 'strokeStyle', 'lineWidth', 'lineCap', 'lineJoin']) layer[name] = context[name];
          layers.push([context, mode, modes.length]);
          [context, mode] = [layer, 0];
          break;
        }
        case 19: {
          const layer = context.canvas;
          [context, mode] = layers.pop();
          context.save();
          context.setTransform(1, 0, 0, 1, 0, 0);
          paint(everything, () => context.drawImage(layer, 0, 0));
          context.restore();
          break;
        }
        case 20: {
          const fill = context.createLinearGradient(words[at], words[at + 1], words[at + 2], words[at + 3]), count = words[at + 4];
          at += 5;
          for (let index = 0; index < count; index++, at += 5) fill.addColorStop(Math.min(1, Math.max(0, words[at])), color(at + 1));
          context.save();
          context.fillStyle = fill;
          paint(everything, () => context.fill(everything));
          context.restore();
          break;
        }
        case 21: {
          const key = text(words[at], words[at + 1]), [x, y, w, h] = words.subarray(at + 2, at + 6), entry = this.pictures.get(key);
          at += 6;
          if (!entry?.bitmap) { isWhole = 0; if (entry && !entry.isBroken) this.load(key, entry); break; }
          entry.used = ++this.used;
          const shape = new Path2D();
          shape.rect(x, y, w, h);
          paint(shape, () => {
            context.save();
            context.translate(x, y + h);
            context.scale(1, -1);
            context.drawImage(entry.bitmap, 0, 0, w, h);
            context.restore();
          });
          break;
        }
        case 22: context.clearRect(words[at], words[at + 1], words[at + 2], words[at + 3]); at += 4; break;
        default: throw new Error(`Unknown command ${command} on the canvas`);
      }
    }
    give(Easel.premultiplied(first.getImageData(0, 0, width, height).data));
    return isWhole;
  }
}
