// The shared code under Node, without a window: files in memory, letters of equal width, no pictures.
import { readFileSync, readdirSync, statSync, openSync, readSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { Core } from '../app/engine/core.js';
import { Files, MemoryStore } from '../app/engine/files.js';

export const root = fileURLToPath(new URL('../../', import.meta.url));

/** Everything that comes with the app, under the names that it has there */
export function resources() {
  const list = {};
  const add = (folder, place, filter = () => true) => {
    for (const name of readdirSync(join(root, folder))) {
      const path = join(root, folder, name), facts = statSync(path);
      if (facts.isDirectory() || !filter(name)) continue;
      list[`${place}/${name}`] = { path, size: facts.size, read: (from, to) => { const bytes = new Uint8Array(to - from), file = openSync(path); readSync(file, bytes, 0, bytes.length, from); return bytes; } };
    }
  };
  add('Kadr/Resources/Fonts', '/app/Fonts');
  add('Kadr/Resources/AudioLibrary', '/app/AudioLibrary');
  add('Packs', '/app', (name) => name.endsWith('.kadrpack'));
  return list;
}

export async function start({ store = new MemoryStore(resources()), answers = {}, wasm = process.env.KADR_WASM ?? join(root, 'Windows/build/core/kadr.wasm') } = {}) {
  const lines = [], files = new Files(store);
  files.onError = (error) => { throw error; };
  const window = {
    lines, log: (line) => lines.push(line), measure: (font, text) => [...text].length * 50, draw: (words, texts, width, height, give) => { give(new Uint8Array(width * height * 4)); return 1; },
    picture: () => ({ width: 100, height: 100 }), pixels: () => new Uint8Array(40_000), keep: () => {},
    ask: async (question) => {
      if (!answers[question.ask]) throw new Error(`Nobody answers ${question.ask}`);
      return answers[question.ask](question);
    },
  };
  const core = await Core.start(readFileSync(wasm), files, window);
  const state = {};
  const read = () => Object.assign(state, core.news());
  /** Waits until the shared code has come to rest in the wanted way. */
  const until = async (is, seconds = 20) => {
    const end = Date.now() + seconds * 1000;
    while (!is(read())) { if (Date.now() > end) throw new Error('Waited too long: ' + is + '\n' + lines.slice(-5).join('\n') + '\n' + (state.ui?.message ?? '')); await new Promise((done) => setTimeout(done, 10)); }
    return state;
  };
  return { core, files, store, state, read, until, lines };
}
