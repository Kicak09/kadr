// The faults that happen to people: the power goes, the disk is full, a recording is broken, the graphics card is gone. Each one is provoked in the program itself.
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { spawn, spawnSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { createServer } from 'node:http';
import { build } from 'esbuild';
import { Speech } from '../main/speech.js';
import { Program, wait } from './program.js';

const SAMPLES = path.join(import.meta.dirname, 'samples'), sample = (name) => path.join(SAMPLES, name);
const say = (text) => console.log('       ' + text);

/** @returns whether everything has passed; a part that fails does not keep the others from running */
export async function hard(program, shots, wanted) {
  const failed = [], begin = Date.now();
  for (const [name, work] of Object.entries(parts)) {
    if (wanted && !wanted.includes(name)) continue;
    const start = Date.now(), home = await fs.mkdtemp(path.join(os.tmpdir(), `kadr-${name}-`)), programs = [];
    const tools = {
      home, shots, program,
      make: (folder = home, options = {}) => { const one = new Program(program, folder, options); programs.push(one); return one; },
      shot: async (one, name) => { await wait(400); await one.page.screenshot({ path: path.join(shots, `${name}.png`), timeout: 20_000 }).catch(() => say(`no picture ${name}`)); },
    };
    console.log(`${((start - begin) / 1000).toFixed(0).padStart(4)} s  hard: ${name}`);
    try { await work(tools); say(`${name}: all right after ${((Date.now() - start) / 1000).toFixed(0)} s`); } catch (error) {
      failed.push(name);
      console.log(`  FAILED ${name}: ${error.stack}`);
      for (const one of programs) if (one.child?.exitCode === null && one.page) { console.log('  said:', JSON.stringify(await one.said().catch(() => null)), (one.lines ?? []).slice(-6).join('\n  ')); await tools.shot(one, `blad-${name}`); }
    }
    for (const one of programs) if (one.child && one.child.exitCode === null && one.child.signalCode === null) await one.kill().catch(() => {});
    await fs.rm(home, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 }).catch(() => {});
  }
  console.log(failed.length ? `hard: FAILED ${failed.join(', ')}` : 'hard: all right');
  return !failed.length;
}

/** The functions that make films, inside of the page */
let maker;
const teach = async (one) => { maker ??= (await build({ entryPoints: [path.join(import.meta.dirname, 'film.js')], bundle: true, write: false, format: 'iife', target: 'chrome140' })).outputFiles[0].text; await one.page.evaluate(maker); };
const film = async (one, place, values) => { await teach(one); await fs.writeFile(place, Buffer.from(await one.page.evaluate((values) => makeFilm(values), { width: 640, height: 360, rate: 10, ...values }), 'base64')); return place; };
const halves = async (home) => (await Program.files(home)).map(([place]) => place).filter((place) => /\.part$|\.new-|\.kadr-part$/.test(place) || /Exports.[0-9A-F-]{36}\./i.test(place));

const parts = {
  /** Kadr is ended in the middle of everything */
  async kill({ home, make }) {
    const kadr = make();
    await kadr.start();
    const source = await film(kadr, path.join(home, 'nagranie.mp4'), { seconds: 4 });
    assert.equal(await kadr.add([source]), 1);
    await kadr.call('addTitle', { text: 'zero' });
    await kadr.until(() => engine.state.ui.selection?.kind === 'title');
    const { selection } = await kadr.state(() => engine.state.ui), id = await kadr.state(() => engine.state.film.id);

    await settled(kadr);
    // While somebody types: how much is lost?
    let worst = 0;
    for (const time of [1300, 2900, 4700, 6100]) {
      const start = Date.now();
      let last = 0;
      while (Date.now() - start < time) { last = Date.now(); await kadr.call('change', { selection, path: ['text'], value: String(last) }); await wait(60); }
      await kadr.kill();
      await kadr.start();
      const found = await kadr.state(() => ({ id: engine.state.film.id, titles: engine.state.film.titles.map((one) => one.text), clips: engine.state.film.clips.length }));
      assert.equal(found.id, id, 'the same film is open');
      assert.equal(found.clips, 1);
      const lost = found.titles[0] === 'zero' || Number(found.titles[0]) < start ? time : last - Number(found.titles[0]);
      worst = Math.max(worst, lost);
      assert.deepEqual(await halves(home), []);
      assert.deepEqual(await kadr.said(), []);
      // A moment of rest, as people have it, so that every round begins with a film on the disk
      await kadr.call('change', { selection, path: ['text'], value: 'zero' });
      await settled(kadr);
    }
    say(`ended while typing: at most ${(worst / 1000).toFixed(1)} s are lost`);
    assert.ok(worst < 6500, `${worst} ms`);

    // While a film is exported
    await kadr.call('export', { codec: 'h264' });
    await kadr.until(() => engine.state.job?.job?.progress > 0.2, null, 120_000);
    await kadr.kill();
    const films = async () => (await Program.files(path.join(home, 'Kadr'))).filter(([place]) => place.endsWith('.mp4'));
    assert.deepEqual(await films(), [], 'half a film is no film');
    await kadr.start();
    await kadr.quiet();
    assert.deepEqual(await halves(home), []);
    // It begins again by itself.
    await kadr.until(() => engine.state.job?.job, null, 20_000);
    assert.match((await kadr.said()).join(), /Dokańczam eksport/);
    await kadr.quiet(240_000);
    for (let turn = 0; turn < 40 && !(await films()).length; turn++) await wait(250);
    assert.equal((await films()).length, 1);
    await settled(kadr);
    await kadr.call('hideFinished');

    // While a film is written into a file of its own, and read out of one
    const big = path.join(home, 'duze.mp4');
    await fs.copyFile(source, big);
    await grow(big, 1500e6);
    assert.equal(await kadr.add([big]), 1);
    const before = (await kadr.state(() => engine.state.film.clips)).length;
    await settled(kadr);
    kadr.call('saveAsFile').catch(() => {});
    for (let turn = 0; turn < 400; turn++) { const half = (await Program.files(kadr.data('Documents/Exports'))).find(([place]) => place.endsWith('.kadrfilm')); if (half && half[1] > 50e6) break; await wait(20); }
    await kadr.kill();
    const packed = async () => (await Program.files(home)).filter(([place]) => /[^\\/]*\.kadrfilm$/.test(place) && !/Exports.[0-9A-F-]{36}\./i.test(place));
    assert.deepEqual(await packed(), [], 'half a .kadrfilm has no name');
    await kadr.start();
    await kadr.quiet();
    assert.equal((await kadr.state(() => engine.state.film.clips)).length, before);
    assert.deepEqual(await halves(home), []);
    await kadr.call('saveAsFile');
    await kadr.quiet(240_000);
    for (let turn = 0; turn < 80 && !(await packed()).some(([place]) => place.includes(`${path.sep}Kadr${path.sep}`)); turn++) await wait(250);
    const [whole] = (await packed()).find(([place]) => place.includes(`${path.sep}Kadr${path.sep}`));

    const other = make(path.join(home, 'drugi'));
    await other.start();
    const places = await other.pick([whole]);
    other.call('open', { files: places }).catch(() => {});
    for (let turn = 0; turn < 400; turn++) { if ((await Program.files(other.data('Documents/Media'))).some(([, size]) => size > 50e6)) break; await wait(20); }
    await other.kill();
    await other.start();
    assert.deepEqual(await halves(other.home), []);
    const left = (await Program.files(other.data('Documents/Media'))).filter(([place, size]) => size > 50e6 && size < 1500e6);
    assert.deepEqual(left, [], 'half a recording has no name');
    await other.call('open', { files: await other.pick([whole]) });
    await other.quiet(240_000);
    assert.equal((await other.state(() => engine.state.film.clips)).length, before);
    await other.close();

    // While a recording is copied from another disk
    const elsewhere = await otherDisk();
    if (elsewhere) {
      const far = path.join(elsewhere, `kadr-daleko-${process.pid}.mp4`);
      await fs.copyFile(big, far);
      try {
        await fs.writeFile(kadr.chosen, JSON.stringify([far]));
        kadr.page.evaluate(() => { kadr.pick(['mp4'], true); }).catch(() => {});
        await kadr.until(() => engine.isCopying, null, 20_000);
        await kadr.kill();
        await kadr.start();
        assert.deepEqual(await Program.files(path.join(home, 'Robocze', 'Import')), []);
        assert.equal((await kadr.state(() => engine.state.film.clips)).length, before);
      } finally { await fs.rm(far, { force: true }); }
    } else say('no second disk: copying was not ended in the middle');
    assert.ok(await kadr.close());
  },

  /** Recordings of every kind that cameras, telephones and accidents make */
  async recordings({ make, home, shot }) {
    const kadr = make(), clips = () => kadr.state(() => engine.state.film.clips.map(({ mediaID }) => engine.state.film.media[mediaID] ?? null));
    await kadr.start();
    const hasHEVC = await kadr.state(async () => (await Promise.all(['hvc1.1.6.L60.B0', 'hvc1.2.4.L60.B0'].map((codec) => VideoDecoder.isConfigSupported({ codec })))).map(({ supported }) => supported));
    say(`HEVC 8 bit: ${hasHEVC[0]}, HEVC 10 bit: ${hasHEVC[1]}`);
    const long = 'nagranie z bardzo długą nazwą '.repeat(7).trim(), deep = path.join(home, ...Array.from({ length: 6 }, (_, index) => `folder ${index} ${'głęboki '.repeat(5).trim()}`));
    await fs.mkdir(deep, { recursive: true });
    const named = async (name, folder = home) => { const place = path.join(folder, name); await fs.copyFile(sample('mono.mp4'), place); return place; };
    const hevc = [/HEVC.*sterownik/s];
    /** [file, what it is, message or null, facts of the recording] */
    const list = [
      [sample('bez-dzwieku.mp4'), null, { hasAudio: false }], [sample('mono.mp4'), null, { hasAudio: true, width: 320, height: 180 }], [sample('pion.mov'), null, { width: 180, height: 320 }],
      [sample('dzwiek-44.mp4'), null, { hasAudio: true }], [sample('dzwiek-51.mp4'), null, { hasAudio: true }], [sample('dzwiek-96.mov'), null, { hasAudio: true }], [sample('dzwiek-ac3.mp4'), /AC-3.*bez dźwięku/, { hasAudio: false }],
      [sample('zmienne-klatki.mp4'), null, {}], [sample('h264-10bit.mp4'), null, {}], [sample('hdr-hlg.webm'), null, { colorFormat: 'hlg' }],
      [sample('uciety-koniec.mp4'), /ucięte/, {}], [sample('uciety-bez-spisu.mp4'), /ucięte: brakuje końca/, null], [sample('pusty.mp4'), /pusty/, null], [sample('tekst.mp4'), /nie da się otworzyć/, null], [sample('obrazek-jako-film.mp4'), /nie da się otworzyć/, null],
      [sample('film-jako-obrazek.jpg'), /obraz|zdjęci/i, null], [sample('prores.mov'), /ProRes/, null],
      [sample('hevc.mov'), hasHEVC[0] ? null : hevc[0], hasHEVC[0] ? { hasAudio: true } : null], [sample('hevc-hdr.mov'), hasHEVC[1] ? null : hevc[0], hasHEVC[1] ? { colorFormat: 'hlg' } : null],
      [await named('Żółć i gęś – ścinki #1 100%.mp4'), null, {}], [await named('wakacje 🏖️👩‍👩‍👧.mp4'), null, {}], [await named(long + '.mp4'), null, {}], [await named('głęboko.mp4', deep), null, {}],
      [path.join(home, 'nie ma mnie.mp4'), /nie ma mnie|Nie ma już/, null],
    ];
    const problems = [];
    for (const [file, message, facts] of list) {
      const before = (await clips()).length, start = Date.now(), name = path.basename(file).slice(0, 40);
      try {
        await kadr.add([file]);
        const said = (await kadr.said()).join('\n'), now = await clips(), time = Date.now() - start;
        say(`${name}: ${now.length - before ? 'added' : 'refused'} in ${time} ms${said ? ` – ${said.slice(0, 260)}` : ''}`);
        if (time > 30_000) problems.push(`${name}: ${time} ms`);
        if (message ? !message.test(said) : said) problems.push(`${name}: said "${said}"`);
        if (now.length - before !== (facts ? 1 : 0)) problems.push(`${name}: ${now.length - before} shots`);
        else if (facts) for (const [key, value] of Object.entries(facts)) if (now.at(-1)[key] !== value) problems.push(`${name}: ${key} is ${now.at(-1)[key]}`);
      } catch (error) { problems.push(`${name}: ${error.message}`); }
    }
    // Every one is looked at in three places; nothing may be black, and nothing may stop.
    const shots = await kadr.state(() => engine.state.timeline.segments.map(({ start, end }) => ({ start, duration: end - start })));
    const names = (await clips()).map((one) => one.title);
    for (const [index, { start, duration }] of shots.entries()) for (const part of [0.02, 0.5, 0.97]) {
      await kadr.call('seek', { time: start + duration * part });
      const light = await Promise.race([kadr.state(async () => { const { data } = await engine.wish('pixels', { width: 64, height: 36 }); let sum = 0; for (let at = 0; at < data.length; at += 4) sum += data[at] + data[at + 1] + data[at + 2]; return sum / data.length; }), wait(20_000).then(() => -1)]);
      if (light < 8) problems.push(`${names[index]} at ${part}: light ${light}`);
    }
    await shot(kadr, '71-nagrania');
    // A recording for bright screens has to look natural on an ordinary one: grey stays grey, and the bright parts are neither white nor dark.
    const colours = async (name) => { const { start } = shots[names.indexOf(name)]; await kadr.call('seek', { time: start + 0.5 }); return kadr.state(async () => { const { width, height, data } = await engine.wish('pixels', { width: 320, height: 180 }); return [0.08, 0.25, 0.42, 0.58, 0.75, 0.92].map((x) => { const at = (Math.floor(0.45 * height) * width + Math.floor(x * width)) * 4; return [...data.slice(at, at + 3)]; }); }); };
    say(`colours of the same picture: SDR ${JSON.stringify(await colours('mono'))}, 10 bit ${JSON.stringify(await colours('h264-10bit'))}, HLG ${JSON.stringify(await colours('hdr-hlg'))}`);
    // Four times as fast, so that the export does not take long
    for (const id of await kadr.state(() => engine.state.film.clips.map((one) => one.id))) await kadr.call('speed', { id, rate: 4 });
    await kadr.call('export', { codec: 'h264' });
    await kadr.quiet(480_000);
    const [exported] = (await Program.files(path.join(home, 'Kadr'))).filter(([place]) => place.endsWith('.mp4'));
    if (!exported) problems.push(`no export: ${await kadr.said()}`);
    await kadr.call('hideFinished');
    assert.deepEqual(problems, []);

    // A recording is lost while Kadr is closed: it says so, goes on, and takes the file again.
    const saved = await kadr.state(() => Object.values(engine.state.film.media).find((one) => one.title === 'mono').fileName);
    await settled(kadr);
    await kadr.close();
    await fs.rm(kadr.data('Documents/Media', saved));
    await kadr.start();
    await kadr.quiet();
    assert.match((await kadr.said()).join(), /mono/);
    const [lost] = await kadr.state(() => Object.values(engine.state.film.media).filter((one) => one.isMissing).map((one) => one.id));
    assert.ok(lost);
    await kadr.call('seek', { time: 2.5 });
    await kadr.call('relink', { id: lost, files: await kadr.pick([sample('mono.mp4')]) });
    await kadr.quiet();
    assert.equal(await kadr.state(() => Object.values(engine.state.film.media).filter((one) => one.isMissing).length), 0);
    // And one is lost while it is open
    const [open] = await kadr.state(() => Object.values(engine.state.film.media).filter((one) => one.title === 'mono').map((one) => one.fileName));
    await fs.rm(kadr.data('Documents/Media', open)).catch(() => {});
    for (const time of [0.5, 2.3, 3.4, 2.9]) await kadr.call('seek', { time });
    await kadr.call('toggle');
    await wait(3000);
    await kadr.call('pause').catch(() => {});
    say(`lost while open: ${JSON.stringify(await kadr.said())}`);
    assert.ok(await kadr.close());
  },

  /** The graphics card goes away, the window moves to another screen, somebody uses fingers. */
  async window({ make, home, shot }) {
    const kadr = make(), film720 = path.join(home, 'nagranie.mp4');
    await kadr.start();
    await kadr.add([await film(kadr, film720, { seconds: 4 })]);
    await kadr.call('addTitle', { text: 'zostaje' });
    await kadr.until(() => engine.state.ui.selection?.kind === 'title');
    const light = () => kadr.state(async () => { const { data } = await engine.wish('pixels', { width: 64, height: 36 }); return data.reduce((sum, value) => sum + value, 0) / data.length; });
    const crash = async () => { const line = await kadr.browser.newBrowserCDPSession(); await kadr.state(() => { window.isOld = true; }); await line.send('Browser.crashGpuProcess').catch(() => {}); };
    const back = async (what) => {
      const start = Date.now();
      await kadr.until(() => !window.isOld && window.engine?.isReady && engine.state.film?.clips.length === 1 && engine.state.film.titles.length === 1, null, 90_000);
      await kadr.quiet();
      await kadr.call('seek', { time: 1 });
      const { gpu } = await kadr.state(() => engine.wish('facts'));
      say(`${what}: back after ${((Date.now() - start) / 1000).toFixed(1)} s on ${gpu}, light ${(await light()).toFixed(0)}, said ${JSON.stringify(await kadr.said())}`);
      assert.ok(await light() > 60);
      assert.equal(await kadr.state(() => engine.state.film.titles[0].text), 'zostaje');
    };
    // Typed a moment ago and not saved by itself yet
    await kadr.call('seek', { time: 1 });
    await crash();
    await back('graphics card lost at rest');
    await kadr.call('toggle');
    await wait(1500);
    await crash();
    await back('lost again right away, while playing');
    await settled(kadr);
    await kadr.call('export', { codec: 'h264' });
    await kadr.until(() => engine.state.job?.job?.progress > 0.15, null, 120_000);
    await crash();
    await back('lost during an export');
    const films = async () => (await Program.files(path.join(home, 'Kadr'))).filter(([place]) => place.endsWith('.mp4'));
    await kadr.until(() => engine.state.job?.job, null, 20_000);
    await kadr.quiet(240_000);
    for (let turn = 0; turn < 40 && !(await films()).length; turn++) await wait(250);
    say(`the export after that: ${(await films()).length} film, said ${JSON.stringify(await kadr.said())}`);
    assert.equal((await films()).length, 1);
    await kadr.call('hideFinished');

    // Other screens: nothing may stand outside of the window, and the picture has as many points as the screen.
    const line = await kadr.page.context().newCDPSession(kadr.page), bad = [];
    for (const [width, height, scale] of [[1000, 640, 1], [1000, 640, 2], [1440, 900, 2], [1920, 1200, 1.25], [1280, 800, 1.5], [1536, 864, 1.75]]) {
      await line.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: scale, mobile: false });
      await wait(1200);
      const facts = await kadr.state(() => {
        const { width, height } = document.querySelector('.stage canvas, canvas').getBoundingClientRect(), outside = [...document.querySelectorAll('button')].filter((one) => { const box = one.getBoundingClientRect(); return box.width && (box.right > innerWidth + 1 || box.bottom > innerHeight + 1) && !one.closest('.browser, .inspector, .timeline, [class*=scroll], nav, .row') && one.checkVisibility(); }).map((one) => one.textContent || one.title || one.ariaLabel);
        return { width, height, ratio: devicePixelRatio, flows: document.documentElement.scrollWidth - innerWidth, outside };
      });
      if (facts.flows > 0 || facts.outside.length) bad.push(`${width} × ${height} at ${scale}: ${JSON.stringify(facts)}`);
      if (scale === 2) await shot(kadr, `72-ekran-${width}`);
    }
    assert.deepEqual(bad, []);
    await line.send('Emulation.setDeviceMetricsOverride', { width: 1280, height: 800, deviceScaleFactor: 1.5, mobile: false });

    // Fingers: a tap selects, a drag moves the time line, two fingers change its scale.
    await line.send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
    await kadr.page.keyboard.press('Escape');
    const touch = async (steps) => { for (const [index, points] of steps.entries()) { await line.send('Input.dispatchTouchEvent', { type: index === 0 ? 'touchStart' : 'touchMove', touchPoints: points.map(([x, y], id) => ({ x, y, id })) }); await wait(40); } await line.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await wait(600); };
    await kadr.call('seek', { time: 2 });
    await wait(500);
    // The time line is one drawing: the moment that is shown stands in the middle of it, the recording in the lane "Film".
    const [middle, lane] = await kadr.state(() => { const box = document.querySelector('.timeline').getBoundingClientRect(), name = [...document.querySelectorAll('.lane')].find((one) => one.textContent.trim() === 'Film').getBoundingClientRect(); return [(name.right + box.right) / 2, name.top + name.height / 2]; });
    await touch([[[middle + 25, lane]]]);
    assert.equal(await kadr.state(() => engine.state.ui.selection?.kind), 'clip', 'a tap selects the shot');
    const time = () => kadr.state(() => engine.time), scale = async () => { await kadr.call('seek', { time: 0.5 }); await wait(400); const from = await time(); await touch(Array.from({ length: 9 }, (_, index) => [[middle + 200 - index * 10, lane]])); const way = await time() - from; assert.ok(way > 0.05, 'a finger moves the film'); return 80 / way; };
    const before = await scale();
    await touch(Array.from({ length: 8 }, (_, index) => [[middle - 30 - index * 15, lane], [middle + 30 + index * 15, lane]]));
    const after = await scale();
    say(`fingers: a second is ${before.toFixed(0)} points wide, after spreading two of them ${after.toFixed(0)}`);
    assert.ok(after > before * 1.5);
    await shot(kadr, '73-dotyk');
    assert.deepEqual(await kadr.said(), []);
  },

  /** The model of the speech comes, and the program is ended while it does, again and again. */
  async download({ home }) {
    const name = 'model-probny', files = ['jeden.bin', 'dwa.bin'], folder = path.join(home, 'mowa'), packed = path.join(home, 'model.tar.bz2');
    await fs.mkdir(path.join(home, name));
    for (const file of files) await fs.writeFile(path.join(home, name, file), randomBytes(6 << 20));
    assert.equal(spawnSync(process.platform === 'win32' ? path.join(process.env.SystemRoot ?? 'C:\\Windows', 'System32', 'tar.exe') : 'tar', ['-cjf', packed, '-C', home, name]).status, 0);
    const data = await fs.readFile(packed), ranges = [];
    const server = createServer(async (request, response) => {
      const from = Number(/bytes=(\d+)/.exec(request.headers.range)?.[1] ?? 0);
      ranges.push(from);
      response.writeHead(from ? 206 : 200, { 'content-length': data.length - from });
      for (let at = from; at < data.length && !response.destroyed; at += 1 << 18) { response.write(data.subarray(at, at + (1 << 18))); await wait(30); }
      response.end();
    }).listen(0, '127.0.0.1');
    await new Promise((done) => server.once('listening', done));
    const model = { name, address: `http://127.0.0.1:${server.address().port}/model`, bytes: data.length, sha256: createHash('sha256').update(data).digest('hex'), files, room: 60_000_000 };
    /** @param isTime(state) when to end it; without it the work is finished */
    const run = (isTime) => new Promise((done) => {
      const child = spawn(process.execPath, [path.join(import.meta.dirname, 'download.js'), folder, JSON.stringify(model)], { stdio: ['ignore', 'pipe', 'inherit'] });
      let last, text = '';
      child.stdout.on('data', (piece) => { text += piece; const lines = text.split('\n'); text = lines.pop(); for (const line of lines) { last = JSON.parse(line); if (isTime?.(last)) child.kill('SIGKILL'); } });
      child.on('exit', () => done(last));
    });
    const isReady = () => new Speech({ folder, model }).isReady();
    try {
      for (const isTime of [(state) => state.part > 0.3, (state) => state.part > 0.7, (state) => state.step === 'check', (state) => state.step === 'unpack']) { await run(isTime); assert.equal(await isReady(), false); }
      const last = await run();
      assert.equal(last.problem, null);
      assert.equal(last.isReady, true);
      for (const file of files) assert.deepEqual(await fs.readFile(path.join(folder, name, file)), await fs.readFile(path.join(home, name, file)));
      assert.deepEqual((await fs.readdir(folder)).sort(), ['gotowy.txt', name].sort(), 'nothing is left over');
      assert.ok(ranges[1] > data.length * 0.2 && ranges[2] > ranges[1], `it goes on where it stopped: ${ranges}`);
      assert.equal(ranges.length, 3, 'what is there is not fetched again');
      await fs.rm(path.join(folder, name, files[0]));
      assert.equal(await isReady(), false, 'a lost file is noticed');
    } finally { server.close(); }
  },

  /** Not a byte is left on the disk */
  async full({ make, shot, home }) {
    const disk = await smallDisk(420);
    if (!disk) { say('no small disk can be made here'); return; }
    try {
      const kadr = make(path.join(disk.place, 'Kadr dom'));
      await kadr.start();
      const source = await film(kadr, path.join(home, 'nagranie.mp4'), { seconds: 4 }), large = path.join(home, 'duże nagranie.mp4');
      await kadr.add([source]);
      await kadr.call('addTitle', { text: 'przed' });
      await kadr.until(() => engine.state.ui.selection?.kind === 'title');
      await settled(kadr);
      const { selection } = await kadr.state(() => engine.state.ui), id = await kadr.state(() => engine.state.film.id), project = kadr.data('Documents/Projects', `${id}.json`), saved = async () => JSON.parse(await fs.readFile(project, 'utf8')).titles[0].text;
      assert.equal(await saved(), 'przed');
      const ballast = path.join(disk.place, 'balast');

      // Saving
      await fill(ballast, 0);
      // A longer text than the old one, so that no free corner of the old file is enough
      await kadr.call('change', { selection, path: ['text'], value: 'po ' + 'x'.repeat(200_000) });
      await kadr.until(() => engine.errors.some((text) => text.includes('Na dysku nie ma już miejsca')), null, 20_000);
      await shot(kadr, '70-pelny-dysk');
      assert.equal(await saved(), 'przed', 'the old film is whole');
      assert.deepEqual(await halves(kadr.home), []);
      assert.equal(await kadr.state(() => engine.wish('leave')), false, 'Kadr knows that something is not saved');
      await fs.rm(ballast);
      for (let turn = 0; turn < 60 && !(await saved()).startsWith('po '); turn++) await wait(250);
      assert.ok((await saved()).startsWith('po '), 'what waited is written as soon as there is room');
      await kadr.until(() => !engine.errors.length, null, 15_000);
      await kadr.call('change', { selection, path: ['text'], value: 'po' });
      await settled(kadr);

      // Bringing in a recording
      await fs.copyFile(source, large);
      await grow(large, 60e6);
      await fill(ballast, 25e6);
      assert.equal(await kadr.add([large]), 0);
      const [told] = await kadr.said();
      assert.match(told, /Na dysku nie ma miejsca na plik „duże nagranie.mp4”/);
      assert.deepEqual(await Program.files(path.join(kadr.home, 'Robocze', 'Import')), []);

      // Exporting
      await fs.rm(ballast);
      await fill(ballast, 0.4e6);
      await kadr.call('export', { codec: 'h264' });
      await kadr.quiet(240_000);
      assert.match((await kadr.said()).join(), /Na dysku nie ma miejsca na ten film/);
      // Room enough at the beginning, but another program takes it meanwhile
      await fs.rm(ballast);
      await kadr.call('export', { codec: 'h264' });
      await kadr.until(() => engine.state.job?.job?.progress > 0.1, null, 120_000);
      await fill(ballast, 0);
      await kadr.quiet(240_000);
      const answers = await kadr.said();
      say(`export on a full disk: ${JSON.stringify(answers)}`);
      assert.ok(answers.some((text) => /miejsca/.test(text)));
      assert.deepEqual((await Program.files(kadr.home)).filter(([place]) => /(Exports|Kadr dom.Kadr).*\.mp4$/.test(place)), []);

      // Starting
      await kadr.close();
      await fs.rm(ballast);
      await fill(ballast, 0);
      await kadr.start();
      await kadr.quiet();
      assert.equal(await kadr.state(() => engine.state.film.titles[0]?.text), 'po');
      await fs.rm(ballast);
      await kadr.close();
    } finally { await disk.remove(); }
  },
};

/** A disk of its own with this many megabytes. -> { place, remove } or null where nobody may make one */
async function smallDisk(megabytes) {
  const run = (tool, words, input) => spawnSync(tool, words, { input, encoding: 'utf8' });
  if (process.platform === 'win32') {
    const file = path.join(os.tmpdir(), `kadr-dysk-${process.pid}.vhd`), letter = 'K';
    const made = run('diskpart', [], `create vdisk file="${file}" maximum=${megabytes + 20} type=expandable\nselect vdisk file="${file}"\nattach vdisk\ncreate partition primary\nformat fs=ntfs quick\nassign letter=${letter}\nexit\n`);
    if (!await fs.stat(`${letter}:\\`).catch(() => null)) { say(`diskpart: ${made.stdout?.slice(-400)}`); return null; }
    return { place: `${letter}:\\`, async remove() { run('diskpart', [], `select vdisk file="${file}"\ndetach vdisk\nexit\n`); await fs.rm(file, { force: true }).catch(() => {}); } };
  }
  const place = await fs.mkdtemp(path.join(os.tmpdir(), 'kadr-dysk-'));
  if (run('mount', ['-t', 'tmpfs', '-o', `size=${megabytes}m`, 'tmpfs', place]).status) return null;
  return { place, async remove() { run('umount', ['-l', place]); await fs.rmdir(place).catch(() => {}); } };
}
/** Fills the disk of a file until only so many bytes are free. */
async function fill(place, left) {
  const handle = await fs.open(place, 'w'), free = async () => { const { bavail, bsize } = await fs.statfs(path.dirname(place)); return bavail * bsize; };
  try { for (let size = 4 << 20; size >= 512;) { if (await free() - left < size) { size >>= 1; continue; } try { if (!(await handle.write(Buffer.alloc(size, 3))).bytesWritten) size >>= 1; } catch { size >>= 1; } } } finally { await handle.close().catch(() => {}); }
}

/** Kadr that is ended twice right after the start does not open the last film a third time: so it has to have worked for a while. */
const settled = async (one) => { for (let turn = 0; turn < 80; turn++) { const settings = JSON.parse(await fs.readFile(one.data('settings.json'), 'utf8').catch(() => '{}')); if (settings['app.unfinishedStarts'] === 0) break; await wait(250); } await wait(1500); };

/** Another disk with room, where a hard link cannot lead */
async function otherDisk() {
  const here = (await fs.stat(os.tmpdir())).dev;
  for (const place of process.platform === 'win32' ? ['D:\\', 'E:\\', 'C:\\'] : ['/dev/shm']) { const facts = await fs.stat(place).catch(() => null); if (facts && facts.dev !== here) { const { bavail, bsize } = await fs.statfs(place); if (bavail * bsize > 4e9) return place; } }
  return null;
}
/** Makes a film as large as it is told with an empty box at its end. */
async function grow(place, size) {
  const handle = await fs.open(place, 'r+'), { size: from } = await handle.stat(), head = Buffer.alloc(16);
  head.writeUInt32BE(1, 0); head.write('free', 4, 'latin1'); head.writeBigUInt64BE(BigInt(size - from), 8);
  await handle.write(head, 0, 16, from);
  const block = Buffer.alloc(16 << 20, 7);
  for (let at = from + 16; at < size; at += block.length) await handle.write(block, 0, Math.min(block.length, size - at), at);
  await handle.close();
}
