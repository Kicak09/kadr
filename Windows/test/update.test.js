// An older installed program updates itself: node test/update.test.js <Kadr.exe> <its version> <the new version> [now or rest]
// "rest" waits until everything of the very first start lies on the disk. Up to 0.1.31 a film had to stand behind the thousand files of the packs, and closing
// earlier than that ended in a question or without the film. Somebody who has used Kadr before has all of them already.
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import fs from 'node:fs/promises';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright-core');
const [program, before, after, manner = Number(process.argv[3].split('.')[2]) > 31 ? 'now' : 'rest'] = process.argv.slice(2), home = await fs.mkdtemp(path.join(os.tmpdir(), 'kadr-update-')), port = 9334;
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
const files = async (folder) => (await fs.readdir(path.join(home, 'Dane', folder), { recursive: true }).catch(() => [])).length;
if (manner === 'rest') {
  for (let turn = 0, last = -1, same = 0; same < 5 || !await files('Documents/Projects'); turn++) { assert.ok(turn < 150, 'the film is saved'); const count = await files('.'); same = count === last ? same + 1 : 0; last = count; await pause(2000); }
  console.log(`everything is on the disk: ${await files('.')} files`);
}
const projects = async () => (await fs.readdir(path.join(home, 'Dane/Documents/Projects'))).filter((name) => name.endsWith('.json'));
const button = (name) => page.getByRole('button', { name });
await button('Pomoc, skróty i aktualizacje').click({ timeout: 60_000 });
await button('Sprawdź aktualizacje').click();
await page.getByText(`Jest nowa wersja: ${after}`).waitFor({ timeout: 60_000 });
console.log('found', after);
const start = Date.now();
await button('Pobierz i zainstaluj').click();
if (await Promise.race([ended, pause(300_000).then(() => 'late')]) === 'late') {
  console.log('windows:', ask(`Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes; foreach ($p in Get-Process Kadr) { foreach ($w in [System.Windows.Automation.AutomationElement]::RootElement.FindAll('Children', (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $p.Id)))) { foreach ($e in $w.FindAll('Descendants', [System.Windows.Automation.Condition]::TrueCondition)) { $e.Current.Name } } }`).split(/\r?\n/).filter(Boolean).slice(0, 60).join(' | '));
  console.log('page:', await Promise.race([page.evaluate(() => document.body.innerText.slice(0, 1500)), pause(5000).then(() => 'no answer')]).catch(String), await files('.'), 'files,', (await projects()).length, 'films');
  assert.fail('the old program does not end');
}
console.log(`loaded and closed after ${Math.round((Date.now() - start) / 1000)} s`);
for (let turn = 0; !(installed().startsWith(after) && Number(running()) > 0); turn++) { assert.ok(turn < 90, `still ${installed()}, running: ${running()}`); await pause(2000); }
console.log(`${installed()} is installed and open after ${Math.round((Date.now() - start) / 1000)} s`);
const [film] = await projects();
assert.ok(film, 'the project is still there');
assert.match(await fs.readFile(path.join(home, 'Dane/Documents/Projects', film), 'utf8'), /Zostaje/);
console.log('the film is as it was');
process.exit(0);
