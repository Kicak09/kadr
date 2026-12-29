// Starts the program itself, the installed one or this folder with the Electron of the development, and can end it at any moment.
import { spawn, spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import fs from 'node:fs/promises';
import path from 'node:path';

const require = createRequire(import.meta.url), here = path.join(import.meta.dirname, '..');
const { chromium } = (() => { try { return require('playwright-core'); } catch { return require('playwright'); } })();
const LOCAL = ['--no-sandbox', '--ozone-platform=headless', '--enable-features=Vulkan', '--use-vulkan=swiftshader', '--enable-unsafe-swiftshader', '--use-webgpu-adapter=swiftshader', '--use-angle=swiftshader'];
let ports = 9400;

export class Program {
  /** @param program Kadr.exe, or null for this folder */
  constructor(program, home, { more = [], environment = {} } = {}) { Object.assign(this, { program, home, more, environment, chosen: path.join(home, 'wybrane.json') }); }

  async start({ isReady = true } = {}) {
    const port = ++ports, begin = Date.now();
    await fs.mkdir(this.home, { recursive: true });
    this.child = spawn(this.program ?? path.join(here, 'node_modules/electron/dist', process.platform === 'win32' ? 'electron.exe' : 'electron'), [...this.program ? [] : LOCAL, `--remote-debugging-port=${port}`, '--use-fake-device-for-media-stream', ...this.more, ...this.program ? [] : [here]],
      { env: { ...process.env, KADR_TEST: '1', KADR_HOME: this.home, KADR_KEEP: this.home, KADR_PICK: this.chosen, ...this.environment }, stdio: process.env.KADR_LOUD ? 'inherit' : 'ignore' });
    this.ended = new Promise((done) => this.child.on('exit', done));
    for (let turn = 0; ; turn++) { try { this.browser = await chromium.connectOverCDP(`http://127.0.0.1:${port}`); break; } catch (error) { if (turn > 240) throw error; await wait(250); } }
    for (let turn = 0; !(this.page = this.browser.contexts()[0].pages().find((one) => one.url().startsWith('kadr://app/'))); turn++) { if (turn > 240) throw new Error('No window'); await wait(250); }
    this.lines = [];
    this.page.on('console', (message) => { if (['error', 'warning'].includes(message.type())) this.lines.push(message.text().slice(0, 500)); });
    this.page.on('pageerror', (error) => this.lines.push(error.stack));
    if (isReady) await this.until(() => window.engine?.isReady && engine.state.library?.packs.length >= 11, null, 120_000);
    this.took = Date.now() - begin;
    return this.page;
  }

  call(name, values = {}) { return this.page.evaluate(([name, values]) => engine.wish('call', { name, values }), [name, values]); }
  state(work, value) { return this.page.evaluate(work, value); }
  until(work, value = null, timeout = 60_000) { return this.page.waitForFunction(work, value, { timeout }); }
  async quiet(timeout = 120_000) { await wait(250); await this.until(() => !engine.state.job?.job && !engine.state.job?.import && !engine.state.player?.isBuilding && !engine.isCopying, null, timeout); await wait(200); }
  /** What the window has told the user since it was asked last */
  async said() { const said = await this.state(() => [...engine.errors, engine.state.ui?.message, engine.state.ui?.note?.text].filter(Boolean)); await this.state(() => { engine.forgive(); engine.call('closeMessage'); }); return said; }
  /** The files go the way of the dialog. -> places, or null */
  async pick(files) { await fs.writeFile(this.chosen, JSON.stringify(files)); return this.page.evaluate(async () => { const list = await kadr.pick(['mp4'], true); if (list.length) await engine.wish('files', { list }); return list.map((one) => one.path); }); }
  async add(files, target = 'mainTrack') { const places = await this.pick(files); if (places.length) { await this.call('importFiles', { files: places, target }); await this.quiet(); } return places.length; }

  /** Like a cut in the power supply: nobody is asked, nothing is finished. */
  async kill() {
    if (process.platform === 'win32') spawnSync('taskkill', ['/F', '/T', '/PID', String(this.child.pid)], { stdio: 'ignore' }); else this.child.kill('SIGKILL');
    await this.ended;
    await this.browser.close().catch(() => {});
    await wait(500);
  }
  /** As with the cross of the window. -> whether it has closed */
  async close(timeout = 30_000) {
    await this.page.evaluate(() => window.close()).catch(() => {});
    const isClosed = await Promise.race([this.ended.then(() => true), wait(timeout).then(() => false)]);
    if (!isClosed) await this.kill(); else await this.browser.close().catch(() => {});
    return isClosed;
  }

  data(...parts) { return path.join(this.home, 'Dane', ...parts); }
  /** Every file below a folder, as [place, size] */
  static async files(folder) {
    const all = [];
    for (const entry of await fs.readdir(folder, { withFileTypes: true, recursive: true }).catch(() => [])) if (entry.isFile()) { const place = path.join(entry.parentPath, entry.name), facts = await fs.stat(place).catch(() => null); if (facts) all.push([place, facts.size]); }
    return all;
  }
}
export const wait = (time) => new Promise((done) => setTimeout(done, time));
