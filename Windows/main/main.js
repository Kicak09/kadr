// The program around the window: one window, its files, the dialogs and the updates.
import { BrowserWindow, app, dialog, ipcMain, nativeTheme, powerSaveBlocker, protocol, session, shell, utilityProcess } from 'electron';
import updater from 'electron-updater';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { Disk, bring as bringFiles, keep, sweepKept } from './files.js';
import { Languages, Voices } from './helper.js';
import { Speech } from './speech.js';
import { Tool } from './tool.js';

const { autoUpdater } = updater;
const PAGE = 'kadr://app/';
/** A release of its own; it is never marked as the latest one, because that is the one for the iPad. */
const UPDATES = 'https://github.com/kicak09/kadr/releases/download/windows/';

protocol.registerSchemesAsPrivileged([{ scheme: 'kadr', privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } }]);
// Chromium keeps a page away from the graphics card for two minutes when the card was lost, and gives the card up after a few times. Kadr begins anew by itself.
for (const word of ['disable-domain-blocking-for-3d-apis', 'disable-gpu-process-crash-limit']) app.commandLine.appendSwitch(word);
const home = process.env.KADR_HOME ?? path.join(process.env.LOCALAPPDATA ?? app.getPath('appData'), 'Kadr');
app.setPath('userData', path.join(home, 'Program'));
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');
// With an old driver Kadr is slow, but it still works. Only our own page runs here.
app.commandLine.appendSwitch('enable-unsafe-webgpu');
app.commandLine.appendSwitch('ignore-gpu-blocklist');
nativeTheme.themeSource = 'dark';

const resources = app.isPackaged ? process.resourcesPath : path.join(app.getAppPath(), 'build');
const library = app.isPackaged ? resources : null, source = path.join(app.getAppPath(), '..');
const kept = new Set();
const keptIn = (isPicture) => path.join(process.env.KADR_KEEP ?? app.getPath(isPicture ? 'pictures' : 'videos'), 'Kadr');
/** What went wrong outside of the window. The report of a problem takes it along. */
const notes = path.join(home, 'bledy.txt'), note = (text) => fs.appendFile(notes, `${new Date().toISOString()} ${text}\n`).catch(() => {});
// Nobody can answer an English window about a line of code. The film goes on, and the reason is written down.
process.on('uncaughtException', (error) => { console.error(error); note(error?.stack ?? error); });
app.on('child-process-gone', (event, { type, reason, exitCode, name }) => { if (reason !== 'clean-exit' && reason !== 'killed') note(`${type} ${name ?? ''} ${reason} ${exitCode}`); });
const inPackage = (inside, outside) => app.isPackaged ? path.join(resources, inside) : path.join(app.getAppPath(), outside);
const parts = { ear: inPackage('speech', `node_modules/sherpa-onnx-${process.platform === 'win32' ? 'win' : process.platform}-x64`), languages: inPackage('languages', 'build/parts/languages'), cleaner: path.join(inPackage('voice', 'build/parts/voice'), 'dpdfnet2_48khz_hr.onnx'),
  tool: path.join(inPackage('tool', 'build/parts/tool'), process.platform === 'win32' ? 'ffmpeg.exe' : 'ffmpeg') };
/** Heavy work has processes of its own. */
const helper = (script, serviceName, places) => () => {
  const child = utilityProcess.fork(path.join(app.getAppPath(), `build/main/${script}.cjs`), [], { serviceName, env: { ...process.env, ...places }, stdio: 'ignore' });
  return { post: (message) => child.postMessage(message), onMessage: (work) => child.on('message', work), onExit: (work) => child.on('exit', work), kill: () => child.kill() };
};
const speech = new Speech({
  folder: path.join(home, 'Model mowy'),
  // A way out of its own, with the proxy settings of Windows. The one of the window stays closed.
  fetch: (address, options) => session.fromPartition('speech').fetch(address, { ...options, credentials: 'omit', cache: 'no-store' }),
  fork: helper('ear', 'Kadr: mowa', { KADR_EAR: parts.ear }),
});
const voice = new Voices(helper('cleaner', 'Kadr: głos', { KADR_EAR: parts.ear, KADR_CLEANER: parts.cleaner }));
const languages = new Languages(helper('interpreter', 'Kadr: języki', { KADR_LANGUAGES: parts.languages }));
const disk = new Disk({ notes,
  speech, voice, languages,
  window: path.join(resources, 'window'), data: path.join(home, 'Dane'), temp: path.join(home, 'Robocze'),
  fixed: library ? { Fonts: path.join(library, 'Fonts'), AudioLibrary: path.join(library, 'AudioLibrary'), '': path.join(library, 'Packs') } : { Fonts: path.join(source, 'Kadr/Resources/Fonts'), AudioLibrary: path.join(source, 'Kadr/Resources/AudioLibrary'), '': path.join(source, 'Packs') },
  /** Finished files lie where people look for them. */
  async keep(file, isPicture) {
    const place = await keep(file, keptIn(isPicture));
    kept.add(place);
    return place;
  },
});

const tool = disk.services.tool = new Tool({ program: parts.tool, disk });
app.on('will-quit', () => tool.rest());

let window = null, waiting = [];

/** Brings files of the user into our own folder. -> their places as the shared code knows them */
async function bring(files) {
  const say = (isCopying) => window?.webContents.send('copying', isCopying);
  if (files.length) say(true);
  try {
    const { list, problems } = await bringFiles(files, disk);
    if (problems.length) window?.webContents.send('trouble', problems.join('\n'));
    return list;
  } finally { if (files.length) say(false); }
}

const FILMS = /\.(kadrfilm|kadrpack)$/i;
const filesIn = (words) => words.filter((word) => FILMS.test(word) && path.isAbsolute(word));
async function offer(files) {
  if (!files.length) return;
  waiting.push(...files);
  if (window?.isWaiting) return;
  const now = waiting;
  waiting = [];
  window?.show();
  window?.webContents.send('open', await bring(now));
}

function open() {
  window = new BrowserWindow({
    width: 1440, height: 900, minWidth: 1000, minHeight: 640, show: false, backgroundColor: '#141414', title: 'Kadr', autoHideMenuBar: true,
    webPreferences: { preload: path.join(app.getAppPath(), 'build/main/preload.cjs'), contextIsolation: true, sandbox: true, nodeIntegration: false, webviewTag: false, spellcheck: false, backgroundThrottling: false, additionalArguments: [`--kadr-version=${app.getVersion()}`], devTools: !app.isPackaged || !!process.env.KADR_TEST },
  });
  window.isWaiting = true;
  window.removeMenu();
  window.once('ready-to-show', () => { if (process.env.KADR_TEST) window.show(); else window.maximize(); });
  const { webContents } = window;
  webContents.setWindowOpenHandler(({ url }) => { if (/^https:\/\//.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  webContents.on('will-navigate', (event) => { if (!event.url.startsWith(PAGE)) event.preventDefault(); });
  // The export of the window before is over, whatever has become of it.
  webContents.on('did-start-loading', () => { stepBack(false); tool.rest(); });
  webContents.on('will-attach-webview', (event) => event.preventDefault());
  webContents.on('did-finish-load', () => webContents.setVisualZoomLevelLimits(1, 1));
  // The window comes back without a question; only when that happens again and again, somebody has to know.
  let gone = [];
  webContents.on('render-process-gone', async (event, { reason, exitCode }) => {
    if (reason === 'clean-exit' || !window) return;
    note(`window ${reason} ${exitCode}`);
    gone = [...gone, Date.now()].filter((time) => time > Date.now() - 180_000);
    if (gone.length > 2) await dialog.showMessageBox(window, { type: 'warning', title: 'Kadr', message: 'Okno Kadru przestaje działać raz za razem.', detail: 'Film jest zapisany. Zamknij inne programy i uruchom ponownie komputer, a potem otwórz Kadr. Szczegóły są w pliku z Pomoc → Zgłoś problem.', buttons: ['Otwórz od nowa'] });
    if (!window) return;
    window.isWaiting = true;
    webContents.once('did-finish-load', () => setTimeout(() => window?.webContents.send('trouble', 'Okno Kadru przestało działać i otworzyło się od nowa. Film jest taki jak przy ostatnim zapisie, kilka sekund wcześniej.'), 4000));
    webContents.reload();
  });
  window.on('close', (event) => { if (window.canClose) return; event.preventDefault(); leave(); });
  // Windows shuts down or the user signs out: there is time for one more save, but not for a question.
  window.on('query-session-end', () => webContents.send('save'));
  window.on('closed', () => { window = null; });
  window.loadURL(PAGE);
}

// MARK: Leaving

let answerOfPage = null;
const askPage = (isSure) => new Promise((done) => { answerOfPage = done; window.webContents.send('leave', isSure); setTimeout(done, 15_000, 'late'); });
/** -> whether the window may close */
async function leave() {
  if (!window || window.isLeaving) return false;
  window.isLeaving = true;
  let answer = await askPage(false);
  if (answer === 'busy') {
    const { response } = await dialog.showMessageBox(window, { type: 'question', title: 'Kadr', message: 'Kadr jeszcze pracuje. Zamknąć go?', detail: 'Projekt jest zapisany. To, co jest w toku, zostanie przerwane, a eksport zacznie się od nowa, gdy otworzysz Kadr.', buttons: ['Zostaw otwarty', 'Zamknij'], defaultId: 0, cancelId: 0 });
    if (!window) return true;
    if (response === 0) { window.isLeaving = false; return false; }
    answer = await askPage(true);
  }
  // Not saved, or no answer at all: only the user may decide to lose something.
  while (window && answer !== 'done') {
    note(`leaving: ${answer}`);
    const isFull = answer === 'unsaved';
    const { response } = await dialog.showMessageBox(window, { type: 'warning', title: 'Kadr', message: isFull ? 'Ostatnie zmiany nie są jeszcze na dysku.' : 'Kadr jeszcze zapisuje film.', detail: isFull ? 'Na dysku brakuje miejsca albo inny program blokuje plik. Zwolnij miejsce i spróbuj ponownie. Jeśli zamkniesz Kadr teraz, zostanie film sprzed ostatnich zmian.' : 'To trwa dłużej niż zwykle. Jeśli zamkniesz Kadr teraz, możesz stracić ostatnie zmiany.', buttons: [isFull ? 'Spróbuj ponownie' : 'Poczekaj', 'Zostaw otwarty', 'Zamknij mimo to'], defaultId: 0, cancelId: 1 });
    if (!window) return true;
    if (response === 1) { window.isLeaving = false; return false; }
    if (response === 2) break;
    answer = await askPage(true);
  }
  if (window) { window.canClose = true; window.close(); }
  return true;
}

// MARK: Wishes of the page

const isOurs = (event) => event.senderFrame?.url.startsWith(PAGE) && event.senderFrame.parent === null;
const handle = (name, work) => ipcMain.handle(name, (event, ...values) => { if (!isOurs(event)) throw new Error('Unknown sender'); return work(...values); });
handle('pick', async (types, isMany) => {
  if (!Array.isArray(types) || !types.every((type) => /^[a-z0-9]{1,8}$/.test(type))) throw new Error('Unknown types');
  // The test cannot use the dialog of the system and leaves its choice in a file.
  if (process.env.KADR_PICK) return bring(JSON.parse(await fs.readFile(process.env.KADR_PICK, 'utf8')));
  const { filePaths } = await dialog.showOpenDialog(window, { filters: [{ name: 'Pliki dla Kadru', extensions: types }], properties: ['openFile', ...(isMany ? ['multiSelections'] : [])] });
  return bring(filePaths);
});
handle('take', (files) => bring(files.filter((file) => typeof file === 'string' && path.isAbsolute(file))));
handle('show', (place) => { if (kept.has(place)) shell.showItemInFolder(place); });
let blocker = null;
/**
 * Chromium lets its graphics process go before all other programs. Without a graphics card that process draws with the processor alone, and during an export
 * another program got a hundredth of its processor. At the lowest priority it gets 95 %, and the film is ready as soon; a little lower was not enough (see the
 * test "share"). With a card the process has little to do itself, and one step back is plenty.
 */
function stepBack(isExporting, hasCard) {
  if (process.platform !== 'win32') return;
  const { PRIORITY_LOW, PRIORITY_BELOW_NORMAL } = os.constants.priority;
  for (const { type, pid } of app.getAppMetrics()) if (type === 'GPU') {
    try { if (isExporting) { earlier.set(pid, earlier.get(pid) ?? os.getPriority(pid)); os.setPriority(pid, hasCard ? PRIORITY_BELOW_NORMAL : PRIORITY_LOW); } else if (earlier.has(pid)) { os.setPriority(pid, earlier.get(pid)); earlier.delete(pid); } } catch { /* The process has just ended. */ }
  }
}
const earlier = new Map();
handle('busy', (isBusy) => {
  if (isBusy && blocker === null) blocker = powerSaveBlocker.start('prevent-app-suspension');
  if (!isBusy && blocker !== null) { powerSaveBlocker.stop(blocker); blocker = null; }
});
handle('stepBack', (isExporting, hasCard) => stepBack(isExporting === true, hasCard !== false));
let isListening = false;
handle('record', (isOn) => { isListening = isOn === true; });
handle('ready', () => { if (!window) return; window.isWaiting = false; const files = waiting; waiting = []; offer(files); });
ipcMain.on('left', (event, answer) => { if (isOurs(event)) { answerOfPage?.(answer); answerOfPage = null; } });

// MARK: Updates, only when they are asked for

Object.assign(autoUpdater, { autoDownload: false, autoInstallOnAppQuit: false, allowDowngrade: false, logger: null });
autoUpdater.on('error', () => {});
handle('lookForUpdate', async () => {
  if (!app.isPackaged) return { state: 'none' };
  autoUpdater.setFeedURL({ provider: 'generic', url: UPDATES });
  const found = await autoUpdater.checkForUpdates();
  return found?.isUpdateAvailable ? { state: 'new', version: found.updateInfo.version } : { state: 'none' };
});
handle('installUpdate', async () => {
  await autoUpdater.downloadUpdate();
  if (await leave()) autoUpdater.quitAndInstall(true, true);
});

// MARK: Start

if (!app.requestSingleInstanceLock()) app.quit();
else {
  app.on('second-instance', (event, words) => { if (!window) return; if (window.isMinimized()) window.restore(); window.focus(); offer(filesIn(words.slice(1))); });
  // An update is put in place after the window has gone.
  app.on('window-all-closed', () => { setTimeout(() => app.quit(), 0); });
  // Otherwise Chromium fetches a dictionary from Google when it starts.
  app.on('session-created', (one) => { one.setSpellCheckerDictionaryDownloadURL('http://127.0.0.1:9/'); one.setSpellCheckerLanguages([]); one.setSpellCheckerEnabled(false); });
  app.whenReady().then(async () => {
    await fs.rm(path.join(home, 'Robocze'), { recursive: true, force: true }).catch(() => {});
    await disk.start();
    for (const isPicture of [false, true]) await sweepKept(keptIn(isPicture)).catch(() => {});
    const own = session.defaultSession;
    // Nothing is allowed but the microphone, only for our own page and only while a commentary is being recorded.
    const isVoice = (contents, permission, kinds, isMain) => isListening && permission === 'media' && isMain && !!window && contents === window.webContents && contents.getURL().startsWith(PAGE) && kinds.length > 0 && kinds.every((kind) => kind === 'audio');
    own.setPermissionRequestHandler((contents, permission, done, details) => done(isVoice(contents, permission, details.mediaTypes ?? [], details.isMainFrame)));
    own.setPermissionCheckHandler((contents, permission, origin, details) => isVoice(contents, permission, [details.mediaType], details.isMainFrame));
    // The window has nothing to look for outside of this computer.
    own.webRequest.onBeforeRequest((details, done) => done({ cancel: !/^(kadr|blob|data|devtools|chrome-extension):/.test(details.url) }));
    protocol.handle('kadr', (request) => new URL(request.url).host === 'app' ? disk.answer(request) : new Response(null, { status: 404 }));
    waiting.push(...filesIn(process.argv.slice(1)));
    open();
  });
}
