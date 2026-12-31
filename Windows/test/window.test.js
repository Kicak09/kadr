// The window in an ordinary Chromium: node test/window.test.js [folder for pictures]
import { createReadStream } from 'node:fs';
import { createRequire } from 'node:module';
import fs from 'node:fs/promises';
import path from 'node:path';
import { Readable } from 'node:stream';
import { scenario } from './scenario.js';
import { serve } from './server.js';

const { chromium } = createRequire(import.meta.url)('playwright');
const shots = path.resolve(process.argv[2] ?? path.join(import.meta.dirname, '../build/shots'));
await fs.mkdir(shots, { recursive: true });
// KADR_MODEL: the packed model on this disk, instead of the one from the internet. It comes slowly, so that it can be stopped.
const local = process.env.KADR_MODEL && (async (address, { signal, headers }) => {
  const from = Number(/\d+/.exec(headers.range ?? '')?.[0] ?? 0);
  const slowly = async function* () { for await (const piece of createReadStream(process.env.KADR_MODEL, { start: from, highWaterMark: 4 << 20, signal })) { yield piece; await new Promise((done) => setTimeout(done, 40)); } };
  return new Response(Readable.toWeb(Readable.from(slowly())), { status: from ? 206 : 200 });
});
const server = await serve(0, undefined, local || undefined);
const browser = await chromium.launch({ args: ['--enable-unsafe-webgpu', '--enable-unsafe-swiftshader', '--enable-features=Vulkan', '--use-webgpu-adapter=swiftshader', '--use-vulkan=swiftshader', '--use-angle=swiftshader', '--autoplay-policy=no-user-gesture-required', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'] });
let code = 0;
try {
  const open = async () => {
    const page = await browser.newPage({ viewport: { width: Number(process.env.KADR_WIDE ?? 1440), height: Number(process.env.KADR_HIGH ?? 900) } });
    page.on('console', (message) => { if (message.type() === 'error' && !message.text().includes('404')) console.log('  page: ' + message.text().slice(0, 600)); });
    page.on('pageerror', (error) => console.log('  page: ' + error.stack));
    await page.goto(server.address);
    return page;
  };
  const page = await open(), start = Date.now();
  const pick = async (paths, click) => { const [chooser] = await Promise.all([page.waitForEvent('filechooser'), click()]); await chooser.setFiles(paths); };
  try { console.log(await scenario(page, { pick, kept: server.kept, shots, only: process.env.KADR_ONLY, step: (name) => console.log(`${((Date.now() - start) / 1000).toFixed(0).padStart(4)} s  ${name}`) })); } catch (error) { await page.screenshot({ path: path.join(shots, 'blad.png') }); console.log('  state:', await page.evaluate(() => JSON.stringify({ errors: engine.errors, message: engine.state.ui?.message, job: engine.state.job })).catch(String)); throw error; }

  // Everything is still there after the window has been closed.
  const name = await page.evaluate(() => engine.state.film.name), count = await page.evaluate(() => engine.state.projects.list.length);
  await page.evaluate(() => engine.wish('leave'));
  await page.close();
  const again = await open();
  // An empty film is not kept.
  if (process.env.KADR_ONLY !== 'layout') await again.waitForFunction(([name, count]) => window.engine?.isReady && engine.state.film?.name === name && engine.state.projects?.list.length === count && engine.state.player?.hasFilm, [name, count], { timeout: 60_000 });
  console.log('all right');
} catch (error) { console.error(error); code = 1; }
await browser.close();
await server.close();
await fs.rm(server.home, { recursive: true, force: true });
process.exit(code);
