// An older installed program updates itself: node test/update.test.js <Kadr.exe> <its version> <the new version>
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import fs from 'node:fs/promises';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright-core');
const [program, before, after] = process.argv.slice(2), home = await fs.mkdtemp(path.join(os.tmpdir(), 'kadr-update-')), port = 9334;
const pause = (time) => new Promise((done) => setTimeout(done, time));
const ask = (script) => execFileSync('powershell', ['-NoProfile', '-Command', script], { encoding: 'utf8', env: { ...process.env, PROGRAM: program } }).trim();
const installed = () => ask('(Get-Item $env:PROGRAM -ErrorAction SilentlyContinue).VersionInfo.ProductVersion');
const running = () => ask('@(Get-Process Kadr -ErrorAction SilentlyContinue).Count');

assert.ok(installed().startsWith(before), `${installed()} is ${before}`);
const child = spawn(program, [`--remote-debugging-port=${port}`], { env: { ...process.env, KADR_TEST: '1', KADR_HOME: home }, stdio: 'inherit' }), ended = new Promise((done) => child.on('exit', done));
let browser, page;
for (let turn = 0; !page; turn++) {
  if (turn > 60) throw new Error('No window');
  browser ??= await chromium.connectOverCDP(`http://127.0.0.1:${port}`).catch(() => undefined);
  page = browser?.contexts()[0].pages().find((one) => one.url().startsWith('kadr://app/'));
  if (!page) await pause(1000);
}
await page.waitForFunction(() => globalThis.engine?.state?.film && engine.state.ui, null, { timeout: 60_000 });
await page.evaluate(() => engine.call('addTitle', { text: 'Zostaje' }));
const button = (name) => page.getByRole('button', { name });
await button('Pomoc, skróty i aktualizacje').click({ timeout: 60_000 });
await button('Sprawdź aktualizacje').click();
await page.getByText(`Jest nowa wersja: ${after}`).waitFor({ timeout: 60_000 });
console.log('found', after);
const start = Date.now();
await button('Pobierz i zainstaluj').click();
assert.notEqual(await Promise.race([ended, pause(420_000).then(() => 'late')]), 'late', 'the old program ends');
console.log(`loaded and closed after ${Math.round((Date.now() - start) / 1000)} s`);
for (let turn = 0; !(installed().startsWith(after) && Number(running()) > 0); turn++) { assert.ok(turn < 90, `still ${installed()}, running: ${running()}`); await pause(2000); }
console.log(`${installed()} is installed and open after ${Math.round((Date.now() - start) / 1000)} s`);
assert.ok((await fs.readdir(path.join(home, 'Dane/Documents/Projects'))).length > 0, 'the project is still there');
process.exit(0);
