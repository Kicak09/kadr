// Separates a voice from everything around it with DPDFNet (Ceva, Apache 2.0), run by the same engine that listens to speech. 48 000 numbers a second, one channel.
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';

const RATE = 48_000;
/** So much later comes a sound out than it went in. */
const LATE = 1920;
const port = process.parentPort ?? { postMessage: (message) => process.send(message), on: (name, work) => process.on(name, (data) => work({ data })) };
const { KADR_EAR: place, KADR_CLEANER: model } = process.env;
const voices = new Map();
let engine;

function run(voice, samples) { return engine.onlineSpeechDenoiserRunWrapper(voice.handle, { samples, sampleRate: RATE, enableExternalBuffer: false })?.samples ?? new Float32Array(); }

const work = {
  begin({ turn }) {
    engine ??= createRequire(path.join(place, 'x.js'))(path.join(place, 'sherpa-onnx.node'));
    voices.set(turn, { skip: LATE, handle: engine.createOnlineSpeechDenoiser({ model: { dpdfnet: { model }, numThreads: os.availableParallelism() > 2 ? 2 : 1, provider: 'cpu', debug: 0 } }) });
    return {};
  },
  /** → as many numbers as came in, all in all, and each at its place */
  clean({ turn, samples, isLast }) {
    const voice = voices.get(turn);
    if (!voice) throw new Error('Przerwano.');
    const { buffer } = Uint8Array.from(samples), parts = [run(voice, new Float32Array(buffer))];
    if (isLast) {
      parts.push(run(voice, new Float32Array(LATE)), engine.onlineSpeechDenoiserFlushWrapper(voice.handle, false)?.samples ?? new Float32Array());
      voices.delete(turn);
    }
    const all = new Float32Array(parts.reduce((sum, part) => sum + part.length, 0));
    let at = 0;
    for (const part of parts) { all.set(part, at); at += part.length; }
    const from = Math.min(voice.skip, all.length);
    voice.skip -= from;
    const result = all.slice(from);
    return new Uint8Array(result.buffer);
  },
  end({ turn }) { voices.delete(turn); return {}; },
};
port.on('message', ({ data }) => { try { port.postMessage({ number: data.number, result: work[data.kind](data) }); } catch (error) { port.postMessage({ number: data.number, error: `Izolacja głosu się nie udała: ${error.message}` }); } });
