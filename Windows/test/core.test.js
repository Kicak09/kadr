// The shared editing code as WebAssembly, without a window: node --test test/core.test.js
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { Files, MemoryStore } from '../app/engine/files.js';
import { withoutSpots } from '../app/engine/spots.js';
import { hesitations } from '../main/ear.js';
import { start } from './host.js';

let kadr;
const facts = { duration: 10, videoEnd: 10, audioEnd: 10, hasVideo: true, hasAudio: false, width: 1920, height: 1080, rotation: 0, frameRate: 30 };
const call = (name, values = {}) => { const result = kadr.core.call(name, values); kadr.read(); return result; };
const near = (value, wanted) => assert.ok(Math.abs(value - wanted) < 0.04, `${value} instead of ${wanted}`);
const bring = async (name, size = 1000) => {
  const path = `/tmp/Import/${crypto.randomUUID()}/${name}`, count = kadr.read().film.clips.length;
  kadr.store.files.set(path, new Uint8Array(1000));
  kadr.files.note(path, size);
  call('importFiles', { files: [path], target: 'mainTrack' });
  await kadr.until((state) => state.film.clips.length === count + 1 && !state.job.import);
};

before(async () => { kadr = await start({ answers: { probe: () => facts } }); await kadr.until((state) => state.library?.packs.length >= 11 && state.sounds?.length > 200, 40); });
after(() => setTimeout(() => process.exit(), 50));

test('everything that comes with Kadr is there', () => {
  assert.ok(kadr.state.library.fonts.length >= 50);
  assert.ok(kadr.state.library.packs.every((pack) => pack.isBundled && pack.name));
  assert.equal(kadr.state.library.names.transitions.length, 11);
});
test('a recording becomes a shot', async () => {
  await bring('jeden.mp4');
  near(kadr.state.timeline.duration, 10);
  assert.equal(kadr.state.film.aspect, 'youtube');
});
test('split, trim, undo and redo', () => {
  call('seek', { time: 4 }); call('split');
  assert.equal(kadr.state.film.clips.length, 2);
  call('seek', { time: 8 }); call('trimHere', { isStart: false });
  near(kadr.state.timeline.duration, 8);
  call('undo'); near(kadr.state.timeline.duration, 10);
  call('redo'); near(kadr.state.timeline.duration, 8);
});
test('the edge of a shot follows the hand and stops at the end of the recording', () => {
  const [first, second] = kadr.state.film.clips;
  call('hold', { id: second.id, kind: 'trimEnd' });
  call('holdMove', { seconds: -1 }); near(kadr.state.timeline.duration, 7);
  call('holdMove', { seconds: 30 }); near(kadr.state.timeline.duration, 10);
  call('holdEnd');
  call('undo'); near(kadr.state.timeline.duration, 8);
  call('moveClip', { id: first.id, index: 1 });
  assert.equal(kadr.state.film.clips[1].id, first.id);
  call('undo');
});
test('speed and transition', () => {
  const [first, second] = kadr.state.film.clips;
  call('speed', { id: first.id, rate: 2 }); near(kadr.state.timeline.duration, 6);
  call('undo');
  call('change', { selection: { kind: 'clip', id: second.id }, path: ['transition'], value: { kind: 'filmDissolve', duration: 1 } });
  assert.ok(kadr.state.timeline.segments[1].head > 0.4);
  call('undo');
  assert.equal(kadr.state.film.clips[1].transition.kind, 'cut');
});
test('titles: many small steps are one step back', () => {
  call('seek', { time: 1 }); call('addTitle', { text: 'Rozdział pierwszy' });
  const { id } = kadr.state.film.titles[0], selection = { kind: 'title', id }, { size } = kadr.state.film.titles[0].style;
  for (const value of [0.07, 0.08, 0.09]) call('change', { selection, path: ['style', 'size'], value, key: 'size' });
  assert.equal(kadr.state.film.titles[0].style.size, 0.09);
  call('undo');
  assert.equal(kadr.state.film.titles[0].style.size, size);
});
test('a wrong value changes nothing', () => {
  const before = JSON.stringify(kadr.state.film);
  assert.throws(() => kadr.core.call('change', { path: ['lookIntensity'], value: 'much' }));
  assert.throws(() => kadr.core.call('nothing like this', {}));
  assert.equal(JSON.stringify(kadr.read().film), before);
});
test('captions from a file', async () => {
  const path = '/tmp/Import/a/napisy.srt', bytes = new TextEncoder().encode('1\n00:00:01,000 --> 00:00:02,000\nZażółć gęślą jaźń\n\n2\n00:00:03,000 --> 00:00:04,000\nw spokojnym kadrze.\n');
  kadr.store.files.set(path, bytes); kadr.files.note(path, bytes.length);
  call('importSubtitles', { files: [path] });
  await kadr.until((state) => state.timeline.cues.length >= 2);
  assert.match(kadr.state.timeline.cues[0].text, /Zażółć/);
});
test('chapters, description and the list of sources', async () => {
  const { film } = kadr.state, [media] = Object.values(film.media);
  call('source', { id: media.id, source: { title: 'Żółta łódź', author: 'Przykładowy autor', link: 'example.org/lodz', licence: 'CC BY 4.0', note: '' } });
  const kit = call('publishing');
  assert.match(kit.text, /Przykładowy autor, Żółta łódź · example\.org\/lodz · CC BY 4\.0/);
  assert.equal(kit.sources[0].link, 'https://example.org/lodz');
  call('sourceList');
  await kadr.until((state) => state.ui.finished.some((file) => file.name.endsWith('.pdf')));
  const list = [...kadr.store.files.keys()].concat([...kadr.files.find('/data/Documents/Exports')?.children?.keys() ?? []]);
  assert.ok(list.some((name) => name.endsWith('.pdf')), list.slice(-5).join());
});
test('a chart takes pasted values', async () => {
  const pack = kadr.state.library.packs.find((one) => one.graphics.some((graphic) => graphic.isChart)), graphic = pack.graphics.find((one) => one.isChart && /słup/i.test(one.name));
  call('addGraphic', { pack: pack.id, graphic: graphic.id });
  await kadr.until((state) => state.film.overlays.some((one) => one.chart));
  const { id } = kadr.state.film.overlays.find((one) => one.chart), chart = () => kadr.state.film.overlays.find((one) => one.id === id).chart;
  call('pasteChart', { id, text: 'Maj 12\nCzerwiec 18,5' });
  assert.deepEqual(chart().values.map((one) => [one.label, one.value]), [['Maj', 12], ['Czerwiec', 18.5]]);
  call('chartNumber', { id, field: 'value', index: 0, text: 'nic', isDone: true });
  assert.equal(chart().values[0].value, 12);
  call('undo'); assert.ok(chart().values.length > 2);
  call('undo');
});
test('handwriting: pressure, eraser, one step back', async () => {
  call('select', { selection: null });
  const stroke = (y) => { call('inkDown', { time: Date.now() / 1000 - 978307200 }); call('inkStroke', { points: Array.from({ length: 12 }, (_, index) => [0.2 + index * 0.05, y, index * 0.02, index / 12]) }); };
  call('beginInk'); stroke(0.3); stroke(0.6);
  assert.equal(kadr.state.ink.strokes.length, 2);
  const { points } = kadr.state.ink.strokes[0];
  assert.ok(points.at(-1) > points[2] * 1.5);
  call('inkErase', { points: [[0.4, 0.6]], begins: true }); assert.equal(kadr.state.ink.strokes.length, 1);
  call('inkUndo'); assert.equal(kadr.state.ink.strokes.length, 2);
  call('endInk', { saves: false }); await kadr.until((state) => !state.ink);
});
test('the project is on the disk and opens again', async () => {
  const { current } = kadr.state.projects, { name } = kadr.state.film;
  call('newProject'); await kadr.until((state) => state.film.clips.length === 0);
  call('openProject', { id: current }); await kadr.until((state) => state.film.clips.length === 2);
  assert.equal(kadr.state.film.name, name);
  call('leave'); kadr.files.flush();
  assert.ok([...kadr.store.files.keys()].some((path) => path.includes(current)));
});
test('recordings of many gigabytes: the list of films and the room on the disk', async () => {
  const [one, two] = [3_000_000_000, 5_500_000_000];
  await bring('duze.mp4', one); await bring('wieksze.mp4', two);
  call('refreshProjects'); await kadr.until((state) => state.projects.list.some((film) => film.bytes >= one + two));
  // Taken out of the film they wait for "Cofnij", and that is said.
  for (const clip of kadr.read().film.clips.slice(-2)) { call('select', { selection: { kind: 'clip', id: clip.id } }); call('delete'); call('removeMedia', { id: clip.mediaID }); }
  call('storage'); await kadr.until((state) => state.desk.storage && !state.desk.isCounting);
  const { undo = 0, unused = 0 } = kadr.state.desk.storage;
  assert.ok(undo + unused >= one + two, `${undo} and ${unused}`);
});
test('the own things as one file', async () => {
  call('saveLook', { text: 'Filtr próbny' }); await kadr.until((state) => state.library.packs.some((pack) => pack.isOwn));
  const count = kadr.state.ui.finished.length;
  call('exportOwnPack'); await kadr.until((state) => state.ui.finished.length === count + 1);
  const file = kadr.state.ui.finished[0].path, bytes = kadr.files.bytes(file, kadr.files.find(file), 0, Infinity);
  assert.equal(String.fromCharCode(...bytes.slice(0, 2)), 'PK');
});
test('a hum is a hesitation, whatever letter the model writes over it', () => {
  // Two words of noise and an even voice between them, or silence
  const sound = (hasHum) => Float32Array.from({ length: 32_000 }, (_, index) => {
    const time = index / 16_000;
    if (time < 0.6 || time > 1.4) return 0.2 * Math.sin(index * index * 0.37);
    return hasHum && time > 0.8 && time < 1.2 ? 0.2 * Math.sin(2 * Math.PI * 120 * time) + 0.1 * Math.sin(2 * Math.PI * 240 * time) : 0;
  });
  const said = (between, before = 'zdanie') => [{ text: before, start: 0, end: 0.6 }, ...between ? [{ text: between, start: 0.85, end: 1.05 }] : [], { text: 'dalej', start: 1.4, end: 2 }];
  const texts = (list, hasHum) => hesitations(list, sound(hasHum)).map((word) => word.text);
  for (const letter of [null, 'N', 'AN', 'm.', 'Hm,']) assert.deepEqual(texts(said(letter), true), ['zdanie', 'yyy', 'dalej']);
  assert.deepEqual(texts(said('N'), false), ['zdanie', 'N', 'dalej']);
  assert.deepEqual(texts(said('on'), true), ['zdanie', 'on', 'dalej']);
  assert.deepEqual(texts(said('m', '5'), true), ['5', 'm', 'dalej']);
});

test('small spots beside a person go away, a second person stays', () => {
  const side = 64, values = new Float32Array(side * side), box = (x, y, w, h, value) => { for (let row = y; row < y + h; row++) for (let at = x; at < x + w; at++) values[row * side + at] = value; };
  box(10, 10, 20, 40, 0.9); // a person of 800 points
  box(40, 12, 8, 14, 0.8); // somebody further away: 112
  box(55, 50, 4, 4, 0.7); // a spot
  box(50, 5, 5, 5, 0.4); // nothing for sure
  withoutSpots(values, side);
  near(values[20 * side + 15], 0.9);
  near(values[15 * side + 43], 0.8);
  assert.equal(values[52 * side + 57], 0);
  assert.equal(values[7 * side + 52], 0);
});

test('names that differ only in the size of a letter are one file, as on Windows', () => {
  const files = new Files(new MemoryStore());
  files.note('/data/Film.MOV', 5);
  assert.equal(files.find('/data/film.mov')?.size, 5);
  assert.equal(files.rename('/data/Film.MOV', '/data/film.mov'), 0);
  assert.deepEqual([...files.find('/data').children.keys()], ['film.mov']);
  assert.equal(files.remove('/data/FILM.mov', false), 0);
  assert.equal(files.find('/data/film.mov'), undefined);
});
