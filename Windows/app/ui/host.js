// What only the program around the page can do. In a plain browser (the tests) files come through an ordinary file field.
import { engine } from './engine.js';

const TYPES = {
  media: '.mp4,.mov,.m4v,.webm,.mkv,.jpg,.jpeg,.png,.webp,.gif,.avif,.bmp', sounds: '.mp3,.m4a,.wav,.aac,.flac,.ogg,.opus', words: '.srt,.vtt,.txt',
  films: '.mp4,.mov,.m4v,.webm,.mkv', packs: '.kadrpack', film: '.kadrfilm', lut: '.cube', style: '.kadrpreset', fonts: '.ttf,.otf',
};
export const kindOf = (name) => { const end = '.' + name.split('.').pop().toLowerCase(); return Object.keys(TYPES).find((kind) => TYPES[kind].split(',').includes(end)); };
export const typesOf = (kind) => TYPES[kind].split(',').map((end) => end.slice(1));

async function send(file) {
  const path = `/tmp/Import/${crypto.randomUUID()}/${file.name}`;
  const answer = await fetch(`/files?path=${encodeURIComponent(path)}&kind=put`, { method: 'POST', body: file });
  if (!answer.ok) throw new Error(`Nie udało się skopiować pliku „${file.name}”.`);
  return { path, size: file.size };
}
function field(kind, isMany) {
  return new Promise((resolve) => {
    const input = Object.assign(document.createElement('input'), { type: 'file', accept: TYPES[kind], multiple: isMany, id: 'file-field' });
    input.style.display = 'none';
    input.onchange = () => { resolve([...input.files]); input.remove(); };
    input.oncancel = () => { resolve([]); input.remove(); };
    document.body.append(input);
    input.click();
  });
}
/** Tells the engine about files that have just been copied. -> their places */
async function arrive(list) {
  if (!list?.length) return null;
  await engine.wish('files', { list });
  return list.map(({ path }) => path);
}
async function bring(work) {
  try { return await arrive(await work()); } catch (error) { engine.fail(error.message.replace(/^Error invoking remote method '\w+': (Error: )?/, '')); return null; }
}
export const pick = async (kind, isMany = true) => {
  if (window.kadr?.pick) return bring(() => window.kadr.pick(typesOf(kind), isMany));
  const files = await field(kind, isMany);
  return files.length ? take(files) : null;
};
/** A file without a place on the disk, as one dragged out of a browser, is written down instead of being passed over. */
export const take = (files) => bring(async () => {
  const [onDisk, others] = [[], []];
  for (const file of files) (window.kadr?.isOnDisk?.(file) ? onDisk : others).push(file);
  return [...onDisk.length ? await window.kadr.take(onDisk) : [], ...await Promise.all(others.map(send))];
});

export const actions = {
  async addMedia(target = 'mainTrack') { const files = await pick('media'); if (files) engine.call('importFiles', { files, target }); },
  async addSounds(lane = 'music') { const files = await pick('sounds'); if (files) engine.call('importSounds', { files, lane, adds: true }); },
  async addNarration() { const files = await pick('sounds', false); if (files) engine.call('importNarration', { files }); },
  async addWords() { const files = await pick('words', false); if (files) engine.call('importSubtitles', { files }); },
  async addPacks() { const files = await pick('packs'); if (files) engine.call('importPacks', { files }); },
  async openFilm() { const files = await pick('film', false); if (files) { await engine.call('open', { files }); return true; } return false; },
  async addLUT() { const files = await pick('lut', false); if (files) engine.call('importLUT', { files }); },
  async addFonts() { const files = await pick('fonts'); if (files) engine.call('importFonts', { files }); },
  /** Files that were let go over the window: each kind finds its way. */
  async drop(files, target = 'mainTrack') {
    const groups = Map.groupBy(files, (file) => kindOf(file.name)), unknown = groups.get(undefined);
    if (unknown) engine.fail(`Kadr nie otwiera takich plików: ${unknown.map((file) => file.name).join(', ')}.`);
    for (const [kind, list] of groups) {
      if (!kind) continue;
      const places = await take(list);
      if (!places) continue;
      const values = { files: places };
      if (kind === 'media') engine.call('importFiles', { ...values, target });
      if (kind === 'sounds') engine.call('importSounds', { ...values, lane: 'music', adds: true });
      if (kind === 'words') engine.call('importSubtitles', values);
      if (kind === 'packs') engine.call('importPacks', values);
      if (kind === 'film') engine.call('open', values);
      if (kind === 'style') engine.call('importStyle', values);
      if (kind === 'lut') engine.call('importLUT', values);
      if (kind === 'fonts') engine.call('importFonts', values);
    }
  },
};
