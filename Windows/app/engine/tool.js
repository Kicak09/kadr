// What the window cannot do itself is done by programs beside it, see main/tool.js and main/helper.js: reading formats without a decoder, writing HEVC and ProRes, separating a voice, translating.
import { RATE } from './media.js';
import { DiskStore, post } from './store.js';

export async function ask(address, body = null) {
  try { return new Response(await post(address, body && !(body instanceof Uint8Array) ? JSON.stringify(body) : body)); } catch (error) {
    // An empty refusal says nothing to people.
    throw /: \d{3}$/.test(error.message) ? new Error('Ta część Kadru nie działa. Zainstaluj Kadr jeszcze raz.') : error;
  }
}
const facts = async (address, body) => (await ask(address, body)).json();

/** Turns a file of ours into one that can be read here, under the same name. -> its new size */
export class Conversion {
  async run({ file, kind, isLarge }, progress) {
    if (this.isStopped) throw new Error('Przerwano.');
    ({ turn: this.turn } = await facts('/tool/convert', { file, kind, isLarge }));
    if (this.isStopped) this.stop();
    for (;;) {
      await new Promise((done) => setTimeout(done, 200));
      const { part, isDone, problem, size } = await (await fetch(`/tool/state?turn=${this.turn}`)).json();
      if (problem) throw new Error(problem);
      if (isDone) return size;
      progress(part);
    }
  }
  stop() { this.isStopped = true; if (this.turn) ask(`/tool/cancel?turn=${this.turn}`).catch(() => {}); }
}

/** A photo of an iPhone as JPEG, upright. The decoder (libheif, LGPL 3) is only read when somebody brings such a photo. */
export async function decodeHEIC(bytes) {
  const { default: start } = await import(/* the bundler leaves it alone */ new URL('/ml/libheif.mjs', self.location.origin).href), heif = await start(), decoder = new heif.HeifDecoder(), pictures = decoder.decode(bytes);
  try {
    const picture = pictures.find((one) => one.is_primary?.()) ?? pictures[0];
    if (!picture) throw new Error('no picture');
    const [width, height] = [picture.get_width(), picture.get_height()], canvas = new OffscreenCanvas(width, height), context = canvas.getContext('2d'), image = context.createImageData(width, height);
    await new Promise((done, fail) => picture.display(image, (result) => (result ? done() : fail(new Error('damaged')))));
    context.putImageData(image, 0, 0);
    return await canvas.convertToBlob({ type: 'image/jpeg', quality: 0.95 });
  } finally { for (const one of pictures) one.free?.(); }
}

/** Writes a film with a codec the window does not have. The same steps as those of FilmWriter, but it takes pixels. */
export class ToolWriter {
  static async open(file, { width, height, frameRate, bitrate, codec, hasSound }) {
    const writer = Object.assign(new ToolWriter(), { takesPixels: true, size: 0, waiting: [], work: Promise.resolve(), sound: hasSound ? `/tmp/Eksport/${crypto.randomUUID()}.f32` : null });
    if (hasSound) await writer.send(new Uint8Array(), 0, true);
    ({ turn: writer.turn } = await facts('/tool/open', { file, width, height, frameRate, bitrate, codec }));
    return writer;
  }
  send(bytes, at, isNew) { return ask(`${DiskStore.url(this.sound)}&kind=write&at=${at}${isNew ? '&isNew=1' : ''}`, bytes); }

  /** Two pictures may be on their way while the next one is drawn. */
  async addPixels(pixels) {
    this.work = this.work.then(() => ask(`/tool/frame?turn=${this.turn}`, pixels));
    this.work.catch(() => {});
    this.waiting.push(this.work);
    if (this.waiting.length > 2) await this.waiting.shift();
  }
  async addSound(samples, from) { await this.send(new Uint8Array(samples.buffer, samples.byteOffset, samples.byteLength), from * 8); }
  async finish() {
    await this.work;
    const { size } = await facts(`/tool/finish?turn=${this.turn}${this.sound ? '&sound=' + encodeURIComponent(this.sound) : ''}`);
    await this.clean();
    return size;
  }
  async cancel() { await ask(`/tool/drop?turn=${this.turn}`).catch(() => {}); await this.clean(); }
  async clean() { if (this.sound) await ask(`${DiskStore.url(this.sound)}&kind=remove`).catch(() => {}); }
}

/** A recording with nothing but the voice in it, piece after piece */
export class Isolation {
  /** @param amount 0…1: how much of everything else goes */
  constructor({ file, to, amount }) { Object.assign(this, { file, to, amount, at: 0, written: 0, dry: [] }); }

  async next(read) {
    if (!this.turn) {
      ({ turn: this.turn } = await facts('/voice/begin'));
      await ask(`${DiskStore.url(this.to)}&kind=write&at=0&isNew=1`, new Uint8Array(44));
    }
    const PIECE = 5, samples = await read(this.at, this.at + PIECE), isDone = samples.length < PIECE * RATE - RATE / 10;
    this.at += PIECE;
    this.dry.push(samples);
    const clean = new Float32Array(await (await ask(`/voice/clean?turn=${this.turn}${isDone ? '&last=1' : ''}`, new Uint8Array(samples.buffer, samples.byteOffset, samples.byteLength))).arrayBuffer());
    for (let index = 0; index < clean.length; index++) clean[index] = clean[index] * this.amount + this.original() * (1 - this.amount);
    if (clean.length) await ask(`${DiskStore.url(this.to)}&kind=write&at=${44 + this.written * 4}`, new Uint8Array(clean.buffer));
    this.written += clean.length;
    if (isDone) await ask(`${DiskStore.url(this.to)}&kind=write&at=0`, header(this.written));
    return { isDone, size: 44 + this.written * 4 };
  }
  /** What was there before comes a little earlier than what is left of it. */
  original() {
    while (this.dry.length && (this.place ??= 0) >= this.dry[0].length) { this.dry.shift(); this.place = 0; }
    return this.dry.length ? this.dry[0][this.place++] : 0;
  }
  async end() { if (this.turn) await ask(`/voice/end?turn=${this.turn}`).catch(() => {}); }
}

/** One channel, 32 bit numbers with a point */
function header(count) {
  const view = new DataView(new ArrayBuffer(44)), text = (at, word) => [...word].forEach((letter, index) => view.setUint8(at + index, letter.charCodeAt(0)));
  text(0, 'RIFF'); view.setUint32(4, 36 + count * 4, true); text(8, 'WAVEfmt '); view.setUint32(16, 16, true);
  view.setUint16(20, 3, true); view.setUint16(22, 1, true); view.setUint32(24, RATE, true); view.setUint32(28, RATE * 4, true); view.setUint16(32, 4, true); view.setUint16(34, 32, true);
  text(36, 'data'); view.setUint32(40, count * 4, true);
  return new Uint8Array(view.buffer);
}
