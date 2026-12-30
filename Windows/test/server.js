// The same files as in the program, but over http://localhost, so that an ordinary Chromium can show the window.
import http from 'node:http';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { Readable } from 'node:stream';
import { fork } from 'node:child_process';
import { Disk, keep } from '../main/files.js';
import { Languages, Voices } from '../main/helper.js';
import { Speech } from '../main/speech.js';
import { Tool } from '../main/tool.js';

/** @param loader stands for the internet, with the signature of fetch */
export async function serve(port = 0, folder, loader) {
  const root = path.join(import.meta.dirname, '../..'), home = folder ?? await fs.mkdtemp(path.join(os.tmpdir(), 'kadr-test-')), kept = path.join(home, 'Kadr');
  await fs.mkdir(kept, { recursive: true });
  const engine = path.join(root, `Windows/node_modules/sherpa-onnx-${process.platform === 'win32' ? 'win' : process.platform}-x64`);
  const parts = path.join(root, 'Windows/build/parts');
  const helper = (script, places) => () => {
    const child = fork(path.join(root, `Windows/main/${script}.js`), { serialization: 'advanced', env: { ...process.env, KADR_EAR: engine, LD_LIBRARY_PATH: engine, ...places } });
    return { post: (message) => child.send(message), onMessage: (work) => child.on('message', work), onExit: (work) => child.on('exit', work), kill: () => child.kill() };
  };
  const speech = new Speech({ folder: path.join(home, 'speech'), fetch: loader ?? fetch, fork: helper('ear') });
  const voice = new Voices(helper('cleaner', { KADR_CLEANER: path.join(parts, 'voice/dpdfnet2_48khz_hr.onnx') })), languages = new Languages(helper('interpreter', { KADR_LANGUAGES: path.join(parts, 'languages') }));
  const disk = new Disk({
    speech, voice, languages,
    window: path.join(root, 'Windows/build/window'), data: path.join(home, 'data'), temp: path.join(home, 'temp'),
    fixed: { Fonts: path.join(root, 'Kadr/Resources/Fonts'), AudioLibrary: path.join(root, 'Kadr/Resources/AudioLibrary'), '': path.join(root, 'Packs') },
    keep: (file) => keep(file, kept),
  });
  const tool = disk.services.tool = new Tool({ program: path.join(parts, 'tool', process.platform === 'win32' ? 'ffmpeg.exe' : 'ffmpeg'), disk });
  await disk.start();
  const server = http.createServer(async (request, response) => {
    const hasBody = !['GET', 'HEAD'].includes(request.method);
    const answer = await disk.answer(new Request(`http://localhost${request.url}`, { method: request.method, headers: Object.entries(request.headers).filter(([, value]) => typeof value === 'string'), ...(hasBody ? { body: Readable.toWeb(request), duplex: 'half' } : {}) }));
    response.writeHead(answer.status, Object.fromEntries(answer.headers));
    if (!answer.body) { response.end(); return; }
    Readable.fromWeb(answer.body).on('error', () => response.destroy()).pipe(response);
  });
  await new Promise((done) => server.listen(port, '127.0.0.1', done));
  return { address: `http://localhost:${server.address().port}/`, home, kept, speech, close: () => new Promise((done) => { for (const one of [speech, voice, languages, tool]) one.rest(); server.closeAllConnections(); server.close(done); }) };
}
if (process.argv[1] === import.meta.filename) { const { address, home } = await serve(Number(process.argv[2] ?? 8080), process.argv[3]); console.log(address, home); }
