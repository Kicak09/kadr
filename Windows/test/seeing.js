// What Kadr sees by itself in a recording: a person without the background, a thing that is followed, a frame that goes after somebody, a hand that shakes.
// The recordings are drawn by film.js around one photo: NASA's portrait of Eileen Collins, public domain.
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';

export async function seeing(page, { call, state, until, button, shot, quiet, fine, step, pick, work, kept, near, only }) {
  const inspector = page.locator('.inspector'), section = (name) => inspector.locator('details.section', { has: page.locator('summary', { hasText: name }) }), clip = () => state(() => engine.state.film.clips[0]), selected = () => state(() => engine.state.ui.selection);
  const open = async (name) => { const part = section(name).first(); if (!await part.evaluate((one) => one.open)) await part.locator('summary').click(); await part.scrollIntoViewIfNeeded(); return part; };
  const photo = (await fs.readFile(path.join(import.meta.dirname, 'person.jpg'))).toString('base64');
  /** Colours of the film as it is now, at places given as parts of the picture */
  const look = (places, size = [320, 180]) => page.evaluate(async ([places, [w, h]]) => { const { width, height, data } = await engine.wish('pixels', { width: w, height: h }); return places.map(([x, y]) => { const at = (Math.floor(y * height) * width + Math.floor(x * width)) * 4; return [...data.slice(at, at + 3)]; }); }, [places, size]);
  /** The same, read from the window itself */
  const seen = async (places) => { const box = await page.locator('.stage canvas').first().boundingBox(), bytes = (await page.screenshot({ clip: box, scale: 'css' })).toString('base64'); return page.evaluate(async ([text, places]) => { const picture = await createImageBitmap(new Blob([Uint8Array.from(atob(text), (one) => one.charCodeAt(0))])), context = new OffscreenCanvas(picture.width, picture.height).getContext('2d'); context.drawImage(picture, 0, 0); return places.map(([x, y]) => [...context.getImageData(Math.floor(x * picture.width), Math.floor(y * picture.height), 1, 1).data].slice(0, 3)); }, [bytes, places]); };
  const middle = (list) => [...list].sort((a, b) => a - b)[Math.floor(list.length / 2)];
  async function begin(name, values) {
    if (await page.locator('.veil').count()) await page.keyboard.press('Escape');
    await call('newProject');
    await until(() => engine.state.film.clips.length === 0);
    const { film, places } = await page.evaluate((values) => makeScene(values), { picture: photo, ...values }), file = path.join(work, name + '.mp4');
    await fs.writeFile(file, Buffer.from(film, 'base64'));
    await pick([file], () => button('Dodaj nagrania').click());
    await until(() => engine.state.film.clips.length === 1);
    await quiet();
    await call('renameProject', { text: name });
    await call('change', { path: ['lookIntensity'], value: 0 });
    await call('seek', { time: 1 });
    await quiet();
    return places;
  }

  if (only !== 'follow' && only !== 'photo') {
  await step('a person without the background');
  await begin('osoba', { seconds: 3 });
  const face = [0.31, 0.27], suit = [0.34, 0.85], wall = [0.6, 0.12], tin = [0.78, 0.6], beside = [0.02, 0.5];
  const before = await look([face, suit, wall, tin]);
  await call('select', { selection: { kind: 'clip', id: (await clip()).id } });
  await (await open('Tło za osobą')).getByRole('tab', { name: 'Sama osoba' }).click();
  await until(() => engine.state.film.clips[0].cutout.mode === 'person' && engine.state.film.clips[0].backdrop.style === 'blur');
  await section('Tło za osobą').getByLabel('Pod spodem').selectOption('color');
  await until(() => engine.state.film.clips[0].backdrop.style === 'color');
  await call('change', { selection: await selected(), path: ['backdrop', 'color'], value: { red: 0.8, green: 0.2, blue: 0.6, alpha: 1 } });
  await look([face]);
  await shot('40-sama-osoba');
  const after = await look([face, suit, wall, tin, beside]), pink = [204, 51, 153];
  assert.ok(near(after[0], before[0], 14) && near(after[1], before[1], 14), `the person has changed: ${after.slice(0, 2)} instead of ${before.slice(0, 2)}`);
  assert.ok(near(after[2], pink, 12) && near(after[3], pink, 12) && near(after[4], pink, 12), `the background is still there: ${after.slice(2)}`);
  await fine();

  await step('the edge of the person is steady');
  // How far the silhouette is wide, frame after frame: it drifts evenly and never jumps.
  const widths = [];
  for (let index = 0; index < 12; index++) {
    await call('seek', { time: 1.5 + index / 30 });
    widths.push(await page.evaluate(async () => { const { width, height, data } = await engine.wish('pixels', { width: 640, height: 360 }); let count = 0; for (let at = 0; at < data.length; at += 4) if (Math.abs(data[at] - 204) + Math.abs(data[at + 1] - 51) + Math.abs(data[at + 2] - 153) > 60) count++; return count / width / height; }));
  }
  const jump = Math.max(...widths.slice(1).map((value, index) => Math.abs(value - widths[index])));
  assert.ok(middle(widths) > 0.2 && middle(widths) < 0.5, `the person takes ${widths.map((value) => value.toFixed(3))}`);
  assert.ok(jump < 0.012, `the silhouette jumps by ${jump}: ${widths.map((value) => value.toFixed(3))}`);

  await step('words behind a person');
  await call('change', { selection: { kind: 'clip', id: (await clip()).id }, path: ['cutout', 'mode'], value: 'none' });
  await call('select', { selection: null });
  await call('seek', { time: 1 });
  await call('addTitle', { text: 'ORBITA' });
  await until(() => engine.state.film.titles.length === 1);
  const title = await selected();
  await call('change', { selection: title, path: ['style'], value: { ...await state(() => engine.state.film.titles[0].style), size: 0.17, weight: 800, verticalPosition: 0.3, textColor: { red: 0, green: 1, blue: 0, alpha: 1 }, shadowOpacity: 0, wrapWidth: 1 } });
  await (await open('Tekst')).locator('label.toggle', { hasText: 'Za osobą' }).click();
  await until(() => engine.state.film.titles[0].style.animation === 'behindSpeakerChapter');
  await call('seek', { time: 2 });
  await quiet();
  await shot('41-tytul-za-osoba');
  const green = await page.evaluate(async () => { const { width, height, data } = await engine.wish('pixels', { width: 640, height: 360 }); const inside = (x0, x1) => { let count = 0; for (let y = 60; y < 170; y++) for (let x = Math.floor(x0 * width); x < x1 * width; x++) { const at = (y * width + x) * 4; if (data[at + 1] > 170 && data[at] < 110 && data[at + 2] < 110) count++; } return count; }; return [inside(0.28, 0.37), inside(0.5, 0.95)]; });
  assert.ok(green[1] > 1500, `the words are not seen beside the person: ${green}`);
  assert.ok(green[0] < 60, `the words cover the face: ${green}`);
  await call('delete');
  await until(() => engine.state.film.titles.length === 0);

  await step('blur behind a person, and the file looks like the preview');
  await call('seek', { time: 0 });
  await button('Grafika').click();
  await button('Rozmyj tło za osobą').click();
  await until(() => engine.state.film.overlays[0]?.effect?.sparesPerson);
  await call('stretch', { reach: 'film' });
  await call('seek', { time: 2 });
  await quiet();
  await shot('42-rozmyte-tlo');
  const places = Array.from({ length: 77 }, (_, index) => [0.05 + index % 11 * 0.09, 0.08 + Math.floor(index / 11) * 0.14]), wanted = await look(places);
  // While it plays the silhouette may be a few frames old, and as soon as it stands still it is exact.
  await call('seek', { time: 0.1 });
  await quiet();
  const start = await state(() => engine.wish('facts'));
  await call('toggle');
  await page.waitForTimeout(3000);
  const played = await state(() => engine.wish('facts'));
  await call('pause');
  await call('seek', { time: 2 });
  await quiet();
  const still = await look(places), off = still.map((color, index) => Math.max(...color.map((value, channel) => Math.abs(value - wanted[index][channel])))), step2 = played.eyes.count - start.eyes.count;
  console.log(`      preview with a person cut out: ${((played.count - start.count) / 3).toFixed(1)} pictures a second, the model has looked ${step2} times in 3 s`);
  assert.ok(Math.max(...off) <= 6, `after a pause the picture is the exact one: ${Math.max(...off)}`);
  const files = async () => (await fs.readdir(kept).catch(() => [])).filter((name) => name.endsWith('.mp4')), old = await files();
  await call('export', { is4K: false, quality: 16, levelsSound: false });
  const from = Date.now();
  await quiet(900_000);
  for (let turn = 0; turn < 240 && (await files()).length === old.length; turn++) await page.waitForTimeout(250);
  const [made] = (await files()).filter((name) => !old.includes(name)), length = await state(() => engine.state.timeline.duration), times = await state(() => engine.wish('facts'));
  assert.ok(made, 'the film is in the folder');
  console.log(`      cutting a person out: ${middle(times.eyes.times).toFixed(0)} ms a frame on ${times.eyes.provider}, a 1080p film of ${length.toFixed(1)} s in ${((Date.now() - from) / 1000).toFixed(0)} s`);
  await call('newProject');
  await until(() => engine.state.film.clips.length === 0);
  await pick([path.join(kept, made)], () => button('Dodaj nagrania').click());
  await until(() => engine.state.film.clips.length === 1);
  await quiet();
  await call('change', { path: ['lookIntensity'], value: 0 });
  await call('seek', { time: 2 });
  await quiet();
  const found = await look(places), far = found.map((color, index) => Math.max(...color.map((value, channel) => Math.abs(value - wanted[index][channel]))));
  assert.ok(middle(far) < 10 && far.filter((value) => value > 30).length < 4, `the file differs from the preview: ${far}`);
  await fine();

  }
  if (only !== 'follow') {
  await step('the main thing on a photo');
  if (only === 'photo') await begin('osoba', { seconds: 3 });
  const picture = path.join(work, 'puszka.png');
  await fs.writeFile(picture, Buffer.from(await page.evaluate(async () => { const canvas = new OffscreenCanvas(800, 600), context = canvas.getContext('2d'), sky = context.createLinearGradient(0, 0, 0, 600); sky.addColorStop(0, '#cfd6d8'); sky.addColorStop(1, '#a9b2b4'); context.fillStyle = sky; context.fillRect(0, 0, 800, 600);
    context.fillStyle = 'rgba(0,0,0,.25)'; context.beginPath(); context.ellipse(420, 492, 170, 26, 0, 0, 7); context.fill(); context.fillStyle = '#b5452f'; context.fillRect(290, 170, 240, 320); context.beginPath(); context.ellipse(410, 170, 120, 34, 0, 0, 7); context.fillStyle = '#d8d2c4'; context.fill(); context.fillStyle = '#e8dfc8'; context.fillRect(290, 270, 240, 110);
    const bytes = new Uint8Array(await (await canvas.convertToBlob({ type: 'image/png' })).arrayBuffer()); let text = ''; for (let at = 0; at < bytes.length; at += 0x8000) text += String.fromCharCode(...bytes.subarray(at, at + 0x8000)); return btoa(text); }), 'base64'));
  await call('seek', { time: 0.5 });
  await call('browser', { tab: 'media' });
  await pick([picture], () => button('Jako nakładka').click());
  await until(() => engine.state.film.overlays.length === 1);
  await quiet();
  const photo = { kind: 'overlay', id: await state(() => engine.state.film.overlays[0].id) };
  await call('select', { selection: photo });
  await call('change', { selection: photo, path: ['layout'], value: 'fullscreen' });
  // The photo has come in by then.
  await call('seek', { time: 2 });
  await quiet();
  const [corner] = await look([[0.12, 0.2]]);
  await (await open('Tło zdjęcia')).getByRole('tab', { name: 'Sam obiekt' }).click();
  await until(() => engine.state.film.overlays[0].cutout.mode === 'person');
  await quiet();
  // The window draws it by itself as soon as the thing has been found.
  for (let turn = 0; turn < 40 && near((await seen([[0.12, 0.2]]))[0], corner, 25); turn++) await page.waitForTimeout(250);
  assert.ok(!near((await seen([[0.12, 0.2]]))[0], corner, 25), 'the preview still shows the ground of the photo');
  await shot('43-sam-obiekt');
  const [clear, red] = await look([[0.12, 0.2], [0.51, 0.7]]);
  assert.ok(!near(clear, corner, 25), `the ground of the photo is still there: ${clear}`);
  assert.ok(red[0] > 130 && red[1] < 110, `the thing is gone: ${red}`);
  await fine();

  }
  await step('a sign that follows a thing');
  let way = await begin('puszka', { hasPerson: false });
  const where = (time) => way[Math.round(time * 30)];
  await call('addEffect', { kind: 'mosaic' });
  await until(() => engine.state.film.overlays.length === 1);
  await call('change', { selection: await selected(), path: ['start'], value: 0 });
  await call('stretch', { reach: 'film' });
  await call('seek', { time: 1 });
  const drawAround = async ([x, y, w, h]) => {
    await quiet();
    const { x: left, y: top, width, height } = await page.locator('.outline').boundingBox(), at = (a, b) => [left + a * width, top + b * height];
    await page.mouse.move(...at(x - w * 0.55, y - h * 0.55));
    await page.mouse.down();
    await page.mouse.move(...at(x, y), { steps: 3 });
    await page.mouse.move(...at(x + w * 0.55, y + h * 0.55), { steps: 3 });
  };
  await (await open('Przyklej do obiektu')).getByRole('button', { name: 'Zakryj wskazany obiekt' }).click();
  await until(() => engine.state.desk.tracking === 'attach');
  await drawAround(where(1));
  await shot('44-obrysuj');
  await page.mouse.up();
  await until(() => !engine.state.desk.tracking);
  await quiet();
  await fine();
  // Outlining is one step back, not two.
  const laid = await state(() => engine.state.film.overlays[0]);
  await call('undo');
  await until(() => engine.state.film.overlays[0].transform.keys.length === 0 && engine.state.film.overlays[0].effect.proportion === 0.8, null, 5000);
  await call('redo');
  await until(() => engine.state.film.overlays[0].transform.keys.length, null, 5000);
  assert.deepEqual(await state(() => engine.state.film.overlays[0]), laid);
  const errors = [];
  let sizes = [];
  for (const time of [0, 0.5, 1.5, 2.2, 3, 3.8]) {
    await call('seek', { time });
    await quiet();
    const box = await state(() => engine.state.canvas.elements.find((one) => one.selection.kind === 'overlay')), [x, y] = where(time), [,, w] = where(1);
    errors.push([(box.center[0] - x) / w, (box.center[1] - y) * 720 / 1280 / w]);
    sizes.push(box.transform.scale);
  }
  const rest = await state(() => engine.state.film.overlays[0].transform.keys.length), speed = middle((await state(() => engine.wish('facts'))).follow);
  // It lies upon the thing itself, wherever it stood before.
  const spread = Math.max(...errors.map(([x, y]) => Math.hypot(x, y)));
  console.log(`      following: ${speed.toFixed(0)} ms a step, ${rest} keys, at most ${spread.toFixed(2)} of the thing beside its place, size ${sizes.map((value) => value.toFixed(2))}`);
  assert.ok(rest > 8 && spread < 0.2, `the effect leaves the thing: ${errors}`);
  await call('seek', { time: 3.2 });
  await quiet();
  await shot('45-podaza');

  await step('a thing that leaves the picture');
  way = await begin('puszka ucieka', { hasPerson: false, leaves: 2 });
  await call('addTitle', { text: 'Tu jest' });
  await until(() => engine.state.film.titles.length === 1);
  await call('change', { selection: await selected(), path: ['start'], value: 0 });
  await call('stretch', { reach: 'film' });
  await call('seek', { time: 1 });
  await (await open('Przyklej do obiektu')).getByRole('button', { name: 'Podążaj za położeniem', exact: true }).click();
  await until(() => engine.state.desk.tracking);
  await drawAround(where(1));
  await page.mouse.up();
  await quiet();
  assert.match(await page.locator('.notes').innerText(), /Obiekt był widoczny przez 2,\d s/);
  // Esc puts the box away without doing anything.
  await section('Przyklej do obiektu').getByRole('button', { name: 'Podążaj za położeniem', exact: true }).click();
  await until(() => engine.state.desk.tracking);
  await page.keyboard.press('Escape');
  await until(() => !engine.state.desk.tracking);
  await fine();

  await step('a vertical frame that goes after a person');
  await begin('osoba w pionie', { hasTin: false, seconds: 5 });
  await call('format', { aspect: 'reels' });
  await quiet();
  await call('select', { selection: null });
  await inspector.getByRole('tab', { name: 'Ruch' }).click();
  await section('Kadrowanie').getByRole('button', { name: 'Śledź mówcę w kadrze' }).click();
  await until(() => Object.values(engine.state.film.media)[0].reframePath.length > 5);
  await quiet();
  const path1 = await state(() => Object.values(engine.state.film.media)[0].reframePath);
  // The face stands at 44 % of the width of the photo.
  for (const { time, x } of path1) { const real = 0.05 + 0.1 * time / 5 + 0.44 * 0.96 * 720 / 1280; assert.ok(Math.abs(x - real) < 0.07, `at ${time} s the frame looks at ${x}, the face is at ${real}`); }
  await call('seek', { time: 4.5 });
  await quiet();
  await shot('46-kadr-za-osoba');
  await section('Kadrowanie').getByRole('button', { name: 'Kadr znów na środku' }).click();
  await until(() => !Object.values(engine.state.film.media)[0].reframePath.length);

  await step('a steady picture from a shaking hand');
  way = await begin('trzesie sie', { hasPerson: false, hasTin: false, shakes: 0.012, seconds: 3 });
  await call('select', { selection: { kind: 'clip', id: (await clip()).id } });
  // How much the picture changes from frame to frame
  const unrest = () => page.evaluate(async () => {
    let last = null, sum = 0, count = 0;
    for (let index = 20; index < 32; index++) { await engine.wish('call', { name: 'seek', values: { time: index / 30 } }); const { data } = await engine.wish('pixels', { width: 640, height: 360 }); if (last) { for (let at = 0; at < data.length; at += 4) sum += Math.abs(data[at + 1] - last[at + 1]); count += data.length / 4; } last = data; }
    return sum / count;
  });
  const shaking = await unrest();
  await (await open('Stabilizacja')).locator('label.toggle', { hasText: 'Uspokój obraz' }).click();
  await until(() => engine.state.film.clips[0].stabilization.isOn, null, 300_000);
  await quiet();
  const calm = await unrest();
  await section('Stabilizacja').getByText(/Kadr przybliżony o \d+%/).waitFor();
  await shot('47-stabilizacja');
  console.log(`      steadying: the picture changes by ${shaking.toFixed(2)} before and ${calm.toFixed(2)} after`);
  assert.ok(calm < shaking * 0.5, `the picture still shakes: ${calm} instead of ${shaking}`);
  await fine();
}
