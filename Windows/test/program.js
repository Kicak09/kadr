// Starts the program itself, the installed one or this folder with the Electron of the development, and can end it at any moment.
import { spawn, spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import fs from 'node:fs/promises';
import path from 'node:path';

const require = createRequire(import.meta.url), here = path.join(import.meta.dirname, '..');
const { chromium } = (() => { try { return require('playwright-core'); } catch { return require('playwright'); } })();
const LOCAL = ['--no-sandbox', '--ozone-platform=headless', '--enable-features=Vulkan', '--use-vulkan=swiftshader', '--enable-unsafe-swiftshader', '--use-webgpu-adapter=swiftshader', '--use-angle=swiftshader'];
// Playwright asks the browser to report every request with its body. Kadr writes its files through requests, so that would be hundreds of megabytes:
// the line between the test and the window breaks off, while Kadr itself goes on. Nothing here needs these reports.
const { stringify } = JSON;
JSON.stringify = (value, ...more) => stringify(value?.method === 'Network.enable' ? { ...value, method: 'Network.disable' } : value, ...more);
let ports = Number(process.env.KADR_PORT ?? 9400);

export class Program {
  /** @param program Kadr.exe, or null for this folder */
  constructor(program, home, { more = [], environment = {} } = {}) { Object.assign(this, { program, home, more, environment, chosen: path.join(home, 'wybrane.json') }); }

  async start({ isReady = true } = {}) {
    const port = this.port = ++ports, begin = this.born = Date.now();
    Object.assign(this, { code: undefined, events: [] });
    const seen = (text) => this.events.push(`${((Date.now() - begin) / 1000).toFixed(1)} s ${text}`);
    await fs.mkdir(this.home, { recursive: true });
    this.child = spawn(this.program ?? path.join(here, 'node_modules/electron/dist', process.platform === 'win32' ? 'electron.exe' : 'electron'), [...this.program ? [] : LOCAL, `--remote-debugging-port=${port}`, '--use-fake-device-for-media-stream', ...this.more, ...this.program ? [] : [here]],
      { env: { ...process.env, KADR_TEST: '1', KADR_HOME: this.home, KADR_KEEP: this.home, KADR_PICK: this.chosen, ...this.environment }, stdio: process.env.KADR_LOUD ? 'inherit' : 'ignore' });
    this.ended = new Promise((done) => this.child.on('exit', (code, signal) => { this.code = signal ?? code; seen(`the program ended: ${this.code}`); done(); }));
    for (let turn = 0; ; turn++) { try { this.browser = await chromium.connectOverCDP(`http://127.0.0.1:${port}`); break; } catch (error) { if (turn > 240) throw error; await wait(250); } }
    for (let turn = 0; !(this.page = this.browser.contexts()[0].pages().find((one) => one.url().startsWith('kadr://app/'))); turn++) { if (turn > 240) throw new Error('No window'); await wait(250); }
    this.lines = [];
    this.browser.on('disconnected', () => seen('the connection is gone'));
    this.page.on('close', () => seen('the page is closed'));
    this.page.on('crash', () => seen('the page has crashed'));
    this.page.on('console', (message) => { if (['error', 'warning'].includes(message.type())) this.lines.push(message.text().slice(0, 500)); });
    this.page.on('pageerror', (error) => this.lines.push(error.stack));
    if (isReady) await this.ready();
    this.took = Date.now() - begin;
    return this.page;
  }

  ready() { return this.until(() => window.engine?.isReady && engine.state.library?.packs.length >= 11, null, 120_000); }
  /** After the window has crashed: takes hold of the new one. */
  async again() {
    for (let turn = 0; ; turn++) {
      await this.browser.close().catch(() => {});
      await wait(1000);
      try {
        this.browser = await chromium.connectOverCDP(`http://127.0.0.1:${this.port}`, { timeout: 10_000 });
        this.page = this.browser.contexts()[0].pages().find((one) => one.url().startsWith('kadr://app/'));
        if (this.page && await Promise.race([this.page.evaluate(() => !window.isOld), wait(3000).then(() => false)])) break;
      } catch (error) { if (turn > 30) throw error; }
      if (turn > 30) throw new Error('The window has not come back');
    }
    await this.ready();
  }

  call(name, values = {}) { return this.page.evaluate(([name, values]) => engine.wish('call', { name, values }), [name, values]); }
  state(work, value) { return this.page.evaluate(work, value); }
  until(work, value = null, timeout = 60_000) { return this.page.waitForFunction(work, value, { timeout }); }
  async quiet(timeout = 120_000) { await wait(250); await this.settle(); await this.until(() => !engine.state.job?.job && !engine.state.job?.import && !engine.state.player?.isBuilding && !engine.isCopying, null, timeout); await wait(200); }
  /** An order may keep the worker busy before the window hears of it: after an answer everything before it has been told. */
  settle() { return this.page.evaluate(() => engine.wish('facts')); }
  /** How it ended, and what the main process has written down */
  async story() {
    await Promise.race([this.ended, wait(5000)]);
    const pages = await fetch(`http://127.0.0.1:${this.port}/json/list`, { signal: AbortSignal.timeout(5000) }).then((answer) => answer.json()).then((list) => list.map(({ type, url }) => `${type} ${url.slice(0, 60)}`).join(', '), (error) => `no answer: ${error.cause?.code ?? error.message}`);
    let system = `\n${await this.pulse().catch(String)}`;
    if (process.platform === 'win32') system += '\n' + spawnSync('powershell', ['-NoProfile', '-Command', `Get-Process Kadr -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Id) $([int]($_.PrivateMemorySize64/1MB)) MB, $([int]$_.CPU) s of work, answers: $($_.Responding)" }; $o = Get-CimInstance Win32_OperatingSystem; "free $([int]($o.FreePhysicalMemory/1KB)) MB, virtual $([int]($o.FreeVirtualMemory/1KB)) of $([int]($o.TotalVirtualMemorySize/1KB)) MB"; Get-WinEvent -FilterHashtable @{LogName='Application','System'; Level=1,2,3; StartTime=(Get-Date).AddMinutes(-3)} -MaxEvents 8 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.TimeCreated) $($_.ProviderName) $($_.Message)".Substring(0, [Math]::Min(500, "$($_.TimeCreated) $($_.ProviderName) $($_.Message)".Length)) }`], { encoding: 'utf8', timeout: 60_000 }).stdout;
    return `code ${this.code ?? 'none, still there'}; ${this.events.join('; ')}; pages: ${pages}; ${(await fs.readFile(path.join(this.home, 'bledy.txt'), 'utf8').catch(() => 'nothing written down')).slice(-900)}${system}`;
  }
  /** Asks the window and its worker past Playwright: does each one answer, does it draw, and where is it when it does not? */
  async pulse() {
    const list = await fetch(`http://127.0.0.1:${this.port}/json/list`, { signal: AbortSignal.timeout(5000) }).then((answer) => answer.json()).catch(() => []), said = [];
    for (const { type, webSocketDebuggerUrl } of list) {
      const line = new WebSocket(webSocketDebuggerUrl), open = new Map(), paused = [];
      let count = 0;
      line.onmessage = ({ data }) => { const message = JSON.parse(data); if (message.id) open.get(message.id)?.(message.result ?? message.error); else if (message.method === 'Debugger.paused') paused.push(message.params.callFrames.slice(0, 14).map(({ functionName, location }) => `${functionName || '?'}:${location.lineNumber + 1}:${location.columnNumber}`).join(' < ')); };
      if (!await Promise.race([new Promise((done) => { line.onopen = () => done(true); line.onerror = () => done(false); }), wait(5000)])) { said.push(`${type}: no line`); continue; }
      const ask = (method, params = {}, time = 4000) => Promise.race([new Promise((done) => { open.set(++count, done); line.send(JSON.stringify({ id: count, method, params })); }), wait(time).then(() => 'no answer')]);
      const value = async (expression) => { const answer = await ask('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }); return answer === 'no answer' ? answer : JSON.stringify(answer.result?.value ?? answer); };
      said.push(`${type}: answers ${await value('1+1')}`);
      if (type === 'page') {
        said.push(`draws ${await value('new Promise((done) => requestAnimationFrame(() => done(document.visibilityState)))')}`);
        said.push(`its engine ${await value("engine.wish('facts')")}`, `shots ${await value('engine.state.film?.clips.length')}`, `errors ${await value('JSON.stringify(engine.errors)')}`);
      }
      await ask('Debugger.enable');
      for (let turn = 0; turn < 3; turn++) { await ask('Debugger.pause', {}, 1500); await wait(500); await ask('Debugger.resume', {}, 1000); }
      said.push(`${type} stands at\n      ${paused.join('\n      ') || 'no code'}`);
      line.close();
    }
    return said.join('; ');
  }
  /** What the window has told the user since it was asked last */
  async said() { return this.state(() => { const said = [...engine.errors, engine.state.ui?.message, engine.state.ui?.note?.text].filter(Boolean); engine.forgive(); engine.call('closeMessage'); return said; }); }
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
    // window.close() of the page would take the window away without asking it to save, which no user can do.
    this.browser.newBrowserCDPSession().then((line) => line.send('Browser.close')).catch(() => {});
    const isClosed = await Promise.race([this.ended.then(() => true), wait(timeout).then(() => false)]);
    if (!isClosed) await this.kill(); else await this.browser.close().catch(() => {});
    return isClosed;
  }

  /** Megabytes of every process of the program, by its kind */
  async memory() {
    const line = await this.browser.newBrowserCDPSession(), { processInfo } = await line.send('SystemInfo.getProcessInfo'), result = {};
    await line.detach();
    const list = processInfo.map(({ type, id }) => [type, id]);
    if (process.platform === 'win32') {
      const said = spawnSync('powershell', ['-NoProfile', '-Command', `Get-Process -Id ${list.map(([, id]) => id).join(',')} -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Id) $($_.PrivateMemorySize64)" }`], { encoding: 'utf8' }).stdout;
      for (const row of said.trim().split(/\r?\n/)) { const [id, size] = row.split(' ').map(Number), type = list.find((one) => one[1] === id)?.[0]; if (type) result[type] = (result[type] ?? 0) + size / 1e6; }
    } else for (const [type, id] of list) { const text = await fs.readFile(`/proc/${id}/status`, 'utf8').catch(() => ''), size = Number(/RssAnon:\s+(\d+)/.exec(text)?.[1] ?? 0) / 1000; result[type] = (result[type] ?? 0) + size; }
    return result;
  }

  /** The small FFmpeg that comes with Kadr */
  get tool() { return this.program ? path.join(path.dirname(this.program), 'resources/tool/ffmpeg.exe') : path.join(here, 'build/parts/tool', process.platform === 'win32' ? 'ffmpeg.exe' : 'ffmpeg'); }
  data(...parts) { return path.join(this.home, 'Dane', ...parts); }
  /** Every file below a folder, as [place, size] */
  static async files(folder) {
    const all = [];
    for (const entry of await fs.readdir(folder, { withFileTypes: true, recursive: true }).catch(() => [])) if (entry.isFile()) { const place = path.join(entry.parentPath, entry.name), facts = await fs.stat(place).catch(() => null); if (facts) all.push([place, facts.size]); }
    return all;
  }
}
export const wait = (time) => new Promise((done) => setTimeout(done, time));
