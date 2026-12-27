// The installed program: node test/program.test.js <Kadr.exe> [folder for pictures] [more switches for the program]
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createRequire } from 'node:module';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { scenario } from './scenario.js';

const { chromium } = createRequire(import.meta.url)('playwright-core');
const [program, folder, ...switches] = process.argv.slice(2), shots = path.resolve(folder ?? 'build/shots'), home = await fs.mkdtemp(path.join(os.tmpdir(), 'kadr-program-')), port = 9333;
await fs.mkdir(shots, { recursive: true });
const child = spawn(program, [`--remote-debugging-port=${port}`, ...switches], { env: { ...process.env, KADR_TEST: '1', KADR_HOME: home, KADR_KEEP: home }, stdio: 'inherit' });
const ended = new Promise((done) => child.on('exit', done));
let code = 0;
try {
  let browser;
  for (let turn = 0; !browser; turn++) { try { browser = await chromium.connectOverCDP(`http://127.0.0.1:${port}`); } catch (error) { if (turn > 60) throw error; await new Promise((done) => setTimeout(done, 1000)); } }
  let page;
  for (let turn = 0; !page; turn++) { page = browser.contexts()[0].pages().find((one) => one.url().startsWith('kadr://app/')); if (!page) { if (turn > 60) throw new Error('No window'); await new Promise((done) => setTimeout(done, 500)); } }
  page.on('console', (message) => { if (['error', 'warning'].includes(message.type())) console.log('  page: ' + message.text().slice(0, 600)); });
  page.on('pageerror', (error) => console.log('  page: ' + error.stack));

  // Nothing of the program or of the network is open to the page.
  assert.deepEqual(await page.evaluate(() => [typeof require, typeof process, typeof module]), ['undefined', 'undefined', 'undefined']);
  assert.equal(await page.evaluate(() => fetch('https://github.com/').then(() => 'open', () => 'closed')), 'closed');
  assert.equal(await page.evaluate(() => fetch('/files?path=/data/../../secret').then((answer) => answer.status)), 500);
  console.log('version', await page.evaluate(() => kadr.version), '| WebGPU', await page.evaluate(async () => { const adapter = await navigator.gpu?.requestAdapter(); return adapter ? `${adapter.info.vendor} ${adapter.info.architecture} ${adapter.info.description}` : 'no adapter'; }));

  // The dialog of the system cannot be used from here, so files are dropped on the window, as from the Explorer.
  const pick = async (paths) => {
    await page.evaluate(() => { document.getElementById('test-field')?.remove(); document.body.append(Object.assign(document.createElement('input'), { type: 'file', multiple: true, id: 'test-field' })); });
    await page.locator('#test-field').setInputFiles(paths);
    await page.evaluate(() => { const data = new DataTransfer(); for (const file of document.getElementById('test-field').files) data.items.add(file); document.querySelector('.app').dispatchEvent(new DragEvent('drop', { bubbles: true, cancelable: true, dataTransfer: data })); document.getElementById('test-field').remove(); });
  };
  const start = Date.now();
  try {
    const result = await scenario(page, { pick, kept: path.join(home, 'Kadr'), shots, step: (name) => console.log(`${((Date.now() - start) / 1000).toFixed(0).padStart(4)} s  ${name}`) });
    console.log(result);
    await fs.copyFile(result.film, path.join(shots, 'film.mp4'));
    console.log('codecs', await page.evaluate(async () => ({ avc: (await VideoEncoder.isConfigSupported({ codec: 'avc1.640033', width: 3840, height: 2160 })).supported, aac: (await AudioEncoder.isConfigSupported({ codec: 'mp4a.40.2', sampleRate: 48_000, numberOfChannels: 2, bitrate: 192_000 })).supported, hevcDecode: (await VideoDecoder.isConfigSupported({ codec: 'hvc1.1.6.L120.B0' })).supported })));
  } catch (error) { await page.screenshot({ path: path.join(shots, 'blad.png') }).catch(() => {}); console.log('  state:', await page.evaluate(() => JSON.stringify({ errors: engine.errors, message: engine.state.ui?.message, job: engine.state.job, facts: null })).catch(String)); throw error; }

  // The window closes by itself and leaves a saved project behind.
  await page.evaluate(() => window.close());
  const left = await Promise.race([ended, new Promise((done) => setTimeout(done, 20_000, 'late'))]);
  assert.notEqual(left, 'late', 'the program ends');
  assert.ok((await fs.readdir(path.join(home, 'Dane/Documents/Projects'))).length >= 3);
  console.log('all right');
} catch (error) { console.error(error); code = 1; }
if (child.exitCode === null) child.kill();
process.exit(code);
