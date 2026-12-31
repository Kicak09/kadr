// The windows of the studio: borders moved by hand, windows put away and brought back, the usual layout, small windows of Kadr
import assert from 'node:assert/strict';

export async function layout(page, { call, state, until, button, shot, fine, step, canStart }) {
  const box = (name) => page.locator(name).first().boundingBox(), kept = () => state(() => JSON.parse(localStorage.getItem('kadr.layout')));
  const border = async (part, x, y, isLast = false) => {
    const place = page.locator(`.border.of-${part}`), { x: left, y: top, width, height } = await (isLast ? place.last() : place.first()).boundingBox(), from = [left + width / 2, top + height / 2];
    await page.mouse.move(...from); await page.mouse.down();
    await page.mouse.move(from[0] + x / 2, from[1] + y / 2, { steps: 3 }); await page.mouse.move(from[0] + x, from[1] + y, { steps: 3 });
    await page.waitForTimeout(100); await page.mouse.up(); await page.waitForTimeout(150);
  };
  const near = (value, wanted, text) => assert.ok(Math.abs(value - wanted) <= 3, `${text}: ${value}, not ${wanted}`);
  /** No button of the bars stands outside the window or under another one. */
  const inside = async (text) => assert.deepEqual(await state(() => [...document.querySelectorAll('.bar button, .tools button, .strip')].filter((one) => {
    const { left, right, top, bottom, width } = one.getBoundingClientRect(), hit = document.elementFromPoint((left + right) / 2, (top + bottom) / 2);
    return width && (left < 0 || top < 0 || right > innerWidth + 1 || bottom > innerHeight + 1 || !(one.contains(hit) || hit?.contains(one)));
  }).map((one) => one.getAttribute('aria-label') ?? one.textContent)), [], text);

  await step('windows: borders');
  if (await page.locator('.veil').count()) await page.keyboard.press('Escape');
  await state(() => localStorage.removeItem('kadr.layout'));
  const before = { library: await box('.browser'), settings: await box('.inspector'), desk: await box('.desk'), stage: await box('.stage') };
  assert.equal(await button('Przywróć układ podstawowy').count(), 0);
  await border('library', 90, 0);
  near((await box('.browser')).width, before.library.width + 90, 'library');
  await border('settings', -40, 0);
  near((await box('.inspector')).width, before.settings.width + 40, 'settings');
  await border('desk', 0, 70);
  near((await box('.desk')).height, before.desk.height - 70, 'timeline');
  await border('desk', 0, -20, true);
  near((await box('.desk')).height, before.desk.height - 50, 'timeline from below the tools');
  near((await box('.stage')).height, before.stage.height + 50, 'picture');
  await inside('moved borders');
  await shot('73-okna-przesuniete');

  await step('windows: put away and brought back');
  await border('settings', 600, 0);
  assert.ok(!await page.locator('.inspector').isVisible());
  assert.deepEqual((await kept()).hidden, ['settings']);
  await button('Pokaż: Ustawienia').click();
  near((await box('.inspector')).width, before.settings.width + 40, 'settings keep their size');
  for (const key of ['b', 'i', 't']) await page.keyboard.press(key);
  assert.equal(await page.locator('.strip').count(), 3);
  await inside('everything put away');
  await shot('74-sam-podglad');
  await call('page', { page: 'edit' });
  // The picture fills the room that was given to it.
  await until(() => { const stage = document.querySelector('.stage').getBoundingClientRect(); return stage.width > innerWidth - 60; });
  await button('Grafika').click();
  await page.locator('.browser').waitFor();
  assert.deepEqual((await kept()).hidden, ['settings', 'desk']);
  await page.getByRole('navigation').getByRole('button', { name: 'Tekst', exact: true }).click();
  await page.locator('.desk').waitFor();
  await page.getByRole('navigation').getByRole('button', { name: 'Montaż', exact: true }).click();

  await step('windows: library over the whole height, the usual layout');
  await button('Okna').click();
  await page.getByRole('menuitemcheckbox', { name: 'Biblioteka na całą wysokość' }).click();
  await page.locator('.windows .away').click({ position: { x: 5, y: 300 } });
  const [tall, tools] = [await box('.browser'), await box('.tools')];
  near(tall.y + tall.height, await state(() => innerHeight), 'library to the bottom');
  near(tools.x, tall.width, 'tools beside the library');
  await inside('tall library');
  await shot('75-biblioteka-na-cala-wysokosc');
  // What is chosen waits for the next start.
  assert.equal((await kept()).isTall, true);
  if (canStart) { await page.reload(); await until(() => window.engine?.isReady && engine.state.library?.packs.length >= 11); }
  near((await box('.browser')).height, tall.height, 'after a start');
  const size = page.viewportSize();
  if (size) {
    for (const [width, height] of [[1000, 640], [1130, 700], [1600, 900]]) { await page.setViewportSize({ width, height }); await page.waitForTimeout(200); await inside(`${width} × ${height}, tall library`); assert.ok((await box('.stage')).width >= 230); await shot(`76-okna-${width}`); }
    await page.setViewportSize(size);
  }
  await button('Przywróć układ podstawowy').click();
  await page.waitForTimeout(200);
  for (const [part, name] of [['library', '.browser'], ['settings', '.inspector'], ['desk', '.desk'], ['stage', '.stage']]) for (const side of ['x', 'y', 'width', 'height']) near((await box(name))[side], before[part][side], `${part} ${side}`);
  // The drawings are seen at once, without scrolling and without moving anything.
  await call('graphics', { pack: null });
  await page.locator('.browser').getByRole('tab', { name: 'Na co dzień' }).click();
  await page.waitForTimeout(200);
  const first = await state(() => document.querySelector('.browser .tiles:not(.aside) .tile').getBoundingClientRect().top), bottom = await state(() => document.querySelector('.browser').getBoundingClientRect().bottom);
  // A window as on a laptop; in the least one they are a short movement away.
  if (await state(() => innerHeight) >= 780) assert.ok(bottom - first >= 80, `only ${Math.round(bottom - first)} points of the drawings are seen`);
  await button('Światło i faktury').click();
  assert.ok(await page.locator('.browser .tiles.aside .tile').count() > 3);
  await button('Światło i faktury').click();
  // The choices move away with the list: the first one can be reached without looking for it.
  await page.locator('.browser .scroll').first().evaluate((list) => { list.scrollTop = 200; });
  const list = await box('.browser .scroll'), library = await box('.browser');
  assert.ok(list.height > library.height * 0.55, `the list has ${list.height} of ${library.height}`);
  await fine();
}
