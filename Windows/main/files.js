// The disk behind the window. The shared code sees three folders: /data (films and library), /tmp and /app (what comes with Kadr).
// The same requests are answered by Electron (kadr://app/…) and by the small server of the tests (http://localhost/…).
import { createReadStream } from 'node:fs';
import * as fs from 'node:fs/promises';
import path from 'node:path';
import { Readable } from 'node:stream';

const TYPES = { html: 'text/html; charset=utf-8', js: 'text/javascript; charset=utf-8', mjs: 'text/javascript; charset=utf-8', css: 'text/css; charset=utf-8', wasm: 'application/wasm', json: 'application/json', png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', webp: 'image/webp', svg: 'image/svg+xml', ttf: 'font/ttf', otf: 'font/otf', mp4: 'video/mp4', m4a: 'audio/mp4', mov: 'video/quicktime' };

/** Nothing comes from outside, and nothing goes there. */
export const POLICY = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; font-src 'self'; media-src 'self' blob:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";

export class Disk {
  /**
   * @param window folder with the page, its scripts and the compiled code
   * @param places { '/data': …, '/tmp': …, '/app': [folders whose files come with Kadr] }
   * @param speech listens to recordings, see speech.js
   * @param keep (path of a finished file, isPicture) -> where the user finds it
   */
  constructor({ window, data, temp, fixed, keep, speech }) { Object.assign(this, { window, data, temp, fixed, keep, speech, isFolderMade: new Set(), turn: Promise.resolve() }); }

  async start() {
    for (const folder of [this.data, this.temp, path.join(this.data, 'Documents'), path.join(this.data, 'Support'), path.join(this.data, 'Caches')]) await fs.mkdir(folder, { recursive: true });
  }

  /** Real place of a name of the shared code. Names that lead out of the three folders are refused. */
  real(name, isWriting = false) {
    const parts = path.posix.normalize('/' + name).split('/').filter(Boolean);
    if (parts.some((part) => part === '..' || part.includes('\\') || part.includes('\0'))) throw new Error('Unknown place');
    const [first, ...rest] = parts;
    if (first === 'data') return path.join(this.data, ...rest.map(Disk.escape));
    if (first === 'tmp') return path.join(this.temp, ...rest.map(Disk.escape));
    if (first === 'app' && !isWriting) {
      const [folder, ...file] = rest;
      if (this.fixed[folder] && file.length) return path.join(this.fixed[folder], ...file);
      if (this.fixed[''] && rest.length === 1) return path.join(this.fixed[''], folder);
    }
    throw new Error('Unknown place');
  }

  /** Letters that Windows does not allow in names */
  static escape(name) { return name.replace(/[<>:"|?*%]|[. ]$/g, (letter) => '%' + letter.charCodeAt(0).toString(16).padStart(2, '0')); }
  static unescape(name) { return name.replace(/%([0-9a-f]{2})/g, (all, code) => String.fromCharCode(parseInt(code, 16))); }

  async list() {
    const all = [];
    const walk = async (folder, name, isFixed, filter = () => true) => {
      const entries = await fs.readdir(folder, { withFileTypes: true }).catch(() => []);
      await Promise.all(entries.map(async (entry) => {
        const real = path.join(folder, entry.name), shown = `${name}/${isFixed ? entry.name : Disk.unescape(entry.name)}`;
        if (!filter(entry)) return;
        if (entry.isDirectory()) { all.push({ path: shown, isFolder: true, isFixed }); await walk(real, shown, isFixed); return; }
        const facts = await fs.stat(real).catch(() => null);
        if (facts?.isFile()) all.push({ path: shown, size: facts.size, mtime: facts.mtimeMs, isFixed });
      }));
    };
    await walk(this.data, '/data', false);
    await walk(this.temp, '/tmp', false);
    for (const [name, folder] of Object.entries(this.fixed)) await walk(folder, name ? `/app/${name}` : '/app', true, name ? undefined : (entry) => entry.isFile() && entry.name.endsWith('.kadrpack'));
    all.push({ path: '/data', isFolder: true }, { path: '/tmp', isFolder: true });
    return all.sort((a, b) => a.path.localeCompare(b.path));
  }

  /** @param request a Request of the Fetch standard -> a Response */
  async answer(request) {
    const url = new URL(request.url);
    try {
      if (url.pathname === '/files') {
        const name = url.searchParams.get('path');
        if (request.method === 'GET' || request.method === 'HEAD') { await this.turn; return name ? await this.file(this.real(name), request) : Disk.json(await this.list()); }
        const body = request.method === 'POST' ? new Uint8Array(await request.arrayBuffer()) : new Uint8Array();
        // One change after another, and nothing is read in between
        const change = this.turn.then(() => this.change(url.searchParams, body));
        this.turn = change.catch(() => {});
        await change;
        return new Response(null, { status: 204 });
      }
      if (request.method === 'POST' && url.pathname === '/keep') {
        const { file, isPicture } = await request.json();
        await this.turn;
        return Disk.json({ place: await this.keep(this.real(file), isPicture) });
      }
      if (url.pathname.startsWith('/speech/')) {
        const answer = await this.speech?.answer(url, request);
        return answer ? Disk.json(answer) : new Response(null, { status: 404 });
      }
      const page = url.pathname === '/' ? '/index.html' : decodeURIComponent(url.pathname);
      if (page.split('/').some((part) => part === '..' || part.includes('\\'))) return new Response(null, { status: 404 });
      return await this.file(path.join(this.window, page), request);
    } catch (error) {
      if (error?.code === 'ENOENT') return new Response(null, { status: 404 });
      return new Response(error?.code === 'ENOSPC' ? 'Na dysku nie ma już miejsca.' : String(error?.message ?? error), { status: 500 });
    }
  }

  static json(value) { return new Response(JSON.stringify(value), { headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } }); }

  async file(real, request) {
    const facts = await fs.stat(real);
    if (!facts.isFile()) return new Response(null, { status: 404 });
    const type = TYPES[path.extname(real).slice(1).toLowerCase()] ?? 'application/octet-stream';
    const headers = { 'content-type': type, 'accept-ranges': 'bytes', 'cache-control': 'no-store', 'content-security-policy': POLICY, 'x-content-type-options': 'nosniff', 'cross-origin-opener-policy': 'same-origin' };
    const range = /^bytes=(\d+)-(\d*)$/.exec(request.headers.get('range') ?? '');
    let from = 0, to = facts.size - 1, status = 200;
    if (range) {
      from = Number(range[1]);
      if (range[2]) to = Math.min(to, Number(range[2]));
      if (from > to) return new Response(null, { status: 416, headers: { 'content-range': `bytes */${facts.size}` } });
      status = 206;
      headers['content-range'] = `bytes ${from}-${to}/${facts.size}`;
    }
    headers['content-length'] = String(Math.max(0, to - from + 1));
    if (request.method === 'HEAD' || to < from) return new Response(null, { status, headers });
    // Small parts at once, the rest as it is read
    if (to - from < 4 << 20) {
      const handle = await fs.open(real);
      try {
        const bytes = new Uint8Array(to - from + 1);
        let at = 0;
        while (at < bytes.length) { const { bytesRead } = await handle.read(bytes, at, bytes.length - at, from + at); if (!bytesRead) break; at += bytesRead; }
        return new Response(bytes.subarray(0, at), { status, headers });
      } finally { await handle.close(); }
    }
    return new Response(Readable.toWeb(createReadStream(real, { start: from, end: to })), { status, headers });
  }

  async change(values, body) {
    const kind = values.get('kind'), real = this.real(values.get('path'), true);
    if (real === this.data || real === this.temp) throw new Error('Unknown place');
    const ready = async (file) => {
      const folder = path.dirname(file);
      if (!this.isFolderMade.has(folder)) { await fs.mkdir(folder, { recursive: true }); this.isFolderMade.add(folder); }
    };
    if (kind === 'put') {
      // Beside the old one first: a computer that is switched off leaves a complete file.
      await ready(real);
      const part = `${real}.part`;
      await fs.writeFile(part, body);
      await fs.rename(part, real);
    } else if (kind === 'write') {
      await ready(real);
      const handle = await fs.open(real, values.get('isNew') ? 'w' : 'r+').catch((error) => { if (error.code === 'ENOENT') return fs.open(real, 'w'); throw error; });
      try { await handle.write(body, 0, body.length, Number(values.get('at'))); } finally { await handle.close(); }
    } else if (kind === 'folder') await fs.mkdir(real, { recursive: true });
    else if (kind === 'remove') { this.isFolderMade.clear(); await fs.rm(real, { recursive: true, force: true }); }
    else if (kind === 'move') {
      const target = this.real(values.get('to'), true);
      await ready(target);
      this.isFolderMade.clear();
      try { await fs.rename(real, target); } catch (error) {
        if (error.code !== 'EXDEV') throw error;
        await fs.copyFile(real, target);
        await fs.rm(real, { force: true });
      }
    } else throw new Error('Unknown change');
  }
}
