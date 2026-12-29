// The same files as in the program, but over http://localhost, so that an ordinary Chromium can show the window.
import http from 'node:http';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { Readable } from 'node:stream';
import { fork } from 'node:child_process';
import { Disk } from '../main/files.js';
import { Speech } from '../main/speech.js';

/** @param loader stands for the internet, with the signature of fetch */
export async function serve(port = 0, folder, loader) {
  const root = path.join(import.meta.dirname, '../..'), home = folder ?? await fs.mkdtemp(path.join(os.tmpdir(), 'kadr-test-')), kept = path.join(home, 'Kadr');
  await fs.mkdir(kept, { recursive: true });
  const engine = path.join(root, `Windows/node_modules/sherpa-onnx-${process.platform === 'win32' ? 'win' : process.platform}-x64`);
  const speech = new Speech({
    folder: path.join(home, 'speech'), fetch: loader ?? fetch,
    fork() {
      const child = fork(path.join(root, 'Windows/main/ear.js'), { serialization: 'advanced', env: { ...process.env, KADR_EAR: engine, LD_LIBRARY_PATH: engine } });
      return { post: (message) => child.send(message), onMessage: (work) => child.on('message', work), onExit: (work) => child.on('exit', work), kill: () => child.kill() };
    },
  });
  const disk = new Disk({
    speech,
    window: path.join(root, 'Windows/build/window'), data: path.join(home, 'data'), temp: path.join(home, 'temp'),
    fixed: { Fonts: path.join(root, 'Kadr/Resources/Fonts'), AudioLibrary: path.join(root, 'Kadr/Resources/AudioLibrary'), '': path.join(root, 'Packs') },
    keep: async (file) => { const place = path.join(kept, path.basename(file)); await fs.copyFile(file, place); return place; },
  });
  await disk.start();
  const server = http.createServer(async (request, response) => {
    const hasBody = !['GET', 'HEAD'].includes(request.method);
    const answer = await disk.answer(new Request(`http://localhost${request.url}`, { method: request.method, headers: Object.entries(request.headers).filter(([, value]) => typeof value === 'string'), ...(hasBody ? { body: Readable.toWeb(request), duplex: 'half' } : {}) }));
    response.writeHead(answer.status, Object.fromEntries(answer.headers));
    if (!answer.body) { response.end(); return; }
    Readable.fromWeb(answer.body).on('error', () => response.destroy()).pipe(response);
  });
  await new Promise((done) => server.listen(port, '127.0.0.1', done));
  return { address: `http://localhost:${server.address().port}/`, home, kept, speech, close: () => new Promise((done) => { speech.rest(); server.closeAllConnections(); server.close(done); }) };
}
if (process.argv[1] === import.meta.filename) { const { address, home } = await serve(Number(process.argv[2] ?? 8080), process.argv[3]); console.log(address, home); }
