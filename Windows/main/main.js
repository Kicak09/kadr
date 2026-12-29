// The program around the window: one window, its files, the dialogs and the updates.
import { BrowserWindow, app, dialog, ipcMain, nativeTheme, powerSaveBlocker, protocol, session, shell, utilityProcess } from 'electron';
import updater from 'electron-updater';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import { Disk } from './files.js';
import { Speech } from './speech.js';

const { autoUpdater } = updater;
const PAGE = 'kadr://app/';
/** A release of its own; it is never marked as the latest one, because that is the one for the iPad. */
const UPDATES = 'https://github.com/kicak09/kadr/releases/download/windows/';
/** More than this is linked instead of copied: the film is there at once and takes no room twice. */
const LINKED = 20 << 20;

protocol.registerSchemesAsPrivileged([{ scheme: 'kadr', privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } }]);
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
const speech = new Speech({
  folder: path.join(home, 'Model mowy'),
  // A way out of its own, with the proxy settings of Windows. The one of the window stays closed.
  fetch: (address, options) => session.fromPartition('speech').fetch(address, { ...options, credentials: 'omit', cache: 'no-store' }),
  fork() {
    const place = app.isPackaged ? path.join(resources, 'speech') : path.join(app.getAppPath(), `node_modules/sherpa-onnx-${process.platform === 'win32' ? 'win' : process.platform}-x64`);
    const child = utilityProcess.fork(path.join(app.getAppPath(), 'build/main/ear.cjs'), [], { serviceName: 'Kadr: mowa', env: { ...process.env, KADR_EAR: place }, stdio: 'ignore' });
    return { post: (message) => child.postMessage(message), onMessage: (work) => child.on('message', work), onExit: (work) => child.on('exit', work), kill: () => child.kill() };
  },
});
const disk = new Disk({
  speech,
  window: path.join(resources, 'window'), data: path.join(home, 'Dane'), temp: path.join(home, 'Robocze'),
  fixed: library ? { Fonts: path.join(library, 'Fonts'), AudioLibrary: path.join(library, 'AudioLibrary'), '': path.join(library, 'Packs') } : { Fonts: path.join(source, 'Kadr/Resources/Fonts'), AudioLibrary: path.join(source, 'Kadr/Resources/AudioLibrary'), '': path.join(source, 'Packs') },
  /** Finished files lie where people look for them. */
  async keep(file, isPicture) {
    const folder = path.join(process.env.KADR_KEEP ?? app.getPath(isPicture ? 'pictures' : 'videos'), 'Kadr'), { name, ext } = path.parse(file);
    await fs.mkdir(folder, { recursive: true });
    for (let number = 1; ; number++) {
      const place = path.join(folder, number === 1 ? name + ext : `${name} (${number})${ext}`);
      try { await (await fs.open(place, 'wx')).close(); } catch (error) { if (error.code === 'EEXIST') continue; throw error; }
      try { await fs.rename(file, place); } catch { await fs.copyFile(file, place); await fs.rm(file, { force: true }); }
      kept.add(place);
      return place;
    }
  },
});

let window = null, waiting = [];

/** Brings files of the user into our own folder. -> their places as the shared code knows them */
async function bring(files) {
  const list = [], say = (isCopying) => window?.webContents.send('copying', isCopying);
  if (files.length) say(true);
  try { for (const file of files) {
    const facts = await fs.stat(file);
    if (!facts.isFile()) continue;
    const name = path.basename(file), place = `/tmp/Import/${randomUUID()}/${name}`, target = disk.real(place, true);
    await fs.mkdir(path.dirname(target), { recursive: true });
    let isThere = false;
    if (facts.size > LINKED) isThere = await fs.link(file, target).then(() => true, () => false);
    if (!isThere) await fs.copyFile(file, target);
    list.push({ path: place, size: facts.size });
  } } finally { if (files.length) say(false); }
  return list;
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
  webContents.on('will-attach-webview', (event) => event.preventDefault());
  webContents.on('did-finish-load', () => webContents.setVisualZoomLevelLimits(1, 1));
  webContents.on('render-process-gone', async (event, { reason }) => {
    if (reason === 'clean-exit' || !window) return;
    await dialog.showMessageBox(window, { type: 'warning', title: 'Kadr', message: 'Okno Kadru przestało działać i otworzy się od nowa.', detail: 'Film zapisuje się na bieżąco, więc nic nie ginie.', buttons: ['Dobrze'] });
    webContents.reload();
  });
  window.on('close', (event) => { if (window.canClose) return; event.preventDefault(); leave(); });
  window.on('closed', () => { window = null; });
  window.loadURL(PAGE);
}

// MARK: Leaving

let answerOfPage = null;
const askPage = (isSure) => new Promise((done) => { answerOfPage = done; window.webContents.send('leave', isSure); setTimeout(done, 8000, 'late'); });
/** -> whether the window may close */
async function leave() {
  if (!window || window.isLeaving) return false;
  window.isLeaving = true;
  let answer = await askPage(false);
  if (answer === 'busy') {
    const { response } = await dialog.showMessageBox(window, { type: 'question', title: 'Kadr', message: 'Kadr jeszcze pracuje. Zamknąć go?', detail: 'To, co jest w toku, zostanie przerwane. Projekt jest zapisany.', buttons: ['Zostaw otwarty', 'Zamknij'], defaultId: 0, cancelId: 0 });
    if (!window) return true;
    if (response === 0) { window.isLeaving = false; return false; }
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
handle('busy', (isBusy) => {
  if (isBusy && blocker === null) blocker = powerSaveBlocker.start('prevent-app-suspension');
  if (!isBusy && blocker !== null) { powerSaveBlocker.stop(blocker); blocker = null; }
});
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
  app.whenReady().then(async () => {
    await fs.rm(path.join(home, 'Robocze'), { recursive: true, force: true }).catch(() => {});
    await disk.start();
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
