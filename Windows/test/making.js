// Everything that is made around a film: sources and description, reels, templates, charts, the voice and the pen
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';

const SENTENCES = [
  'Dlaczego małe biurko tak szybko robi się pełne?', 'Zwykle winne są trzy rzeczy, które da się zmienić w jeden wieczór.', 'Pierwsza to kable, bo leżą tam, gdzie powinny leżeć ręce.', 'Zbierz je pod blatem i przypnij jedną opaską.',
  'Druga rzecz to lampka, która stoi za daleko od okna.', 'Przestaw ją na bok, a zyskasz całą szerokość blatu.', 'Trzecia rzecz to papiery, które nie mają swojego miejsca.', 'Dlatego jedna półka nad biurkiem zmienia najwięcej.',
  'Najpierw zmierz miejsce przy oknie i zapisz wymiary.', 'Najpierw zmierz miejsce przy oknie i zapisz wszystkie wymiary.', 'Potem wybierz półkę o dziesięć centymetrów węższą od blatu.', 'Taka półka kosztuje około stu złotych i wystarcza na lata.',
  'Ile czasu zajmuje montaż jednej półki?', 'Około trzydziestu minut, razem z przygotowaniem narzędzi.', 'Na koniec sprawdź poziom i dopiero wtedy dokręć śruby.', 'Tak powstaje spokojne miejsce do pracy w małym pokoju.',
];
const recordingOf = (work) => path.join(work, 'biurko drugie.mp4');
const clock = (time) => new Date(time * 1000).toISOString().slice(11, 23).replace('.', ',');

export async function making(page, { call, state, until, button, shot, quiet, fine, step, pick, work, kept, near, pixels, isShort }) {
  const overlay = (id) => state((id) => engine.state.film.overlays.find((one) => one.id === id), id), selected = () => state(() => engine.state.ui.selection), inspector = page.locator('.inspector'), sheet = page.locator('.sheet');
  const part = (name) => page.getByRole('navigation').getByRole('button', { name, exact: true }).click(), toggle = (label, inside = page) => inside.locator('label.toggle', { hasText: label });
  const files = async (extension) => (await fs.readdir(kept).catch(() => [])).filter((name) => name.endsWith(extension));
  const arrived = async (extension, before, count = 1) => { for (let turn = 0; turn < 240; turn++) { const now = (await files(extension)).filter((name) => !before.includes(name)); if (now.length >= count) return now; await page.waitForTimeout(250); } assert.fail(`no new ${extension} in the folder`); };

  await step('a longer film');
  if (await page.locator('.veil').count()) await page.keyboard.press('Escape');
  await call('newProject');
  await until(() => engine.state.film.clips.length === 0);
  const film = path.join(work, 'biurko.mp4'), words = path.join(work, 'biurko.srt'), picture = path.join(work, 'polka.png');
  await fs.writeFile(film, Buffer.from(await page.evaluate(() => makeFilm({ width: 640, height: 360, seconds: 80, rate: 10, colors: ['#5f6a63', '#8d8371', '#3f4a52', '#a4a097'] })), 'base64'));
  await fs.writeFile(recordingOf(work), Buffer.from(await page.evaluate(() => makeFilm({ width: 640, height: 360, seconds: 20, rate: 10, colors: ['#7a6a58', '#4e5a4c', '#c9bfa8', '#5b5148'] })), 'base64'));
  await fs.writeFile(words, SENTENCES.map((text, index) => `${index + 1}\n${clock(index * 5 + 0.2)} --> ${clock(index * 5 + 4.6)}\n${text}\n`).join('\n'));
  await fs.writeFile(picture, Buffer.from(await page.evaluate(async () => { const canvas = new OffscreenCanvas(800, 450), context = canvas.getContext('2d'); context.fillStyle = '#d8cdb8'; context.fillRect(0, 0, 800, 450); context.fillStyle = '#7a5a3a'; context.fillRect(120, 210, 560, 36); const bytes = new Uint8Array(await (await canvas.convertToBlob()).arrayBuffer()); return btoa(String.fromCharCode(...bytes)); }), 'base64'));
  await pick([film], () => button('Dodaj nagrania').click());
  await until(() => engine.state.film.clips.length === 1);
  await quiet();
  await call('renameProject', { text: 'Małe biurko' });
  await part('Montaż');
  await inspector.getByRole('tab', { name: 'Napisy' }).click();
  await pick([words], () => inspector.getByRole('button', { name: 'Plik SRT lub VTT' }).click());
  await until(() => engine.state.timeline.cues.length > 8);
  await quiet();
  await fine();
  await part('Tekst');

  await step('the same sentence twice');
  await button('Oczyść').click();
  await button('Zdania powiedziane dwa razy…').click();
  await sheet.locator('.takes').first().waitFor();
  assert.equal(await sheet.locator('.takes').count(), 1);
  assert.equal(await sheet.locator('.takes input[type=radio]').count(), 2);
  await shot('19-powtorki');
  const whole = await state(() => engine.state.timeline.duration);
  await button('Wytnij powtórki').click();
  await until((whole) => engine.state.timeline.duration < whole - 3, whole);
  await quiet();

  await step('a picture over a sentence');
  await page.locator('.moment').nth(3).click();
  await button('Pokaż nakładkę na tym zdaniu').click();
  await shot('20-zaslona');
  await pick([picture], () => button('Wybierz z dysku').click());
  await until(() => engine.state.film.overlays.length === 1);
  await quiet();
  const covered = await state(() => engine.state.film.overlays[0]);
  assert.ok(covered.start > 14 && covered.start < 16.2 && covered.duration > 3 && covered.duration < 6, `the picture lies at ${covered.start} for ${covered.duration} s`);

  await step('sources, description, chapters, list and cover');
  await part('Montaż');
  await call('select', { selection: { kind: 'overlay', id: covered.id } });
  const source = inspector.locator('details.section', { hasText: 'Źródło' });
  await source.locator('summary').click();
  for (const [label, text] of [['Tytuł', 'Półka z drewna'], ['Autor lub kanał', 'Przykładowy autor'], ['Link', 'example.org/polka'], ['Licencja lub zgoda', 'CC BY 4.0']]) { await source.getByLabel(label, { exact: true }).fill(text); await page.waitForTimeout(260); }
  await until(() => Object.values(engine.state.film.media).some((one) => one.source?.licence === 'CC BY 4.0'));
  await source.scrollIntoViewIfNeeded();
  await shot('21-zrodlo');
  await button('Podpis źródła').click();
  await until(() => engine.state.film.titles.length === 1);
  for (const [time, text] of [[0, 'Skąd bałagan'], [30, 'Pomiar'], [55, 'Montaż']]) { await call('select', { selection: null }); await call('seek', { time }); const count = await state(() => engine.state.film.titles.length); await call('addTitle', { text }); await until((count) => engine.state.film.titles.length > count && engine.state.ui.selection?.kind === 'title', count); const { id } = await selected(); await call('change', { selection: { kind: 'title', id }, path: ['isChapter'], value: true }); }
  await call('select', { selection: null });
  await button('Eksport').click();
  await sheet.getByLabel('Wstęp do opisu tego filmu').fill('Trzy proste zmiany w małym pokoju.');
  await sheet.locator('.description').filter({ hasText: 'Trzy proste zmiany' }).waitFor();
  const kit = await call('publishing');
  assert.match(kit.text, /0:00 Skąd bałagan[\s\S]*0:30 Pomiar[\s\S]*0:55 Montaż/);
  assert.match(kit.text, /Półka z drewna/);
  assert.ok(kit.sources.some((one) => one.hasCredit && /^https:\/\/example\.org\/polka/.test(one.link)), JSON.stringify(kit.sources));
  await button('Kopiuj opis').click();
  await button('Skopiowano').waitFor();
  await shot('22-eksport');
  await button('Lista jako PDF').scrollIntoViewIfNeeded();
  await shot('23-publikacja');
  let before = [...await files('.pdf'), ...await files('.jpg'), ...await files('.png')];
  await button('Lista jako PDF').click();
  const [list] = await arrived('.pdf', before);
  assert.equal((await fs.readFile(path.join(kept, list))).subarray(0, 5).toString(), '%PDF-');
  // The message about the file covers nothing of the window, however long the place of the file is.
  await page.locator('.note').first().waitFor();
  const edges = () => page.evaluate(() => [document.querySelector('.sheet').getBoundingClientRect().bottom, document.querySelector('.notes').getBoundingClientRect().top]);
  await page.evaluate(() => { document.querySelector('.note small').textContent += ' C:\\Dokumenty\\Nagrania'.repeat(12); });
  await page.waitForTimeout(300);
  const [below, above] = await edges();
  assert.ok(below <= above, `the message covers the window: ${below} > ${above}`);
  await button('Zapisz klatkę').click();
  await quiet();
  const image = (await fs.readdir(kept)).filter((name) => /\.(jpe?g|png)$/i.test(name) && !before.includes(name));
  assert.equal(image.length, 1, 'the frame is in the folder');
  await page.keyboard.press('Escape');
  await fine();

  await step('reels');
  await part('Rolka');
  await page.getByRole('tab', { name: '12–30 s' }).click();
  await button('Znajdź najlepsze fragmenty').click();
  await until(() => engine.state.reels.cards?.length > 0);
  await quiet();
  const reel = page.locator('.card').first(), first = await state(() => engine.state.reels.cards[0]);
  if (await reel.getByRole('button', { name: 'Skończ zdanie później' }).isEnabled()) { await reel.getByRole('button', { name: 'Skończ zdanie później' }).click(); await until((length) => engine.state.reels.cards[0].duration > length + 1, first.duration); }
  for (const index of [6, 4]) {
    await part('Tekst');
    await page.locator('.moment').nth(index).click();
    await button('Rolka z tego zdania').click();
    await until((text) => engine.state.reels?.cards?.some((card) => card.isOwn && card.title.startsWith(text)), index === 6 ? 'Trzecia' : 'Druga');
  }
  await page.getByRole('article').first().waitFor();
  const cards = await state(() => engine.state.reels.cards);
  for (const [index, card] of cards.entries()) { const isOn = index < 2; if (card.isChosen !== isOn) await page.locator('.card').nth(index).getByRole('button', { name: /^Wybierz: / }).click(); }
  await toggle('Tytuł', page.locator('.words')).click();
  await page.locator('.card').first().getByLabel('Tekst na początku rolki').fill('Lampka na bok');
  await page.waitForTimeout(300);
  await shot('24-rolki');
  await button('Utwórz rolki (2)').click();
  await until(() => engine.state.reels.ready.length === 2);
  await quiet();
  await shot('25-gotowe-rolki');
  await button('Obejrzyj').click();
  await until(() => engine.state.film.canvas.height > engine.state.film.canvas.width && engine.state.player.hasFilm);
  await quiet();
  await call('pause');
  await call('seek', { time: 1 });
  await quiet();
  assert.equal(await state(() => engine.state.film.titles[0].text), 'Lampka na bok');
  await shot('26-rolka');
  before = await files('.mp4');
  await page.locator('.steps').getByRole('button', { name: 'Następna rolka' }).click();
  await until(() => engine.state.reels.ready[1].id === engine.state.film.id);
  await quiet();
  await page.locator('.steps').getByRole('button', { name: 'Eksportuj (2)' }).click();
  await shot('27-kilka-filmow');
  const lengths = await state(() => engine.state.reels.ready.length);
  if (isShort) await page.keyboard.press('Escape');
  else {
    const began = Date.now();
    await sheet.getByRole('button', { name: 'Eksportuj wybrane (2)' }).click();
    await quiet(1_200_000);
    await fine();
    assert.equal((await arrived('.mp4', before, lengths)).length, 2);
    console.log(`       two reels in ${((Date.now() - began) / 1000).toFixed(0)} s`);
  }
  await button('‹ Wróć do filmu').click();
  await until(() => engine.state.film.name === 'Małe biurko');
  await quiet();

  await step('templates');
  await part('Montaż');
  await page.locator('.browser').getByRole('tab', { name: 'Paczki' }).click();
  await page.locator('.browser').getByRole('tab', { name: 'Szablony filmów' }).click();
  await button('Zapisz ten film jako szablon').click();
  await page.getByLabel('Nazwa szablonu').fill('Jedno ujęcie');
  await button('Zapisz').click();
  const own = page.getByRole('article', { name: 'Jedno ujęcie' });
  await own.waitFor();
  await shot('28-szablony');
  const ready = page.locator('article.template').filter({ hasNotText: 'Jedno ujęcie' }).first(), name = await ready.getAttribute('aria-label'), old = await state(() => engine.state.film.id);
  await pick([film, recordingOf(work)], () => ready.getByRole('button', { name: 'Nowy film' }).click());
  await until((old) => engine.state.places?.isOpen && engine.state.film.id !== old, old);
  await quiet();
  const places = await state(() => engine.state.places);
  console.log(`       template: ${name}, ${places.shots.length} shots, ${places.titles.length} titles, ${places.photos.length} pictures`);
  const words2 = sheet.locator('.line textarea').first();
  if (await words2.count()) await words2.fill('Własny tytuł');
  await shot('29-szablon');
  if (places.shots.length > 1) { const [from] = places.shots; await sheet.getByRole('button', { name: 'Ujęcie 1: później' }).click(); await until((file) => engine.state.places.shots[1].media.file === file, from.media.file); }
  await sheet.getByRole('button', { name: 'Gotowe' }).click();
  await until(() => !engine.state.places?.isOpen);
  await quiet();
  if (places.titles.length) assert.ok(await state(() => engine.state.film.titles.some((title) => title.text === 'Własny tytuł')));
  await shot('30-z-szablonu');
  await own.getByRole('button', { name: /^Usuń/ }).click();
  await sheet.getByRole('button', { name: 'Usuń', exact: true }).click();
  await own.waitFor({ state: 'detached' });
  await fine();

  await step('charts and moving drawings');
  await button('Projekty').click();
  await sheet.getByRole('button', { name: /Małe biurko/ }).first().click();
  await until(() => engine.state.film.name === 'Małe biurko');
  await quiet();
  const add = async (want) => {
    const found = await state((want) => { for (const pack of engine.state.library.packs) for (const one of pack.graphics) if (want === 'chart' ? one.isChart && /słup/i.test(one.name) : one.frames > 1) return { pack: pack.id, graphic: one.id, name: one.name }; }, want), count = await state(() => engine.state.film.overlays.length);
    assert.ok(found, want);
    await call('select', { selection: null });
    await call('seek', { time: want === 'chart' ? 5 : 25 });
    await call('addGraphic', found);
    await until((count) => engine.state.film.overlays.length > count && engine.state.ui.selection?.kind === 'overlay', count);
    await quiet();
    return (await selected()).id;
  };
  const chart = await add('chart'), value = inspector.getByLabel('Wartość 1', { exact: true });
  await value.fill('48,5');
  await value.press('Enter');
  await until((id) => engine.state.film.overlays.find((one) => one.id === id).chart.values[0].value === 48.5, chart);
  await inspector.getByLabel('Tytuł nad wykresem').fill('Czas przy biurku');
  const rows = (await overlay(chart)).chart.values.length;
  await inspector.getByRole('button', { name: 'Dodaj', exact: true }).click();
  await until(([id, rows]) => engine.state.film.overlays.find((one) => one.id === id).chart.values.length === rows + 1, [chart, rows]);
  await inspector.getByRole('button', { name: 'Wklej kilka' }).click();
  await inspector.getByLabel('Kilka wartości naraz').fill('Maj 12\nCzerwiec 18\nLipiec 30');
  await inspector.getByRole('button', { name: 'Wstaw do wykresu' }).click();
  await until((id) => engine.state.film.overlays.find((one) => one.id === id).chart.values.map((one) => `${one.label} ${one.value}`).join() === 'Maj 12,Czerwiec 18,Lipiec 30', chart);
  await inspector.getByLabel('Maksimum').fill('40');
  await inspector.getByLabel('Maksimum').blur();
  await until((id) => engine.state.film.overlays.find((one) => one.id === id).chart.maximum === 40, chart);
  await call('pause');
  await call('seek', { time: 7.5 });
  await quiet();
  await inspector.locator('summary', { hasText: /^Wartości/ }).scrollIntoViewIfNeeded();
  await shot('31-wykres');
  await inspector.getByLabel('Rodzaj').selectOption('line');
  await toggle('Druga linia', inspector).click();
  await inspector.getByLabel('Druga linia, wartość 3', { exact: true }).fill('22');
  await inspector.getByLabel('Druga linia, wartość 3', { exact: true }).blur();
  await until((id) => { const { chart } = engine.state.film.overlays.find((one) => one.id === id); return chart.kind === 'line' && chart.second?.[2] === 22; }, chart);
  await inspector.getByRole('slider', { name: 'Przerwa między wartościami' }).fill('1');
  await until((id) => engine.state.film.overlays.find((one) => one.id === id).chart.pause === 1, chart);
  await call('lengthen', { seconds: 3 });
  await call('pause');
  await call('seek', { time: 10.5 });
  await quiet();
  await inspector.locator('summary', { hasText: 'Wygląd wykresu' }).scrollIntoViewIfNeeded();
  await shot('32-wykres-linia');
  const thing = await add('thing');
  await inspector.getByLabel('Odtwarzanie').selectOption('loop');
  await until((id) => engine.state.film.overlays.find((one) => one.id === id).object.play === 'loop', thing);
  await call('pause');
  const color = inspector.locator('details.section', { hasText: 'Kolor grafiki' }), part1 = color.getByLabel('Kolor 1', { exact: true });
  if (await part1.count()) { await part1.fill('#3a7bd5'); await until((id) => engine.state.film.overlays.find((one) => one.id === id).colors, thing); }
  await quiet();
  await call('seek', { time: 26 });
  await quiet();
  await color.scrollIntoViewIfNeeded();
  await shot('33-przedmiot');
  await fine();

  await step('the voice');
  await call('select', { selection: null });
  await part('Dźwięk');
  await inspector.getByLabel('Tekst do czytania podczas nagrywania').fill('Zaczynamy od kabli. Potem przestawiamy lampkę na bok, a na końcu wieszamy półkę nad blatem.');
  await page.waitForTimeout(300);
  await call('seek', { time: 2 });
  const record = async (seconds, name) => {
    const count = await state(() => engine.state.film.audioClips.length);
    await button('Nagraj lektora').click();
    await until(() => engine.state.player.isRecording && engine.time > 2.05);
    await until((time) => engine.time > time, 2 + seconds);
    if (name) await shot(name);
    await button('Zakończ nagranie').click();
    await until((count) => engine.state.film.audioClips.length > count, count);
    await quiet();
    const { id } = await selected(), clip = await state((id) => engine.state.film.audioClips.find((one) => one.id === id), id);
    assert.equal(clip.lane, 'narration');
    assert.ok(Math.abs(clip.start - 2) < 0.05, `the voice begins at ${clip.start}`);
    return page.evaluate(async (path) => { const answer = await fetch('/files?path=' + encodeURIComponent('/data/Documents/UserAudio/' + path)); const sound = await new OfflineAudioContext(1, 1, 48_000).decodeAudioData(await answer.arrayBuffer()), data = sound.getChannelData(0); let top = 0; for (const value of data) top = Math.max(top, Math.abs(value)); return { seconds: sound.duration, top, begins: data.findIndex((value) => Math.abs(value) > 0.02) / 48_000, clicks: Array.from(data.keys()).filter((at) => data[at] > 0.3 && !data.subarray(Math.max(0, at - 9600), at).some((value) => value > 0.3)).map((at) => at / 48_000) }; }, clip.asset.path);
  };
  const heard = await record(3, '34-lektor');
  console.log(`       microphone: ${heard.seconds.toFixed(2)} s, loudest ${heard.top.toFixed(2)}, first sound at ${heard.begins.toFixed(2)}, ${heard.clicks.map((time) => time.toFixed(2))}`);
  assert.ok(heard.seconds > 2.5 && heard.top > 0.01, 'something was heard');
  await shot('35-lektor-w-filmie');
  // Outside of a recording the program gives the microphone to nobody, and the camera never.
  if (await state(() => !!window.kadr.record)) for (const wish of [{ audio: true }, { video: true }]) assert.equal(await page.evaluate((wish) => navigator.mediaDevices.getUserMedia(wish).then(() => 'open', (error) => error.name), wish), 'NotAllowedError');
  await call('delete');
  // A click at a known moment of the film has to lie at the same moment of the recording.
  await page.evaluate(() => {
    const context = new AudioContext({ sampleRate: 48_000 }), out = context.createMediaStreamDestination(), { mediaDevices } = navigator, own = mediaDevices.getUserMedia.bind(mediaDevices);
    window.clicked = [];
    mediaDevices.getUserMedia = async () => { mediaDevices.getUserMedia = own; const buffer = context.createBuffer(1, 480, 48_000); buffer.getChannelData(0).fill(0.8); const hum = context.createOscillator(), quiet = context.createGain(); quiet.gain.value = 0.05; hum.connect(quiet); quiet.connect(out); hum.start(); const wanted = [3, 3.7, 5]; const timer = setInterval(() => { if (!engine.state.player.isRecording || engine.time < wanted[0]) return; const source = context.createBufferSource(); source.buffer = buffer; source.connect(out); source.start(); clicked.push(engine.time - 2); wanted.shift(); if (!wanted.length) clearInterval(timer); }, 1); return out.stream; };
  });
  await call('seek', { time: 2 });
  const timed = await record(4), clicked = await state(() => clicked), late = clicked.map((time, index) => ((timed.clicks[index] ?? 99) - time) * 1000);
  console.log(`       clicks at ${clicked.map((time) => time.toFixed(2))}, heard at ${timed.clicks.map((time) => time.toFixed(2))} of ${timed.seconds.toFixed(2)} s, hum from ${timed.begins.toFixed(2)}`);
  console.log(`       voice against the picture: ${late.map((value) => value.toFixed(0)).join(', ')} ms`);
  assert.ok(late.length === 3 && late.every((value) => Math.abs(value) < 90), `the voice is late by ${late} ms`);
  await fine();

  // A commentary recorded somewhere else, and its captions when the model is there
  const others = await state(() => engine.state.film.audioClips.length);
  await call('delete');
  await call('seek', { time: 30 });
  await pick([path.join(import.meta.dirname, 'mowa.ogg')], () => button('Dodaj nagrany plik').click());
  await until((count) => engine.state.film.audioClips.length === count && engine.state.ui.selection?.kind === 'audio', others);
  await quiet();
  if (await state(() => engine.state.speech?.isReady)) {
    await button('Generuj napisy z tego nagrania').click();
    await quiet(300_000);
    await until(() => engine.state.timeline.cues.some((cue) => /biurko do pracy|lampka powinna/i.test(cue.text) && cue.start > 29));
    await shot('35-napisy-lektora');
  }
  await fine();

  await step('the pen');
  await part('Montaż');
  await call('select', { selection: null });
  await call('seek', { time: 40 });
  await quiet();
  const pen = await page.context().newCDPSession(page), glass = page.locator('.glass');
  /** @param line places as parts of the picture, with the pressure of a real pen when it is one */
  const write = async (line, pointerType = 'pen') => {
    const box = await glass.boundingBox(), send = (type, [x, y, force = 0.5]) => pen.send('Input.dispatchMouseEvent', { type, x: box.x + x * box.width, y: box.y + y * box.height, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1, pointerType, force });
    const count = await state(() => engine.state.ink?.strokes.length);
    await send('mousePressed', line[0]);
    for (const point of line.slice(1)) { await send('mouseMoved', point); await page.waitForTimeout(8); }
    await send('mouseReleased', line.at(-1));
    return count;
  };
  const wave = (y, force) => Array.from({ length: 40 }, (_, index) => [0.2 + index / 39 * 0.6, y + Math.sin(index / 39 * Math.PI * 4) * 0.06, force(index / 39)]);
  await button('Dodaj').click();
  await button('Pisz na filmie').click();
  await until(() => engine.state.ink);
  await glass.waitFor();
  let count = await write(wave(0.3, (part) => 0.05 + part * 0.9));
  await until((count) => engine.state.ink.strokes.length === count + 1, count);
  const widths = await state(() => engine.state.ink.strokes[0].points.filter((_, index) => index % 3 === 2));
  console.log(`       width by pressure: ${widths[2].toFixed(2)} -> ${widths.at(-3).toFixed(2)}`);
  assert.ok(widths.at(-3) > widths[2] * 1.4, 'pressure makes the line thicker');
  await button('Marker').click();
  count = await write([[0.3, 0.6], [0.5, 0.6], [0.7, 0.6]], 'mouse');
  await until((count) => engine.state.ink.strokes.length === count + 1, count);
  await shot('36-pioro');
  await button('Gumka').click();
  await write([[0.5, 0.52], [0.5, 0.6], [0.5, 0.68]], 'mouse');
  await until(() => engine.state.ink.strokes.length === 1);
  await page.keyboard.press('Control+z');
  await until(() => engine.state.ink.strokes.length === 2);
  const drawings = await state(() => engine.state.film.overlays.length);
  await page.locator('.inkbar').getByRole('button', { name: 'Gotowe' }).click();
  await until((count) => !engine.state.ink && engine.state.film.overlays.length > count, drawings);
  await quiet();
  const { id: written } = await selected();
  assert.equal((await overlay(written)).writing.strokes.length, 2);
  await inspector.getByLabel('Jak się pojawia').selectOption('still');
  await until((id) => engine.state.film.overlays.find((one) => one.id === id).writing.pace === 'still', written);
  await quiet();
  await shot('37-pismo');
  await call('select', { selection: null });
  await call('seek', { time: 46 });
  await quiet();
  await button('Dodaj').click();
  await button('Pisz na tablicy').click();
  await until(() => engine.state.ink?.board);
  await page.locator('.inkbar').getByRole('button', { name: 'Tablica' }).click();
  await page.locator('.inkbar').getByLabel('Wzór').selectOption('grid');
  await until(() => engine.state.ink.board.pattern === 'grid');
  await page.locator('.away').click({ position: { x: 5, y: 5 } });
  await write(wave(0.4, () => 0.6));
  // Writing while the film runs keeps the pace of the hand.
  await page.keyboard.press('Space');
  await until(() => engine.state.ink.isLive && engine.time > 46.6);
  count = await write(wave(0.7, () => 0.4));
  await page.keyboard.press('Space');
  await until((count) => engine.state.ink.strokes.length === count + 1 && !engine.state.ink.isLive, count);
  await shot('38-tablica');
  await page.keyboard.press('Enter');
  await until(() => !engine.state.ink && engine.state.ui.selection?.kind === 'overlay');
  await quiet();
  const board = await overlay((await selected()).id);
  assert.equal(board.writing.pace, 'live');
  assert.ok(board.writing.strokes[1].start > 0.4, `the second line begins after ${board.writing.strokes[1].start} s`);
  await shot('39-tablica-w-filmie');
  await fine();
  return { list: path.join(kept, list) };
}
