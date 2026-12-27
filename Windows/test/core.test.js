// The shared editing code as WebAssembly, without a window: node --test test/core.test.js
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { start } from './host.js';

let kadr;
const facts = { duration: 10, videoEnd: 10, audioEnd: 10, hasVideo: true, hasAudio: false, width: 1920, height: 1080, rotation: 0, frameRate: 30 };
const call = (name, values = {}) => { const result = kadr.core.call(name, values); kadr.read(); return result; };
const near = (value, wanted) => assert.ok(Math.abs(value - wanted) < 0.04, `${value} instead of ${wanted}`);
const bring = async (name) => {
  const path = `/tmp/Import/${crypto.randomUUID()}/${name}`, count = kadr.read().film.clips.length;
  kadr.store.files.set(path, new Uint8Array(1000));
  kadr.files.note(path, 1000);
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
test('the project is on the disk and opens again', async () => {
  const { current } = kadr.state.projects, { name } = kadr.state.film;
  call('newProject'); await kadr.until((state) => state.film.clips.length === 0);
  call('openProject', { id: current }); await kadr.until((state) => state.film.clips.length === 2);
  assert.equal(kadr.state.film.name, name);
  call('leave'); kadr.files.flush();
  assert.ok([...kadr.store.files.keys()].some((path) => path.includes(current)));
});
