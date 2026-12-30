// The few things that the page may ask of the program
import { contextBridge, ipcRenderer, webUtils } from 'electron';

const version = process.argv.find((word) => word.startsWith('--kadr-version='))?.split('=')[1] ?? '';
contextBridge.exposeInMainWorld('kadr', {
  version,
  pick: (types, isMany) => ipcRenderer.invoke('pick', types, isMany),
  isOnDisk: (file) => !!webUtils.getPathForFile(file),
  take: (files) => ipcRenderer.invoke('take', files.map((file) => webUtils.getPathForFile(file))),
  show: (place) => ipcRenderer.invoke('show', place),
  busy: (isBusy) => ipcRenderer.invoke('busy', isBusy),
  stepBack: (isExporting, hasCard) => ipcRenderer.invoke('stepBack', isExporting, hasCard),
  record: (isOn) => ipcRenderer.invoke('record', isOn),
  ready: () => ipcRenderer.invoke('ready'),
  lookForUpdate: () => ipcRenderer.invoke('lookForUpdate'),
  installUpdate: () => ipcRenderer.invoke('installUpdate'),
  onLeave: (work) => ipcRenderer.on('leave', async (event, isSure) => { let answer = 'late'; try { answer = await work(isSure); } finally { ipcRenderer.send('left', answer); } }),
  onCopying: (work) => ipcRenderer.on('copying', (event, isCopying) => work(isCopying)),
  onSave: (work) => ipcRenderer.on('save', () => work()),
  onTrouble: (work) => ipcRenderer.on('trouble', (event, text) => work(text)),
  onOpen: (work) => ipcRenderer.on('open', (event, list) => work(list)),
});
