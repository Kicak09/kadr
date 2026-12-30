// The files of the shared code. The tree is kept in memory, the contents lie in a store: the disk behind the window, or plain memory in a test.
// Reading waits for the store, because Swift cannot wait for a promise. Writing goes on beside the work, in the order in which it was asked for.

const NOENT = 44, EXIST = 20, BADF = 8, INVAL = 28, ISDIR = 31, NOTDIR = 54, NOTEMPTY = 55, NOTSUP = 58, IO = 29, ROFS = 69;
/** Files up to this size are held as a whole. */
const WHOLE = 16 << 20, CACHE = 160 << 20, PIECE = 4 << 20;

const now = () => Date.now();

/** Names in a folder. Windows takes "Film.mov" and "film.mov" for the same file, so a new one must not get the name of another. */
class Names extends Map {
  constructor() { super(); this.known = new Map(); }
  key(name) { return super.has(name) ? name : this.known.get(name.toLowerCase()) ?? name; }
  get(name) { return super.get(this.key(name)); }
  has(name) { return super.has(this.key(name)); }
  set(name, value) { const key = this.key(name); this.known.set(key.toLowerCase(), key); return super.set(key, value); }
  delete(name) { const key = this.key(name); this.known.delete(key.toLowerCase()); return super.delete(key); }
}

class Folder {
  constructor(isFixed = false) { this.children = new Names(); this.mtime = now(); this.isFixed = isFixed; }
}

class File {
  constructor(size = 0, mtime = now(), data = null, isFixed = false) {
    Object.assign(this, { size, mtime, data, isFixed, isDirty: false, isLarge: false, tail: null, used: 0 });
  }
}

/** The work of the user on the disk */
const WORK = /^\/data\/Documents\/(Projects|Media)(\/|$)/;
/** What Kadr unpacks and notes for itself; all of it comes again */
const OWN = /^\/(tmp\/|data\/(Documents\/Packs\/(?!moje\/)|Support\/(\.new-)?projects\.json|Caches|settings\.json|journal\.txt))/;
const isOwn = ({ kind, path, isUnpacked }) => isUnpacked || kind === 'folder' || (kind !== 'move' && OWN.test(path));

export class Files {
  /**
   * @param store list() -> [{ path, size, mtime, isFolder }], read(path, from, to), writeNow(path, bytes, at) waiting;
   *              change({ kind, path, to, bytes }) -> promise, changeNow(change) waiting
   */
  constructor(store) {
    this.store = store;
    this.root = new Folder();
    this.queue = [];
    this.isWriting = false;
    this.held = 0;
    this.tick = 0;
    this.onError = () => {};
    /** What could not be written yet, by its place. It is kept in memory and tried again until it lies on the disk. */
    this.unsaved = new Map();
    this.onSaved = () => {};
    for (const { path, size, mtime, isFolder, isFixed } of store.list()) {
      const parts = path.split('/').filter(Boolean), name = parts.pop();
      let place = this.root;
      for (const part of parts) {
        if (!place.children.has(part)) place.children.set(part, new Folder(isFixed));
        place = place.children.get(part);
      }
      if (!place.children.has(name)) place.children.set(name, isFolder ? new Folder(isFixed) : new File(size, mtime, null, isFixed));
    }
  }

  static clean(path) {
    const parts = [];
    for (const part of path.split('/')) { if (part === '..') parts.pop(); else if (part && part !== '.') parts.push(part); }
    return parts;
  }

  find(path) {
    let place = this.root;
    for (const part of Files.clean(path)) {
      if (!(place instanceof Folder)) return undefined;
      place = place.children.get(part);
      if (!place) return undefined;
    }
    return place;
  }

  parent(path) {
    const parts = Files.clean(path), name = parts.pop();
    return { folder: this.find('/' + parts.join('/')), name };
  }

  // MARK: Contents

  /** The whole content of a small file, or a part of a large one */
  bytes(path, file, from, to) {
    // What was moved or written a moment ago has to reach the disk before it is read from there.
    if (!file.data && this.queue.some((step) => !step.isRunning && [step.path, step.to].some((name) => name && (path === name || path.startsWith(name + '/'))))) this.flush();
    to = Math.min(to, file.size);
    if (from >= to) return new Uint8Array();
    if (file.data) { file.used = ++this.tick; return file.data.subarray(from, to); }
    this.settle(path, file);
    if (file.size > WHOLE) {
      const ahead = file.ahead;
      if (ahead && from >= ahead.from && to <= ahead.from + ahead.bytes.length) return ahead.bytes.subarray(from - ahead.from, to - ahead.from);
      const bytes = this.store.read(path, from, Math.min(file.size, Math.max(to, from + PIECE)));
      file.ahead = { from, bytes };
      return bytes.subarray(0, to - from);
    }
    file.data = this.store.read(path, 0, file.size);
    file.used = ++this.tick;
    this.held += file.size;
    if (this.held > CACHE) this.forget();
    return file.data.subarray(from, to);
  }

  /** Lets go of contents that lie on the disk anyway. */
  forget() {
    const all = [];
    const walk = (folder) => { for (const child of folder.children.values()) child instanceof Folder ? walk(child) : child.data && !child.isDirty && !child.isUnsaved && all.push(child); };
    walk(this.root);
    all.sort((a, b) => b.used - a.used);
    let sum = 0;
    for (const file of all) { sum += file.size; if (sum > CACHE / 2) { file.data = null; sum -= file.size; } }
    this.held = sum;
  }

  write(path, file, at, bytes) {
    const end = at + bytes.length;
    file.mtime = now();
    file.ahead = null;
    if (file.isLarge || end > WHOLE) {
      if (!file.isLarge) {
        const known = file.size ? this.bytes(path, file, 0, file.size).slice() : new Uint8Array();
        Object.assign(file, { isLarge: true, isDirty: false, tail: null });
        file.data = null;
        this.flush();
        this.store.writeNow(path, known, 0, true);
      }
      // Pieces at the end are collected, everything else goes to its place at once.
      if (at === file.size) {
        file.tail ??= { from: at, parts: [], length: 0 };
        file.tail.parts.push(bytes.slice());
        file.tail.length += bytes.length;
        file.size = end;
        if (file.tail.length >= PIECE) this.settle(path, file);
      } else {
        this.settle(path, file);
        this.store.writeNow(path, bytes, at);
        file.size = Math.max(file.size, end);
      }
      return;
    }
    if (!file.data && file.size) this.bytes(path, file, 0, file.size);
    if (!file.room || file.room.length < end || file.data?.buffer !== file.room.buffer) {
      const room = new Uint8Array(Math.max(end, Math.min(WHOLE, end * 2), 256));
      if (file.data) room.set(file.data.subarray(0, file.size));
      file.room = room;
    }
    file.room.set(bytes, at);
    file.size = Math.max(file.size, end);
    file.data = file.room.subarray(0, file.size);
    file.isDirty = true;
  }

  /** Writes the collected end of a large file. */
  settle(path, file) {
    if (!file.tail) return;
    const { from, parts, length } = file.tail, all = new Uint8Array(length);
    let at = 0;
    for (const part of parts) { all.set(part, at); at += part.length; }
    file.tail = null;
    this.store.writeNow(path, all, from);
  }

  resize(path, file, size) {
    if (size === 0) { Object.assign(file, { size: 0, data: new Uint8Array(), room: null, isLarge: false, tail: null, ahead: null, isDirty: true, mtime: now() }); return; }
    const old = size < file.size ? this.bytes(path, file, 0, size).slice() : this.bytes(path, file, 0, file.size).slice();
    const data = new Uint8Array(size);
    data.set(old);
    Object.assign(file, { size, data, room: null, isLarge: false, tail: null, isDirty: true, mtime: now() });
  }

  // MARK: Changes on the disk

  close(path, file) {
    this.settle(path, file);
    if (!file.isDirty) return;
    file.isDirty = false;
    file.room = null;
    this.held += file.size;
    this.change({ kind: 'put', path, bytes: file.data });
  }

  change(step) {
    if (step.kind === 'put' && this.unsaved.has(step.path)) this.unsaved.set(step.path, step);
    if (step.kind === 'put') this.queue = this.queue.filter((old) => old.isRunning || old.kind !== 'put' || old.path !== step.path);
    this.queue.splice(this.place(step), 0, step);
    this.next();
  }

  /**
   * Films and their recordings go before everything else that waits: at the first start a thousand files of the packs are on their way, and what somebody
   * makes meanwhile must not stand behind them. Steps that have to do with the same place keep their order.
   */
  place(step) {
    const ways = ({ path, to }) => to ? [path, to] : [path], isWork = (one) => ways(one).some((way) => WORK.test(way));
    if (!isWork(step)) return this.queue.length;
    const isNear = (one) => ways(one).some((a) => ways(step).some((b) => a === b || a.startsWith(b + '/') || b.startsWith(a + '/')));
    let at = this.queue.length;
    while (at > 0 && !this.queue[at - 1].isRunning && !isWork(this.queue[at - 1]) && !isNear(this.queue[at - 1])) at--;
    return at;
  }

  async next() {
    if (this.isWriting) return;
    this.isWriting = true;
    // Several small settings in a row become one step.
    await 0;
    while (this.queue.length) {
      const step = this.queue[0];
      step.isRunning = true;
      try { await this.store.change(step); this.done(step); } catch (error) { this.failed(error, step); }
      if (this.queue[0] === step) this.queue.shift();
    }
    this.isWriting = false;
    this.whenIdle?.();
    this.whenIdle = null;
  }

  /** Everything that waits is written before the next line, or only what is wanted. A step that is on its way reaches the store first. */
  flush(isWanted = () => true) {
    const waiting = this.queue.filter((step) => !step.isRunning && isWanted(step));
    this.queue = this.queue.filter((step) => !waiting.includes(step));
    for (const step of waiting) { try { this.store.changeNow(step); this.done(step); } catch (error) { this.failed(error, step); } }
  }

  done(step) {
    const place = step.kind === 'move' ? step.to : step.path;
    if (!this.unsaved.has(place)) return;
    this.unsaved.delete(place);
    const file = this.find(place);
    if (file) file.isUnsaved = false;
    if (!this.unsaved.size) this.onSaved();
  }

  /** A full disk or a program that holds the file: the old file is whole, and the new one waits for its turn. */
  failed(error, step) {
    if (step.kind !== 'put') { this.onError(error, step); return; }
    const isNew = !this.unsaved.size, file = this.find(step.path);
    this.unsaved.set(step.path, step);
    if (file) file.isUnsaved = true;
    if (isNew) this.onError(error, step);
    this.clock ??= setTimeout(() => { this.clock = null; this.again(); }, 4000);
  }
  /** Tries once more to write what waits. */
  again() { for (const step of this.unsaved.values()) { step.isRunning = false; this.change(step); } }

  /** Resolves once this file lies on the disk the way the shared code has left it. */
  async written(path) { while (this.queue.some((step) => step.path === path || step.to === path || path.startsWith(step.path + '/') || (step.to && path.startsWith(step.to + '/')))) await this.idle(); }

  /**
   * Before the window closes: the work of the user at once, and the rest when it comes soon. The files that come with Kadr need not hold anybody up, because
   * what is missing of them is unpacked again at the next start.
   */
  async leave() {
    this.again();
    const last = this.queue.findLastIndex((step) => !isOwn(step)), before = new Set(this.queue.slice(0, last + 1));
    this.flush((step) => before.has(step));
    await Promise.race([this.idle(), new Promise((done) => setTimeout(done, 1000))]);
    return [...this.unsaved.values()].every(isOwn);
  }

  idle() { return this.queue.length || this.isWriting ? new Promise((done) => { const old = this.whenIdle; this.whenIdle = () => { old?.(); done(); }; }) : Promise.resolve(); }

  makeFolder(path) {
    const { folder, name } = this.parent(path);
    if (!(folder instanceof Folder)) return NOENT;
    if (folder.children.has(name)) return EXIST;
    if (folder.isFixed) return ROFS;
    folder.children.set(name, new Folder());
    folder.mtime = now();
    this.change({ kind: 'folder', path });
    return 0;
  }

  remove(path, isFolder) {
    const { folder, name } = this.parent(path), file = folder?.children?.get(name);
    if (!file) return NOENT;
    if (file.isFixed) return ROFS;
    if (isFolder ? !(file instanceof Folder) : file instanceof Folder) return isFolder ? NOTDIR : ISDIR;
    if (isFolder && file.children.size) return NOTEMPTY;
    folder.children.delete(name);
    file.isGone = true;
    for (const place of this.unsaved.keys()) if (place === path || place.startsWith(path + '/')) this.unsaved.delete(place);
    if (file.data) this.held -= file.size;
    this.change({ kind: 'remove', path });
    return 0;
  }

  rename(path, to) {
    const from = this.parent(path), target = this.parent(to), file = from.folder?.children?.get(from.name);
    if (!file || !(target.folder instanceof Folder)) return NOENT;
    if (file.isFixed || target.folder.isFixed) return ROFS;
    // The same name with other letters, small and large, is a new name all the same.
    if (file === target.folder.children.get(target.name) && from.name === target.name) return 0;
    from.folder.children.delete(from.name);
    target.folder.children.set(target.name, file);
    // What never reached the disk under its first name is written under the new one.
    if (this.unsaved.delete(path)) { this.change({ kind: 'put', path: to, bytes: file.data }); return 0; }
    const isUnpacked = path.startsWith('/tmp/pack-');
    // A new file that was only written to take the place of an old one goes there at once.
    const waiting = this.queue.findIndex((step) => !step.isRunning && step.kind === 'put' && step.path === path);
    if (waiting >= 0 && file instanceof File && file.data) {
      this.queue.splice(waiting, 1);
      this.change({ kind: 'put', path: to, bytes: file.data, isUnpacked });
    } else this.change({ kind: 'move', path, to, isUnpacked });
    return 0;
  }

  /** A file that the window has written itself */
  note(path, size) {
    const parts = Files.clean(path), name = parts.pop();
    let place = this.root;
    for (const part of parts) {
      if (!place.children.has(part)) place.children.set(part, new Folder());
      place = place.children.get(part);
    }
    place.children.set(name, new File(size));
  }

  /** Copies a stretch of one file to a place in another without taking it into memory. */
  async splice({ from, at, size, to, toAt }) {
    const target = this.find(to);
    if (!(this.find(from) instanceof File) || !(target instanceof File)) throw new Error('Tego pliku nie ma już na dysku.');
    this.settle(from, this.find(from));
    this.settle(to, target);
    if (!target.isLarge) {
      const known = target.size ? this.bytes(to, target, 0, target.size).slice() : new Uint8Array();
      Object.assign(target, { isLarge: true, isDirty: false, data: null, room: null });
      this.flush();
      await this.written(to);
      this.store.writeNow(to, known, 0, true);
    }
    await this.written(from);
    await this.store.splice({ from, at, size, to, toAt });
    Object.assign(target, { size: Math.max(target.size, toAt + size), mtime: now(), ahead: null });
  }

  // MARK: WASI

  /** The functions of the system that the compiled code asks for */
  system({ memory, environment = {}, log = () => {} }) {
    const encoder = new TextEncoder(), decoder = new TextDecoder();
    let view = new DataView(new ArrayBuffer()), bytes = new Uint8Array();
    const look = () => { const { buffer } = memory(); if (view.buffer !== buffer) { view = new DataView(buffer); bytes = new Uint8Array(buffer); } };
    const open = new Map([[0, { out: true }], [1, { out: true }], [2, { out: true }], [3, { path: '/', file: this.root, at: 0 }]]);
    let last = 3, line = '';
    const text = (at, length) => decoder.decode(bytes.subarray(at, at + length));
    const full = (fd, at, length) => { const name = text(at, length), base = open.get(fd)?.path ?? '/'; return '/' + Files.clean(name.startsWith('/') ? name : base + '/' + name).join('/'); };
    const words = Object.entries(environment).map(([key, value]) => encoder.encode(`${key}=${value}\0`));
    const names = [encoder.encode('/app/Kadr\0')];
    const sizes = (list) => (count, size) => { look(); view.setUint32(count, list.length, true); view.setUint32(size, list.reduce((sum, item) => sum + item.length, 0), true); return 0; };
    const copy = (list) => (places, buffer) => { look(); for (const item of list) { view.setUint32(places, buffer, true); bytes.set(item, buffer); places += 4; buffer += item.length; } return 0; };
    const numbers = new WeakMap();
    let count = 1n;
    const number = (file) => { if (!numbers.has(file)) numbers.set(file, count++); return numbers.get(file); };
    const describe = (file, at) => {
      bytes.fill(0, at, at + 64);
      view.setBigUint64(at + 8, number(file), true);
      view.setUint8(at + 16, file instanceof Folder ? 3 : 4);
      view.setBigUint64(at + 24, 1n, true);
      view.setBigUint64(at + 32, BigInt(file.size ?? 0), true);
      for (const place of [40, 48, 56]) view.setBigUint64(at + place, BigInt(Math.round(file.mtime)) * 1_000_000n, true);
      return 0;
    };
    const guarded = (work) => (...values) => { look(); try { return work(...values); } catch (error) { this.onError(error); return IO; } };
    const read = (fd, vectors, amount, place, done) => {
      const entry = open.get(fd);
      if (!entry?.file) return entry ? NOTSUP : BADF;
      if (entry.file instanceof Folder) return ISDIR;
      let at = place ?? entry.at, sum = 0;
      for (let index = 0; index < amount; index++) {
        const target = view.getUint32(vectors + index * 8, true), length = view.getUint32(vectors + index * 8 + 4, true);
        const part = this.bytes(entry.path, entry.file, at, at + length);
        bytes.set(part, target);
        at += part.length;
        sum += part.length;
        if (part.length < length) break;
      }
      if (place === undefined) entry.at = at;
      view.setUint32(done, sum, true);
      return 0;
    };
    const system = {
      args_get: copy(names), args_sizes_get: sizes(names), environ_get: copy(words), environ_sizes_get: sizes(words),
      clock_res_get: (id, at) => { look(); view.setBigUint64(at, 1000n, true); return 0; },
      clock_time_get: (id, precision, at) => { look(); view.setBigUint64(at, id === 0 ? BigInt(Date.now()) * 1_000_000n : BigInt(Math.round(performance.now() * 1e6)), true); return 0; },
      fd_close: guarded((fd) => {
        const entry = open.get(fd);
        if (!entry) return BADF;
        open.delete(fd);
        if (entry.file instanceof File && !entry.file.isGone) this.close(entry.path, entry.file);
        return 0;
      }),
      fd_fdstat_get: guarded((fd, at) => {
        const entry = open.get(fd);
        if (!entry) return BADF;
        bytes.fill(0, at, at + 24);
        view.setUint8(at, entry.out ? 2 : entry.file instanceof Folder ? 3 : 4);
        view.setUint16(at + 2, entry.appends ? 1 : 0, true);
        view.setBigUint64(at + 8, 0x1fffffffn, true);
        view.setBigUint64(at + 16, 0x1fffffffn, true);
        return 0;
      }),
      fd_fdstat_set_flags: (fd, flags) => { const entry = open.get(fd); if (!entry) return BADF; entry.appends = (flags & 1) === 1; return 0; },
      fd_filestat_get: guarded((fd, at) => { const entry = open.get(fd); return entry ? describe(entry.file ?? new File(), at) : BADF; }),
      fd_filestat_set_size: guarded((fd, size) => { const entry = open.get(fd); if (!(entry?.file instanceof File)) return BADF; this.resize(entry.path, entry.file, Number(size)); return 0; }),
      fd_pread: guarded((fd, vectors, amount, place, done) => read(fd, vectors, amount, Number(place), done)),
      fd_read: guarded((fd, vectors, amount, done) => read(fd, vectors, amount, undefined, done)),
      fd_prestat_get: guarded((fd, at) => { if (fd !== 3) return BADF; view.setUint32(at, 0, true); view.setUint32(at + 4, 1, true); return 0; }),
      fd_prestat_dir_name: guarded((fd, at) => { bytes[at] = 47; return 0; }),
      fd_readdir: guarded((fd, buffer, length, cookie, done) => {
        const entry = open.get(fd);
        if (!(entry?.file instanceof Folder)) return NOTDIR;
        const list = [['.', entry.file], ['..', entry.file], ...entry.file.children];
        let used = 0;
        for (let index = Number(cookie); index < list.length && used < length; index++) {
          const [name, file] = list[index], letters = encoder.encode(name), item = new Uint8Array(24 + letters.length), head = new DataView(item.buffer);
          head.setBigUint64(0, BigInt(index + 1), true);
          head.setBigUint64(8, number(file), true);
          head.setUint32(16, letters.length, true);
          head.setUint8(20, file instanceof Folder ? 3 : 4);
          item.set(letters, 24);
          const part = item.subarray(0, Math.min(item.length, length - used));
          bytes.set(part, buffer + used);
          used += part.length;
        }
        view.setUint32(done, used, true);
        return 0;
      }),
      fd_seek: guarded((fd, offset, whence, at) => {
        const entry = open.get(fd);
        if (!entry?.file) return entry ? 70 : BADF;
        const place = Number(offset) + (whence === 0 ? 0 : whence === 1 ? entry.at : entry.file.size ?? 0);
        if (place < 0) return INVAL;
        entry.at = place;
        view.setBigUint64(at, BigInt(place), true);
        return 0;
      }),
      fd_sync: () => 0,
      fd_tell: guarded((fd, at) => { view.setBigUint64(at, BigInt(open.get(fd)?.at ?? 0), true); return 0; }),
      fd_write: guarded((fd, vectors, amount, done) => {
        const entry = open.get(fd);
        if (!entry) return BADF;
        let sum = 0;
        for (let index = 0; index < amount; index++) {
          const from = view.getUint32(vectors + index * 8, true), length = view.getUint32(vectors + index * 8 + 4, true), part = bytes.subarray(from, from + length);
          if (entry.out) {
            line += decoder.decode(part);
            const lines = line.split('\n');
            line = lines.pop();
            lines.forEach(log);
          } else {
            if (entry.file.isFixed) return ROFS;
            if (entry.appends) entry.at = entry.file.size;
            if (length) this.write(entry.path, entry.file, entry.at, part);
            entry.at += length;
          }
          sum += length;
        }
        view.setUint32(done, sum, true);
        return 0;
      }),
      path_create_directory: guarded((fd, at, length) => this.makeFolder(full(fd, at, length))),
      path_filestat_get: guarded((fd, flags, at, length, target) => { const file = this.find(full(fd, at, length)); return file ? describe(file, target) : NOENT; }),
      path_filestat_set_times: () => 0,
      path_link: () => NOTSUP, path_readlink: () => INVAL, path_symlink: () => NOTSUP,
      path_open: guarded((fd, lookup, at, length, flags, rights, inheriting, mode, target) => {
        const path = full(fd, at, length);
        let file = this.find(path);
        if (file && flags & 4) return EXIST;
        if (!file) {
          if (!(flags & 1)) return NOENT;
          const { folder, name } = this.parent(path);
          if (!(folder instanceof Folder)) return NOENT;
          if (folder.isFixed) return ROFS;
          file = new File();
          file.isDirty = true;
          file.data = new Uint8Array();
          folder.children.set(name, file);
          folder.mtime = now();
        } else if (flags & 2 && !(file instanceof Folder)) return NOTDIR;
        else if (flags & 8 && file instanceof File) { if (file.isFixed) return ROFS; this.resize(path, file, 0); }
        open.set(++last, { path, file, at: 0, appends: (mode & 1) === 1 });
        view.setUint32(target, last, true);
        return 0;
      }),
      path_remove_directory: guarded((fd, at, length) => this.remove(full(fd, at, length), true)),
      path_rename: guarded((fd, at, length, other, to, toLength) => {
        const [path, target] = [full(fd, at, length), full(other, to, toLength)], failure = this.rename(path, target);
        if (!failure) for (const entry of open.values()) if (entry.path === path) entry.path = target;
        return failure;
      }),
      path_unlink_file: guarded((fd, at, length) => this.remove(full(fd, at, length), false)),
      poll_oneoff: () => NOTSUP,
      proc_exit: (code) => { throw new Error(`The shared code has ended with ${code}.`); },
      random_get: (at, length) => { look(); for (let start = 0; start < length; start += 65_536) crypto.getRandomValues(bytes.subarray(at + start, at + Math.min(length, start + 65_536))); return 0; },
    };
    return system;
  }
}

/** Everything in memory, for tests and for the first look at a file */
export class MemoryStore {
  constructor(fixed = {}) { this.fixed = fixed; this.files = new Map(); }
  list() { return Object.entries(this.fixed).map(([path, file]) => ({ path, size: file.size, mtime: 0, isFixed: true })); }
  read(path, from, to) { const file = this.fixed[path]; return file ? file.read(from, to) : this.files.get(path).slice(from, to); }
  writeNow(path, bytes, at, isNew) {
    const old = isNew ? new Uint8Array() : this.files.get(path) ?? new Uint8Array(), all = new Uint8Array(Math.max(old.length, at + bytes.length));
    all.set(old);
    all.set(bytes, at);
    this.files.set(path, all);
  }
  async change(step) { this.changeNow(step); }
  changeNow({ kind, path, to, bytes }) {
    if (kind === 'put') this.files.set(path, bytes.slice());
    if (kind === 'remove') this.files.delete(path);
    if (kind === 'move') for (const [name, data] of [...this.files]) if (name === path || name.startsWith(path + '/')) { this.files.delete(name); this.files.set(to + name.slice(path.length), data); }
  }
}
