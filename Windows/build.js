// Puts the window together: node build.js [folder with kadr.wasm]
import { build } from 'esbuild';
import fs from 'node:fs/promises';
import path from 'node:path';

const here = import.meta.dirname, out = path.join(here, 'build', 'window'), core = process.argv[2] ?? path.join(here, 'build', 'core');
await fs.mkdir(out, { recursive: true });
await build({
  entryPoints: { ui: path.join(here, 'app/ui/main.jsx'), worker: path.join(here, 'app/engine/worker.js'), listener: path.join(here, 'app/engine/listener.js') },
  outdir: out, bundle: true, format: 'esm', target: "chrome140", minify: true, sourcemap: 'linked', jsx: 'automatic', jsxImportSource: 'preact', legalComments: 'none',
  external: ['node:*'],
});
await build({
  entryPoints: { main: path.join(here, 'main/main.js'), preload: path.join(here, 'main/preload.js'), ear: path.join(here, 'main/ear.js'), cleaner: path.join(here, 'main/cleaner.js'), interpreter: path.join(here, 'main/interpreter.js') },
  outdir: path.join(here, 'build', 'main'), outExtension: { '.js': '.cjs' }, bundle: true, platform: 'node', format: 'cjs', target: 'node22', external: ['electron'],
});
for (const [from, to] of [['app/index.html', 'index.html'], ['app/style.css', 'style.css'], ['app/engine/shaders.wgsl', 'shaders.wgsl'], ['LICENCES.txt', 'licences.txt']]) await fs.copyFile(path.join(here, from), path.join(out, to));
// The models and the runtime that looks through them
const ml = path.join(out, 'ml'), runtime = path.join(here, 'node_modules/onnxruntime-web/dist');
await fs.mkdir(ml, { recursive: true });
for (const file of await fs.readdir(path.join(here, 'models'))) if (file.endsWith('.onnx')) await fs.copyFile(path.join(here, 'models', file), path.join(ml, file));
for (const file of ['ort-wasm-simd-threaded.asyncify.mjs', 'ort-wasm-simd-threaded.asyncify.wasm']) await fs.copyFile(path.join(runtime, file), path.join(ml, file));
await fs.copyFile(path.join(here, 'node_modules/libheif-js/libheif-wasm/libheif-bundle.mjs'), path.join(ml, 'libheif.mjs'));
await fs.copyFile(path.join(here, 'node_modules/libheif-js/libheif-wasm/LICENSE'), path.join(ml, 'libheif-licence.txt'));
await fs.copyFile(path.join(core, 'kadr.wasm'), path.join(out, 'kadr.wasm'));
console.log(`window: ${out}`);
