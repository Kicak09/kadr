// Windows over the editor: projects, export, crop, format, help
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, picture, useKadr } from './engine.js';
import { actions } from './host.js';
import { Icon } from './icons.jsx';
import { Checks, Kit, useKit } from './publishing.jsx';
import { Series } from './reels.jsx';
import { Fillers, Storage, Versions } from './whole.jsx';
import { Bitmap, Button, Choice, Section, Segments, Sheet, Slider, Sure, TextField, Toggle, minutes, size } from './parts.jsx';

const day = (time) => new Date(time * 1000).toLocaleDateString('pl-PL', { day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' });

export function Projects({ onClose }) {
  const { projects, film } = useKadr('projects', 'film'), [deleting, setDeleting] = useState(null), [, update] = useState(0);
  // The open film is saved first, so that the list shows it as it is now.
  useEffect(() => { engine.call('refreshProjects'); }, []);
  const [older, setOlder] = useState(null);
  if (!projects) return null;
  const go = async (name, values) => { await engine.call(name, values); onClose(); };
  const card = (one) => one.picture && picture(`media|${one.picture.file}|cover`, () => engine.wish('thumbnail', { file: one.picture.file, isImage: one.picture.isImage, time: 0.5, side: 240, isHeight: false }), () => update((count) => count + 1));
  return <Sheet title="Projekty" isWide onClose={onClose}>
    <div class="current"><label>Nazwa tego filmu<TextField label="Nazwa filmu" value={film.name} onChange={(text) => engine.call('renameProject', { text })} /></label>
      <Button icon="update" onClick={() => engine.call('saveAsFile')}>Zapisz jako plik .kadrfilm</Button></div>
    <div class="pair"><Button class="light" icon="add" onClick={() => go('newProject')} data-first>Nowy film</Button><Button icon="folder" onClick={async () => { if (await actions.openFilm()) onClose(); }}>Otwórz plik .kadrfilm</Button></div>
    <ul class="projects">{projects.list.map((one) => { const isCurrent = one.id === projects.current, cover = card(one); return <li key={one.id} class={isCurrent ? 'now' : ''}>
      <button type="button" class="open" onClick={() => isCurrent ? onClose() : go('openProject', { id: one.id })}><span class="ground dark full">{cover ? <Bitmap bitmap={cover} /> : <Icon name="video" size={28} />}</span><b>{one.name}</b><small>{isCurrent ? 'Otwarty teraz' : day(one.modified)} · {minutes(one.duration)} · {size(one.bytes)}</small></button>
      <div><button type="button" class="small" aria-expanded={older === one.id} aria-label={`Wersje z poprzednich dni: ${one.name}`} title="Wersje z poprzednich dni" onClick={() => setOlder(older === one.id ? null : one.id)}><Icon name="undo" size={16} /></button><button type="button" class="small" aria-label={`Zrób kopię: ${one.name}`} title="Zrób kopię" onClick={() => engine.call('duplicateProject', { id: one.id })}><Icon name="copy" size={16} /></button><button type="button" class="small" aria-label={`Usuń projekt: ${one.name}`} title="Usuń" onClick={() => setDeleting(one)}><Icon name="trash" size={16} /></button></div>
    </li>; })}</ul>
    {older && <div class="fields"><b>{projects.list.find((one) => one.id === older)?.name}</b><Versions id={older} isSaid onOpen={onClose} /></div>}
    <Storage />
    {deleting && <div class="question" role="alertdialog" aria-label="Usuwanie projektu"><p>Usunąć „{deleting.name}”? Tego nie można cofnąć.</p><div class="ends"><Button onClick={() => setDeleting(null)}>Zostaw</Button><Button class="danger" onClick={() => { engine.call('deleteProject', { id: deleting.id }); setDeleting(null); }}>Usuń projekt</Button></div></div>}
  </Sheet>;
}

const CODECS = [
  { id: 'h264', name: 'H.264 (działa wszędzie)', hint: 'Najlepszy wybór do publikowania.' },
  { id: 'hevc', name: 'HEVC (mniejszy plik)', hint: 'Podobna jakość, plik mniejszy o prawie jedną trzecią. Jeśli karta graficzna nie zapisuje HEVC, robi to procesor i eksport trwa dłużej.' },
  { id: 'master', name: 'ProRes (do dalszej obróbki)', hint: 'Duży plik dla DaVinci Resolve, Premiere i Final Cut. Do publikowania wybierz H.264.' },
];
const remembered = () => CODECS.find(({ id }) => id === localStorage.getItem('kadr.codec'))?.id ?? 'h264';

/** Subtitles in another language, made on this computer */
function Languages() {
  const { desk } = useKadr('desk'), [language, setLanguage] = useState('en');
  return <><Choice label="Napisy .srt w innym języku" value={language} options={LANGUAGES} onChange={setLanguage} />
    <Button disabled={desk?.isTranslating} onClick={() => engine.call('translate', { language })}>{desk?.isTranslating ? 'Tłumaczę…' : 'Przetłumacz i zapisz'}</Button>
    <p class="quiet">Tłumaczy Kadr, na tym komputerze i bez internetu. Przejrzyj wynik przed publikacją.</p></>;
}
const LANGUAGES = [['en', 'Angielski'], ['de', 'Niemiecki'], ['es', 'Hiszpański'], ['fr', 'Francuski'], ['it', 'Włoski'], ['uk', 'Ukraiński']].map(([id, name]) => ({ id, name }));

export function Export({ onClose, isSeries }) {
  const [kit, again] = useKit(), { reels } = useKadr('reels'), series = reels?.films.length > 1;
  const { film, ui, timeline } = useKadr('ui', 'film', 'timeline'), [codec, setCodec] = useState(remembered), [is4K, set4K] = useState(false), [quality, setQuality] = useState(16), [levelsSound, setLevels] = useState(true), [bytes, setBytes] = useState(null);
  useEffect(() => { let isCurrent = true; engine.call('exportSize', { codec, is4K, quality }).then((value) => isCurrent && setBytes(value)); return () => { isCurrent = false; }; }, [codec, is4K, quality, timeline]);
  const isEmpty = !timeline?.duration, start = () => { localStorage.setItem('kadr.codec', codec); engine.call('export', { codec, is4K, quality, levelsSound }); onClose(); };
  const shot = timeline?.segments.findLast((one) => one.start <= engine.time + 0.001) ?? timeline?.segments[0], here = shot && film?.media[shot.media];
  const side = film ? [film.canvas.width * (is4K ? 2 : 1), film.canvas.height * (is4K ? 2 : 1)] : [0, 0];
  return <Sheet title="Eksport" isWide={!isEmpty} onClose={onClose}><div class={isEmpty ? '' : 'halves'}><div>
    <Segments value={is4K ? '4k' : 'hd'} options={[{ id: 'hd', name: '1080p' }, { id: '4k', name: '4K' }]} onChange={(id) => { set4K(id === '4k'); setQuality(id === '4k' ? 40 : 16); }} />
    <Choice label="Format" value={codec} options={CODECS} onChange={setCodec} />
    <p class="quiet">{codec === 'master' ? 'Film MOV (ProRes 422 i dźwięk bez kompresji)' : `Film MP4 (${codec === 'hevc' ? 'HEVC' : 'H.264'} i AAC)`}, {side[0]} × {side[1]}, {film?.frameRate} kl./s{bytes ? `, około ${size(bytes)}` : ''}</p>
    <p class="quiet">{CODECS.find((one) => one.id === codec).hint}</p>
    {codec !== 'master' && <Slider label="Jakość" min={is4K ? 20 : 6} max={is4K ? 80 : 30} step={1} rest={is4K ? 40 : 16} value={quality} show={(value) => `${Math.round(value)} Mb/s`} onChange={setQuality} />}
    <Toggle label="Wyrównaj dźwięk do −14 LUFS" value={levelsSound} onChange={setLevels} />
    {!isSeries && <Checks kit={kit} onClose={onClose} />}
    {isSeries && series && <Section title="Kilka filmów naraz"><Series settings={{ codec, is4K, quality, levelsSound }} onClose={onClose} /></Section>}
    <Button class={(isSeries ? '' : 'light ') + 'big'} data-first={!isSeries || undefined} disabled={isEmpty} onClick={start}>{isSeries ? 'Eksportuj tylko otwarty film' : 'Eksportuj film'}</Button>
    {isEmpty && <p class="quiet">Najpierw dodaj nagranie.</p>}
    {timeline?.cues.length > 0 && <Section title="Same napisy"><div class="pair"><Button onClick={() => { engine.call('exportText', { extension: 'srt' }); onClose(); }}>Napisy .srt</Button><Button onClick={() => { engine.call('exportText', { extension: 'vtt' }); onClose(); }}>Napisy .vtt</Button></div><Languages /></Section>}
    {!isEmpty && !isSeries && <Section title="Dla innych programów" isOpen={false}>
      <Button onClick={() => { engine.call('exportText', { extension: 'fcpxml' }); onClose(); }}>Lista cięć .fcpxml</Button>
      <p class="quiet">Do DaVinci Resolve i Final Cut. Przenosi cięcia, nakładki i głośność. Ściszanie muzyki pod głosem, wygaszenia i przesunięty dźwięk trzeba tam ustawić jeszcze raz. Nagrania zostają w Kadrze, więc nie usuwaj projektu, dopóki pracujesz na tej liście.</p>
    </Section>}
    {here?.kind === 'video' && !isSeries && <Section title="Sam dźwięk nagrania" isOpen={false}>
      <Button onClick={() => { engine.call('swapSound'); onClose(); }}>Podmień dźwięk w „{here.title}”</Button>
      <p class="quiet">Całe nagranie spod czerwonej linii, bez cięć, z poprawionym głosem. Obraz jest kopiowany bez ponownej kompresji, więc nie traci jakości, a plik MOV powstaje szybko. Warstwa Dolby Vision nie przechodzi, zostaje zwykły HDR.</p>
    </Section>}
    {!isSeries && series && <Section title="Kilka filmów naraz" isOpen={false}><Series settings={{ codec, is4K, quality, levelsSound }} onClose={onClose} /></Section>}
    {ui.finished.length > 0 && <Section title="Gotowe pliki"><Finished files={ui.finished} removes /></Section>}
  </div>{!isEmpty && <div><Kit kit={kit} again={again} /></div>}</div></Sheet>;
}

/** The beginning and the end say most: the disk and the name of the file. The rest is in the title. */
export function shortPath(path, most = 46) {
  if (path.length <= most) return path;
  const mark = path.includes('\\') ? '\\' : '/', name = path.slice(path.lastIndexOf(mark)), room = most - 1;
  if (name.length >= room - 6) return path.slice(0, 6) + '…' + path.slice(-(room - 6));
  return path.slice(0, room - name.length) + '…' + name;
}

export function Finished({ files, removes, isShort }) {
  return <ul class="list">{files.map((file) => { const place = engine.kept.get(file.path); return <li class="media" key={file.id}><div><b title={file.name}>{shortPath(file.name, 40)}</b><small title={place}>{place ? isShort ? shortPath(place, 32) : `Zapisane: ${shortPath(place)}` : file.isSaved ? 'Zapisane w folderze Kadr' : 'Zapisuję w folderze Kadr…'}{file.loudness !== undefined && !isShort ? ` · ${file.loudness.toFixed(1).replace('.', ',').replace('-', '−')} LUFS` : ''}</small></div>
    {window.kadr?.show && place && <Button icon="folder" onClick={() => window.kadr.show(place)}>Pokaż w folderze</Button>}
    {removes && place && <button type="button" class="small" aria-label={`Usuń z listy: ${file.name}`} title="Usuń z listy. Plik w folderze Kadr zostaje." onClick={() => engine.call('deleteFinished', { id: file.id })}><Icon name="close" size={16} /></button>}</li>; })}</ul>;
}

export function Format({ onClose }) {
  const { film, library } = useKadr('film', 'library'), seen = new Set(), names = { youtube: 'YouTube', reels: 'Rolki', portrait: 'Post', square: 'Kwadrat', classic: 'Klasyczny', cinema: 'Kino' }, current = library.aspects.find((one) => one.id === film.aspect);
  return <Sheet title="Format filmu" onClose={onClose}><div class="formats">{library.aspects.filter((one) => { const shape = one.width + 'x' + one.height; return !seen.has(shape) && seen.add(shape); }).map((one) => <button type="button" key={one.id} aria-pressed={one.width === current?.width && one.height === current?.height} onClick={() => { engine.call('format', { aspect: one.id }); onClose(); }}>
    <i style={{ width: 54 * Math.min(1, one.ratio), height: 54 / Math.max(1, one.ratio) }} /><b>{ratioName(one)}</b><small>{names[one.id] ?? one.title}</small></button>)}</div>
    {film.aspectIsAutomatic && <p class="quiet">Teraz: automatycznie, według pierwszego nagrania.</p>}
    {film.canvas.height > film.canvas.width && film.clips.some((clip) => { const media = film.media[clip.mediaID]; return media?.kind === 'video' && media.width > media.height; }) && <Button onClick={() => { engine.call('reframe'); onClose(); }}>Śledź mówcę w kadrze</Button>}</Sheet>;
}
export function ratioName({ width, height }) {
  const known = [[9, 16], [16, 9], [4, 5], [1, 1], [4, 3], [21, 9], [3, 4]].find(([a, b]) => Math.abs(a / b - width / height) < 0.03);
  return known ? known.join(':') : (width / height).toFixed(2).replace('.', ',') + ':1';
}

// MARK: Crop

export function Crop({ target, onClose }) {
  const { film } = engine.state, [area, setArea] = useState(target.area ?? { x: 0, y: 0, width: 1, height: 1 }), [shape, setShape] = useState('free'), [bitmap, setBitmap] = useState(null), box = useRef(), hand = useRef();
  const selection = useRef(engine.state.ui.selection).current, source = target.width / target.height, own = film.canvas.width / film.canvas.height, LEAST = 0.08;
  useEffect(() => { engine.wish('thumbnail', { file: target.file, isImage: target.isImage, time: target.time, side: 900, isHeight: false }).then(setBitmap, (error) => engine.fail(error.message)); }, []);
  const ratio = { free: null, film: own, square: 1, wide: 16 / 9, tall: 9 / 16 }[shape];
  function choose(id) {
    setShape(id);
    const wanted = { film: own, square: 1, wide: 16 / 9, tall: 9 / 16 }[id];
    if (!wanted) return;
    const width = Math.min(1, wanted / source), height = Math.min(1, source / wanted);
    setArea({ x: (1 - width) / 2, y: (1 - height) / 2, width, height });
  }
  const point = (event) => { const place = box.current.getBoundingClientRect(); return [(event.clientX - place.left) / place.width, (event.clientY - place.top) / place.height]; };
  function down(event) {
    event.currentTarget.setPointerCapture(event.pointerId);
    hand.current = { from: point(event), area, corner: event.target.dataset.corner };
  }
  function move(event) {
    const now = hand.current;
    if (!now) return;
    const [x, y] = point(event), [dx, dy] = [x - now.from[0], y - now.from[1]], old = now.area;
    if (!now.corner) { setArea({ ...old, x: Math.min(1 - old.width, Math.max(0, old.x + dx)), y: Math.min(1 - old.height, Math.max(0, old.y + dy)) }); return; }
    const isRight = now.corner.includes('e'), isBottom = now.corner.includes('s'), fixedX = isRight ? old.x : old.x + old.width, fixedY = isBottom ? old.y : old.y + old.height;
    const roomX = isRight ? 1 - fixedX : fixedX, roomY = isBottom ? 1 - fixedY : fixedY;
    let width = Math.min(roomX, Math.max(LEAST, old.width + (isRight ? dx : -dx))), height = Math.min(roomY, Math.max(LEAST, old.height + (isBottom ? dy : -dy)));
    if (ratio) { height = width * source / ratio; if (height > roomY) { height = roomY; width = height * ratio / source; } }
    setArea({ x: isRight ? fixedX : fixedX - width, y: isBottom ? fixedY : fixedY - height, width, height });
  }
  const share = (value) => value * 100 + '%', view = source > 1 ? { width: 'min(100%, 720px)' } : { width: `min(100%, ${Math.round(480 * source)}px)` };
  return <Sheet title="Kadruj" isWide onClose={onClose}>
    <Segments value={shape} options={[{ id: 'free', name: 'Dowolnie' }, { id: 'film', name: `Jak film (${ratioName(film.canvas)})` }, { id: 'square', name: '1:1' }, { id: 'wide', name: '16:9' }, { id: 'tall', name: '9:16' }]} onChange={choose} />
    <div class="crop" ref={box} style={{ ...view, aspectRatio: String(source) }}>{bitmap && <Bitmap bitmap={bitmap} />}
      <div class="shade" style={{ clipPath: `polygon(evenodd, 0 0, 100% 0, 100% 100%, 0 100%, 0 0, ${[[0, 0], [1, 0], [1, 1], [0, 1], [0, 0]].map(([a, b]) => `${share(area.x + a * area.width)} ${share(area.y + b * area.height)}`).join(', ')})` }} />
      <div class="area" style={{ left: share(area.x), top: share(area.y), width: share(area.width), height: share(area.height) }} onPointerDown={down} onPointerMove={move} onPointerUp={() => { hand.current = null; }} onPointerCancel={() => { hand.current = null; }}>{['nw', 'ne', 'sw', 'se'].map((corner) => <i key={corner} class={corner} data-corner={corner} />)}</div></div>
    <p class="quiet">Przeciągnij rogi albo przesuń ramkę. Inny kształt niż format filmu zostanie pokazany w całości, z tłem dookoła.</p>
    <div class="ends"><Button onClick={() => { setShape('free'); setArea({ x: 0, y: 0, width: 1, height: 1 }); }}>Cały kadr</Button><Button class="light" onClick={() => { engine.call('crop', { selection, area }); onClose(); }}>Gotowe</Button></div>
  </Sheet>;
}

// MARK: Help and updates

/** What happened in the program, written down on this computer only; nothing is sent. */
function Journal({ onClose }) {
  const { desk } = useKadr('desk'), [text, setText] = useState(''), { scan, guide = [] } = desk ?? {}, isRunning = !!scan?.isRunning, done = guide.filter((one) => one.isDone).length;
  useEffect(() => () => { if (engine.state.desk?.scan?.isRunning) engine.call('stopScan'); }, []);
  return <Section title="Zgłoś problem" isOpen={false}>
    <p class="quiet">Kadr zapisuje zacięcia, błędy i czas działania. Plik trafi do folderu Kadr w Twoim folderze Wideo; nie ma w nim nagrań ani tekstu, a nazwy projektów i plików są usunięte. Wyślesz go samodzielnie osobie, która pomaga Ci z programem.</p>
    <textarea rows="3" aria-label="Co Ci przeszkadzało?" placeholder="Na przykład: podgląd rwał przy napisach…" value={text} onInput={(event) => setText(event.currentTarget.value)} />
    <Button class="light" disabled={isRunning || desk?.isWorking} onClick={() => engine.call('scan', { text })}>{isRunning ? 'Sprawdzam…' : 'Sprawdź ten komputer i zapisz plik'}</Button>
    <p class="quiet" aria-live="polite">{isRunning ? 'Zostaw to okno otwarte. Zamknięcie przerywa sprawdzanie.' : 'Trwa kilka minut. Używa pierwszych sekund otwartego filmu i niczego w nim nie zmienia.'}</p>
    {scan?.results.length > 0 && <ul class="results">{scan.results.map((one) => <li key={one.title} class={one.state}><Icon name={one.state === 'passed' ? 'check' : one.state === 'failed' ? 'close' : 'eye'} size={16} /><span><b>{one.title}</b><small>{one.detail}</small></span></li>)}</ul>}
    <Button icon="file" disabled={isRunning} onClick={() => { engine.call('journal', { text }); onClose(); }}>Tylko dziennik, bez sprawdzania</Button>
    {guide.length > 0 && <details class="guide"><summary>Co wypróbować ({done} z {guide.length})</summary><ul class="results">{guide.map((one) => <li key={one.name} class={one.isDone ? 'passed' : 'skipped'}><Icon name={one.isDone ? 'check' : 'play'} size={16} /><span><b>{one.name}</b><small>{one.how}</small></span></li>)}</ul></details>}
  </Section>;
}

const KEYS = [['Spacja', 'odtwórz lub zatrzymaj'], ['← →', 'klatka w lewo lub w prawo'], ['Shift + ← →', 'sekunda'], ['↑ ↓', 'poprzednie i następne cięcie'], ['S', 'podziel'], ['Q, W', 'utnij przed linią, utnij po linii'], ['Delete, X', 'usuń'], ['Ctrl + Z, Ctrl + Y', 'cofnij, ponów'], ['Ctrl + C, V, D', 'kopiuj, wklej, powiel'], ['Ctrl + Shift + V', 'wklej sam wygląd'], ['Ctrl + A', 'zaznacz wszystko'], ['Ctrl + 1 … 5', 'strony: Montaż, Tekst, Kolor, Dźwięk, Rolka'], ['J, K, L', 'cofnij o 3 sekundy, zatrzymaj, graj szybciej'], ['Prawy przycisk na osi', 'co można zrobić w tym miejscu'], ['M', 'znacznik'], ['+ −', 'przybliż, oddal oś czasu'], ['0', 'cały film na osi'], ['F', 'duży podgląd'], ['B, I, T', 'pokaż lub schowaj: biblioteka, ustawienia, oś czasu'], ['Ctrl + I', 'dodaj nagrania'], ['Ctrl + E', 'eksport'], ['Kółko myszy', 'przewijanie; z Ctrl przybliżanie, z Shift ścieżki'], ['Pióro', 'przesuwa film cztery razy dokładniej']];
export function Help({ onClose }) {
  const [update, setUpdate] = useState({ state: 'idle' });
  const look = async () => { setUpdate({ state: 'looking' }); try { setUpdate(await window.kadr.lookForUpdate()); } catch { setUpdate({ state: 'failed' }); } };
  const install = async () => { setUpdate({ ...update, state: 'loading' }); try { await window.kadr.installUpdate(); } catch { setUpdate({ state: 'failed' }); } };
  const [licences, setLicences] = useState(null), [isSure, setSure] = useState(false), { speech } = useKadr('speech');
  const { film } = useKadr('film');
  return <Sheet title="Kadr na Windows" onClose={onClose}>
    {window.kadr?.lookForUpdate && <Section title="Aktualizacje"><p>Zainstalowana wersja: {window.kadr.version}</p>
      {update.state === 'new' ? <><p>Jest nowa wersja: {update.version}</p><Button class="light" onClick={install}>Pobierz i zainstaluj</Button></> : <Button disabled={update.state === 'looking' || update.state === 'loading'} onClick={look}>Sprawdź aktualizacje</Button>}
      <p class="quiet" aria-live="polite">{{ looking: 'Sprawdzam…', loading: 'Pobieram. Kadr zapisze film, zamknie się i otworzy w nowej wersji.', none: 'Masz najnowszą wersję.', failed: 'Nie udało się. Potrzebny jest internet; spróbuj jeszcze raz za chwilę.' }[update.state] ?? 'Projekty zostają. Kadr łączy się z internetem tylko po naciśnięciu tego przycisku.'}</p></Section>}
    {speech?.isReady && <Section title="Rozpoznawanie mowy"><p>Model mowy jest na tym komputerze i zajmuje 670 MB. Nagrania nigdzie nie są wysyłane.</p>
      {isSure ? <><p>Usunąć go? Nowe napisy będą wymagały internetu i ponownego pobrania {speech.megabytes} MB.</p><div class="pair"><Button class="danger" onClick={() => { setSure(false); engine.call('deleteModel'); }}>Usuń model</Button><Button onClick={() => setSure(false)}>Zostaw</Button></div></> : <Button onClick={() => setSure(true)}>Usuń model mowy</Button>}</Section>}
    <Section title="Skróty"><dl class="keys">{KEYS.map(([key, text]) => <><dt>{key}</dt><dd>{text}</dd></>)}</dl></Section>
    {film && <Fillers film={film} />}
    <Journal onClose={onClose} />
    <Section title="Licencje" isOpen={false}>{licences ? <pre>{licences}</pre> : <Button onClick={() => fetch('/licences.txt').then((answer) => answer.text()).then(setLicences)}>Pokaż licencje</Button>}</Section>
  </Sheet>;
}
