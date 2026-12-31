// One film from the first recording to the finished file, the same steps in Chromium (window.test.js) and in the installed program (program.test.js)
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import { build } from 'esbuild';
import { desk, large, rest } from './desk.js';
import { layout } from './layout.js';
import { making } from './making.js';
import { seeing } from './seeing.js';

const WAIT = Number(process.env.KADR_WAIT) || 120_000;
const WORDS = '1\n00:00:00,100 --> 00:00:00,500\nZażółć gęślą\n\n2\n00:00:00,500 --> 00:00:00,900\njaźń w spokojnym kadrze.\n';

/**
 * @param page the window
 * @param tools { pick(paths, click) → chooses files in the dialog that the click opens or drops them on the window, choose(paths, click) → always the dialog, kept: folder with finished files, shots: folder for pictures, step(name) }
 */
export async function scenario(page, { pick, choose = pick, kept, shots, shoot = (file) => page.screenshot({ path: file }), step = (name) => console.log('· ' + name), only }) {
  const call = (name, values = {}) => page.evaluate(([name, values]) => engine.wish('call', { name, values }), [name, values]);
  const state = (work, value) => page.evaluate(work, value);
  const until = (work, value, timeout = WAIT) => page.waitForFunction(work, value, { timeout });
  const button = (name) => page.getByRole('button', { name, exact: true });
  const shot = async (name) => { await page.waitForTimeout(500); await shoot(path.join(shots, `${name}.png`)); };
  const quiet = async (timeout = WAIT) => { await page.waitForTimeout(250); await until(() => !engine.state.job?.job && !engine.state.job?.import && !engine.state.player?.isBuilding, null, timeout); await page.waitForTimeout(250); };
  const fine = async () => assert.deepEqual(await state(() => engine.errors), []);
  /** Colours at places given as parts of the picture */
  const pixels = (places) => page.evaluate(async (places) => { const { width, height, data } = await engine.wish('pixels', { width: 320, height: 180 }); return places.map(([x, y]) => { const at = (Math.floor(y * height) * width + Math.floor(x * width)) * 4; return [data[at], data[at + 1], data[at + 2]]; }); }, places);
  const near = (found, wanted, reach) => found.every((value, index) => Math.abs(value - wanted[index]) <= reach);
  const bar = (kind) => state((kind) => engine.state.timeline.bars.find((one) => one.selection.kind === kind), kind);

  await step('start');
  await until(() => window.engine?.isReady && engine.state.library?.packs.length >= 11 && engine.state.sounds?.length > 200);
  await fine();
  assert.equal(await state(() => engine.state.film.clips.length), 0);
  await shot('01-pusty');

  const work = await fs.mkdtemp(path.join(shots, 'pliki-')), recording = path.join(work, 'cztery pola.mp4');
  const maker = await build({ entryPoints: [path.join(import.meta.dirname, 'film.js')], bundle: true, write: false, format: 'iife', target: 'chrome140' });
  await page.evaluate(maker.outputFiles[0].text);
  const tools = { call, state, until, button, shot, quiet, fine, step, pick, work, kept, near, pixels, isShort: only === 'short' };
  if (only === 'layout') return layout(page, { ...tools, canStart: true });
  if (only === 'desk') return desk(page, { ...tools, pick: choose });
  if (only === 'large') return large(page, { ...tools, pick: choose });
  if (only === 'rest') return rest(page, { ...tools, pick: choose });
  if (only === 'seeing' || only === 'follow' || only === 'photo') return seeing(page, { ...tools, pick: choose, only });
  if (only) return making(page, { ...tools, pick: choose });
  await step('add a film');
  await fs.writeFile(recording, Buffer.from(await page.evaluate(() => makeFilm()), 'base64'));
  await pick([recording], () => button('Dodaj nagrania').click());
  await until(() => engine.state.film.clips.length === 1);
  await quiet();
  await fine();
  assert.equal(await state(() => engine.state.film.aspect), 'youtube');
  // Without a look the colours of the recording stay what they are.
  await call('change', { path: ['lookIntensity'], value: 0 });
  await quiet();
  await call('seek', { time: 0 });
  await quiet();
  const corners = [[0.15, 0.15], [0.85, 0.15], [0.15, 0.85], [0.85, 0.85]], colors = [[192, 48, 48], [48, 160, 64], [48, 80, 192], [192, 176, 64]];
  const plain = await pixels(corners);
  plain.forEach((color, index) => assert.ok(near(color, colors[index], 9), `corner ${index}: ${color} instead of ${colors[index]}`));

  await step('cut, undo, redo with the keyboard');
  await call('seek', { time: 1 });
  await page.locator('.timeline canvas').focus();
  await page.keyboard.press('w');
  await until(() => Math.abs(engine.state.timeline.duration - 1) < 0.05);
  await page.keyboard.press('Control+z');
  await until(() => engine.state.timeline.duration > 2);
  await page.keyboard.press('Control+y');
  await until(() => Math.abs(engine.state.timeline.duration - 1) < 0.05);
  await call('seek', { time: 0.5 });
  await page.keyboard.press('s');
  await until(() => engine.state.film.clips.length === 2);
  await page.keyboard.press('Escape');

  await step('title');
  await call('seek', { time: 0 });
  await page.getByRole('toolbar').getByRole('button', { name: 'Tytuł' }).click();
  await page.getByRole('textbox', { name: 'Tekst tytułu' }).fill('Rozdział pierwszy');
  await until(() => engine.state.film.titles[0]?.text === 'Rozdział pierwszy');
  await call('change', { selection: (await bar('title')).selection, path: ['start'], value: 0 });
  await call('change', { selection: (await bar('title')).selection, path: ['duration'], value: 1 });
  await quiet();
  await call('seek', { time: 0.6 });
  await page.waitForTimeout(700);
  const before = await state(() => engine.state.canvas.elements.find((one) => one.selection.kind === 'title'));
  assert.ok(before, 'the title can be taken hold of');
  const box = await page.locator('.hands').boundingBox(), at = ([x, y]) => [box.x + x * box.width, box.y + y * box.height];
  await page.mouse.move(...at(before.center));
  await page.mouse.down();
  await page.mouse.move(...at([before.center[0] + 0.1, before.center[1] + 0.1]), { steps: 4 });
  await page.mouse.move(...at([before.center[0] + 0.1, before.center[1] + 0.2]), { steps: 4 });
  await page.waitForTimeout(400);
  await page.mouse.up();
  await until((y) => engine.state.canvas.elements.find((one) => one.selection.kind === 'title')?.center[1] > y + 0.15, before.center[1]);
  const written = await page.evaluate(async () => { const { data } = await engine.wish('pixels', { width: 640, height: 360 }); let count = 0; for (let index = 0; index < data.length; index += 4) if (Math.min(data[index], data[index + 1], data[index + 2]) > 225) count++; return count; });
  assert.ok(written > 300, `white letters in the picture: ${written}`);
  await shot('02-tytul');

  await step('trim on the timeline with the mouse');
  await page.keyboard.press('Escape');
  await call('select', { selection: (await bar('title')).selection });
  await page.waitForTimeout(400);
  const line = await page.locator('.timeline canvas').boundingBox(), title = await bar('title'), now = await state(() => ({ time: engine.time, zoom: engine.state.ui.zoom })), middle = line.x + 118 + (line.width - 118) / 2, edge = middle + (title.end - now.time) * now.zoom + 6;
  const lane = await page.locator('.lane').first().boundingBox();
  await page.mouse.move(edge, lane.y + lane.height / 2);
  await page.mouse.down();
  await page.mouse.move(edge - 0.1 * now.zoom, lane.y + lane.height / 2, { steps: 5 });
  await page.waitForTimeout(500);
  await page.mouse.move(edge - 0.3 * now.zoom, lane.y + lane.height / 2, { steps: 5 });
  await page.waitForTimeout(500);
  await page.mouse.up();
  await until((end) => engine.state.timeline.bars.find((one) => one.selection.kind === 'title').end < end - 0.15, title.end);

  await step('graphic, effect of the library and sound');
  await button('Grafika').click();
  await page.locator('.browser .tile .ground:not(.dark)').first().click();
  await until(() => engine.state.film.overlays.length === 1);
  await call('change', { selection: (await bar('overlay')).selection, path: ['start'], value: 0 });
  await call('change', { selection: (await bar('overlay')).selection, path: ['duration'], value: 1 });
  await page.getByRole('toolbar').getByRole('button', { name: 'Dźwięk' }).click();
  await page.locator('.sound').first().waitFor();
  await shot('03-dzwieki');
  await page.getByRole('button', { name: /^Dodaj do filmu:/ }).first().click();
  await until(() => engine.state.film.audioClips.some((one) => one.lane === 'music'));
  await quiet();
  await fine();

  await step('look and transition');
  await call('select', { selection: null });
  await page.getByRole('tab', { name: 'Filtry' }).click();
  const tiles = page.locator('.browser .tile canvas');
  await tiles.first().waitFor({ timeout: 60_000 });
  await call('change', { path: ['lookIntensity'], value: 1 });
  await page.locator('.browser .tile').filter({ hasText: /noir|czarno/i }).first().click();
  await quiet();
  await page.waitForTimeout(500);
  const grey = await pixels([[0.04, 0.04]]);
  assert.ok(Math.max(...grey[0]) - Math.min(...grey[0]) < 40 || !near(grey[0], plain[0], 12), `the look changes the picture: ${grey[0]}`);
  await shot('04-filtry');
  await call('change', { path: ['lookIntensity'], value: 0 });
  await call('change', { selection: { kind: 'clip', id: await state(() => engine.state.film.clips[1].id) }, path: ['transition'], value: { kind: 'filmDissolve', duration: 0.2 } });
  await quiet();

  await step('captions from a file');
  const words = path.join(work, 'napisy.srt');
  await fs.writeFile(words, WORDS);
  await page.getByRole('navigation').getByRole('button', { name: 'Tekst', exact: true }).click();
  await pick([words], () => button('Plik SRT lub VTT').click());
  await until(() => engine.state.timeline.cues.length > 0);
  await quiet();
  await shot('05-napisy');

  await step('play');
  await call('seek', { time: 0 });
  await page.locator('.timeline canvas').focus();
  await page.keyboard.press('Space');
  await until(() => engine.time > 0.2, null, 30_000);
  await until(() => !engine.state.player.isPlaying, null, 60_000);
  await fine();

  await step('export');
  const listed = async () => (await fs.readdir(kept).catch(() => [])).sort(), old = new Set(await listed());
  const duration = await state(() => engine.state.timeline.duration);
  await button('Eksport').click();
  await shot('06-eksport');
  await button('Eksportuj film').click();
  await until(() => engine.state.job?.job, null, 10_000);
  await quiet(900_000);
  await fine();
  assert.equal(await state(() => engine.state.ui.message ?? null), null);
  // The copy for the person follows a moment after the end of the work.
  const kind = async (extension) => {
    for (let turn = 0; turn < 60; turn++) {
      const name = (await listed()).find((one) => one.endsWith(extension) && !old.has(one));
      if (name && (await fs.stat(path.join(kept, name))).size) return name;
      await page.waitForTimeout(250);
    }
    assert.fail(`no ${extension} in the folder`);
  };
  const film = await kind('.mp4');
  await shot('07-gotowy');
  await button('Eksport').click();
  await button('Napisy .srt').click();
  await quiet();
  const text = await kind('.srt');
  assert.match(await fs.readFile(path.join(kept, text), 'utf8'), /Zażółć gęślą[\s\S]*jaźń/);

  await step('read the film back');
  await call('seek', { time: 0.75 });
  await page.waitForTimeout(600);
  const places = [[0.1, 0.1], [0.9, 0.1], [0.1, 0.92], [0.9, 0.92]], made = await pixels(places);
  await call('newProject');
  await until(() => engine.state.film.clips.length === 0);
  await pick([path.join(kept, film)], () => button('Dodaj nagrania').click());
  await until(() => engine.state.film.clips.length === 1);
  await quiet();
  const media = await state(() => Object.values(engine.state.film.media).find((one) => one.kind === 'video'));
  assert.equal(`${media.width}x${media.height}`, '1920x1080');
  assert.ok(Math.abs(media.duration - duration) < 0.12, `${media.duration} s instead of ${duration} s`);
  assert.ok(media.hasAudio, 'the film has sound');
  await call('change', { path: ['lookIntensity'], value: 0 });
  await call('seek', { time: 0.75 });
  await quiet();
  await page.waitForTimeout(600);
  (await pixels(places)).forEach((color, index) => assert.ok(near(color, made[index], 16), `place ${index}: ${color} instead of ${made[index]}`));
  await shot('08-wczytany');

  await step('.kadrfilm there and back');
  await button('Projekty').click();
  await button('Zapisz jako plik .kadrfilm').click();
  await quiet();
  await page.keyboard.press('Escape');
  const file = await kind('.kadrfilm');
  const count = await state(() => engine.state.projects.list.length);
  await button('Projekty').click();
  await shot('09-projekty');
  await pick([path.join(kept, file)], () => button('Otwórz plik .kadrfilm').click());
  await until((count) => engine.state.projects.list.length === count + 1 && engine.state.film.clips.length === 1, count);
  await quiet();
  assert.ok(await state(() => Object.values(engine.state.film.media).every((one) => !one.isMissing)));
  await fine();
  assert.deepEqual(await state(() => engine.wish('facts').then((facts) => facts.errors)), []);
  await speech(page, tools);
  await making(page, { ...tools, pick: choose });
  await layout(page, tools);
  await desk(page, { ...tools, pick: choose });
  await large(page, { ...tools, pick: choose, size: 2_300_000_000 });
  await rest(page, { ...tools, pick: choose });
  await seeing(page, { ...tools, pick: choose });
  return { film: path.join(kept, film), gpu: await state(() => engine.wish('facts').then((facts) => facts.gpu)) };
}

// Made with the free voice "darkman" of Piper; nobody has said it.
const SAID = 'dzisiaj pokażę jak urządzić małe biurko do pracy zacznijmy od światła to zdanie wytnę później jakby co lampka powinna stać z boku'.split(' ');

/** Captions from speech with the real model, and everything that is done with the text */
async function speech(page, { call, state, until, button, shot, quiet, fine, step, pick, work }) {
  const length = () => state(() => engine.state.timeline.duration), words = () => state(() => engine.state.text.sentences.flatMap((sentence) => sentence.words));
  await step('a film with a voice');
  // The list of projects is still open where the files were dropped on the window.
  if (await page.locator('.veil').count()) await page.keyboard.press('Escape');
  await call('newProject');
  await until(() => engine.state.film.clips.length === 0);
  const film = path.join(work, 'mowa.mp4'), voice = (await fs.readFile(path.join(import.meta.dirname, 'mowa.ogg'))).toString('base64');
  await fs.writeFile(film, Buffer.from(await page.evaluate((voice) => makeFilm({ voice, width: 640, height: 360 }), voice), 'base64'));
  await pick([film], () => button('Dodaj nagrania').click());
  await until(() => engine.state.film.clips.length === 1);
  await quiet();
  await page.getByRole('navigation').getByRole('button', { name: 'Tekst', exact: true }).click();
  const first = page.locator('.words').getByRole('button', { name: /^Napisy z mowy \(488 MB/ });
  await first.waitFor();
  assert.equal(await page.getByText('Plik gotowy').count(), 0, 'the note about the film before is gone');
  await shot('10-mowa');

  await step('the model: begin, stop, go on');
  await first.click();
  await until(() => /[1-9]\d?%/.test(engine.state.job?.job?.detail ?? ''), null, 300_000);
  await shot('11-model');
  await button('Przerwij').click();
  await quiet();
  assert.equal(await state(() => engine.state.speech.isReady), false);
  await step('the model: to the end');
  let start = Date.now();
  await first.click();
  await until(() => engine.state.speech.isReady || engine.state.speech.problem, null, 1_200_000);
  assert.equal(await state(() => engine.state.speech.problem ?? null), null);
  const loaded = (Date.now() - start) / 1000;
  await step('listening');
  start = Date.now();
  await quiet(300_000);
  await fine();
  assert.equal(await state(() => engine.state.speech.problem ?? null), null);
  const heard = (await words()).filter((word) => !word.hidden).map((word) => word.t.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '')), known = SAID.filter((word) => heard.includes(word)).length;
  console.log(`       model ready after ${loaded.toFixed(0)} s, 15 s of speech in ${((Date.now() - start) / 1000).toFixed(1)} s, ${known} of ${SAID.length} words: ${heard.join(' ')}`);
  assert.ok(known >= SAID.length * 0.85, 'the words are understood');
  assert.ok(await state(() => engine.state.timeline.cues.length) >= 3);
  await call('seek', { time: 1.2 });
  await shot('12-tekst');

  await step('cutting by text');
  const all = await length(), row = page.locator('.sentence-row').filter({ hasText: 'zdanie' });
  await row.locator('.moment').click();
  await shot('13-zdanie');
  await button('Wytnij zdanie z filmu').click();
  await until((all) => engine.state.timeline.duration < all - 1.5, all);
  assert.ok(await row.locator('.cut').count() >= 3);
  await call('undo');
  await until((all) => Math.abs(engine.state.timeline.duration - all) < 0.05, all);
  // Two words with the mouse, then the keyboard
  const word = (text) => page.locator('.text [data-word]').filter({ hasText: text }).first();
  await word('lampka').hover();
  await page.mouse.down();
  await word('powinna').hover();
  await word('stać').hover();
  await page.mouse.up();
  await page.getByText('Wybrane słowa: 3').waitFor();
  await shot('14-wybrane');
  await page.keyboard.press('Delete');
  await until((all) => engine.state.timeline.duration < all - 0.8, all);
  await call('undo');
  await word('biurko').click();
  const field = page.getByRole('textbox', { name: 'Popraw zdanie' });
  await field.waitFor();
  await field.fill((await field.inputValue()).replace('biurko', 'stanowisko'));
  await field.press('Enter');
  await until(() => engine.state.timeline.cues.some((cue) => cue.text.includes('stanowisko')));
  await button('Gotowe').click();

  await step('pauses and hesitations');
  await button('Pauzy').click();
  await until(() => engine.state.speech.found?.count >= 2);
  await shot('15-pauzy');
  await button('Wytnij pauzy').click();
  await quiet();
  const short = await length();
  assert.ok(short < all - 1.5, `${short} s instead of ${all} s`);
  await page.locator('.text .gone').first().click();
  await button('Przywróć').click();
  await until((short) => engine.state.timeline.duration > short + 0.2, short);
  await button('Oczyść').click();
  const fillers = await state(() => engine.state.speech.fillers);
  console.log(`       pauses: ${all.toFixed(2)} s -> ${short.toFixed(2)} s, hesitations: ${fillers}`);
  await shot('16-oczysc');
  assert.ok(fillers >= 1);
  await page.locator('.words').getByRole('button', { name: /^Wytnij wypełniacze/ }).click();
  await until(() => engine.state.speech.fillers === 0);
  await quiet();
  await call('seek', { time: 0 });
  await page.locator('.timeline canvas').focus();
  await page.keyboard.press('Space');
  await until(() => engine.time > 1.5, null, 60_000);
  await page.waitForFunction(() => document.querySelector('.text .now'));
  await call('pause');
  await shot('17-gotowe');
  await page.getByRole('tab', { name: 'Oś czasu' }).click();
  await shot('18-os');
  await fine();
}
