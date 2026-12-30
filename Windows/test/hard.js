// The faults that happen to people: the power goes, the disk is full, a recording is broken, the graphics card is gone. Each one is provoked in the program itself.
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFile, spawn, spawnSync } from 'node:child_process';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { createServer } from 'node:http';
import { promisify } from 'node:util';
import { build } from 'esbuild';
import { Speech } from '../main/speech.js';
import { Program, wait } from './program.js';

const SAMPLES = path.join(import.meta.dirname, 'samples'), sample = (name) => path.join(SAMPLES, name);
const say = (text) => console.log('       ' + text);

/**
 * @param wanted names of the parts in their order, or nothing for all of them
 * @param more switches with which this computer can draw
 * @returns whether everything has passed; a part that fails does not keep the others from running
 */
export async function hard(program, shots, wanted, more = []) {
  const failed = [], begin = Date.now();
  for (const name of wanted ?? Object.keys(parts)) {
    const work = parts[name];
    const start = Date.now(), home = await fs.mkdtemp(path.join(os.tmpdir(), `kadr-${name}-`)), programs = [];
    const tools = {
      home, shots, program,
      make: (folder = home, options = {}) => { const one = new Program(program, folder, { ...options, more: [...more, ...options.more ?? []] }); programs.push(one); return one; },
      shot: async (one, name) => { await wait(400); await one.page.screenshot({ path: path.join(shots, `${name}.png`), timeout: 20_000 }).catch(() => say(`no picture ${name}`)); },
    };
    console.log(`${((start - begin) / 1000).toFixed(0).padStart(4)} s  hard: ${name}`);
    const watch = await watched(path.join(home, 'komputer.txt'));
    try { await work(tools); say(`${name}: all right after ${((Date.now() - start) / 1000).toFixed(0)} s`); } catch (error) {
      failed.push(name);
      console.log(`  FAILED ${name}: ${error.stack}`);
      console.log('  the computer:\n' + await watch.said());
      for (const one of programs) if (one.child) console.log('  story:', await one.story());
      for (const one of programs) if (one.child?.exitCode === null && one.page) { console.log('  said:', JSON.stringify(await one.said().catch(() => null)), (one.lines ?? []).slice(-6).join('\n  ')); await tools.shot(one, `blad-${name}`); }
    }
    watch.stop();
    for (const one of programs) if (one.child && one.child.exitCode === null && one.child.signalCode === null) await one.kill().catch(() => {});
    await fs.rm(home, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 }).catch(() => {});
  }
  console.log(failed.length ? `hard: FAILED ${failed.join(', ')}` : 'hard: all right');
  return !failed.length;
}

/** Writes down every five seconds who works on this computer and how much memory is left, past everything that may be stuck. */
async function watched(file) {
  if (process.platform !== 'win32') return { stop() {}, said: async () => '' };
  const child = spawn('powershell', ['-NoProfile', '-Command', `(Get-Process -Id $PID).PriorityClass = 'High'; $old = @{}; while ($true) {
    $all = Get-Process; $o = Get-CimInstance Win32_OperatingSystem
    $top = $all | ForEach-Object { $was = $old[$_.Id]; $old[$_.Id] = $_.CPU; [pscustomobject]@{ Name = "$($_.ProcessName) $($_.Id)"; Work = $(if ($was -ne $null) { $_.CPU - $was } else { 0 }); Size = [int]($_.PrivateMemorySize64/1MB) } } | Sort-Object Work -Descending | Select-Object -First 5
    Add-Content -LiteralPath '${file}' ("$(Get-Date -Format HH:mm:ss) free $([int]($o.FreePhysicalMemory/1KB)) MB, virtual $([int]($o.FreeVirtualMemory/1KB)) MB; " + (($top | ForEach-Object { "$($_.Name): $([math]::Round($_.Work, 1)) s $($_.Size) MB" }) -join ', ')); Start-Sleep 5 }`], { stdio: 'ignore' });
  return { stop: () => child.kill(), said: async () => (await fs.readFile(file, 'utf8').catch(() => 'nothing')).trim().split(/\r?\n/).slice(-90).join('\n') };
}

/** The functions that make films, inside of the page */
let maker;
const teach = async (one) => { maker ??= (await build({ entryPoints: [path.join(import.meta.dirname, 'film.js')], bundle: true, write: false, format: 'iife', target: 'chrome140' })).outputFiles[0].text; await one.page.evaluate(maker); };
const film = async (one, place, values) => { await teach(one); await fs.writeFile(place, Buffer.from(await one.page.evaluate((values) => makeFilm(values), { width: 640, height: 360, rate: 10, ...values }), 'base64')); return place; };
const halves = async (home) => (await Program.files(home)).map(([place]) => place).filter((place) => /\.part$|\.new-|\.kadr-part$/.test(place) || /Exports.[0-9A-F-]{36}\./i.test(place));

const parts = {
  /** Kadr is ended in the middle of everything */
  async kill({ home, make }) {
    // At the very first start a thousand files of the packs are unpacked, and somebody already works.
    for (const [index, isClosed] of [false, true].entries()) {
      const first = make(path.join(home, `pierwszy ${index}`)), saved = () => first.state(() => engine.state.film.titles.map((one) => one.text));
      await first.start({ isReady: false });
      await first.until(() => globalThis.engine?.state?.film && engine.state.ui);
      await first.call('addTitle', { text: 'od razu' });
      if (isClosed) { const start = Date.now(); assert.ok(await first.close()); say(`closed right after the first start: ${Date.now() - start} ms`); } else { await wait(4000); await first.kill(); }
      const films = (await Program.files(first.data('Documents/Projects'))).filter(([place]) => place.endsWith('.json'));
      assert.equal(films.length, 1, 'the film of the first minute is on the disk');
      assert.match(await fs.readFile(films[0][0], 'utf8'), /od razu/);
      await first.start();
      if (isClosed) assert.deepEqual(await saved(), ['od razu']);
      await first.kill();
    }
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
      assert.deepEqual(await halves(kadr.data('')), []);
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
    // It begins again by itself. A film of four seconds may be ready before anybody looks.
    await kadr.until(() => engine.state.job?.job || engine.state.ui?.finished.length, null, 60_000);
    assert.match((await kadr.said()).join(), /Dokańczam eksport/);
    await kadr.quiet(240_000);
    for (let turn = 0; turn < 40 && !(await films()).length; turn++) await wait(250);
    assert.equal((await films()).length, 1);
    assert.deepEqual(await halves(kadr.data('')), []);
    await settled(kadr);
    await kadr.call('hideFinished');

    // While a film is written into a file of its own, and read out of one
    const big = path.join(home, 'duze.mp4');
    await fs.copyFile(source, big);
    await grow(big, 3000e6);
    assert.equal(await kadr.add([big]), 1);
    const before = (await kadr.state(() => engine.state.film.clips)).length;
    await settled(kadr);
    kadr.call('saveAsFile').catch(() => {});
    for (let turn = 0; turn < 400; turn++) { const half = (await Program.files(kadr.data('Documents/Exports'))).find(([place]) => place.endsWith('.kadrfilm')); if (half && half[1] > 50e6) break; await wait(20); }
    await kadr.kill();
    const packed = async () => (await Program.files(home)).filter(([place]) => /[^\\/]*\.kadrfilm$/.test(place) && !/Exports.[0-9A-F-]{36}\./i.test(place));
    assert.deepEqual((await packed()).filter(([, size]) => size < 3000e6), [], 'half a .kadrfilm has no name');
    await kadr.start();
    await kadr.quiet();
    assert.equal((await kadr.state(() => engine.state.film.clips)).length, before);
    assert.deepEqual(await halves(kadr.data('')), []);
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
    const left = (await Program.files(other.data('Documents/Media'))).filter(([place, size]) => size > 50e6 && size < 3000e6);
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
    /** [file, what it is, message or null, facts of the recording] */
    const list = [
      [sample('bez-dzwieku.mp4'), null, { hasAudio: false }], [sample('mono.mp4'), null, { hasAudio: true, width: 320, height: 180 }], [sample('pion.mov'), null, { width: 180, height: 320 }],
      [sample('dzwiek-44.mp4'), null, { hasAudio: true }], [sample('dzwiek-51.mp4'), null, { hasAudio: true }], [sample('dzwiek-96.mov'), null, { hasAudio: true }], [sample('dzwiek-ac3.mp4'), null, { hasAudio: true, width: 320 }],
      [sample('zmienne-klatki.mp4'), null, {}], [sample('h264-10bit.mp4'), null, {}], [sample('hdr-hlg.webm'), null, { colorFormat: 'hlg' }],
      [sample('uciety-koniec.mp4'), /ucięte/, {}], [sample('uciety-bez-spisu.mp4'), /ucięte: brakuje końca/, null], [sample('pusty.mp4'), /pusty/, null], [sample('tekst.mp4'), /nie da się otworzyć/, null], [sample('obrazek-jako-film.mp4'), /nie da się otworzyć/, null],
      [sample('film-jako-obrazek.jpg'), /obraz|zdjęci/i, null], [await named('IMG_0001.HEIC'), /HEIC.*JPG/s, null], [sample('prores.mov'), null, { width: 160, height: 90 }], [sample('stary-aparat.avi'), null, { hasAudio: true, width: 320 }],
      [sample('hevc.mov'), null, { hasAudio: true, width: 320 }], [sample('hevc-hdr.mov'), null, { colorFormat: 'hlg', width: 320 }],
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
        // The very first picture waits for the programs of the graphics card; without a card that is half a minute.
        if (time > (file === list[0][0] ? 90_000 : 30_000)) problems.push(`${name}: ${time} ms`);
        if (message ? !message.test(said) : said) problems.push(`${name}: said "${said}"`);
        if (now.length - before !== (facts ? 1 : 0)) problems.push(`${name}: ${now.length - before} shots`);
        else if (facts) for (const [key, value] of Object.entries(facts)) if (now.at(-1)[key] !== value) problems.push(`${name}: ${key} is ${now.at(-1)[key]}`);
      } catch (error) { problems.push(`${name}: ${error.message}`); }
    }
    // Photos lie over the film.
    for (const name of ['zdjecie.heic', 'zdjecie.tiff']) {
      const before = await kadr.state(() => engine.state.film.overlays.length);
      await kadr.add([sample(name)]);
      const [count, photo] = await kadr.state(() => { const { film } = engine.state, last = film.overlays.at(-1); return [film.overlays.length, last && film.media[last.mediaID]]; }), said = (await kadr.said()).join();
      say(`${name}: ${JSON.stringify(photo)} ${said}`);
      if (count !== before + 1 || photo.width !== 320 || photo.height !== 180 || said) problems.push(`${name}: ${count - before} photos, ${said}`);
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
    say(`colours of the same picture: SDR ${JSON.stringify(await colours('mono'))}, 10 bit ${JSON.stringify(await colours('h264-10bit'))}, HLG ${JSON.stringify(await colours('hdr-hlg'))}, HEVC ${JSON.stringify(await colours('hevc'))}, HEVC HLG ${JSON.stringify(await colours('hevc-hdr'))}, ProRes ${JSON.stringify(await colours('prores'))}`);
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
/** What the window cannot do alone: HEVC and ProRes files, a voice without its noise, subtitles in another language, and a long recording that has to be prepared */
  async formats({ make, home, shot }) {
    const kadr = make(), kept = path.join(home, 'Kadr'), tool = kadr.tool, run = async (...options) => { const { stderr } = await promisify(execFile)(tool, ['-hide_banner', '-nostdin', ...options], { maxBuffer: 1 << 26 }).catch((error) => error); return String(stderr); };
    const made = async (ending) => (await Program.files(kept)).map(([place]) => place).filter((place) => place.endsWith(ending));
    await kadr.start();
    // Speech with traffic around it
    const quiet = path.join(import.meta.dirname, 'mowa.ogg'), source = path.join(home, 'ulica.mov');
    assert.equal(await run('-y', '-i', quiet, '-t', '12', '-f', 'f32le', '-ar', '48000', '-ac', '1', '-c:a', 'pcm_f32le', path.join(home, 'mowa.f32')).then((said) => /rror/.test(said)), false);
    const voice = new Float32Array(new Uint8Array(await fs.readFile(path.join(home, 'mowa.f32'))).buffer), street = voice.slice();
    let low = 0;
    for (let index = 0, seed = 1; index < street.length; index++) { seed = seed * 16807 % 2147483647; const noise = seed / 2147483647 - 0.5; low = low * 0.97 + noise * 0.03; street[index] += low * 0.9 + noise * 0.02; }
    await fs.writeFile(path.join(home, 'ulica.f32'), new Uint8Array(street.buffer));
    const seconds = Math.floor(voice.length / 48000), side = [640, 360], frame = Buffer.alloc(side[0] * side[1] * 4), pictures = await fs.open(path.join(home, 'obraz.rgba'), 'w');
    for (let index = 0; index < seconds * 10; index++) { for (let at = 0; at < frame.length; at += 4) { const x = at / 4 % side[0], y = Math.floor(at / 4 / side[0]); frame[at] = (x + index * 4) & 255; frame[at + 1] = (y + index) & 255; frame[at + 2] = 90; frame[at + 3] = 255; } await pictures.write(frame); }
    await pictures.close();
    const recorded = await run('-y', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-video_size', side.join('x'), '-framerate', '10', '-i', path.join(home, 'obraz.rgba'), '-f', 'f32le', '-ar', '48000', '-ac', '1', '-i', path.join(home, 'ulica.f32'), '-c:v', 'prores_ks', '-pix_fmt', 'yuv422p10le', '-c:a', 'pcm_s16le', '-shortest', source);
    const before = (await fs.stat(source)).size, sum = async () => createHash('sha256').update(await fs.readFile(source)).digest('hex'), original = await sum();
    let shown = null;
    const adding = kadr.add([source]), looking = (async () => { for (let turn = 0; turn < 200 && !shown; turn++) { shown = await kadr.state(() => engine.state.job?.import?.title === 'Przygotowuję nagranie' ? engine.state.job.import : null); await wait(60); } })();
    const start = Date.now();
    assert.equal(await adding, 1, recorded);
    await looking;
    say(`ProRes of ${seconds} s and ${(before / 1e6).toFixed(0)} MB prepared in ${Date.now() - start} ms, shown as ${JSON.stringify(shown)}`);
    assert.ok(shown, 'the work was not shown');
    assert.equal(await sum(), original, 'the recording of the user has changed');
    await shot(kadr, '75-prores');

    // The noise in the pauses of the finished voice, with and without isolation
    const loudness = async (file) => {
      await run('-y', '-i', file, '-vn', '-f', 'f32le', '-ar', '48000', '-ac', '1', '-c:a', 'pcm_f32le', path.join(home, 'wynik.f32'));
      const samples = new Float32Array(new Uint8Array(await fs.readFile(path.join(home, 'wynik.f32'))).buffer), STEP = 4800, parts = [];
      for (let at = 0; at + STEP <= Math.min(voice.length, samples.length); at += STEP) { let own = 0, all = 0; for (let index = at; index < at + STEP; index++) { own += voice[index] ** 2; all += samples[index] ** 2; } parts.push([own, all]); }
      parts.sort((one, other) => one[0] - other[0]);
      const level = (list) => 10 * Math.log10(list.reduce((total, [, all]) => total + all, 0) / list.length / STEP + 1e-12), few = Math.max(3, Math.floor(parts.length / 10));
      return { pauses: level(parts.slice(0, few)), speech: level(parts.slice(-few * 3)) };
    };
    const results = {};
    const voices = async () => Object.fromEntries(await Program.files(kadr.data('Caches')));
    for (const amount of [0, 1]) {
      const known = await voices(), begin = Date.now();
      await kadr.call('voiceKindValue', { kind: 'camera', part: 'isolation', value: amount || 0.001 });
      let file, size = -1;
      for (let turn = 0; turn < 900; turn++) { await wait(200); const [place, now] = Object.entries(await voices()).find(([place]) => !known[place] && /[0-9a-f_.]+\.caf$/i.test(place) && !/part|raw|stretch/.test(place)) ?? []; if (place && now === size) { file = place; break; } size = now ?? -1; }
      assert.ok(file, 'no finished voice');
      results[amount] = await loudness(file);
      say(`isolation ${amount}: ${path.basename(file)} after ${Date.now() - begin} ms, ${JSON.stringify(results[amount])}`);
    }
    assert.ok(results[1].speech - results[1].pauses > results[0].speech - results[0].pauses + 12, 'the noise is still there');
    // Two seconds are enough for the pictures; without a graphics card every one of them takes long.
    await kadr.call('seek', { time: 2 });
    await kadr.call('trimHere', { isStart: false });
    for (const codec of ['h264', 'hevc', 'master']) {
      const known = new Set([...await made('.mp4'), ...await made('.mov')]), begin = Date.now(), before = (await kadr.memory()).renderer;
      await kadr.call('export', { codec, quality: 12 });
      await kadr.quiet(480_000);
      const grown = (await kadr.memory()).renderer - before;
      let file;
      // The finished film is carried to its folder after the work; a virus scanner may hold it for a moment.
      for (let turn = 0; turn < 100 && !file; turn++) { [file] = [...await made('.mp4'), ...await made('.mov')].filter((place) => !known.has(place)); if (!file) await wait(200); }
      assert.ok(file, `${codec}: ${await kadr.said()}`);
      const facts = await run('-i', file, '-c:v', 'rawvideo', '-c:a', 'pcm_s16le', '-f', 'null', '-'), length = /Duration: 00:00:([\d.]+)/.exec(facts)?.[1], line = (/Video: [^\n]*/.exec(facts) ?? [''])[0], heard = (/Audio: [^\n]*/.exec(facts) ?? [''])[0];
      say(`${codec}: ${Date.now() - begin} ms, ${((await fs.stat(file)).size / 1e6).toFixed(1)} MB, ${length} s, ${line.slice(0, 120)}, ${heard.slice(0, 50)}`);
      // Sixty pictures take 500 MB: none of them may stay.
      say(`${codec}: the window has taken ${grown.toFixed(0)} MB more`);
      assert.ok(grown < 350, `${codec}: the window keeps ${grown} MB`);
      assert.ok(Math.abs(length - 2) < 0.15, `${codec}: ${length} s`);
      assert.match(line, { h264: /h264/, hevc: /hevc.*bt709/, master: /prores.*yuv422p10le.*bt709/ }[codec]);
      assert.match(heard, codec === 'master' ? /pcm_s24le/ : /aac|opus/);
      assert.ok(!/rror|nvalid/.test(facts), facts.slice(-600));
      // The same moment of all three has the same colours.
      await run('-y', '-ss', '1', '-i', file, '-frames:v', '1', '-pix_fmt', 'rgba', '-f', 'rawvideo', path.join(home, `${codec}.rgba`));
    }
    // Means of 16 × 9 fields; a player rounds the edges between colours in its own way.
    const middle = (data) => { const sums = new Float64Array(576); for (let at = 0; at < data.length; at += 4) { const x = at / 4 % 1920, y = Math.floor(at / 7680), field = (Math.floor(y / 120) * 16 + Math.floor(x / 120)) * 4; for (let part = 0; part < 3; part++) sums[field + part] += data[at + part] / 14_400; } return sums; };
    const pixels = Object.fromEntries(await Promise.all(['h264', 'hevc', 'master'].map(async (codec) => [codec, middle(await fs.readFile(path.join(home, `${codec}.rgba`)))])));
    for (const codec of ['hevc', 'master']) { const far = Math.max(...pixels.h264.map((value, index) => Math.abs(value - pixels[codec][index]))); say(`${codec}: colours differ from H.264 by at most ${far.toFixed(1)}`); assert.ok(pixels.h264.some((value) => value > 40) && far < 8, `${codec}: colours are ${far} off`); }

    // An export of every kind that is stopped leaves nothing behind.
    for (const codec of ['hevc', 'master']) {
      const count = (await Program.files(kept)).length;
      await kadr.call('export', { codec, is4K: true });
      await wait(2500);
      await kadr.call('cancelJob');
      await kadr.quiet();
      assert.equal((await Program.files(kept)).length, count);
    }
    // A recording that is given up while it is being prepared
    const large = path.join(home, 'duze.mov');
    await run('-y', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-video_size', side.join('x'), '-framerate', '10', '-i', path.join(home, 'obraz.rgba'), '-vf', 'scale=3840:2160', '-c:v', 'prores_ks', '-pix_fmt', 'yuv422p10le', '-frames:v', '60', large);
    const media = (await Program.files(kadr.data('Documents/Media'))).length, stopping = kadr.add([large]);
    await kadr.until(() => engine.state.job?.import?.title === 'Przygotowuję nagranie');
    await kadr.call('cancelImport');
    await stopping;
    await kadr.quiet();
    assert.equal(await kadr.state(() => engine.state.film.clips.length), 1);
    assert.equal((await Program.files(kadr.data('Documents/Media'))).length, media, 'the unfinished copy is still there');

    // Subtitles, one of them a sentence that is longer than a line
    for (let turn = 0; turn < 3 && await kadr.state(() => engine.state.timeline.duration) < seconds - 0.5; turn++) await kadr.call('undo');
    const words = path.join(home, 'napisy.srt');
    await fs.writeFile(words, '1\n00:00:01,000 --> 00:00:04,000\nDzisiaj pokażę wam, jak zmontować film.\n\n2\n00:00:05,000 --> 00:00:08,000\nNajpierw wycinamy wszystkie pauzy i pomyłki, a kiedy zostanie już tylko to, co naprawdę ważne, dodajemy muzykę, napisy i kilka spokojnych ujęć z podróży, żeby widz mógł odpocząć.\n');
    await kadr.call('importSubtitles', { files: await kadr.pick([words]) });
    await kadr.quiet();
    for (const [language, known] of [['en', /film|movie|video/i], ['de', /Film|Video/], ['uk', /фільм|відео/i], ['es', /película|vídeo|video/i], ['fr', /film|vidéo/i], ['it', /film|video/i]]) {
      const begin = Date.now();
      await kadr.call('translate', { language });
      let file;
      for (let turn = 0; turn < 300 && !file; turn++) { [file] = await made(`.${language}.srt`); if (!file) await wait(100); }
      assert.ok(file, `${language}: ${await kadr.said()}`);
      const text = await fs.readFile(file, 'utf8');
      say(`${language} in ${Date.now() - begin} ms: ${text.replace(/\s+/g, ' ')}`);
      assert.match(text, known);
      assert.ok(text.split(' --> ').length >= 4 && !/\n\n\n/.test(text), text);
    }
    await kadr.call('hideFinished');
    await kadr.page.getByRole('button', { name: 'Eksport', exact: false }).first().click();
    await shot(kadr, '76-eksport');
    await kadr.page.keyboard.press('Escape');
    assert.deepEqual(await kadr.said(), []);
    assert.ok(await kadr.close());
    assert.deepEqual(await halves(home), []);
  },

  /** What another program gets, the check of this computer, and a commentary that was cut off */
  async others({ make, home, shot }) {
    const kadr = make(), kept = path.join(home, 'Kadr'), made = async (ending) => { for (let turn = 0; ; turn++) { const found = (await Program.files(kept)).find(([place]) => place.endsWith(ending)); if (found) return found[0]; assert.ok(turn < 240, `no ${ending}`); await wait(250); } };
    await kadr.start();
    const source = path.join(home, 'Zażółć & gęś 100% #1.mp4');
    await fs.copyFile(await film(kadr, path.join(home, 'nagranie.mp4'), { seconds: 6 }), source);
    assert.equal(await kadr.add([source]), 1);

    // A list of cuts names the recordings where they lie.
    await kadr.call('exportText', { extension: 'fcpxml' });
    const list = await fs.readFile(await made('.fcpxml'), 'utf8'), places = [...list.matchAll(/src="([^"]*)"/g)].map(([, address]) => address.replace(/&#(\d+);/g, (all, code) => String.fromCodePoint(code)));
    assert.ok(places.length >= 1, list.slice(0, 900));
    for (const address of places) { assert.match(address, process.platform === 'win32' ? /^file:\/\/\/[A-Z]:\// : /^file:\/\/\//); assert.ok((await fs.stat(fileURLToPath(address))).size > 1000, address); }
    say(`cuts for another program: ${places.at(-1)}`);

    // Another sound; the picture stays bit by bit.
    await kadr.call('hideFinished');
    let start = Date.now();
    await kadr.call('swapSound');
    await kadr.quiet();
    assert.deepEqual(await kadr.said(), []);
    const swapped = await made('.mov');
    say(`another sound for 6 s of picture in ${Date.now() - start} ms`);
    const facts = async (file) => { const bytes = await fs.readFile(file); return kadr.page.evaluate((data) => packetsOf(data), bytes.toString('base64')); };
    const [before, after] = [await facts(source), await facts(swapped)];
    assert.deepEqual(after.video, before.video, 'the same pictures at the same times');
    assert.ok(Math.abs(after.soundEnd - before.soundEnd) < 0.1 && after.codec === before.codec, JSON.stringify([after.soundEnd, before.soundEnd, after.codec]));
    assert.ok(after.level > 0.01, `the sound is silent: ${after.level}`);
    // It is a recording like any other, upright as well.
    assert.equal(await kadr.add([swapped]), 1);
    await kadr.call('undo');
    await kadr.add([sample('pion.mov')]);
    const { start: at } = await kadr.state(() => engine.state.timeline.segments.at(-1));
    await kadr.call('seek', { time: at + 0.1 });
    await kadr.call('swapSound');
    await kadr.quiet();
    const upright = await made('pion-audio.mov');
    await kadr.add([upright]);
    assert.deepEqual(await kadr.state(() => { const { width, height } = engine.state.film.media[engine.state.film.clips.at(-1).mediaID]; return [width, height]; }), [180, 320]);
    await kadr.call('undo'); await kadr.call('undo');

    // A word that was cut out comes back from the red line on the timeline.
    const words = path.join(home, 'napisy.srt'), panel = kadr.page;
    await fs.writeFile(words, '1\n00:00:01,000 --> 00:00:03,000\nraz dwa trzy cztery\n');
    await kadr.call('importSubtitles', { files: await kadr.pick([words]) });
    await kadr.until(() => engine.state.timeline.cues.length > 0);
    const id = await kadr.state(() => Object.values(engine.state.film.media).find((one) => one.transcript?.length).transcript[1].id);
    await kadr.call('cutWords', { ids: [id], isCut: true });
    await kadr.until(() => engine.state.timeline.segments.length === 2);
    await kadr.quiet();
    await kadr.call('seek', { time: 2 });
    await wait(500);
    const [left, row] = await kadr.state(() => { const { timeline, ui } = engine.state, box = document.querySelector('.timeline canvas').getBoundingClientRect(), name = [...document.querySelectorAll('.lane')].find((one) => /Film/.test(one.textContent)).getBoundingClientRect(); return [box.left + 118 + (box.width - 118) / 2 + (timeline.segments[1].start - engine.time) * ui.zoom, name.top + name.height / 2]; });
    await panel.mouse.click(left, row);
    await panel.getByRole('button', { name: 'Posłuchaj' }).waitFor({ timeout: 5000 });
    await shot(kadr, 'wyciety-kawalek');
    say(`at the red line: ${await panel.locator('.seam h3').innerText()}`);
    await panel.locator('.seam').getByRole('button', { name: 'Przywróć' }).click();
    await kadr.until(() => engine.state.timeline.segments.length === 1);

    // Graphics by the style of their drawing
    const styles = panel.getByLabel('Styl rysunku'), known = await kadr.state(() => new Set(engine.state.library.packs.flatMap((pack) => pack.graphics.map((one) => one.look).filter(Boolean))).size);
    for (const shelf of ['Na co dzień', 'Obrazki']) {
      await panel.getByRole('tab', { name: shelf }).click();
      await wait(500);
      if (!await styles.count()) { say(`${shelf}: one style of drawing`); continue; }
      const names = await styles.locator('option').allTextContents(), look = names[1][0].toLowerCase() + names[1].slice(1), titles = () => panel.locator('.page .tile small').allTextContents(), before = (await titles()).length;
      await styles.selectOption({ index: 1 });
      await wait(500);
      const drawn = await kadr.state((look) => engine.state.library.packs.flatMap((pack) => pack.graphics.filter((one) => one.look === look).map((one) => one.name)), look), now = await titles();
      say(`${shelf}: ${names.slice(1).join(', ')}; ${before} tiles, ${now.length} of them "${names[1]}"`);
      assert.ok(now.length && now.some((name) => drawn.includes(name)));
      await shot(kadr, `styl-rysunku-${shelf === 'Obrazki' ? 2 : 1}`);
      await styles.selectOption({ index: 0 });
    }
    assert.ok(known > 0);

    // The check of this computer
    await panel.getByRole('button', { name: /^Pomoc/ }).click();
    await panel.getByText('Zgłoś problem').click();
    start = Date.now();
    await panel.getByRole('button', { name: 'Sprawdź ten komputer i zapisz plik' }).click();
    await kadr.until(() => engine.state.desk.scan.isRunning);
    await kadr.until(() => !engine.state.desk.scan.isRunning, null, 400_000);
    const { results } = await kadr.state(() => engine.state.desk.scan);
    for (const { title, state, detail } of results) say(`${state} ${title}: ${detail}`);
    await panel.getByText('Karta graficzna', { exact: true }).scrollIntoViewIfNeeded();
    await shot(kadr, 'sprawdzenie');
    assert.ok(results.length >= 10);
    assert.deepEqual(results.filter((one) => one.state === 'failed' && !/HEVC/.test(one.title)), []);
    const report = await fs.readFile(await made('.txt'), 'utf8');
    assert.match(report, /Eksport 1080p/);
    assert.ok(!/gęś|nagranie\.mp4/.test(report), 'names stay out of the report');
    say(`the check took ${((Date.now() - start) / 1000).toFixed(0)} s`);
    assert.deepEqual(await halves(home), []);
    await panel.keyboard.press('Escape');

    // The power goes while somebody speaks.
    await kadr.call('record');
    await kadr.until(() => engine.state.player.isRecording, null, 20_000);
    await wait(5000);
    await kadr.kill();
    await kadr.start();
    const saved = await made('.wav');
    const spoken = ((await fs.stat(saved)).size - 44) / 96_000;
    say(`a commentary of 5 s was cut off, ${spoken.toFixed(1)} s are saved in ${path.basename(saved)}`);
    assert.ok(spoken > 2.5);
    assert.match((await kadr.said()).join(), /lektora/);
  },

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
    // The whole window is gone.
    await settled(kadr);
    const clips = await kadr.state(() => engine.state.film.clips.length);
    await kadr.state(() => { window.isOld = true; });
    const last = await kadr.page.context().newCDPSession(kadr.page);
    last.send('Page.crash').catch(() => {});
    await kadr.again();
    assert.deepEqual(await kadr.state(() => [engine.state.film.clips.length, engine.state.film.titles.at(-1).text]), [clips, 'zostaje']);
    await kadr.until(() => engine.errors.some((text) => /otworzyło się od nowa/.test(text)), null, 20_000);
    say(`the window was gone: ${(await kadr.said()).join(' ')} (${(await kadr.story()).trim()})`);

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
    await kadr.until(() => engine.state.job?.job || engine.state.ui?.finished.length, null, 20_000);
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

  /** While a film is exported, other programs need their turn, above all on a computer without a graphics card. */
  async share({ make, home }) {
    const kadr = make();
    await kadr.start();
    assert.equal(await kadr.add([await film(kadr, path.join(home, 'nagranie.mp4'), { seconds: 120 })]), 1);
    await settled(kadr);
    // Another program that wants one processor for five seconds: how much of it does it get, and how long does it stand still?
    const other = async () => {
      const work = `let worst = 0, last = performance.now(); const end = last + 5000; while (last < end) { const now = performance.now(); worst = Math.max(worst, now - last); last = now; } console.log(JSON.stringify({ part: process.cpuUsage().user / 5e6, worst: Math.round(worst) }))`;
      const start = Date.now(), child = spawn(process.execPath, ['-e', work], { stdio: ['ignore', 'pipe', 'ignore'] });
      let text = '';
      child.stdout.on('data', (piece) => { text += piece; });
      const isOver = await Promise.race([new Promise((done) => child.on('close', () => done(true))), wait(60_000).then(() => false)]);
      if (!isOver) child.kill();
      return { ...isOver ? JSON.parse(text) : { part: 0, worst: 60_000 }, whole: Date.now() - start };
    };
    say(`alone: ${JSON.stringify(await other())}`);
    await kadr.call('export', { codec: 'h264' });
    await kadr.until(() => engine.state.job?.job?.progress > 0.081, null, 120_000);
    const part = () => kadr.state(() => engine.state.job?.job?.progress ?? null), pace = async (work) => { const from = [Date.now(), await part()], result = await work(); return { ...result, speed: +((await part() - from[1]) / 0.92 * 120 / ((Date.now() - from[0]) / 1000)).toFixed(3) }; };
    const during = await pace(other);
    say(`during an export: ${JSON.stringify(during)}`);
    if (process.platform === 'win32') {
      const shell = (command) => new Promise((done) => { const child = spawn('powershell', ['-NoProfile', '-Command', `(Get-Process -Id $PID).PriorityClass = 'RealTime'; ${command}`], { stdio: ['ignore', 'pipe', 'pipe'] }); let text = ''; child.stdout.on('data', (piece) => { text += piece; }); child.stderr.on('data', (piece) => { text += piece; }); child.on('close', () => done(text.trim().replace(/\s+/g, ' '))); });
      const { processInfo } = await (await kadr.browser.newBrowserCDPSession()).send('SystemInfo.getProcessInfo'), { id } = processInfo.find((one) => one.type === 'GPU');
      say(await shell(`Get-Process Kadr | ForEach-Object { "$($_.Id) $($_.PriorityClass);" }; (Get-Process -Id ${id}).Threads | Sort-Object TotalProcessorTime -Descending | Select-Object -First 10 | ForEach-Object { "$($_.BasePriority)/$($_.CurrentPriority) $([int]$_.TotalProcessorTime.TotalSeconds) s;" }`));
    }
    assert.ok(during.part > 0.25 && during.worst < 3000, 'another program stands still');
    await kadr.call('cancelJob');
    await kadr.until(() => !engine.state.job?.job, null, 30_000);
    if (process.platform === 'win32') { await wait(1000); const levels = spawnSync('powershell', ['-NoProfile', '-Command', 'Get-Process Kadr | ForEach-Object { $_.PriorityClass }'], { encoding: 'utf8' }).stdout.trim().split(/\s+/); say(`afterwards: ${levels.join(', ')}`); assert.ok(!levels.includes('Idle'), 'it comes forward again'); }
    await kadr.close();
  },

  /** An hour with 300 cuts, 9,000 words and 100 graphics; KADR_MINUTES says how long it is played and searched through */
  async long({ make, home, shot }) {
    const kadr = make(), MINUTES = Number(process.env.KADR_MINUTES) || 10, SHOTS = 300, WORDS = 9000;
    await kadr.start();
    const empty = await kadr.memory();
    // A shot of twelve seconds out of every place of a recording of ten minutes
    const file = await film(kadr, path.join(home, 'dlugie.mp4'), { seconds: 600, rate: 10 });
    assert.equal(await kadr.add([file]), 1);
    const pack = await kadr.state(() => { const one = engine.state.library.packs.find((pack) => pack.graphics.length > 12); return { id: one.id, graphics: one.graphics.slice(0, 12).map(({ id }) => id) }; });
    for (const graphic of pack.graphics) await kadr.call('addGraphic', { pack: pack.id, graphic });
    await kadr.quiet();
    await settled(kadr);
    const id = await kadr.state(() => engine.state.film.id), project = kadr.data('Documents/Projects', `${id}.json`);
    await kadr.close();
    const large = JSON.parse(await fs.readFile(project, 'utf8')), [clip] = large.clips, media = large.media[1], figures = large.overlays;
    large.clips = Array.from({ length: SHOTS }, (_, index) => ({ ...clip, id: randomUUID().toUpperCase(), sourceStart: index * 37 % 588, sourceEnd: index * 37 % 588 + 12, transition: index % 10 ? { kind: 'cut', duration: 0.5 } : { kind: 'filmDissolve', duration: 0.5 } }));
    const count = WORDS / SHOTS * 50 - 10, words = ['spokojny', 'dzień', 'nad', 'wodą', 'zaczyna', 'się', 'od', 'światła'];
    media.transcript = Array.from({ length: count }, (_, index) => ({ id: randomUUID().toUpperCase(), text: words[index % words.length], start: index * 0.4, end: index * 0.4 + 0.3, isCut: false, isEmphasized: false }));
    large.overlays = Array.from({ length: 100 }, (_, index) => ({ ...figures[index % figures.length], id: randomUUID().toUpperCase(), start: 5 + index * 35 }));
    await fs.writeFile(project, JSON.stringify(large));
    for (const place of await Program.files(kadr.home)) if (/Undo/.test(place[0])) await fs.rm(place[0], { force: true });

    await kadr.start({ isReady: false });
    await kadr.until(() => engine.state.film?.clips.length === 300 && engine.state.player?.hasFilm, null, 120_000);
    await kadr.quiet();
    const facts = await kadr.state(() => ({ duration: engine.state.player.duration, words: engine.state.timeline.bars.filter((bar) => bar.selection.kind === 'captions').length }));
    say(`${(facts.duration / 60).toFixed(0)} min, ${SHOTS} shots, ${large.overlays.length} graphics: open ${((Date.now() - kadr.born) / 1000).toFixed(1)} s after the start of the program`);
    assert.ok(facts.duration > 3400);

    /** Until the change stands in the window and the picture is new */
    const time = async (work, isDone) => { const start = Date.now(); await work(); await kadr.until(isDone.work, isDone.value, 15_000); await kadr.state(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)))); return Date.now() - start; };
    const cuts = [];
    for (let index = 0; index < 8; index++) {
      await kadr.call('seek', { time: 199 + index * 396 });
      await wait(300);
      const { length } = await kadr.state(() => engine.state.film.clips);
      say(`cut ${index + 1}: ${text(await kadr.memory())}`);
      cuts.push(await time(() => kadr.call('split'), { work: (length) => engine.state.film.clips.length === length + 1, value: length }));
    }
    const undo = await time(() => kadr.call('undo'), { work: () => engine.state.film.clips.length === 307 });
    say(`a cut is seen after ${cuts.sort((a, b) => a - b).join(', ')} ms, undoing it after ${undo} ms`);
    const seeks = [];
    for (let index = 0; index < 20; index++) seeks.push(await kadr.state(async (time) => { const start = performance.now(); engine.call('seek', { time }); for (;;) { const { shown } = await engine.wish('facts'); if (Math.abs((shown ?? -9) - time) < 0.02) return Math.round(performance.now() - start); await new Promise((done) => setTimeout(done, 10)); if (performance.now() - start > 20_000) return 20_000; } }, (index * 977) % 3500 + 0.5));
    seeks.sort((a, b) => a - b);
    say(`a jump to another place: in the middle ${seeks[10]} ms, at most ${seeks.at(-1)} ms`);
    await shot(kadr, '74-godzina');

    // Playing and searching
    const memory = [[0, await kadr.memory()]], begin = Date.now();
    say(`memory with an empty film ${text(empty)}, with the hour ${text(memory[0][1])}`);
    for (let turn = 0; Date.now() - begin < MINUTES * 60_000; turn++) {
      await kadr.call('seek', { time: (turn * 611) % 3400 });
      await kadr.call('toggle');
      await wait(12_000);
      await kadr.call('pause');
      for (let step = 0; step < 40; step++) { await kadr.call('seek', { time: ((turn * 311) % 3300) + step * 1.7 }); await wait(60); }
      const minutes = (Date.now() - begin) / 60_000;
      if (minutes - memory.at(-1)[0] > Math.max(0.5, MINUTES / 10)) memory.push([minutes, await kadr.memory()]);
    }
    for (const [minutes, now] of memory) say(`${minutes.toFixed(1).padStart(5)} min: ${text(now)}`);
    assert.deepEqual(await kadr.said(), []);
    // The first part fills the caches, so what counts is the way from the middle to the end.
    const half = memory.slice(Math.floor(memory.length / 2)), all = (one) => Object.values(one).reduce((sum, value) => sum + value, 0), growth = all(half.at(-1)[1]) - all(half[0][1]);
    say(`from the middle to the end: ${growth.toFixed(0)} MB`);
    assert.ok(growth < 250, `the memory grows by ${growth} MB`);

    // The export of the hour, for a part of the time: how fast it goes, and whether it grows
    await kadr.call('export', { codec: 'h264' });
    await kadr.until(() => engine.state.job?.job?.progress > 0.0002, null, 240_000);
    const steps = [], born = Date.now(), wanted = Math.max(1, MINUTES * 0.4) * 60_000;
    while (Date.now() - born < wanted) { steps.push([Date.now() - born, await kadr.state(() => engine.state.job?.job?.progress ?? null), await kadr.memory()]); await wait(wanted / 12); }
    say(`steps of the export: ${steps.map(([time, part, now]) => `${(time / 1000).toFixed(0)} s ${part === null ? 'none' : (part * 100).toFixed(2) + '%'} ${all(now).toFixed(0)} MB`).join(', ')}`);
    if (process.platform === 'win32') say(`priority of the processes: ${spawnSync('powershell', ['-NoProfile', '-Command', 'Get-Process Kadr | ForEach-Object { "$($_.PriorityClass) $([int]$_.CPU) s" }'], { encoding: 'utf8', timeout: 60_000 }).stdout.trim().split(/\r?\n/).join(', ')}`);
    const known = steps.filter(([, part]) => part !== null), [from, to] = [known[Math.floor(known.length / 3)], known.at(-1)], speed = (to[1] - from[1]) * facts.duration / ((to[0] - from[0]) / 1000);
    say(`export of the hour: ${speed.toFixed(2)} × the time of the film, after ${(to[1] * facts.duration).toFixed(0)} s of it ${(all(to[2]) - all(from[2])).toFixed(0)} MB more`);
    assert.ok(speed > 0 && all(to[2]) - all(from[2]) < 250, 'the export grows');
    await kadr.call('cancelJob');
    await kadr.until(() => !engine.state.job?.job, null, 30_000);
    assert.deepEqual((await Program.files(path.join(home, 'Kadr'))).filter(([place]) => place.endsWith('.mp4')), []);
    await kadr.close();
  },

  /** A film in one file as an iPad writes it, and the way back */
  async travel({ make, home }) {
    const kadr = make(), MAGIC = Buffer.from('KADRFILM1\n');
    await kadr.start();
    assert.equal(await kadr.add([sample('mono.mp4')]), 1);
    await kadr.call('addTitle', { text: 'Zażółć gęślą jaźń 🎬' });
    await settled(kadr);
    const id = await kadr.state(() => engine.state.film.id), plain = JSON.parse(await fs.readFile(kadr.data('Documents/Projects', `${id}.json`), 'utf8')), [clip] = plain.clips, item = plain.media[1];
    // iPadOS may give letters with their marks apart, signs that Windows does not have in names, and names that differ only in the size of a letter.
    const names = ['Żółw nad wodą.mov'.normalize('NFD'), 'Nagranie 12:30?.mov', 'IMG_0001.MOV', 'img_0001.mov', 'rodzina 👨‍👩‍👧 *.mov', 'CON.mov', 'koniec. .mov', `${'długa nazwa '.repeat(9)}.mov`, 'olbrzym.mov'];
    const contents = await fs.readFile(sample('mono.mp4')), huge = Number(process.env.KADR_HUGE) || (process.platform === 'win32' ? 2.3e9 : 4.2e9), ids = names.map(() => randomUUID().toUpperCase());
    // Every one is a little longer, so that none can be taken for another.
    const sizes = names.map((_, index) => index === names.length - 1 ? huge : contents.length + 8 * (index + 1));
    const film = { ...plain, name: 'Film: z iPada / próba', aNewerField: { of: 'the iPad' }, clips: ids.map((mediaID) => ({ ...clip, id: randomUUID().toUpperCase(), mediaID })), media: ids.flatMap((id, index) => [id, { ...item, id, fileName: names[index], title: names[index].replace(/\.mov$/i, '') }]) };
    const head = Buffer.from(JSON.stringify({ film, files: names.map((name, index) => ({ folder: 'Media', name, size: sizes[index] })) })), length = Buffer.alloc(8), file = path.join(home, 'z iPada.kadrfilm');
    length.writeBigUInt64LE(BigInt(head.length));
    const handle = await fs.open(file, 'w');
    let at = 0;
    for (const part of [MAGIC, length, head]) { await handle.write(part, 0, part.length, at); at += part.length; }
    for (const size of sizes) { const box = Buffer.alloc(16); box.writeUInt32BE((size - contents.length) % 2 ** 32, 0); box.write('free', 4, 'latin1'); await handle.write(contents, 0, contents.length, at); await handle.write(box, 0, 8, at + contents.length); at += size; }
    await handle.truncate(at);
    await handle.close();

    const start = Date.now();
    await kadr.call('open', { files: await kadr.pick([file]) });
    for (let last = '', turn = 0; turn < 600 && await kadr.state((id) => engine.state.film.id === id, id); turn++) {
      const now = JSON.stringify([await kadr.state(() => [engine.state.job, engine.errors, engine.state.ui.message]), await Program.files(kadr.data('Documents/Media')).then((all) => all.length)]);
      if (process.env.KADR_LOUD && now !== last) say(`${((Date.now() - start) / 1000).toFixed(1)} ${last = now}`);
      await wait(500);
    }
    await kadr.quiet(300_000);
    say(`a film of ${(at / 1e9).toFixed(1)} GB opened in ${((Date.now() - start) / 1000).toFixed(0)} s, said ${JSON.stringify(await kadr.said())}`);
    const opened = await kadr.state(() => ({ name: engine.state.film.name, titles: engine.state.film.titles.map((one) => one.text), media: Object.fromEntries(Object.values(engine.state.film.media).map((one) => [one.id, one])), clips: engine.state.film.clips.map((one) => one.mediaID) }));
    assert.equal(opened.name, film.name);
    assert.deepEqual(opened.titles, ['Zażółć gęślą jaźń 🎬']);
    assert.deepEqual(opened.clips, ids);
    assert.deepEqual(Object.values(opened.media).filter((one) => one.isMissing).map((one) => one.fileName), []);
    assert.equal(new Set(Object.values(opened.media).map((one) => one.fileName.toLowerCase())).size, names.length, 'no file has taken the place of another');
    for (const [index, id] of ids.entries()) {
      const { size } = await kadr.state(async (name) => ({ size: Number((await fetch(`/files?path=${encodeURIComponent(`/data/Documents/Media/${name}`)}`, { method: 'HEAD' })).headers.get('content-length')) }), opened.media[id].fileName);
      assert.equal(size, sizes[index], names[index]);
      await kadr.call('seek', { time: index * 2 + 1 });
      const light = await kadr.state(async () => { const { data } = await engine.wish('pixels', { width: 64, height: 36 }); return data.reduce((sum, value) => sum + value, 0) / data.length; });
      assert.ok(light > 60, `${names[index]} is seen: ${light}`);
    }
    // Good news may still stand there.
    assert.deepEqual((await kadr.said()).filter((text) => !text.endsWith(' jest otwarty.')), []);
    // The same names again find the files that are here already.
    const before = (await Program.files(kadr.data('Documents/Media'))).length;
    await fs.rm(file);

    await kadr.call('saveAsFile');
    await kadr.quiet(300_000);
    let written;
    for (let turn = 0; turn < 240 && !written; turn++) { written = (await Program.files(path.join(home, 'Kadr'))).find(([place]) => place.endsWith('.kadrfilm')); await wait(250); }
    const back = await fs.open(written[0], 'r'), first = Buffer.alloc(18);
    await back.read(first, 0, 18, 0);
    assert.deepEqual(first.subarray(0, 10), MAGIC);
    const text = Buffer.alloc(Number(first.readBigUInt64LE(10)));
    await back.read(text, 0, text.length, 18);
    await back.close();
    const written_ = JSON.parse(text), total = written_.files.reduce((sum, one) => sum + one.size, 18 + text.length);
    assert.equal(written[1], total, 'as long as its list says');
    assert.deepEqual(written_.files.map((one) => one.size).sort((a, b) => a - b), [...sizes].sort((a, b) => a - b));
    // What an iPad looks for: the names of the list are the names of the film, with a slash nowhere.
    assert.deepEqual(new Set(written_.files.map((one) => one.name)), new Set(written_.film.media.filter((_, index) => index % 2).map((one) => one.fileName)));
    say(`${path.basename(written[0])}: ${written_.files.map((one) => one.name).join(' | ')}`);
    assert.ok(before >= names.length);
    await kadr.close();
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
      for (const isTime of [(state) => state.part > 0.3, (state) => state.part > 0.7, (state) => state.step === 'check', (state) => state.step === 'unpack']) {
        const before = await run(isTime);
        // A quick computer has unpacked it before it could be stopped: then it has to be whole.
        if (await isReady()) { assert.equal(before.step === 'unpack' || before.isReady, true); for (const file of files) assert.deepEqual(await fs.readFile(path.join(folder, name, file)), await fs.readFile(path.join(home, name, file))); }
      }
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
      // Most of it at once, so that the rest is gone in a moment
      await fill(ballast, 14e6);
      const rest = path.join(disk.place, 'reszta');
      await kadr.call('export', { codec: 'h264' });
      await kadr.until(() => engine.state.job?.job?.progress > 0.02, null, 120_000);
      await fill(rest, 0);
      await kadr.quiet(240_000);
      const answers = await kadr.said();
      say(`export on a full disk: ${JSON.stringify(answers)}`);
      assert.ok(answers.some((text) => /miejsca/.test(text)));
      assert.deepEqual((await Program.files(kadr.home)).filter(([place]) => /(Exports|Kadr dom.Kadr).*\.mp4$/.test(place)), []);

      // Starting
      await kadr.close();
      await fs.rm(rest);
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

const text = (memory) => Object.entries(memory).map(([name, size]) => `${name} ${size.toFixed(0)} MB`).join(', ');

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
