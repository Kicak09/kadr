// The installed program: node test/program.test.js <Kadr.exe> [folder for pictures] [more switches for the program]
import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { scenario } from './scenario.js';

const { chromium } = createRequire(import.meta.url)('playwright-core');
const [program, folder, ...switches] = process.argv.slice(2), shots = path.resolve(folder ?? 'build/shots'), home = await fs.mkdtemp(path.join(os.tmpdir(), 'kadr-program-')), port = 9333;
await fs.mkdir(shots, { recursive: true });
let drawn = [], child, ended, canShoot = true, tries = 0;

/** The program with these switches, or null when it cannot draw with them (a runner has no graphics card) */
async function begin(more, isLast = false) {
  child = spawn(program, [`--remote-debugging-port=${port}`, '--use-fake-device-for-media-stream', ...more], { env: { ...process.env, KADR_TEST: '1', KADR_HOME: home, KADR_KEEP: home, KADR_PICK: path.join(home, 'wybrane.json') }, stdio: 'inherit' });
  ended = new Promise((done) => child.on('exit', done));
  let browser, page;
  for (let turn = 0; !browser; turn++) { try { browser = await chromium.connectOverCDP(`http://127.0.0.1:${port}`); } catch (error) { if (turn > 60) throw error; await new Promise((done) => setTimeout(done, 1000)); } }
  for (let turn = 0; !page; turn++) { page = browser.contexts()[0].pages().find((one) => one.url().startsWith('kadr://app/')); if (!page) { if (turn > 60) throw new Error('No window'); await new Promise((done) => setTimeout(done, 500)); } }
  const answer = await Promise.race([page.evaluate(async () => {
    const adapter = await navigator.gpu?.requestAdapter();
    if (!adapter) return { problem: 'no adapter' };
    const device = await adapter.requestDevice(), canvas = document.createElement('canvas'), name = `${adapter.info.vendor} ${adapter.info.architecture} ${adapter.info.description}`;
    let lost = null;
    device.lost.then((reason) => { lost = reason.message; });
    canvas.width = canvas.height = 64;
    canvas.style = 'position:fixed;left:0;top:0;z-index:999';
    document.body.append(canvas);
    const context = canvas.getContext('webgpu');
    context.configure({ device, format: 'rgba8unorm', usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_DST });
    const small = new OffscreenCanvas(64, 64), pen = small.getContext('2d');
    pen.fillStyle = '#ff8000'; pen.fillRect(0, 0, 64, 64);
    for (let turn = 0; turn < 20 && !lost; turn++) {
      device.queue.copyExternalImageToTexture({ source: small }, { texture: context.getCurrentTexture() }, [64, 64]);
      await new Promise((done) => setTimeout(done, 50));
    }
    const probe = document.createElement('canvas').getContext('2d');
    probe.drawImage(canvas, 0, 0);
    const color = [...probe.getImageData(20, 20, 1, 1).data];
    canvas.remove();
    device.destroy();
    return { name, color, problem: lost };
  }), new Promise((done) => setTimeout(done, 30_000, { problem: 'no answer' }))]).catch((error) => ({ problem: String(error) }));
  // Frames have to come one after another; pictures of the window are a wish of the test only.
  if (!answer.problem) {
    answer.frames = await page.evaluate(() => new Promise((done) => { let count = 0; const next = () => { count++; requestAnimationFrame(next); }; requestAnimationFrame(next); setTimeout(() => done(count), 2000); }));
    answer.visible = await page.evaluate(() => document.visibilityState);
    const start = Date.now();
    canShoot = await page.screenshot({ path: path.join(shots, `proba-${++tries}.png`), timeout: 10_000 }).then(() => true, () => false);
    answer.picture = canShoot ? Date.now() - start : 'none';
    if (answer.frames < 10) answer.problem = 'no frames';
    else if (!canShoot && !isLast) answer.problem = 'no picture';
  }
  console.log(more.join(' ') || 'no switches', JSON.stringify(answer));
  if (!answer.problem) return page;
  await browser.close().catch(() => {});
  child.kill();
  await Promise.race([ended, new Promise((done) => setTimeout(done, 10_000))]);
  return null;
}

let code = 0;
try {
  let page = null;
  const swift = ['--enable-unsafe-swiftshader', '--use-webgpu-adapter=swiftshader', '--use-angle=swiftshader'];
  const ways = switches.length ? [switches] : [[], ['--disable-features=CalculateNativeWinOcclusion'], ['--disable-direct-composition'], ['--disable-gpu-compositing'], ['--use-angle=d3d11-warp'], ['--in-process-gpu'], swift, []];
  for (const [index, more] of ways.entries()) { page = await begin(more, index === ways.length - 1); if (page) { drawn = more; break; } }
  assert.ok(page, 'a way to draw');
  // Only some of the faults, when one of them is being looked for: KADR_PARTS=long,long
  if (process.env.KADR_PARTS) {
    child.kill();
    await ended;
    const { hard } = await import('./hard.js');
    process.exit(await hard(program, shots, process.env.KADR_PARTS.split(','), drawn) ? 0 : 1);
  }
  page.on('console', (message) => { if (['error', 'warning'].includes(message.type())) console.log('  page: ' + message.text().slice(0, 600)); });
  page.on('pageerror', (error) => console.log('  page: ' + error.stack));

  // Nothing of the program or of the network is open to the page.
  assert.deepEqual(await page.evaluate(() => [typeof require, typeof process, typeof module]), ['undefined', 'undefined', 'undefined']);
  assert.equal(await page.evaluate(() => fetch('https://github.com/').then(() => 'open', () => 'closed')), 'closed');
  assert.equal(await page.evaluate(() => fetch('/files?path=/data/../../secret').then((answer) => answer.status)), 500);
  console.log('version', await page.evaluate(() => kadr.version));

  // The dialog of the system cannot be used from here, so files are dropped on the window, as from the Explorer.
  const pick = async (paths) => {
    await page.evaluate(() => { document.getElementById('test-field')?.remove(); document.body.append(Object.assign(document.createElement('input'), { type: 'file', multiple: true, id: 'test-field' })); });
    // By their places on the disk: Playwright would send only what is in them.
    const tools = await page.context().newCDPSession(page), { root } = await tools.send('DOM.getDocument'), { nodeId } = await tools.send('DOM.querySelector', { nodeId: root.nodeId, selector: '#test-field' });
    await tools.send('DOM.setFileInputFiles', { files: paths, nodeId });
    await tools.detach();
    assert.ok(await page.evaluate(() => [...document.getElementById('test-field').files].every((file) => kadr.isOnDisk(file))), 'the files have places');
    await page.evaluate(() => { const data = new DataTransfer(); for (const file of document.getElementById('test-field').files) data.items.add(file); document.querySelector('.app').dispatchEvent(new DragEvent('drop', { bubbles: true, cancelable: true, dataTransfer: data })); document.getElementById('test-field').remove(); });
  };
  const choose = async (paths, click) => { await fs.writeFile(path.join(home, 'wybrane.json'), JSON.stringify(paths)); await click(); };
  // Where the window cannot give a picture of itself, the whole desktop is taken.
  const shoot = async (file) => {
    // A window in which nothing moves may give no new frame to a picture, so it is asked again.
    if (canShoot) {
      // A spot in the corner, hardly seen, that changes with every frame
      await page.evaluate(() => { const spot = Object.assign(document.createElement('i'), { id: 'test-spot' }); spot.style = 'position:fixed;left:0;top:0;width:2px;height:2px;z-index:999'; document.body.append(spot); let turn = 0; const next = () => { if (!spot.isConnected) return; spot.style.background = turn++ % 2 ? '#141414' : '#151515'; requestAnimationFrame(next); }; next(); });
      try {
        for (let turn = 1; turn <= 8; turn++) {
          if (await page.screenshot({ path: file, timeout: 10_000 }).then(() => true, () => false)) { if (turn > 1) console.log(`       picture at the ${turn}. time, ${await stall()}`); return; }
        }
      } finally { await page.evaluate(() => document.getElementById('test-spot')?.remove()); }
      throw new Error('No picture of the window');
    }
    const script = `Add-Type -AssemblyName System.Windows.Forms,System.Drawing; $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $i=New-Object System.Drawing.Bitmap $b.Width,$b.Height; [System.Drawing.Graphics]::FromImage($i).CopyFromScreen($b.Location,[System.Drawing.Point]::Empty,$b.Size); $i.Save('${file}')`;
    await new Promise((done) => spawn('powershell', ['-NoProfile', '-Command', script], { stdio: 'inherit' }).on('exit', done));
  };
  // The longest time without a frame, since it was asked last
  await page.evaluate(() => { window.stall = { last: performance.now(), longest: 0, count: 0 }; const next = (now) => { stall.longest = Math.max(stall.longest, now - stall.last); stall.last = now; stall.count++; requestAnimationFrame(next); }; requestAnimationFrame(next); });
  const stall = () => page.evaluate(() => { const text = `${stall.count} frames, longest wait ${Math.round(Math.max(stall.longest, performance.now() - stall.last))} ms`; Object.assign(stall, { longest: 0, count: 0 }); return text; });
  const start = Date.now();
  let before = '';
  const step = async (name) => { const text = `${((Date.now() - start) / 1000).toFixed(0).padStart(4)} s  `; console.log(`       ${before} ${await stall()}`); before = name + ':'; console.log(text + name); };
  try {
    const result = await scenario(page, { pick, choose, shoot, kept: path.join(home, 'Kadr'), shots, step });
    console.log(result);
    await fs.copyFile(result.film, path.join(shots, 'film.mp4'));
    console.log('codecs', await page.evaluate(async () => ({ avc: (await VideoEncoder.isConfigSupported({ codec: 'avc1.640033', width: 3840, height: 2160 })).supported, aac: (await AudioEncoder.isConfigSupported({ codec: 'mp4a.40.2', sampleRate: 48_000, numberOfChannels: 2, bitrate: 192_000 })).supported, hevcDecode: (await VideoDecoder.isConfigSupported({ codec: 'hvc1.1.6.L120.B0' })).supported })));
  } catch (error) { await shoot(path.join(shots, 'blad.png')).catch(() => {}); console.log('  ' + await stall().catch(String), process.platform === 'win32' ? spawnSync('powershell', ['-NoProfile', '-Command', 'Get-Process Kadr | ForEach-Object { "$($_.Id) $($_.PriorityClass) $([int]$_.CPU) s" }'], { encoding: 'utf8' }).stdout.trim().split(/\r?\n/).join(', ') : ''); console.log('  state:', await page.evaluate(() => JSON.stringify({ errors: engine.errors, message: engine.state.ui?.message, job: engine.state.job, facts: null })).catch(String)); throw error; }

  // The window closes by itself and leaves a saved project behind.
  // As with the cross of the window; window.close() of the page would not ask it to save.
  page.context().browser().newBrowserCDPSession().then((line) => line.send('Browser.close')).catch(() => {});
  const left = await Promise.race([ended, new Promise((done) => setTimeout(done, 20_000, 'late'))]);
  assert.notEqual(left, 'late', 'the program ends');
  assert.ok((await fs.readdir(path.join(home, 'Dane/Documents/Projects'))).length >= 3);
  console.log('all right');
} catch (error) { console.error(error); code = 1; }
if (child.exitCode === null) child.kill();

// A run on GitHub that publishes nothing is an examination: then the faults that happen to people are provoked as well, see hard.js.
const wish = await fs.readFile(process.env.GITHUB_EVENT_PATH ?? '', 'utf8').then(JSON.parse, () => null);
if (!code && String(wish?.inputs?.publish) === 'false') {
  process.env.KADR_MINUTES ??= '6';
  const { hard } = await import('./hard.js');
  if (!await hard(program, shots, ['download', 'kill', 'full', 'recordings', 'formats', 'window', 'travel', 'others', 'share', 'long', 'long'], drawn)) code = 1;
}
process.exit(code);
