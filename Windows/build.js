// Puts the window together: node build.js [folder with kadr.wasm]
import { build } from 'esbuild';
import fs from 'node:fs/promises';
import path from 'node:path';

const here = import.meta.dirname, out = path.join(here, 'build', 'window'), core = process.argv[2] ?? path.join(here, 'build', 'core');
await fs.mkdir(out, { recursive: true });
await build({
  entryPoints: { ui: path.join(here, 'app/ui/main.jsx'), worker: path.join(here, 'app/engine/worker.js') },
  outdir: out, bundle: true, format: 'esm', target: "chrome140", minify: true, sourcemap: 'linked', jsx: 'automatic', jsxImportSource: 'preact', legalComments: 'none',
  external: ['node:*'],
});
for (const [from, to] of [['app/index.html', 'index.html'], ['app/style.css', 'style.css'], ['app/engine/shaders.wgsl', 'shaders.wgsl'], ['LICENCES.txt', 'licences.txt']]) await fs.copyFile(path.join(here, from), path.join(out, to));
await fs.copyFile(path.join(core, 'kadr.wasm'), path.join(out, 'kadr.wasm'));
console.log(`window: ${out}`);
