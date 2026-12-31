// The library on the left: graphics, filters, sounds, media and packs
import { useEffect, useMemo, useRef, useState } from 'preact/hooks';
import { engine, fileAddress, mediaPath, picture, thumbnail, useKadr } from './engine.js';
import { actions, pick } from './host.js';
import { Icon } from './icons.jsx';
import { Templates } from './templates.jsx';
import { Bitmap, Button, Choice, Naming, Picture, Segments, Sheet, Sure, Toggle, minutes } from './parts.jsx';

const TABS = [{ id: 'graphics', name: 'Grafiki' }, { id: 'looks', name: 'Filtry' }, { id: 'sounds', name: 'Dźwięki' }, { id: 'media', name: 'Media' }, { id: 'packs', name: 'Paczki' }];
/** The same words for the search with and without Polish letters */
const plain = (text) => text.toLowerCase().replaceAll('ł', 'l').normalize('NFD').replace(/\p{M}/gu, '');
const matches = (query, ...texts) => { const all = plain(texts.flat().filter(Boolean).join(' ')); return plain(query).split(/\s+/).every((word) => all.includes(word)); };

export function Browser() {
  const { ui } = useKadr('ui'), [query, setQuery] = useState('');
  const tab = ui?.browserTab === 'styles' ? 'looks' : ui?.browserTab ?? 'graphics';
  const Page = { graphics: Graphics, looks: Looks, sounds: Sounds, media: Media, packs: Packs }[tab];
  return <aside class="browser" aria-label="Biblioteka">
    <label class="search"><Icon name="search" size={18} /><input type="search" placeholder="Szukaj w Kadrze" aria-label="Szukaj w Kadrze" value={query} onInput={(event) => setQuery(event.currentTarget.value)} /></label>
    {query.trim() ? <Found query={query.trim()} /> : <>
      <nav class="tabs" role="tablist">{TABS.map(({ id, name }) => <button type="button" role="tab" key={id} aria-selected={id === tab} onClick={() => engine.call('browser', { tab: id })}>{name}</button>)}</nav>
      <Page />
    </>}
  </aside>;
}

/** Draws only as many tiles as fit; the rest follows while scrolling. */
function Tiles({ items, children, class: name = '' }) {
  const [count, setCount] = useState(36), end = useRef();
  useEffect(() => setCount(36), [items]);
  useEffect(() => {
    const watcher = new IntersectionObserver(([{ isIntersecting }]) => isIntersecting && setCount((now) => now + 36), { rootMargin: '500px' });
    watcher.observe(end.current);
    return () => watcher.disconnect();
  }, [items, count]);
  return <><div class={'tiles ' + name}>{items.slice(0, count).map(children)}</div><i ref={end} class="end" /></>;
}

const allGraphics = (packs) => packs.flatMap((pack) => pack.graphics.map((graphic) => ({ ...graphic, pack: pack.id, packName: pack.name })));
/** `mode`: taken for removing, or put in the place of the chosen drawing */
function Graphic({ item, mode = {} }) {
  const { picked, replaced, onPick } = mode, isPicked = picked?.has(item.key);
  const press = () => { if (picked) onPick(item.key); else if (replaced) engine.call('replaceGraphic', { id: replaced, pack: item.pack, graphic: item.id }); else engine.call('addGraphic', { pack: item.pack, graphic: item.id }); };
  return <button type="button" class="tile" title={item.name} aria-pressed={picked ? isPicked : undefined} onClick={press}>
    <span class="ground"><Picture address={fileAddress(item.path)} />{isPicked && <i class="taken"><Icon name="check" size={14} /></i>}{item.moves && <i class="moves"><Icon name="play" size={9} isFilled /></i>}</span><small>{item.name}</small>
  </button>;
}

/** The quiet drawings of one line, which suit nearly every film */
const CALM = 'spokojne linie';

function Graphics() {
  const { library, ui } = useKadr('library', 'ui', 'film'), { film } = engine.state;
  const [shelf, setShelf] = useState('everyday'), [category, setCategory] = useState(null);
  const pack = library?.packs.find((one) => one.id === ui?.graphicPack), shelfOf = ui?.graphicShelf;
  useEffect(() => { if (pack && shelfOf) { setShelf(shelfOf); setCategory(null); } }, [pack?.id, shelfOf]);
  const [look, setLook] = useState(null), [isMoving, setMoving] = useState(false), [picked, setPicked] = useState(null), [replaces, setReplaces] = useState(false), { desk } = useKadr('desk'), chosen = ui?.selection?.kind === 'overlay' && film?.overlays.find((one) => one.id === ui.selection.id && one.isGraphic && !one.effect && !one.chart && !one.writing);
  useEffect(() => { if (!chosen) setReplaces(false); }, [!!chosen]);
  // The effects made of pictures open when they are wanted: the drawings need the room.
  const [hasLights, setLights] = useState(false);
  // Another choice begins at its top.
  const list = useRef();
  useEffect(() => { if (list.current) list.current.scrollTop = 0; }, [category, look, shelf, isMoving, pack?.id]);
  const mode = { picked, replaced: replaces && chosen ? chosen.id : null, onPick: (key) => { const next = new Set(picked); if (!next.delete(key)) next.add(key); setPicked(next); } };
  const items = useMemo(() => {
    const all = allGraphics(pack ? [pack] : library?.packs ?? []);
    if (shelf === 'used') return [];
    return all.filter((item) => (pack || !item.isTwin) && (!isMoving || item.moves) && item.isPicture === (shelf === 'pictures'));
  }, [library, pack, shelf, isMoving]);
  // Styles of drawing on this shelf, the calm one first
  const looks = [...new Set(items.map((item) => item.look).filter(Boolean))].sort((a, b) => (b === CALM) - (a === CALM)), chosenLook = looks.includes(look) ? look : null, drawn = chosenLook ? items.filter((item) => item.look === chosenLook) : items;
  if (!library) return null;
  const kinds = library.categories.filter((one) => drawn.some((item) => item.category === one.id)), shown = category && kinds.some((one) => one.id === category) ? drawn.filter((item) => item.category === category) : drawn;
  const effects = library.packs.flatMap((one) => (pack ? one === pack : true) ? one.effects.map((effect) => ({ ...effect, pack: one.id })) : []);
  const hasLooks = looks.length > 1 || looks.length === 1 && items.some((item) => !item.look);
  return <div class="page">
    {pack && <div class="filter"><span>{pack.name}</span><button type="button" class="small" aria-label="Pokaż wszystkie paczki" onClick={() => engine.call('graphics', { pack: null })}><Icon name="close" size={14} /></button></div>}
    <Segments value={shelf} options={[{ id: 'everyday', name: 'Na co dzień' }, { id: 'pictures', name: 'Obrazki' }, { id: 'used', name: 'W filmie' }]} onChange={(id) => { setShelf(id); setCategory(null); }} />
    {chosen && !picked && shelf !== 'used' && <Toggle label="Zamień zaznaczoną grafikę" value={replaces} onChange={setReplaces} />}
    {picked && <div class="fields"><b>Zaznaczone: {picked.size}</b><div class="pair"><Button class="danger" disabled={!picked.size} onClick={() => { engine.call('removeGraphics', { keys: [...picked] }); setPicked(null); }}>Usuń z biblioteki</Button><Button onClick={() => setPicked(null)}>Anuluj</Button></div></div>}
    {desk?.removal && <div class="fields"><p>{desk.removal}</p><Button icon="undo" onClick={() => engine.call('undoRemoval')}>Cofnij</Button></div>}
    {shelf === 'used' ? <Used /> : <div class="scroll" ref={list}>
      {kinds.length > 1 && <div class="chips"><button type="button" aria-pressed={!category} onClick={() => setCategory(null)}>Wszystkie</button>{shelf === 'everyday' && <button type="button" aria-pressed={isMoving} onClick={() => setMoving(!isMoving)}>Ruchome</button>}{kinds.map((one) => <button type="button" key={one.id} aria-pressed={category === one.id} onClick={() => setCategory(one.id)}>{one.name}</button>)}</div>}
      {shelf === 'everyday' && !category && !picked && !mode.replaced && <><div class="chips plain" role="group" aria-label="Efekty na film"><b>Efekty</b>{effects.length > 0 && <button type="button" aria-expanded={hasLights} aria-pressed={hasLights} onClick={() => setLights(!hasLights)}>Światło i faktury</button>}{library.names.effects.map((one) => <button type="button" key={one.id} onClick={() => engine.call('addEffect', { kind: one.id })}>{one.name}</button>)}
        <button type="button" onClick={() => engine.call('addEffect', { kind: 'blur', sparesPerson: true })}>Rozmyj tło za osobą</button><button type="button" onClick={() => engine.call('freezeFrame')}>Stopklatka</button></div>
        {hasLights && effects.length > 0 && <div class="tiles wide aside">{effects.map((effect) => <button type="button" class="tile" key={effect.pack + effect.id} title={effect.name} onClick={() => engine.call('addPackEffect', { pack: effect.pack, effect: effect.id })}><span class="ground dark"><Picture address={fileAddress(effect.picture)} /></span><small>{effect.name}</small></button>)}</div>}</>}
      {hasLooks && <Choice label="Styl rysunku" value={chosenLook ?? ''} options={[{ id: '', name: 'Wszystkie' }, ...looks.map((id) => ({ id, name: id[0].toUpperCase() + id.slice(1) }))]} onChange={(id) => setLook(id || null)} />}
      {shown.length ? <>{!hasLooks && <h3>{category ? kinds.find((one) => one.id === category)?.name : 'Grafiki'}</h3>}<Tiles items={shown}>{(item) => <Graphic key={item.key} item={item} mode={mode} />}</Tiles></> : <p class="quiet">Nic tu nie ma.</p>}
      {!picked && shown.length > 0 && <Button icon="check" onClick={() => setPicked(new Set())}>Zaznacz kilka do usunięcia</Button>}
      {desk?.removed > 0 && <Button icon="undo" onClick={() => engine.call('restoreGraphics')}>Przywróć usunięte grafiki ({desk.removed})</Button>}
    </div>}
  </div>;
}

/** What is already in the film, as it was finally designed: one more of it at the playhead */
function Used() {
  const { film, desk } = useKadr('film', 'desk'), [list, setList] = useState(null), [, update] = useState(0), markers = desk?.markers ?? 0;
  useEffect(() => { let isCurrent = true; engine.call('used').then((value) => isCurrent && setList(value)); return () => { isCurrent = false; }; }, [film?.modifiedAt, film?.id]);
  if (!list) return <div class="scroll" />;
  const row = (one, isTitle) => { const shown = one.file && !one.file.endsWith('.svg') && picture(`used|${one.file}|${one.time}`, () => engine.wish('thumbnail', { file: one.file, isImage: one.isImage, time: one.isImage ? 0 : one.time, side: 160, isHeight: false }), () => update((count) => count + 1)); return <li class="media" key={one.id}>
    {one.file && <span class="ground">{one.file.endsWith('.svg') ? <Picture address={fileAddress(one.file)} /> : shown && <Bitmap bitmap={shown} />}</span>}
    <div><b>{one.name}</b>{one.count > 1 && <small>{one.count}×</small>}</div>
    <button type="button" class="small" aria-label={`Wstaw jeszcze raz: ${one.name}`} title="Wstaw w miejscu czerwonej linii" onClick={() => engine.call('putUsed', { id: one.id })}><Icon name="add" size={18} /></button>
    {markers > 0 && <button type="button" class="small" aria-label={`Wstaw na znacznikach (${markers}): ${one.name}`} title={`Wstaw na znacznikach (${markers})`} onClick={() => engine.call('putUsed', { id: one.id, atMarkers: true })}><Icon name="marker" size={16} /></button>}
    <button type="button" class="small" aria-label={`Pokaż w filmie: ${one.name}`} title="Pokaż w filmie" onClick={() => engine.call('findUsed', { id: one.id })}><Icon name="eye" size={16} /></button>
    {(isTitle || one.isImage) && <button type="button" class="small" aria-label={`Zapisz w paczce „Moje”: ${one.name}`} title="Zapisz w paczce „Moje”" onClick={() => engine.call('saveUsed', { id: one.id, text: one.name.slice(0, 28) })}><Icon name="star" size={16} /></button>}
  </li>; };
  const isEmpty = !list.overlays.length && !list.titles.length;
  return <div class="scroll"><p class="quiet">{isEmpty ? 'Dodaj grafikę albo tytuł i ustaw je po swojemu. Potem wstawisz je stąd jednym kliknięciem.' : 'Gotowe elementy z Twoimi kolorami i animacją. Kopia pojawi się w miejscu czerwonej linii.'}</p>
    {!isEmpty && <Button onClick={() => engine.call('matchEverything')}>Dopasuj wszystkie kolory do filmu</Button>}
    {list.overlays.length > 0 && <><h3>Grafiki i nakładki</h3><ul class="list">{list.overlays.map((one) => row(one, false))}</ul></>}{list.titles.length > 0 && <><h3>Tytuły</h3><ul class="list">{list.titles.map((one) => row(one, true))}</ul></>}</div>;
}

// MARK: Filters

/** Frame of the film on which the filters are shown */
function useFrame() {
  const { film, timeline } = engine.state, segment = timeline?.segments[Math.floor((timeline.segments.length - 1) / 2)], item = segment && film?.media[segment.media];
  if (!item || item.isMissing) return { width: 240, height: 160 };
  const ratio = item.width / item.height, time = Math.round((segment.sourceStart + segment.sourceEnd) / 2 * 10) / 10;
  return { file: mediaPath(item), isImage: item.kind === 'image', time, width: ratio > 1 ? 240 : Math.round(240 * ratio / 2) * 2, height: ratio > 1 ? Math.round(240 / ratio / 2) * 2 : 240 };
}
function LookTile({ item, frame }) {
  const [, update] = useState(0), { film, ui } = engine.state;
  const card = picture(`look|${frame.file}|${frame.time}|${JSON.stringify(item.look)}`, () => engine.wish('look', { look: item.look, ...frame }), () => update((count) => count + 1));
  const current = ui?.selection?.kind === 'clip' ? film?.clips.find((clip) => clip.id === ui.selection.id)?.look ?? film?.look : film?.look, isChosen = JSON.stringify(current) === JSON.stringify(item.look);
  return <button type="button" class="tile" aria-pressed={isChosen} onClick={() => engine.call('chooseLook', { look: item.look })}><span class="ground dark full">{card && <Bitmap bitmap={card} />}</span><small>{item.name}</small></button>;
}
function Looks() {
  const { library, ui, film } = useKadr('library', 'film', 'ui', 'timeline'), frame = useFrame();
  if (!library || !film) return null;
  const clip = ui?.selection?.kind === 'clip' && film.clips.find((one) => one.id === ui.selection.id);
  return <div class="page scroll">
    <p class="quiet">{clip ? 'Filtr dostanie tylko zaznaczone ujęcie.' : 'Filtr dostanie cały film. Zaznacz ujęcie, żeby zmienić tylko je.'}</p>
    {clip?.look && <Button onClick={() => engine.call('removeShotLook', { id: clip.id })}>Wróć do filtra całego filmu</Button>}
    <h3>Kadr</h3><div class="tiles">{library.looks.map((item) => <LookTile key={item.id} item={item} frame={frame} />)}</div>
    {library.packs.filter((pack) => pack.looks.length).map((pack) => <section key={pack.id}><h3>{pack.name}</h3><div class="tiles">{pack.looks.map((item) => <LookTile key={item.id} item={item} frame={frame} />)}</div></section>)}
    <h3>Style całego filmu</h3>
    <p class="quiet">Styl zmienia kolor, czcionki, ruch i dźwięk naraz. Pauzy wycina tylko w filmie, którego jeszcze nie tniesz. Możesz cofnąć.</p>
    <ul class="list">{library.styles.map((style) => <Style key={style.id} style={style} />)}</ul>
    <Naming label="Zapisz jako mój styl" suggestion={film.name} onName={(text) => engine.call('saveStyle', { text })} />
    <Button icon="folder" onClick={async () => { const files = await pick('style'); if (files) engine.call('importStyle', { files }); }}>Wgraj styl .kadrpreset</Button>
  </div>;
}

function Style({ style }) {
  const { desk } = engine.state;
  return <li><button type="button" class="row" aria-pressed={desk?.style === style.id} onClick={() => engine.call('applyStyle', { style: style.id })}><b>{style.name}</b><small>{style.summary}</small></button>
    {!style.isBuiltIn && <div class="pair"><Button icon="file" onClick={() => engine.call('exportStyle', { style: style.id })}>Zapisz do pliku</Button><Sure label="Usuń styl" question={`Usunąć styl „${style.name}”? Filmy, które go używają, zostają bez zmian.`} onYes={() => engine.call('deleteStyle', { style: style.id })} /></div>}</li>;
}

// MARK: Sounds

function Sound({ sound }) {
  const [isAsking, setAsking] = useState(false);
  const { listening } = engine.state, isPlaying = listening?.playing === sound.id, isTried = listening?.trying === sound.id;
  return <li class="sound">
    <button type="button" class="round" aria-label={isPlaying ? `Zatrzymaj: ${sound.title}` : `Posłuchaj: ${sound.title}`} onClick={() => isPlaying ? engine.call('stopListening') : engine.call('listen', { sound: sound.id })}><Icon name={isPlaying ? 'pause' : 'play'} size={16} isFilled={!isPlaying} /></button>
    <div><b>{sound.title}</b><small>{[sound.mood ?? sound.category, sound.length, sound.author].filter(Boolean).join(' · ')}</small></div>
    <button type="button" class={'small' + (sound.isFavorite ? ' on' : '')} aria-pressed={sound.isFavorite} aria-label={`Ulubiony: ${sound.title}`} onClick={() => engine.call('favorite', { sound: sound.id })}><Icon name="star" size={16} isFilled={sound.isFavorite} /></button>
    {sound.lane === 'music' && engine.state.player?.hasFilm && <button type="button" class={'small' + (isTried ? ' on' : '')} aria-label={`Posłuchaj pod filmem: ${sound.title}`} title="Posłuchaj pod filmem" onClick={() => engine.call('tryUnderVoice', { sound: sound.id })}><Icon name="video" size={16} /></button>}
    <button type="button" class="small" aria-label={`Dodaj do filmu: ${sound.title}`} title="Dodaj do filmu" onClick={() => engine.call('addSound', { sound: sound.id })}><Icon name="add" size={18} /></button>
    {sound.isOwn && <button type="button" class="small" aria-label={`Usuń z biblioteki: ${sound.title}`} title="Usuń z biblioteki" onClick={() => setAsking(true)}><Icon name="trash" size={16} /></button>}
    {isAsking && <Sheet title="Usuwanie dźwięku" onClose={() => setAsking(false)}><p>Usunąć dźwięk „{sound.title}”? Filmy, w których jest, trzeba będzie przed eksportem poprawić. Tego nie można cofnąć.</p><div class="ends"><Button onClick={() => setAsking(false)}>Zostaw</Button><Button class="danger" onClick={() => { setAsking(false); engine.call('deleteSound', { sound: sound.id }); }}>Usuń</Button></div></Sheet>}
  </li>;
}
function Sounds() {
  const { sounds, library } = useKadr('sounds', 'listening', 'library', 'ui'), [shelf, setShelf] = useState('music'), [kind, setKind] = useState(null), list = useRef();
  useEffect(() => { if (list.current) list.current.scrollTop = 0; }, [shelf, kind]);
  if (!sounds || !library) return null;
  const own = shelf === 'favorites' ? sounds.filter((one) => one.isFavorite) : sounds.filter((one) => one.shelf === shelf), kinds = [...new Set(own.map((one) => one.mood ?? one.category))].filter(Boolean).sort((a, b) => a.localeCompare(b, 'pl')), shown = kind ? own.filter((one) => (one.mood ?? one.category) === kind) : own;
  const shelves = [...library.names.shelves.filter((one) => sounds.some((sound) => sound.shelf === one.id)), { id: 'favorites', name: 'Ulubione' }];
  return <div class="page">
    <div class="chips shelves">{shelves.map((one) => <button type="button" key={one.id} aria-pressed={shelf === one.id} onClick={() => { setShelf(one.id); setKind(null); }}>{one.name}</button>)}</div>
    <div class="scroll" ref={list}>
      {kinds.length > 1 && <div class="chips"><button type="button" aria-pressed={!kind} onClick={() => setKind(null)}>Wszystkie</button>{kinds.map((one) => <button type="button" key={one} aria-pressed={kind === one} onClick={() => setKind(one)}>{one}</button>)}</div>}
      <ul class="list">{shown.map((sound) => <Sound key={sound.id} sound={sound} />)}</ul>{!shown.length && <p class="quiet">{shelf === 'favorites' ? 'Oznacz dźwięk gwiazdką, a znajdziesz go tutaj.' : 'Nic tu nie ma.'}</p>}
      <Button icon="file" onClick={() => actions.addSounds(['ambient', 'places'].includes(shelf) ? 'ambient' : ['sfx', 'narration'].includes(shelf) ? shelf : 'music')}>Dodaj dźwięk z dysku</Button></div>
  </div>;
}

// MARK: Media

function Media() {
  const { film, desk } = useKadr('film', 'timeline', 'desk'), [, update] = useState(0);
  if (!film) return null;
  const used = new Set([...film.clips, ...film.overlays].map((one) => one.mediaID)), items = Object.values(film.media).filter((item) => !film.overlays.some((one) => one.mediaID === item.id && one.isGraphic));
  return <div class="page scroll">
    <div class="pair"><Button icon="add" onClick={() => actions.addMedia()}>Do filmu</Button><Button icon="overlays" onClick={() => actions.addMedia('overlay')}>Jako nakładka</Button></div>
    <Button icon="folder" onClick={() => actions.addMedia('library')}>Tylko do biblioteki</Button>
    {!items.length && <p class="quiet">Tu będą nagrania i zdjęcia tego filmu.</p>}
    <ul class="list">{items.map((item) => {
      const card = !item.isMissing && thumbnail(item, item.kind === 'image' ? 0 : Math.min(1, item.duration / 2), 80, () => update((count) => count + 1));
      return <li class="media" key={item.id}>
        <span class="ground dark full">{card && <Bitmap bitmap={card} />}</span>
        <div><b>{item.title}</b><small>{item.isMissing ? 'Brak pliku' : [item.kind === 'image' ? 'zdjęcie' : minutes(item.duration), `${item.width} × ${item.height}`, used.has(item.id) && 'w filmie'].filter(Boolean).join(' · ')}</small></div>
        {item.isMissing ? <Button onClick={async () => { const files = await pick('media', false); if (files) engine.call('relink', { id: item.id, files }); }}>Wskaż plik ponownie</Button> : <>
          <button type="button" class="small" aria-label={`Wstaw do filmu: ${item.title}`} title="Wstaw do filmu" onClick={() => engine.call('placeMedia', { id: item.id, target: 'mainTrack' })}><Icon name="add" size={18} /></button>
          <button type="button" class="small" aria-label={`Wstaw jako nakładkę: ${item.title}`} title="Wstaw jako nakładkę" onClick={() => engine.call('placeMedia', { id: item.id, target: 'overlay' })}><Icon name="overlays" size={16} /></button></>}
        {desk?.missingSounds.includes(item.id) && <Button onClick={async () => { const files = await pick('sounds', false); if (files) engine.call('relinkSound', { id: item.id, files }); }}>Brak dźwięku z rejestratora: wskaż plik</Button>}
        {!used.has(item.id) && <button type="button" class="small" aria-label={`Usuń z projektu: ${item.title}`} title="Usuń z projektu" onClick={() => engine.call('removeMedia', { id: item.id })}><Icon name="trash" size={16} /></button>}
      </li>;
    })}</ul>
  </div>;
}

// MARK: Packs

function TitleTile({ pack, title }) {
  const [, update] = useState(0), { film } = engine.state;
  const made = picture(`title|${film?.aspect}|${pack.id}|${title.id}|${JSON.stringify(title.style)}`, () => engine.wish('title', { pack: pack.id, title: title.id, width: 540 }), () => update((count) => count + 1));
  return <button type="button" class="tile" title={title.name} onClick={() => engine.call('addPackTitle', { pack: pack.id, title: title.id })}><span class="ground dark"><Cut made={made} /></span><small>{title.name}</small></button>;
}
/** The part of the picture with something in it */
function Cut({ made }) {
  const canvas = useRef();
  useEffect(() => {
    if (!made?.bitmap || !canvas.current) return;
    const { bitmap, box } = made, x = Math.max(0, box[0] - 0.03) * bitmap.width, y = Math.max(0, box[1] - 0.02) * bitmap.height, w = Math.min(bitmap.width - x, (box[2] + 0.06) * bitmap.width), h = Math.min(bitmap.height - y, (box[3] + 0.04) * bitmap.height);
    [canvas.current.width, canvas.current.height] = [Math.max(1, Math.round(w)), Math.max(1, Math.round(h))];
    canvas.current.getContext('2d').drawImage(bitmap, x, y, w, h, 0, 0, canvas.current.width, canvas.current.height);
  }, [made]);
  return <canvas ref={canvas} />;
}

/** A new name and removal for everything the person has saved */
function Own({ kind, item }) {
  const change = (text) => engine.call('changeOwn', { kind, template: item.id, item: item.id, ...(text ? { text } : {}) });
  return <div class="own"><Naming icon="text" label="Zmień nazwę" suggestion={item.name} onName={change} /><Sure label="Usuń" question={`Usunąć „${item.name}”? Tego nie można cofnąć.`} onYes={() => change()} /></div>;
}
const OwnList = ({ kind, items }) => items.length > 0 && <details class="ownlist"><summary>Zmień nazwy lub usuń</summary>{items.map((item) => <div key={item.id}><b>{item.name}</b><Own kind={kind} item={item} /></div>)}</details>;

function Packs() {
  const { library, desk, ui, film } = { ...useKadr('library', 'film', 'desk', 'ui') }, [part, setPart] = useState('packs'), [open, setOpen] = useState(null), [deleting, setDeleting] = useState(null), frame = useFrame();
  if (!library) return null;
  const pack = library.packs.find((one) => one.id === open);
  if (pack) return <div class="page scroll">
    <Button class="link" onClick={() => setOpen(null)}>‹ Wszystkie paczki</Button>
    <h2>{pack.name}</h2><p class="quiet">{pack.about}</p>
    {pack.templates.length > 0 && <Button icon="video" onClick={() => { setOpen(null); setPart('templates'); }}>Szablony filmów ({pack.templates.length})</Button>}
    {pack.graphics.length > 0 && <Button icon="graphic" onClick={() => engine.call('graphics', { pack: pack.id })}>Grafiki z tej paczki ({pack.graphics.length})</Button>}
    {pack.titles.length > 0 && <><h3>Tytuły</h3><div class="tiles two">{pack.titles.map((title) => <TitleTile key={title.id} pack={pack} title={title} />)}</div>{pack.isOwn && <OwnList kind="title" items={pack.titles} />}</>}
    {pack.isOwn && <OwnList kind="graphic" items={pack.graphics} />}
    {pack.looks.length > 0 && <><h3>Filtry</h3><div class="tiles">{pack.looks.map((item) => <LookTile key={item.id} item={item} frame={frame} />)}</div>{pack.isOwn && <OwnList kind="look" items={pack.looks} />}</>}
    {pack.styles.length > 0 && <><h3>Style</h3><ul class="list">{library.styles.filter((style) => pack.styles.includes(style.id)).map((style) => <li key={style.id}><button type="button" class="row" onClick={() => engine.call('applyStyle', { style: style.id })}><b>{style.name}</b><small>{style.summary}</small></button></li>)}</ul></>}
    {pack.fonts.length > 0 && <p class="quiet">Czcionki: {pack.fonts.join(', ')}</p>}
    <Button class="danger" icon="trash" onClick={() => { engine.call('consequences', { pack: pack.id }); setDeleting(pack); }}>Usuń paczkę</Button>
    {deleting && <Sheet title={deleting.isOwn ? 'Usunąć paczkę „Moje” ze wszystkim, co w niej jest?' : `Usunąć paczkę „${deleting.name}”?`} onClose={() => setDeleting(null)}><p>{desk?.consequences[deleting.id] ?? 'Sprawdzam, w których filmach jest używana…'}</p>{deleting.isOwn && <p class="warn">Tego nie można cofnąć.</p>}<div class="ends"><Button onClick={() => setDeleting(null)}>Zostaw</Button><Button class="danger" disabled={desk?.consequences[deleting.id] === undefined} onClick={() => { engine.call('deletePack', { pack: deleting.id }); setDeleting(null); setOpen(null); }}>Usuń</Button></div></Sheet>}
  </div>;
  const parts = <Segments value={part} options={[{ id: 'packs', name: 'Paczki' }, { id: 'templates', name: 'Szablony filmów' }]} onChange={setPart} />;
  if (part === 'templates') return <div class="page scroll">{parts}<Templates /></div>;
  return <div class="page scroll">
    {parts}
    <Button icon="add" onClick={actions.addPacks}>Dodaj paczkę z pliku</Button>
    <Toggle label="Nowe elementy w kolorach filmu" value={ui?.matchesFilm} onChange={(isOn) => engine.call('matchesFilm', { isOn })} />
    <ul class="list">{library.packs.map((one) => <li key={one.id}><button type="button" class="row" onClick={() => setOpen(one.id)}><b>{one.name}</b><small>{[one.graphics.length && `grafiki: ${one.graphics.length}`, one.titles.length && `tytuły: ${one.titles.length}`, one.looks.length && `filtry: ${one.looks.length}`, one.sounds && `dźwięki: ${one.sounds}`, one.templates.length && `szablony: ${one.templates.length}`].filter(Boolean).join(' · ')}</small></button></li>)}</ul>
    {library.packs.some((one) => one.isOwn) && <Button icon="file" onClick={() => engine.call('exportOwnPack')}>Zapisz moją paczkę do pliku</Button>}
    {desk?.missingPacks > 0 && <Button icon="undo" onClick={() => engine.call('restorePacks')}>Przywróć paczki Kadru ({desk.missingPacks})</Button>}
    {desk?.removed > 0 && <Button icon="undo" onClick={() => engine.call('restoreGraphics')}>Przywróć usunięte grafiki ({desk.removed})</Button>}
  </div>;
}

// MARK: Search

const tab = (inspector, page = 'edit') => async () => { await engine.call('page', { page }); if (engine.state.ui.selection) await engine.call('select', { selection: null }); engine.call('inspector', { tab: inspector }); };
/** What the program can do, found by the words somebody would use */
const TOOLS = [
  ['Rozmyj tło za osobą', 'blur efekt maska', () => engine.call('addEffect', { kind: 'blur', sparesPerson: true })], ['Zakryj twarz', 'mozaika cenzura efekt', () => engine.call('addEffect', { kind: 'mosaic' })], ['Lupa', 'powiększ efekt', () => engine.call('addEffect', { kind: 'magnify' })],
  ['Stopklatka', 'zatrzymaj obraz klatka', () => engine.call('freezeFrame')], ['Zapisz klatkę jako zdjęcie', 'okładka miniatura', () => engine.call('saveFrame', { withWords: true })], ['Początek i koniec filmu', 'czerń ściemnienie wygaszenie fade', tab('motion')], ['Zbliżenia i przejścia', 'zoom ruch sprężyna', tab('motion')],
  ['Śledź mówcę w kadrze', 'pion rolka kadrowanie', tab('motion')], ['Lektor', 'nagraj głos mikrofon', tab('audio')], ['Popraw głos', 'szum redukcja kompresja', tab('audio')], ['Rytm muzyki', 'uderzenia beat cięcia', tab('audio')], ['Automatyczne odgłosy', 'efekty dźwiękowe', tab('audio')],
  ['Napisy', 'srt tekst mowa', tab('captions')], ['Dobierz kolor sam', 'filtr automatyczny', () => engine.call('autoLook')], ['Koła koloru', 'korekcja cienie światła', tab('color')], ['Porównaj przed i po', 'oryginał', () => engine.call('compare', { split: 0.5 })], ['Pisz na filmie', 'pióro rysik odręcznie', () => engine.call('beginInk')],
];

function Found({ query }) {
  const { library, sounds } = useKadr('library', 'sounds', 'listening', 'film'), frame = useFrame();
  if (!library || !sounds) return null;
  const graphics = allGraphics(library.packs).filter((item) => matches(query, item.name, item.tags, item.packName)), looks = [...library.looks, ...library.packs.flatMap((pack) => pack.looks)].filter((item) => matches(query, item.name));
  const titles = library.packs.flatMap((pack) => pack.titles.filter((title) => matches(query, title.name, title.text)).map((title) => [pack, title])), heard = sounds.filter((sound) => matches(query, sound.title, sound.category, sound.mood, sound.tags)), tools = TOOLS.filter(([name, words]) => matches(query, name, words));
  return <div class="page scroll">
    {tools.length > 0 && <><h3>Funkcje</h3>{tools.slice(0, 5).map(([name, , work]) => <Button key={name} onClick={work}>{name}</Button>)}</>}
    {graphics.length > 0 && <><h3>Grafiki</h3><div class="tiles">{graphics.slice(0, 30).map((item) => <Graphic key={item.key} item={item} />)}</div></>}
    {titles.length > 0 && <><h3>Tytuły</h3><div class="tiles two">{titles.slice(0, 8).map(([pack, title]) => <TitleTile key={pack.id + title.id} pack={pack} title={title} />)}</div></>}
    {looks.length > 0 && <><h3>Filtry</h3><div class="tiles">{looks.slice(0, 12).map((item) => <LookTile key={item.id} item={item} frame={frame} />)}</div></>}
    {heard.length > 0 && <><h3>Dźwięki</h3><ul class="list">{heard.slice(0, 40).map((sound) => <Sound key={sound.id} sound={sound} />)}</ul></>}
    {!tools.length && !graphics.length && !looks.length && !titles.length && !heard.length && <p class="quiet">Nic nie pasuje do „{query}”.</p>}
  </div>;
}
