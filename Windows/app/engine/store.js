// The disk as the window sees it: requests to its own address, which main/files.js answers.
const address = (path) => '/files?path=' + encodeURIComponent(path);

/** Sends something and reads the answer to its end: as long as an answer has not been read, the browser keeps everything that was sent. */
export async function post(url, body = null) {
  const answer = await fetch(url, { method: 'POST', body }), bytes = await answer.arrayBuffer();
  if (!answer.ok) throw new Error(new TextDecoder().decode(bytes) || `${url}: ${answer.status}`);
  return bytes;
}

export class DiskStore {
  static async open() {
    const store = new DiskStore();
    store.all = await (await fetch('/files')).json();
    return store;
  }
  static url(path) { return new URL(address(path), self.location.href).href; }
  list() { return this.all; }

  /** The shared code cannot wait for a promise, so its worker waits here. */
  ask(method, url, { headers = {}, body = null } = {}) {
    const request = new XMLHttpRequest();
    request.open(method, url, false);
    request.responseType = 'arraybuffer';
    for (const [name, value] of Object.entries(headers)) request.setRequestHeader(name, value);
    request.send(body);
    if (request.status >= 400) throw new Error(new TextDecoder().decode(request.response) || `${method} ${url}: ${request.status}`);
    return new Uint8Array(request.response ?? 0);
  }
  read(path, from, to) { return to > from ? this.ask('GET', address(path), { headers: { range: `bytes=${from}-${to - 1}` } }) : new Uint8Array(); }
  writeNow(path, bytes, at, isNew = false) { this.ask('POST', `${address(path)}&kind=write&at=${at}${isNew ? '&isNew=1' : ''}`, { body: bytes }); }
  async splice({ from, at, size, to, toAt }) {
    await post(`${address(from)}&kind=splice&at=${at}&size=${size}&to=${encodeURIComponent(to)}&toAt=${toAt}`);
  }
  static change({ kind, path, to }) { return `${address(path)}&kind=${kind}${to ? '&to=' + encodeURIComponent(to) : ''}`; }
  changeNow(step) { this.ask('POST', DiskStore.change(step), { body: step.bytes ?? null }); }
  async change(step) { await post(DiskStore.change(step), step.bytes ?? null); }
}
