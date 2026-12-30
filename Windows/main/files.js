// The disk behind the window. The shared code sees three folders: /data (films and library), /tmp and /app (what comes with Kadr).
// The same requests are answered by Electron (kadr://app/…) and by the small server of the tests (http://localhost/…).
import { createReadStream } from 'node:fs';
import * as fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { randomUUID } from 'node:crypto';
import { Readable } from 'node:stream';

const TYPES = { html: 'text/html; charset=utf-8', js: 'text/javascript; charset=utf-8', mjs: 'text/javascript; charset=utf-8', css: 'text/css; charset=utf-8', wasm: 'application/wasm', json: 'application/json', png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', webp: 'image/webp', svg: 'image/svg+xml', ttf: 'font/ttf', otf: 'font/otf', mp4: 'video/mp4', m4a: 'audio/mp4', mov: 'video/quicktime' };

/** Nothing comes from outside, and nothing goes there. */
export const POLICY = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; font-src 'self'; media-src 'self' blob:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";

export const FULL = 'Na dysku nie ma już miejsca.';
/** What went wrong, in words for people */
export function problem(error, name = null) {
  const file = name ? `„${name}”` : 'pliku';
  switch (error?.code) {
    case 'ENOSPC': return name ? `Na dysku nie ma miejsca na plik ${file}. Zwolnij miejsce i spróbuj ponownie.` : FULL;
    case 'ENOENT': return name ? `Pliku ${file} nie ma już w tym miejscu. Mógł zostać przeniesiony albo usunięty.` : 'Tego pliku nie ma już na dysku.';
    case 'EACCES': case 'EPERM': case 'EBUSY': return `Windows nie pozwala teraz użyć ${name ? 'pliku ' + file : 'pliku'}. Zamknij program, w którym jest otwarty, i spróbuj ponownie.`;
    case 'EROFS': return 'Na tym dysku nie można nic zapisać.';
    case 'EIO': case 'UNKNOWN': case 'ETIMEDOUT': return `Nie udało się odczytać ${name ? 'pliku ' + file : 'pliku'}. Jeśli leży w OneDrive albo na telefonie, pobierz go najpierw na ten komputer (prawy przycisk myszy → Zawsze zachowuj na tym urządzeniu).`;
    default: return String(error?.message ?? error);
  }
}

const isLocked = (error) => ['EPERM', 'EACCES', 'EBUSY'].includes(error?.code);
/** Virus scanners, search and OneDrive hold a fresh file for a moment. */
export async function patiently(work, turns = process.platform === 'win32' ? 12 : 1) {
  for (let turn = 1; ; turn++) { try { return await work(); } catch (error) { if (!isLocked(error) || turn >= turns) throw error; await new Promise((done) => setTimeout(done, 20 * turn)); } }
}

/** Takes away what a program that was ended in the middle has left behind. */
async function sweep(folder, isLeft) {
  for (const entry of await fs.readdir(folder, { withFileTypes: true }).catch(() => [])) {
    const place = path.join(folder, entry.name);
    if (entry.isDirectory()) await sweep(place, isLeft); else if (entry.isFile() && isLeft(entry.name)) await fs.rm(place, { force: true }).catch(() => {});
  }
}

/** Puts a finished file where people look for it. It gets its name only when it is complete. -> its place */
export async function keep(file, folder) {
  let { name, ext } = path.parse(file);
  // Windows keeps these names for itself, and the Explorer opens no file that has one.
  if (/^(con|prn|aux|nul|com\d|lpt\d)$/i.test(name)) name = `Film ${name}`;
  await fs.mkdir(folder, { recursive: true });
  let whole = file;
  const free = async () => { for (let number = 1; ; number++) { const place = path.join(folder, number === 1 ? name + ext : `${name} (${number})${ext}`); if (!await fs.lstat(place).catch(() => null)) return place; } };
  try { const place = await free(); await patiently(() => fs.rename(whole, place)); return place; } catch (error) {
    if (error.code !== 'EXDEV') throw error;
  }
  // Another disk: a copy beside its place first
  whole = path.join(folder, `${randomUUID()}${HALF}`);
  try {
    await fs.copyFile(file, whole);
    const handle = await fs.open(whole, 'r+');
    try { await handle.sync(); } finally { await handle.close(); }
    const place = await free();
    await patiently(() => fs.rename(whole, place));
    await fs.rm(file, { force: true }).catch(() => {});
    return place;
  } catch (error) { await fs.rm(whole, { force: true }).catch(() => {}); throw error; }
}
const HALF = '.kadr-part';
export const sweepKept = (folder) => sweep(folder, (name) => name.endsWith(HALF));

/**
 * Brings files of the user into our own folder.
 * @param disk where they go
 * @param more anything above this size is linked instead of copied: the film is there at once and takes no room twice
 * @returns their places as the shared code knows them, and what could not be brought, in words
 */
export async function bring(files, disk, { more = 20 << 20 } = {}) {
  const list = [], problems = [], clouds = Object.entries(process.env).filter(([name, place]) => /^onedrive/i.test(name) && place).map(([, place]) => path.resolve(place).toLowerCase() + path.sep);
  for (const file of files) {
    const known = path.basename(file);
    let folder = null;
    try {
      const facts = await fs.stat(file);
      if (!facts.isFile()) continue;
      if (!facts.size) { problems.push(`Plik „${known}” jest pusty. Skopiuj go jeszcze raz z telefonu albo aparatu.`); continue; }
      // Room for „-2” and the like: a name may have 255 letters.
      const { name, ext } = path.parse(known), short = [...name].slice(0, 100).join('').trimEnd() + ext;
      const place = `/tmp/Import/${randomUUID()}/${short}`, target = disk.real(place, true);
      folder = path.dirname(target);
      await fs.mkdir(folder, { recursive: true });
      // What lies in OneDrive may be only a name so far, and a second name for such a file does not work.
      const isInCloud = facts.blocks === 0 || clouds.some((cloud) => path.resolve(file).toLowerCase().startsWith(cloud));
      if (!(facts.size > more && !isInCloud && await fs.link(file, target).then(() => true, () => false))) {
        const room = await fs.statfs(folder).then((disk) => disk.bavail * disk.bsize, () => Infinity);
        if (room < facts.size) throw Object.assign(new Error('The disk is full'), { code: 'ENOSPC' });
        await patiently(() => fs.copyFile(file, target));
        if ((await fs.stat(target)).size !== facts.size) throw Object.assign(new Error('Not all of the file has come'), { code: 'EIO' });
      }
      list.push({ path: place, size: facts.size });
    } catch (error) {
      problems.push(problem(error, known));
      if (folder) await fs.rm(folder, { recursive: true, force: true }).catch(() => {});
    }
  }
  return { list, problems };
}

export class Disk {
  /**
   * @param window folder with the page, its scripts and the compiled code
   * @param places { '/data': …, '/tmp': …, '/app': [folders whose files come with Kadr] }
   * @param speech listens to recordings, see speech.js; `voice` cleans them, `languages` translates, `tool` reads and writes what the window cannot
   * @param notes a text about faults outside of the window
   * @param keep (path of a finished file, isPicture) -> where the user finds it
   */
  constructor({ window, data, temp, fixed, keep, speech, voice, languages, tool, notes }) { Object.assign(this, { window, data, temp, fixed, keep, notes, services: { speech, voice, languages, tool }, isFolderMade: new Set(), turn: Promise.resolve() }); }

  async start() {
    for (const folder of [this.data, this.temp, path.join(this.data, 'Documents'), path.join(this.data, 'Support'), path.join(this.data, 'Caches')]) await fs.mkdir(folder, { recursive: true });
    // Nothing is running yet, so every half of a file is one that nobody finishes any more.
    await sweep(this.data, (name) => name.endsWith('.part') || name.startsWith('.new-'));
    await sweep(path.join(this.data, 'Caches'), (name) => /\.(raw|part)-/.test(name));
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

  /** For other programs: file:///C:/Users/… */
  address(name) { return pathToFileURL(this.real(name)).href; }
  static xml(text) { return text.replace(/[&<>"']/g, (letter) => `&#${letter.charCodeAt(0)};`); }
  static plain(text) { return text.replace(/&(amp|lt|gt|quot|apos|#(\d+));/g, (all, name, code) => code ? String.fromCodePoint(code) : { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" }[name]); }

  /** Letters that Windows does not allow in names */
  static escape(name) { return name.replace(/[<>:"|?*%]|[. ]$/g, (letter) => '%' + letter.charCodeAt(0).toString(16).padStart(2, '0')).replace(/^(?=(con|prn|aux|nul|com\d|lpt\d)(\.|$))./i, (letter) => '%' + letter.charCodeAt(0).toString(16)); }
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
      if (request.method === 'GET' && url.pathname === '/room') { const { bavail, bsize } = await fs.statfs(this.data); return Disk.json({ free: bavail * bsize, system: `${os.version()} (${os.release()})`, memory: os.totalmem() }); }
      // What went wrong outside of the window, without the name of the user
      if (request.method === 'GET' && url.pathname === '/notes') return new Response((await fs.readFile(this.notes ?? '', 'utf8').catch(() => '')).slice(-6000).replaceAll(os.homedir(), '~'));
      // A list of cuts for another program: it has to name the recordings where they lie on this disk.
      if (request.method === 'POST' && url.pathname === '/places') return new Response((await request.text()).replace(/src="file:\/\/(\/data\/[^"]*)"/g, (all, address) => `src="${Disk.xml(this.address(decodeURIComponent(Disk.plain(address))))}"`));
      if (request.method === 'POST' && url.pathname === '/keep') {
        const { file, isPicture } = await request.json();
        await this.turn;
        return Disk.json({ place: await this.keep(this.real(file), isPicture) });
      }
      const service = this.services[url.pathname.split('/')[1]];
      if (service) {
        await this.turn;
        const answer = await service.answer(url, request);
        return answer instanceof Uint8Array ? new Response(answer, { headers: { 'cache-control': 'no-store' } }) : answer ? Disk.json(answer) : new Response(null, { status: 404 });
      }
      const page = url.pathname === '/' ? '/index.html' : decodeURIComponent(url.pathname);
      if (page.split('/').some((part) => part === '..' || part.includes('\\'))) return new Response(null, { status: 404 });
      return await this.file(path.join(this.window, page), request);
    } catch (error) {
      if (error?.code === 'ENOENT') return new Response(null, { status: 404 });
      return new Response(problem(error), { status: 500 });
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
      try {
        const handle = await fs.open(part, 'w');
        try { await handle.writeFile(body); await handle.sync(); } finally { await handle.close(); }
        await patiently(() => fs.rename(part, real));
      } catch (error) { await fs.rm(part, { force: true }).catch(() => {}); throw error; }
    } else if (kind === 'write') {
      await ready(real);
      const handle = await fs.open(real, values.get('isNew') ? 'w' : 'r+').catch((error) => { if (error.code === 'ENOENT') return fs.open(real, 'w'); throw error; });
      try {
        // A disk that is nearly full takes only a part.
        for (let done = 0, at = Number(values.get('at')); done < body.length;) {
          const { bytesWritten } = await handle.write(body, done, body.length - done, at + done);
          if (!bytesWritten) throw Object.assign(new Error('The disk is full'), { code: 'ENOSPC' });
          done += bytesWritten;
        }
      } finally { await handle.close(); }
    } else if (kind === 'splice') {
      const source = await fs.open(real, 'r'), [size, from, to] = ['size', 'at', 'toAt'].map((name) => Number(values.get(name)));
      try {
        const target = await fs.open(this.real(values.get('to'), true), 'r+'), buffer = Buffer.allocUnsafe(Math.min(8 << 20, Math.max(1, size)));
        try {
          for (let done = 0; done < size;) {
            const { bytesRead } = await source.read(buffer, 0, Math.min(buffer.length, size - done), from + done);
            if (!bytesRead) throw Object.assign(new Error('The file is shorter than it should be'), { code: 'EIO' });
            for (let written = 0; written < bytesRead;) {
              const { bytesWritten } = await target.write(buffer, written, bytesRead - written, to + done + written);
              if (!bytesWritten) throw Object.assign(new Error('The disk is full'), { code: 'ENOSPC' });
              written += bytesWritten;
            }
            done += bytesRead;
          }
        } finally { await target.close(); }
      } finally { await source.close(); }
    } else if (kind === 'folder') await fs.mkdir(real, { recursive: true });
    else if (kind === 'remove') { this.isFolderMade.clear(); await fs.rm(real, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 }); }
    else if (kind === 'move') {
      const target = this.real(values.get('to'), true);
      await ready(target);
      this.isFolderMade.clear();
      try { await patiently(() => fs.rename(real, target)); } catch (error) {
        if (error.code !== 'EXDEV') throw error;
        try { await fs.copyFile(real, `${target}.part`); await fs.rename(`${target}.part`, target); } catch (failure) { await fs.rm(`${target}.part`, { force: true }); throw failure; }
        await fs.rm(real, { force: true });
      }
    } else throw new Error('Unknown change');
  }
}
