// The page's side of the engine: wishes go to the worker, its news come back, and the sound is played here.
import { useEffect, useRef, useState } from 'preact/hooks';
import { microphone } from './voice.js';

const epoch = () => performance.timeOrigin + performance.now();

class Engine {
  constructor() {
    Object.assign(this, { state: {}, listeners: new Set(), waiting: new Map(), count: 0, anchor: null, kept: new Map(), errors: [] });
  }

  async start(canvas) {
    this.worker = new Worker('/worker.js', { type: 'module' });
    this.worker.onmessage = ({ data }) => this.hear(data);
    this.worker.onerror = (event) => this.fail(event.message);
    const screen = canvas.transferControlToOffscreen();
    return this.wish('start', { canvas: screen, zone: Intl.DateTimeFormat().resolvedOptions().timeZone }, [screen]);
  }

  wish(wish, values = {}, transfer = []) {
    return new Promise((resolve, reject) => {
      const id = ++this.count;
      this.waiting.set(id, { resolve, reject });
      this.worker.postMessage({ id, wish, values }, transfer);
    });
  }
  /** One order for the shared code; a problem is shown to the user. */
  call(name, values = {}) { this.onCall?.(name, values); return this.wish('call', { name, values }).catch((error) => { this.fail(error.message); return null; }); }

  hear(data) {
    if (data.id) {
      const { resolve, reject } = this.waiting.get(data.id);
      this.waiting.delete(data.id);
      if ('error' in data) reject(new Error(data.error)); else resolve(data.result);
      return;
    }
    if (data.event === 'state') {
      this.state = { ...this.state, ...data.news };
      if (data.news.listening) this.listen(data.news.listening);
      this.tell(Object.keys(data.news));
    } else if (data.event === 'play') this.begin(data);
    else if (data.event === 'sound') this.play(data);
    else if (data.event === 'stop') this.stop();
    else if (data.event === 'exporting') window.kadr?.stepBack?.(data.isExporting, data.hasCard);
    else if (data.event === 'kept') { this.kept.set(data.file, data.place); this.tell(['ui']); }
    else if (data.event === 'microphone') this.listenTo(data);
    else if (data.event === 'lost') this.again();
    else if (data.event === 'error') { if (data.isUnsaved) this.unsaved = data.text; this.fail(data.text); }
    // What had no room before lies on the disk now. Other messages stay until somebody has read them.
    else if (data.event === 'saved') { this.errors = this.errors.filter((text) => text !== this.unsaved); this.tell(['errors']); }
  }

  /** After sleep or a new driver the graphics processor is gone: the film is saved and the window begins anew. */
  async again() {
    // A new driver takes the card away several times in a row. Five times in two minutes is a card that is broken.
    const times = JSON.parse(sessionStorage.getItem('again') ?? '[]').filter((time) => Date.now() - time < 120_000);
    await Promise.race([this.wish('leave').catch(() => {}), new Promise((done) => setTimeout(done, 5000))]);
    if (times.length >= 5) { this.fail('Karta graficzna co chwilę przestaje odpowiadać. Film jest zapisany. Uruchom ponownie komputer, a jeśli to nie pomoże, zainstaluj nowszy sterownik karty.'); return; }
    sessionStorage.setItem('again', JSON.stringify([...times, Date.now()]));
    await new Promise((done) => setTimeout(done, times.length * 700));
    // The window begins anew when there is a card again.
    for (let turn = 0; turn < 40 && !await navigator.gpu?.requestAdapter().catch(() => null); turn++) await new Promise((done) => setTimeout(done, 500));
    location.reload();
  }

  fail(text) { if (this.errors.at(-1) !== text) this.errors = [...this.errors.slice(-3), text]; this.tell(['errors']); }
  forgive() { this.errors = []; this.tell(['errors']); }

  tell(names) { for (const listener of [...this.listeners]) listener(names); }

  // MARK: Sound of the film

  wake() {
    this.sound ??= new AudioContext({ sampleRate: 48_000, latencyHint: 'interactive' });
    this.sound.resume();
  }
  async listenTo({ number, order }) {
    this.wake();
    let problem = null;
    try { await microphone(this, order); } catch (error) { console.warn('microphone', error.name, error.message); problem = error.message || 'microphone'; }
    this.wish('heard', { number, problem });
  }

  begin({ turn, rate, isRecording }) {
    this.stop();
    this.wake();
    this.gate = this.sound.createGain();
    // The film runs silently, so that the microphone does not hear it.
    this.isRecording = !!isRecording;
    if (isRecording) this.gate.gain.value = 0;
    this.gate.connect(this.sound.destination);
    Object.assign(this, { turn, rate, base: null });
  }

  play({ turn, at, data }) {
    if (turn !== this.turn) return;
    const { sound } = this;
    if (this.base === null) {
      this.base = sound.currentTime + 0.06 - at;
      const start = epoch() + (0.06 + (sound.outputLatency || sound.baseLatency || 0)) * 1000;
      this.anchor = { start, time: this.state.player.time, rate: this.rate };
      this.wish('anchor', { turn, time: start });
    }
    const buffer = sound.createBuffer(2, data[0].length, 48_000), source = sound.createBufferSource();
    data.forEach((samples, side) => buffer.copyToChannel(samples, side));
    source.buffer = buffer;
    source.connect(this.gate);
    const late = sound.currentTime - (this.base + at);
    if (late < buffer.duration) source.start(Math.max(0, this.base + at), Math.max(0, late));
  }

  stop() {
    this.turn = null;
    this.anchor = null;
    if (!this.gate) return;
    const { gate, sound } = this;
    // A few milliseconds down, so that nothing clicks
    gate.gain.setTargetAtTime(0, sound.currentTime, 0.008);
    setTimeout(() => gate.disconnect(), 80);
    this.gate = null;
  }

  /** Where the playhead is at this moment; the state only says it a few times a second. */
  get time() {
    const { player } = this.state;
    if (!player) return 0;
    if (!player.isPlaying || !this.anchor) return player.time;
    return Math.min(player.duration, Math.max(this.anchor.time, this.anchor.time + (epoch() - this.anchor.start) / 1000 * this.anchor.rate));
  }

  // MARK: A sound of the library

  listen({ sound, changes }) {
    if (changes === this.changes) return;
    this.changes = changes;
    this.listener?.pause();
    this.listener = null;
    if (!sound) return;
    const player = new Audio(fileAddress(sound.file));
    Object.assign(player, { volume: Math.min(1, sound.volume), currentTime: sound.at || 0 });
    player.onended = () => this.call('soundEnded').then(() => this.call('stopListening'));
    player.play().catch((error) => { if (error.name !== 'AbortError') this.fail('Tego dźwięku nie da się odtworzyć.'); });
    this.listener = player;
  }
}

export const engine = new Engine();
export const fileAddress = (path) => '/files?path=' + encodeURIComponent(path);
if (!window.kadr) window.kadr = {};

/** Parts of the state; the component is drawn again when one of them changes. */
export function useKadr(...names) {
  const [, update] = useState(0), wanted = useRef(names);
  useEffect(() => {
    const listener = (changed) => { if (changed.some((name) => wanted.current.includes(name))) update((count) => count + 1); };
    engine.listeners.add(listener);
    update((count) => count + 1);
    return () => engine.listeners.delete(listener);
  }, []);
  return engine.state;
}

// MARK: Pictures for lists

const pictures = new Map(), queue = [];
let running = 0;
function next() {
  while (running < 3 && queue.length) {
    const job = queue.pop();
    running++;
    job().finally(() => { running--; next(); });
  }
}
/** Asks for a picture once and hands it to everybody; the newest wish is answered first. */
export function picture(key, make, ready) {
  const known = pictures.get(key);
  if (known?.value) return known.value;
  if (known) { if (ready) known.ready.add(ready); return null; }
  const entry = { value: null, ready: new Set(ready ? [ready] : []) };
  pictures.set(key, entry);
  if (pictures.size > 900) for (const [old, { value }] of pictures) { if (value) { value.close?.(); pictures.delete(old); } if (pictures.size < 700) break; }
  queue.push(async () => {
    try { entry.value = await make(); } catch { entry.isBroken = true; }
    entry.ready.forEach((work) => work());
    entry.ready.clear();
  });
  next();
  return null;
}
export const forgetPictures = (start) => { for (const key of pictures.keys()) if (key.startsWith(start)) pictures.delete(key); };
export const mediaPath = (item) => '/data/Documents/Media/' + item.fileName;
export const soundPath = (asset) => (asset.origin === 'bundled' ? '/app/AudioLibrary/' : '/data/Documents/UserAudio/') + asset.path;
export const thumbnail = (item, time, side, ready) => picture(`media|${item.fileName}|${time.toFixed(2)}|${side}`, () => engine.wish('thumbnail', { file: mediaPath(item), isImage: item.kind === 'image', time, side, isHeight: true }), ready);
export const wave = (file, ready) => picture(`wave|${file}`, () => engine.wish('wave', { file }), ready);
