// A process of its own that only listens: the window stays quick, and all its memory is gone when it ends.
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';

const RATE = 16_000;
/** The model hears a sound best in one piece, but its memory grows with the length. */
const LONGEST = 28, SHORTEST = 14;
const HOP = RATE / 50;

const port = process.parentPort ?? { postMessage: (message) => process.send(message), on: (name, work) => process.on(name, (data) => work({ data })) };
let engine, listener, problem, turn = 0, kept = new Float32Array(), heard = 0;

/** The quietest place where a long sound can be divided */
export function border(samples, from, to) {
  let best = to, lowest = Infinity;
  const energy = [];
  for (let at = from; at + HOP <= to; at += HOP) { let sum = 0; for (let index = at; index < at + HOP; index++) sum += samples[index] ** 2; energy.push(sum); }
  // A quarter of a second: a pause and not the gap in front of a "p"
  for (let index = 6; index < energy.length - 6; index++) {
    let sum = 0;
    for (let near = index - 6; near <= index + 6; near++) sum += energy[near];
    if (sum <= lowest) { lowest = sum; best = from + index * HOP + HOP / 2; }
  }
  return best;
}

/** Parts of words with their moments → words */
export function words({ tokens = [], timestamps = [], durations = [], ys_log_probs: sure = [] }, length) {
  const list = [];
  // Figures come with a space of their own in front of them.
  tokens.forEach((token, index) => {
    const isSign = !/[\p{L}\p{N}]/u.test(token), start = timestamps[index], end = Math.min(length, start + (durations[index] || 0.08));
    if (/^[ ▁]/.test(token) && (!isSign || !token.replace(/[ ▁]+/, '')) || !list.length) list.push({ text: token.replace(/^[ ▁]+/, ''), start, end, sure: sure[index] ?? 0 });
    else {
      const last = list.at(-1);
      last.text += token.replace(/^[ ▁]+/, '');
      if (!isSign) { last.end = end; last.sure = Math.min(last.sure, sure[index] ?? 0); }
    }
  });
  return list.filter(({ text }) => /[\p{L}\p{N}]/u.test(text)).map(({ text, start, end, sure }) => ({ text, start, end: Math.max(end, start + 0.04), confidence: Math.round(Math.exp(sure) * 100) / 100 }));
}

/** Beside a pause the model is up to half a second off, and always into the silence. There the sound itself shows where a word begins and ends. */
export function tighten(list, samples) {
  const hop = RATE / 100, loud = new Float32Array(Math.floor(samples.length / hop));
  for (let frame = 0; frame < loud.length; frame++) { let sum = 1e-9; for (let index = frame * hop; index < (frame + 1) * hop; index++) sum += samples[index] ** 2; loud[frame] = Math.log(sum); }
  const sorted = loud.slice().sort(), floor = sorted[Math.floor(sorted.length * 0.05)], voice = sorted[Math.floor(sorted.length * 0.9)], limit = floor + (voice - floor) * 0.35;
  const isVoice = (frame) => frame >= 0 && frame < loud.length && loud[frame] > limit && (loud[frame + 1] > limit || loud[frame - 1] > limit);
  // Music under the voice, or no pause at all: nothing to go by.
  if (!(voice - floor > 3)) return list;
  list.forEach((word, index) => {
    let from = Math.round(word.start * 100), to = Math.min(loud.length, Math.round(word.end * 100));
    const next = index + 1 < list.length ? Math.round(list[index + 1].start * 100) : loud.length;
    let start = from, end = to;
    while (start < to && !isVoice(start)) start++;
    while (end > from && !isVoice(end - 1)) end--;
    if (end - start < 5) return;
    if (end === to) while (end < next && end < to + 15 && isVoice(end)) end++;
    // A little air: the first and the last sound of a word are often quiet.
    if (start > from) word.start = Math.max(from, start - 3) / 100;
    if (end !== to) word.end = end > to ? Math.min(next, end) / 100 : Math.min(to, end + 5) / 100;
  });
  return list;
}

/** How evenly a voice sounds around a moment: [likeness of one wave to the next, pitch in Hz] */
function tone(samples, at) {
  const half = RATE / 50, from = Math.max(0, at - half), part = samples.subarray(from, Math.min(samples.length, at + half));
  let best = 0, pitch = 0;
  for (let lag = Math.floor(RATE / 380); lag <= Math.floor(RATE / 70); lag++) {
    let both = 0, one = 1e-9, other = 1e-9;
    for (let index = 0; index + lag < part.length; index++) { both += part[index] * part[index + lag]; one += part[index] ** 2; other += part[index + lag] ** 2; }
    const likeness = both / Math.sqrt(one * other);
    if (likeness > best + 0.02) { best = likeness; pitch = RATE / lag; }
  }
  return [best, pitch];
}

/** What the model writes here and there where somebody only hums ("N", "AN"); which of it depends on the processor. After a number it is a unit. */
const isHum = (word, before) => /^([aeuyh]{0,2}[nmh]{1,3}|[ąę])[^\p{L}\p{N}]*$/iu.test(word.text) && !/\p{N}/u.test(before?.text ?? '');

/** The model passes over "yyy" and "eee". An even voice in a place without a word is one of them: it is written down, but not for the captions. */
export function hesitations(all, samples) {
  const hums = all.filter((word, index) => isHum(word, all[index - 1])), list = all.filter((word) => !hums.includes(word));
  const step = RATE / 100, energy = (at) => { let sum = 0; for (let index = at; index < Math.min(samples.length, at + step); index++) sum += samples[index] ** 2; return Math.sqrt(sum / step); };
  let voice = 0, count = 0;
  for (const { start, end } of list) for (let at = Math.round(start * RATE); at < end * RATE; at += step) { voice += energy(at); count++; }
  const limit = voice / Math.max(1, count) * 0.35, found = [];
  for (let index = 0; index <= list.length; index++) {
    const from = (list[index - 1]?.end ?? 0) + 0.02, to = (list[index]?.start ?? samples.length / RATE) - 0.02;
    let run = [];
    const close = () => {
      // Long, and on about one note: a word that was not understood goes up and down.
      if (run.length >= 20) found.push({ text: 'yyy', start: run[0].time, end: Math.min(to, run.at(-1).time + 0.02), confidence: 1, isFiller: true });
      run = [];
    };
    if (to - from >= 0.2) for (let time = from; time < to; time += 0.01) {
      const at = Math.round(time * RATE), [likeness, pitch] = energy(at) > limit ? tone(samples, at) : [0, 0];
      if (likeness < 0.6) { close(); continue; }
      if (run.length && Math.max(pitch, ...run.map((one) => one.pitch)) > 1.4 * Math.min(pitch, ...run.map((one) => one.pitch))) close();
      run.push({ time, pitch });
    }
    close();
  }
  for (const word of list) if (/^(e+|y+|m{2,}|yhm)[^\p{L}\p{N}]*$/iu.test(word.text) && word.end - word.start >= 0.15) { word.text = { e: 'eee', y: 'yyy', m: 'mmm' }[word.text[0].toLowerCase()]; word.isFiller = true; }
  // Where the sound itself has no hum, the letter stays what it was.
  const kept = hums.filter((word) => !found.some((one) => one.start < word.end + 0.1 && one.end > word.start - 0.1));
  return [...list, ...kept, ...found].sort((a, b) => a.start - b.start);
}

function listen(samples) {
  // Almost nothing to hear: silence would only make the model guess.
  let peak = 0;
  for (const value of samples) if (Math.abs(value) > peak) peak = Math.abs(value);
  const shift = heard / RATE;
  heard += samples.length;
  if (samples.length < RATE * 0.2 || peak < 0.003) return [];
  const stream = engine.createOfflineStream(listener);
  engine.acceptWaveformOffline(stream, { samples, sampleRate: RATE });
  engine.decodeOfflineStream(listener, stream);
  const list = words(JSON.parse(engine.getOfflineStreamResultAsJson(stream)), samples.length / RATE);
  return hesitations(tighten(list, samples), samples).map((word) => ({ ...word, start: shift + word.start, end: shift + word.end }));
}

const work = {
  open({ folder }) {
    engine = createRequire(path.join(process.env.KADR_EAR, 'x.js'))(path.join(process.env.KADR_EAR, 'sherpa-onnx.node'));
    const file = (name) => path.join(folder, name);
    listener = engine.createOfflineRecognizer({
      featConfig: { sampleRate: RATE, featureDim: 80 },
      modelConfig: {
        transducer: { encoder: file('encoder.int8.onnx'), decoder: file('decoder.int8.onnx'), joiner: file('joiner.int8.onnx') }, tokens: file('tokens.txt'),
        // The other half of the processor belongs to the window.
        numThreads: Math.min(8, Math.max(2, Math.floor(os.availableParallelism() / 2))), provider: 'cpu', modelType: 'nemo_transducer', debug: 0,
      },
    });
  },
  begin(order) { if (!listener) throw new Error(problem); ({ turn } = order); kept = new Float32Array(); heard = 0; },
  hear(order) {
    if (order.turn !== turn) throw new Error('Przerwano.');
    const { buffer, byteOffset, byteLength } = Uint8Array.from(order.samples), fresh = new Float32Array(buffer, byteOffset, byteLength / 4), list = [];
    const all = new Float32Array(kept.length + fresh.length);
    all.set(kept);
    all.set(fresh, kept.length);
    let at = 0;
    while (all.length - at > LONGEST * RATE) {
      const end = border(all, at + SHORTEST * RATE, at + LONGEST * RATE);
      list.push(...listen(all.slice(at, end)));
      at = end;
    }
    kept = all.slice(at);
    if (order.isLast) { list.push(...listen(kept)); kept = new Float32Array(); }
    return list;
  },
};

if (process.env.KADR_EAR) port.on('message', ({ data }) => {
  try { port.postMessage({ number: data.number, result: work[data.kind](data) ?? {} }); } catch (error) { if (data.kind === 'open') problem = `Model mowy się nie otworzył (${error?.message ?? error}). Usuń go i pobierz jeszcze raz.`; port.postMessage({ number: data.number, error: String(error?.message ?? error) }); }
});
