// Opens, decodes and encodes films and sounds with the codecs of the computer (WebCodecs); mediabunny reads and writes the files.
import { ALL_FORMATS, AudioSample, AudioSampleSink, AudioSampleSource, EncodedPacketSink, EncodedVideoPacketSource, Input, MovOutputFormat, Mp4OutputFormat, Output, StreamTarget, UrlSource, VideoSample, VideoSampleSink, VideoSampleSource, canEncodeAudio } from 'mediabunny';
import { DiskStore } from './store.js';

export const RATE = 48_000;

/** Set by the worker: waits until a file is written. */
export const disk = { written: async () => {} };
const inputs = new Map();
/** A file stays open for a while: the same recording is asked for again and again. */
export function open(file) {
  const known = inputs.get(file);
  if (known) { inputs.delete(file); inputs.set(file, known); return known; }
  const entry = (async () => {
    await disk.written(file);
    const input = new Input({ formats: ALL_FORMATS, source: new UrlSource(DiskStore.url(file)) });
    // A telephone writes its spatial sound beside the plain one: the first sound that can be read is taken.
    const video = await input.getPrimaryVideoTrack();
    let audio = await input.getPrimaryAudioTrack();
    if (audio && !await audio.canDecode()) for (const one of await input.getAudioTracks()) if (await one.canDecode()) { audio = one; break; }
    return { input, video, audio };
  })();
  entry.catch(() => inputs.delete(file));
  inputs.set(file, entry);
  if (inputs.size > 24) inputs.delete(inputs.keys().next().value);
  return entry;
}
export const forget = (file) => { inputs.delete(file); blocks.forEach((value, key) => { if (key.startsWith(file + '|')) blocks.delete(key); }); };

/** Looks along the boxes of an MP4 or MOV. -> whether it is one, whether its list of frames is there, and whether its end is missing */
async function whole(file) {
  const answer = await fetch(DiskStore.url(file), { method: 'HEAD' });
  if (!answer.ok) throw new Error(`no answer about its size: ${answer.status}`);
  const size = Number(answer.headers.get('content-length')) || 0, facts = { isMovie: false, hasList: false, isCut: false };
  for (let at = 0, turn = 0; at + 8 <= size && turn < 200; turn++) {
    const head = new DataView(await (await fetch(DiskStore.url(file), { headers: { range: `bytes=${at}-${Math.min(size, at + 16) - 1}` } })).arrayBuffer()), kind = String.fromCharCode(...new Uint8Array(head.buffer, 4, 4));
    if (!/^[a-zA-Z0-9 ]{4}$/.test(kind) || (!turn && !['ftyp', 'moov', 'wide', 'mdat', 'free', 'skip'].includes(kind))) break;
    facts.isMovie = true;
    facts.hasList ||= kind === 'moov';
    const short = head.getUint32(0), length = short === 1 && head.byteLength >= 16 ? Number(head.getBigUint64(8)) : short || size - at;
    if (length < 8) break;
    at += length;
    if (at > size) facts.isCut = true;
  }
  return facts;
}
const names = { avc: 'H.264', hevc: 'HEVC', vp9: 'VP9', av1: 'AV1', vp8: 'VP8', prores: 'ProRes', ac3: 'AC-3', eac3: 'E-AC-3', aac: 'AAC' };
const named = async (track) => { const inner = await track.getInternalCodecId(), codec = await track.getCodec(); return names[codec] ?? codec ?? (typeof inner === 'string' && /^[\x20-\x7e]+$/.test(inner) ? inner.trim() : undefined); };

export async function probe(file) {
  let found;
  // A recording that has just been added may still be on its way to its place; looked at too early it seemed to be whole.
  await disk.written(file);
  const boxes = await whole(file).catch((error) => { console.warn(`${file}: ${error.message}`); return {}; });
  try { found = await open(file); } catch {
    throw new Error(boxes.isMovie && !boxes.hasList ? 'To nagranie jest ucięte: brakuje końca pliku ze spisem klatek. Skopiuj je jeszcze raz z telefonu albo aparatu. Jeśli tam też się nie otwiera, zapis został przerwany.'
      : 'Tego pliku nie da się otworzyć. Kadr czyta między innymi filmy MP4, MOV, MKV, WebM, AVI i MXF oraz dźwięki MP3, M4A, WAV, FLAC i OGG.');
  }
  const { video, audio } = found, facts = { duration: 0, videoEnd: 0, audioEnd: 0, hasVideo: !!video, hasAudio: false, width: 0, height: 0, rotation: 0, frameRate: 30, isCut: boxes.isCut || undefined };
  if (!video && !audio) throw new Error('W tym pliku nie ma ani obrazu, ani dźwięku.');
  if (audio && await audio.canDecode()) Object.assign(facts, { hasAudio: true, audioEnd: await audio.computeDuration() }); else if (audio) facts.silent = await named(audio) ?? 'nieznany format';
  if (video) {
    const [space, canDecode] = await Promise.all([video.getColorSpace(), video.canDecode()]);
    Object.assign(facts, { videoEnd: await video.computeDuration(), width: await video.getSquarePixelWidth(), height: await video.getSquarePixelHeight(), rotation: await video.getRotation(), codec: await named(video), isUnreadable: !canDecode });
    const rate = await video.computeFrameRateMetrics().catch(() => null);
    if (rate) Object.assign(facts, { frameRate: rate.averageFrameRate || rate.bestGuessFrameRate || 30, shortestFrame: rate.maxFrameRate ? 1 / rate.maxFrameRate : undefined });
    facts.transfer = { hlg: 'hlg', 'arib-std-b67': 'hlg', pq: 'pq', smpte2084: 'pq' }[space?.transfer];
  }
  facts.duration = Math.max(facts.videoEnd, facts.audioEnd);
  return facts;
}

// MARK: Frames

/** Frames of one recording one after another. Going on is cheap, jumping starts again at the key frame before. */
export class FrameReader {
  constructor(file) { Object.assign(this, { file, current: null, next: null, steps: null, isEnded: false, work: Promise.resolve() }); }

  /** -> the VideoSample that is seen at this moment; it belongs to the reader. */
  at(time) {
    const result = this.work.then(() => this.find(time));
    this.work = result.catch(() => {});
    return result;
  }

  async find(time) {
    if (this.isClosed) return null;
    const { current } = this, slack = 1e-4;
    if (current && time + slack >= current.timestamp && (this.next ? time + slack < this.next.timestamp : this.isEnded)) return current;
    if (!this.steps || !current || time + slack < current.timestamp || time - current.timestamp > 1.5) await this.jump(time);
    while (!this.isEnded && (!this.next || this.next.timestamp <= time + slack)) {
      if (this.next) { this.current?.close(); this.current = this.next; this.next = null; }
      const { value, done } = await this.steps.next();
      if (done) this.isEnded = true; else if (!this.current) this.current = value; else this.next = value;
    }
    return this.current;
  }

  async jump(time) {
    await this.stop();
    const { video } = await open(this.file);
    if (!video) return;
    this.sink ??= new VideoSampleSink(video);
    const first = await video.getFirstTimestamp();
    this.isEnded = false;
    this.steps = this.sink.samples(Math.max(first, time));
  }

  async stop() {
    this.current?.close();
    this.next?.close();
    [this.current, this.next] = [null, null];
    const { steps } = this;
    this.steps = null;
    await steps?.return?.();
  }
  close() { this.isClosed = true; this.work = this.work.then(() => this.stop()).catch(() => {}); }
}

/** Every frame of a stretch, one after another; whoever asks closes them. */
export async function frames(file, from, to) {
  const { video } = await open(file);
  if (!video) throw new Error('W tym pliku nie ma obrazu.');
  return new VideoSampleSink(video).samples(Math.max(from, await video.getFirstTimestamp()), to);
}

/** A small upright picture of a film */
export async function still(file, time, side, isHeight = false) {
  const { video } = await open(file);
  if (!video) throw new Error('W tym pliku nie ma obrazu.');
  const sample = await new VideoSampleSink(video).getSample(Math.max(time, await video.getFirstTimestamp()));
  if (!sample) throw new Error('W tym miejscu nie ma obrazu.');
  try {
    const { displayWidth: w, displayHeight: h } = sample, scale = Math.min(1, side / (isHeight ? h : Math.max(w, h)));
    const canvas = new OffscreenCanvas(Math.max(1, Math.round(w * scale)), Math.max(1, Math.round(h * scale)));
    sample.draw(canvas.getContext('2d', { willReadFrequently: true }), 0, 0, canvas.width, canvas.height);
    return canvas;
  } finally { sample.close(); }
}

// MARK: Sound

const TAPS = 16, PHASES = 256, tables = new Map();
/** Windowed sinc: other sample rates without an audible trace */
function table(cutoff) {
  const key = cutoff.toFixed(4);
  if (tables.has(key)) return tables.get(key);
  const half = Math.ceil(TAPS / cutoff), result = { half, data: new Float32Array((PHASES + 1) * half * 2) };
  for (let phase = 0; phase <= PHASES; phase++) {
    let sum = 0;
    const row = result.data.subarray(phase * half * 2, (phase + 1) * half * 2);
    for (let tap = 0; tap < half * 2; tap++) {
      const x = tap - half + 1 - phase / PHASES, window = Math.abs(x) < half ? 0.5 + 0.5 * Math.cos(Math.PI * x / half) : 0;
      row[tap] = window * (x === 0 ? cutoff : Math.sin(Math.PI * x * cutoff) / (Math.PI * x));
      sum += row[tap];
    }
    for (let tap = 0; tap < half * 2; tap++) row[tap] /= sum;
  }
  tables.set(key, result);
  return result;
}

/** One stretch of a file as separate channels at the wanted rate; silence where the file has nothing */
async function decode(file, from, count, rate, channels) {
  const { audio } = await open(file), result = Array.from({ length: channels }, () => new Float32Array(count));
  if (!audio) return result;
  const length = count / rate, pad = 0.12;
  let source = null, base = 0, sourceRate = 0;
  for await (const sample of new AudioSampleSink(audio).samples(Math.max(await audio.getFirstTimestamp(), from - pad), from + length + pad)) {
    const { sampleRate, numberOfFrames, numberOfChannels, timestamp } = sample;
    if (!source) {
      sourceRate = sampleRate;
      base = Math.round((from - pad) * sampleRate);
      source = Array.from({ length: channels }, () => new Float32Array(Math.ceil((length + 2 * pad) * sampleRate) + 4096));
    }
    const at = Math.round(timestamp * sampleRate) - base, planes = [];
    for (let plane = 0; plane < numberOfChannels; plane++) { const data = new Float32Array(numberOfFrames); sample.copyTo(data, { planeIndex: plane, format: 'f32-planar' }); planes.push(data); }
    sample.close();
    // One channel is heard on both sides; of many the first two carry the sound, and the middle one the voice.
    const parts = numberOfChannels === 1 ? [planes[0], planes[0]] : numberOfChannels > 2 ? [0, 1].map((side) => planes[side].map((value, index) => value + 0.707 * planes[2][index])) : planes;
    for (let index = 0; index < numberOfFrames; index++) {
      const place = at + index;
      if (place < 0 || place >= source[0].length) continue;
      if (channels === 1) source[0][place] = (parts[0][index] + parts[1][index]) / 2; else { source[0][place] = parts[0][index]; source[1][place] = parts[1][index]; }
    }
  }
  if (!source) return result;
  if (sourceRate === rate && Number.isInteger(from * rate)) {
    const shift = from * rate - base;
    result.forEach((data, channel) => data.set(source[channel].subarray(shift, shift + count)));
    return result;
  }
  const { half, data } = table(Math.min(1, rate / sourceRate)), step = sourceRate / rate;
  for (let index = 0; index < count; index++) {
    const place = from * sourceRate + index * step - base, whole = Math.floor(place), row = Math.round((place - whole) * PHASES) * half * 2, start = whole - half + 1;
    for (let channel = 0; channel < channels; channel++) {
      let sum = 0;
      const samples = source[channel];
      for (let tap = 0; tap < half * 2; tap++) { const at = start + tap; if (at >= 0 && at < samples.length) sum += samples[at] * data[row + tap]; }
      result[channel][index] = sum;
    }
  }
  return result;
}

const BLOCK = 2 * RATE, blocks = new Map();
/** Blocks of two seconds in stereo stay in memory: about four minutes of sound. */
function block(file, number) {
  const key = `${file}|${number}`;
  let found = blocks.get(key);
  if (found) blocks.delete(key); else {
    found = decode(file, number * BLOCK / RATE, BLOCK, RATE, 2);
    found.catch(() => blocks.delete(key));
  }
  blocks.set(key, found);
  if (blocks.size > 120) blocks.delete(blocks.keys().next().value);
  return found;
}

/** Interleaved samples for the shared code */
export async function sound(file, from, to, rate, channels) {
  const { audio } = await open(file);
  if (!audio) throw new Error('W tym pliku nie ma dźwięku.');
  const start = from, end = Math.min(to, await audio.computeDuration()), count = Math.max(0, Math.round((end - start) * rate)), result = new Float32Array(count * channels), piece = 4 * rate;
  for (let at = 0; at < count; at += piece) {
    const length = Math.min(piece, count - at), planes = await decode(file, start + at / rate, length, rate, channels);
    for (let channel = 0; channel < channels; channel++) for (let index = 0; index < length; index++) result[(at + index) * channels + channel] = planes[channel][index];
  }
  return result;
}

/** Everything that is heard at one moment: the tracks of a plan with their volumes */
export class Mixer {
  constructor(plan) { this.tracks = plan.tracks.filter((track) => track.isSound); this.duration = plan.duration; }

  static gain(ramps, time) {
    if (!ramps.length) return 1;
    let value = ramps[0].from;
    for (const ramp of ramps) {
      if (time < ramp.start) break;
      value = time >= ramp.end || ramp.end <= ramp.start ? ramp.to : ramp.from + (ramp.to - ramp.from) * (time - ramp.start) / (ramp.end - ramp.start);
    }
    return value;
  }

  /** -> [left, right] from this sample on */
  async mix(from, count) {
    const result = [new Float32Array(count), new Float32Array(count)];
    await Promise.all(this.tracks.flatMap((track) => track.segments.filter((segment) => segment.file && segment.start * RATE < from + count && (segment.start + segment.duration) * RATE > from).map((segment) => this.add(result, from, count, track, segment))));
    return result;
  }

  async add(result, from, count, track, segment) {
    const first = Math.max(from, Math.round(segment.start * RATE)), last = Math.min(from + count, Math.round((segment.start + segment.duration) * RATE));
    if (last <= first) return;
    const speed = segment.sourceDuration / segment.duration, isPlain = Math.abs(speed - 1) < 1e-4;
    const place = (index) => segment.sourceStart * RATE + (index - segment.start * RATE) * (isPlain ? 1 : speed);
    const start = isPlain ? Math.round(place(first)) : place(first), low = Math.floor(start / BLOCK), high = Math.floor((place(last) + 2) / BLOCK);
    const parts = await Promise.all(Array.from({ length: high - low + 1 }, (_, index) => low + index < 0 ? null : block(segment.file, low + index).catch(() => null)));
    const STEP = 128;
    for (let at = first; at < last; at += STEP) {
      const end = Math.min(last, at + STEP), a = Mixer.gain(track.ramps, at / RATE), b = Mixer.gain(track.ramps, end / RATE);
      if (a === 0 && b === 0) continue;
      for (let index = at; index < end; index++) {
        const volume = a + (b - a) * (index - at) / (end - at), exact = isPlain ? start + index - first : place(index), whole = Math.floor(exact), rest = exact - whole;
        const part = parts[Math.floor(whole / BLOCK) - low];
        if (!part) continue;
        const inside = ((whole % BLOCK) + BLOCK) % BLOCK;
        for (let side = 0; side < 2; side++) {
          let value = part[side][inside];
          if (rest) { const other = inside + 1 < BLOCK ? part[side][inside + 1] : parts[Math.floor((whole + 1) / BLOCK) - low]?.[side][0] ?? 0; value += (other - value) * rest; }
          result[side][index - from] += value * volume;
        }
      }
    }
  }
}

/** Faster or slower with the same pitch: short pieces are laid over each other where they fit best. */
export class Stretcher {
  constructor(mixer, start, speed) { Object.assign(this, { mixer, start, speed, count: 0, tail: null, last: null }); }
  static HOP = 960;
  static SEARCH = 480;

  /** The next stretch of 20 ms steps */
  async read(steps) {
    const { HOP, SEARCH } = Stretcher, result = [new Float32Array(steps * HOP), new Float32Array(steps * HOP)];
    const place = (step) => Math.round(this.start + step * HOP * this.speed);
    const from = Math.min(place(this.count) - SEARCH, this.last === null ? Infinity : this.last + HOP), to = Math.max(place(this.count + steps), (this.last ?? 0) + HOP) + 2 * HOP + SEARCH;
    const source = await this.mixer.mix(from, to - from);
    for (let step = 0; step < steps; step++, this.count++) {
      let at = place(this.count) - from;
      if (this.last !== null) {
        // What would have come next without any change
        const wanted = this.last + HOP - from;
        let best = -Infinity, found = at;
        for (let shift = -SEARCH; shift <= SEARCH; shift += 8) {
          const here = at + shift;
          if (here < 0) continue;
          let sum = 0, energy = 1e-6;
          for (let index = 0; index < HOP; index += 6) { const value = source[0][here + index] + source[1][here + index]; sum += value * (source[0][wanted + index] + source[1][wanted + index]); energy += value * value; }
          const score = sum / Math.sqrt(energy);
          if (score > best) { best = score; found = here; }
        }
        at = found;
      }
      for (let side = 0; side < 2; side++) {
        for (let index = 0; index < HOP; index++) {
          const rise = 0.5 - 0.5 * Math.cos(Math.PI * index / HOP);
          result[side][step * HOP + index] = this.tail ? this.tail[side][index] * (1 - rise) + source[side][at + index] * rise : source[side][at + index];
        }
      }
      this.tail = source.map((samples) => samples.slice(at + HOP, at + 2 * HOP));
      this.last = at + from;
    }
    return result;
  }
}

// MARK: Writing

export class FilmWriter {
  /** @param copied a track of a recording whose picture goes into the new file as it is, with copyPicture() */
  static async open(file, { frameRate, bitrate, hasSound, codec = 'avc', copied = null }) {
    const writer = new FilmWriter();
    let work = Promise.resolve();
    writer.size = 0;
    const send = (data, at, isNew) => fetch(`${DiskStore.url(file)}&kind=write&at=${at}${isNew ? '&isNew=1' : ''}`, { method: 'POST', body: data }).then(async (answer) => { if (!answer.ok) throw new Error(await answer.text()); });
    await send(new Uint8Array(), 0, true);
    const target = new StreamTarget(new WritableStream({
      write: ({ data, position }) => { writer.size = Math.max(writer.size, position + data.length); return (work = work.then(() => send(data, position))); },
    }), { chunked: true, chunkSize: 8 << 20 });
    writer.output = new Output({ format: copied ? new MovOutputFormat({ fastStart: false }) : new Mp4OutputFormat({ fastStart: false }), target });
    if (copied) {
      writer.video = new EncodedVideoPacketSource(await copied.getCodec());
      writer.output.addVideoTrack(writer.video, { rotation: await copied.getRotation() });
    } else {
      writer.video = new VideoSampleSource({ codec, bitrate: Math.round(bitrate), keyFrameInterval: 2, latencyMode: 'quality', hardwareAcceleration: 'no-preference' });
      writer.output.addVideoTrack(writer.video, { frameRate });
    }
    if (hasSound) {
      const options = { numberOfChannels: 2, sampleRate: RATE, bitrate: 192_000 };
      writer.soundCodec = await canEncodeAudio('aac', options) ? 'aac' : copied ? 'pcm-s16' : 'opus';
      writer.audio = new AudioSampleSource({ codec: writer.soundCodec, bitrate: 192_000 });
      writer.output.addAudioTrack(writer.audio);
    }
    await writer.output.start();
    return writer;
  }

  async addFrame(canvas, time, duration) {
    const frame = new VideoFrame(canvas, { timestamp: Math.round(time * 1e6), duration: Math.round(duration * 1e6), alpha: 'discard' }), sample = new VideoSample(frame);
    try { await this.video.add(sample); } finally { sample.close(); }
  }
  /** Interleaved stereo */
  async addSound(samples, from) {
    const sample = new AudioSample({ data: samples, format: 'f32', numberOfChannels: 2, sampleRate: RATE, timestamp: from / RATE });
    try { await this.audio.add(sample); } finally { sample.close(); }
  }
  /** The pictures of a recording one after another, not decoded and not touched. before(time) brings the sound up to there. */
  async copyPicture(track, before) {
    const sink = new EncodedPacketSink(track), decoderConfig = await track.getDecoderConfig();
    // A few cameras begin a little before zero; the file may not.
    const late = Math.max(0, -await track.getFirstTimestamp());
    let isFirst = true;
    for await (const packet of sink.packets()) {
      await before(packet.timestamp + late, late);
      await this.video.add(late ? packet.clone({ timestamp: packet.timestamp + late }) : packet, isFirst ? { decoderConfig } : undefined);
      isFirst = false;
    }
    return late;
  }
  async finish() { await this.output.finalize(); return this.size; }
  async cancel() { await this.output.cancel().catch(() => {}); }
}
