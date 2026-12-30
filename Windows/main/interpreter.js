// Translates on this computer with the engine and the models of Firefox Translations (Bergamot, MPL 2.0). From Polish to English, and from there on to the other languages.
import * as fs from 'node:fs/promises';
import path from 'node:path';
import { Worker } from 'node:worker_threads';
import { gunzipSync } from 'node:zlib';

const port = process.parentPort ?? { postMessage: (message) => process.send(message), on: (name, work) => process.on(name, (data) => work({ data })) };
const folder = process.env.KADR_LANGUAGES, FIRST = 'plen';
let worker, count = 0, second = null, work = Promise.resolve();
const waiting = new Map();

function call(name, ...args) {
  return new Promise((resolve, reject) => { const id = ++count; waiting.set(id, { resolve, reject }); worker.postMessage({ id, name, args }); });
}
async function load(pair) {
  const read = async (name) => { const bytes = gunzipSync(await fs.readFile(path.join(folder, name))); return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.length); };
  const [model, shortlist, vocab] = await Promise.all([`model.${pair}.intgemm.alphas.bin.gz`, `lex.50.50.${pair}.s2t.bin.gz`, `vocab.${pair}.spm.gz`].map(read));
  await call('loadTranslationModel', { from: pair.slice(0, 2), to: pair.slice(2) }, { model, shortlist, vocabs: [vocab] });
}
async function open() {
  if (worker) return;
  // The engine looks for its program under the path of an address: "/D:/…" and "%20" are no places on a disk, so it is told the right one.
  worker = new Worker(`const fs = require('node:fs/promises'), path = require('node:path'), { workerData } = require('node:worker_threads'), read = fs.readFile;
    fs.readFile = (place, ...rest) => read(/[.]wasm$/.test(String(place)) ? path.join(workerData, path.basename(String(place))) : place, ...rest);
    require(path.join(workerData, 'translator-worker.js'));`, { eval: true, workerData: folder });
  const over = (error) => { for (const { reject } of waiting.values()) reject(error); waiting.clear(); worker = null; second = null; };
  worker.on('message', ({ id, result, error }) => { const one = waiting.get(id); waiting.delete(id); if (error) one?.reject(new Error(error.message)); else one?.resolve(result); });
  worker.on('error', over);
  worker.on('exit', () => over(new Error('the engine has ended')));
  await call('initialize', { cacheSize: 0 });
  await load(FIRST);
}
async function translate({ texts, to }) {
  await open();
  const pair = `en${to}`;
  if (to !== 'en' && second !== pair) {
    // All models at once do not fit into the memory of the engine.
    if (second) await call('freeTranslationModel', { from: 'en', to: second.slice(2) });
    second = null;
    await load(pair);
    second = pair;
  }
  const models = [{ from: 'pl', to: 'en' }, ...(to === 'en' ? [] : [{ from: 'en', to }])], result = [];
  for (let at = 0; at < texts.length; at += 32) result.push(...await call('translate', { models, texts: texts.slice(at, at + 32).map((text) => ({ text, html: false })) }));
  return result.map(({ target }) => target.text.trim());
}
port.on('message', ({ data }) => {
  work = work.then(() => translate(data)).then((result) => port.postMessage({ number: data.number, result }), (error) => {
    console.error(error);
    worker?.terminate();
    port.postMessage({ number: data.number, error: 'Tłumaczenie się nie udało. Zamknij inne programy i spróbuj ponownie.' });
  });
});
