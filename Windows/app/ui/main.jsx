import { options, render } from 'preact';
import { useEffect, useRef, useState } from 'preact/hooks';
import { Browser } from './browser.jsx';
import { engine, useKadr } from './engine.js';
import { actions, pick } from './host.js';
import { Icon } from './icons.jsx';
import { InkBar, inkKey } from './ink.jsx';
import { Border, LayoutMenu, Strip, arrange, layout } from './layout.jsx';
import { Inspector } from './inspector.jsx';
import { Recording } from './narration.jsx';
import { Button, Segments, minutes } from './parts.jsx';
import { Cover, Reels, StepBar, Takes } from './reels.jsx';
import { Crop, Export, Finished, Format, Help, Projects, ratioName } from './sheets.jsx';
import { Stage } from './stage.jsx';
import { TemplateSheet } from './templates.jsx';
import { Timeline } from './timeline.jsx';
import { AgainQuestion, Words } from './words.jsx';

// Plain numbers in styles are pixels.
const before = options.vnode;
options.vnode = (node) => {
  const style = typeof node.type === 'string' && node.props.style;
  if (style && typeof style === 'object') node.props.style = Object.fromEntries(Object.entries(style).map(([name, value]) => [name, typeof value === 'number' && value !== 0 ? value + 'px' : value]));
  before?.(node);
};

const PAGES = [['edit', 'Montaż'], ['text', 'Tekst'], ['color', 'Kolor'], ['sound', 'Dźwięk'], ['reel', 'Rolka']];

function App() {
  const { ui, film, projects, errors, ink, places, reels } = { ...useKadr('ui', 'film', 'projects', 'errors', 'job', 'ink', 'places', 'reels', 'layout'), errors: engine.errors };
  const canvas = useRef(), [isReady, setReady] = useState(false), [problem, setProblem] = useState(null), [sheet, setSheet] = useState(null), [crop, setCrop] = useState(null), [isLarge, setLarge] = useState(false), [isOver, setOver] = useState(null), [hasText, setHasText] = useState(true), [size, setSize] = useState([innerWidth, innerHeight]);
  const latest = useRef();
  latest.current = { sheet: sheet || crop || places?.isOpen, isLarge, setLarge, setSheet };

  useEffect(() => {
    engine.start(canvas.current).then(() => { engine.isReady = true; setReady(true); window.kadr?.ready?.(); }, (error) => setProblem(error.message));
    engine.openCrop = async () => { const target = await engine.call('cropTarget'); if (target) setCrop(target); };
    engine.open = (name, values) => setSheet({ name, ...values });
    const keys = (event) => shortcut(event, latest.current);
    window.addEventListener('keydown', keys);
    const measure = () => setSize([innerWidth, innerHeight]);
    window.addEventListener('resize', measure);
    return () => { window.removeEventListener('keydown', keys); window.removeEventListener('resize', measure); };
  }, []);
  useEffect(() => {
    window.kadr?.onLeave?.(async (isSure) => {
      if (!engine.isReady) return 'done';
      if (engine.state.job?.job && !isSure) return 'busy';
      if (engine.state.job?.job) await engine.call('cancelJob');
      return await engine.wish('leave') ? 'done' : 'unsaved';
    });
    window.kadr?.onSave?.(() => { if (engine.isReady) engine.wish('leave'); });
    window.kadr?.onTrouble?.((text) => engine.fail(text));
    window.kadr?.onCopying?.((isCopying) => { engine.isCopying = isCopying; engine.tell(['copying']); });
    window.kadr?.onOpen?.(async (list) => { await engine.wish('files', { list }); for (const { path } of list) await engine.call(path.toLowerCase().endsWith('.kadrpack') ? 'importPacks' : 'open', { files: [path] }); });
  }, []);
  // Long work goes on when nobody touches the computer.
  const { job } = engine.state, isBusy = !!(job?.job || job?.import);
  useEffect(() => { window.kadr?.busy?.(isBusy); }, [isBusy]);
  useEffect(() => { document.title = film?.name ? `${film.name} – Kadr` : 'Kadr'; }, [film?.name]);

  const drag = {
    onDragOver: (event) => { if (![...event.dataTransfer.types].includes('Files')) return; event.preventDefault(); setOver(event.target.closest?.('.timeline, .browser') ? 'part' : 'film'); },
    onDragLeave: (event) => { if (!event.relatedTarget) setOver(null); },
    onDrop: (event) => { event.preventDefault(); setOver(null); const files = [...event.dataTransfer.files]; if (files.length) actions.drop(files, event.target.closest?.('.browser') ? 'library' : 'mainTrack'); },
  };
  const name = sheet?.name ?? sheet, close = () => setSheet(null), isRecording = ui?.recording !== undefined, isBusyHand = !!ink || isRecording, hasPanel = ui?.page === 'text' || ui?.page === 'reel', place = reels?.ready.findIndex((one) => one.id === film?.id) ?? -1;
  // What is read while speaking stands in the place of the timeline.
  const isWhole = isLarge && !isRecording, chosen = isRecording ? { ...layout.now, hidden: layout.now.hidden.filter((part) => part !== 'desk') } : ink ? { ...layout.now, isTall: false } : layout.now, rooms = arrange(chosen, size), off = (part) => !isWhole && chosen.hidden.includes(part), { left, right, bottom, tools, tall } = rooms;
  const grid = isWhole ? undefined : { gridTemplateColumns: `${left}px minmax(0, 1fr) ${right}px`, gridTemplateRows: `52px minmax(0, 1fr) ${tools}px ${bottom}px`, gridTemplateAreas: tall ? '"bar bar bar" "left stage right" "left tools tools" "left desk desk"' : '"bar bar bar" "left stage right" "tools tools tools" "desk desk desk"' };
  return <div class={'app' + (isWhole ? ' large' : '') + (ink ? ' writing' : '') + (isRecording ? ' speaking' : '') + ['library', 'settings', 'desk'].map((part) => off(part) ? ` no-${part}` : '').join('')} style={grid} {...(isBusyHand ? {} : drag)}>
    <header class="bar" inert={isBusyHand}>
      <Button icon="projects" class="plain" disabled={!projects} onClick={() => setSheet('projects')}>Projekty</Button>
      <strong class="name" title={film?.name}>{film?.name}</strong>
      {film && <Button icon="format" class="format" onClick={() => setSheet('format')}>Format {ratioName(film.canvas)}</Button>}
      <nav class="pages">{ui && PAGES.map(([id, name]) => <button type="button" key={id} aria-current={ui.page === id ? 'page' : undefined} onClick={() => { setHasText(true); turnTo(id); }}>{name}</button>)}</nav>
      <LayoutMenu />
      <button type="button" class="plain" aria-label="Pomoc, skróty i aktualizacje" title="Pomoc, skróty i aktualizacje" onClick={() => setSheet('help')}><Icon name="more" /></button>
      <button type="button" class="plain" aria-label="Cofnij" title="Cofnij (Ctrl + Z)" disabled={!ui?.canUndo} onClick={() => engine.call('undo')}><Icon name="undo" /></button>
      <button type="button" class="plain" aria-label="Ponów" title="Ponów (Ctrl + Y)" disabled={!ui?.canRedo} onClick={() => engine.call('redo')}><Icon name="redo" /></button>
      <Button class="light" disabled={!isReady} onClick={() => setSheet('export')}>Eksport</Button>
    </header>
    <main><div class="side" inert={isBusyHand}><Browser /></div><Stage canvasRef={canvas} /><div class="side" inert={isBusyHand}><Inspector /></div></main>
    {!isWhole && !ink && <>
      {off('library') && <Strip part="library" />}{off('settings') && <Strip part="settings" />}{off('desk') && <Strip part="desk" />}
      <Border part="library" places={rooms} style={{ left: left - 3, top: 52, bottom: tall ? 0 : bottom + tools }} />
      <Border part="settings" places={rooms} style={{ right: right - 3, top: 52, bottom: bottom + tools }} />
      {[tools, 0].map((above) => <Border key={above ? 'over' : 'under'} part="desk" places={rooms} style={{ left: tall ? left : 0, right: 0, bottom: bottom + above - 3 }} />)}
    </>}
    {ink ? <InkBar /> : <Tools width={isWhole ? size[0] : rooms.row} isOff={isRecording} onLarge={() => setLarge(!isLarge)} isLarge={isLarge} />}
    <div class={'desk' + (hasPanel && !hasText ? ' line' : '') + (rooms.row < 1120 ? ' narrow' : '')} inert={!!ink}><Timeline />{isRecording ? <Recording /> : hasPanel && !isLarge && <>
      {hasText && (ui.page === 'reel' ? <Reels /> : <Words />)}<div class="turn"><Segments value={hasText ? 'text' : 'line'} options={[{ id: 'text', name: ui.page === 'reel' ? 'Rolki' : 'Tekst' }, { id: 'line', name: 'Oś czasu' }]} onChange={(id) => setHasText(id === 'text')} /></div></>}
      {place >= 0 && !reels.isOrigin && !isBusyHand && <StepBar place={place} ready={reels.ready} count={reels.count} />}</div>
    {isOver && <div class="drop"><b>Upuść tutaj</b></div>}
    {!isReady && !problem && <div class="start"><b>Kadr</b><span>Otwieram…</span></div>}
    {problem && <div class="start"><b>Kadr nie może się uruchomić</b><span>{problem}</span></div>}
    <Notes errors={errors} />
    <AgainQuestion />
    {name === 'projects' && <Projects onClose={close} />}
    {name === 'export' && <Export isSeries={sheet.isSeries} onClose={close} />}
    {name === 'format' && <Format onClose={close} />}
    {name === 'help' && <Help onClose={close} />}
    {name === 'takes' && <Takes onClose={close} />}
    {name === 'cover' && <Cover ids={sheet.ids} onClose={close} />}
    {places?.isOpen && !sheet && <TemplateSheet key={film.id} />}
    {crop && <Crop target={crop} onClose={() => setCrop(null)} />}
  </div>;
}

function turnTo(page) {
  engine.call('page', { page });
  // The words and the reels stand there.
  if (page === 'text' || page === 'reel') layout.show('desk');
  if (page !== 'edit' && engine.state.ui.selection) engine.call('select', { selection: null });
  if (page === 'color') engine.call('browser', { tab: 'looks', isQuiet: true });
  if (page === 'sound') engine.call('browser', { tab: 'sounds', isQuiet: true });
}

function Tools({ width, onLarge, isLarge, isOff }) {
  const { ui, player, film } = useKadr('ui', 'player', 'film', 'timeline'), hasFilm = player?.hasFilm, [isAdding, setAdding] = useState(false), [isLooking, setLooking] = useState(false), { desk } = useKadr('desk'), places = desk?.places ?? [], before = (isOn) => () => engine.call('original', { isOn });
  const tool = (icon, name, work, isOn = true, title = name) => <button type="button" class="tool" aria-label={name} title={title} disabled={!isOn} onClick={work}><Icon name={icon} /><span>{name}</span></button>;
  const call = (name, values) => () => engine.call(name, values), isShot = ui?.selection && ['clip', 'overlay'].includes(ui.selection.kind);
  return <div class={'tools' + (width < 1330 ? ' tight' : '') + (width < 1130 ? ' tiny' : '') + (width < 985 ? ' double' : '')} role="toolbar" aria-label="Narzędzia" inert={isOff}>
    <div class="group">
      <div class="holder">{tool('add', 'Dodaj', () => setAdding(!isAdding), !!ui)}
        {isAdding && <><div class="away" onPointerDown={() => setAdding(false)} /><div class="menu up" onClick={() => setAdding(false)}><Button icon="video" onClick={() => actions.addMedia()}>Film na koniec, zdjęcie nad film</Button><Button icon="overlays" onClick={() => actions.addMedia('overlay')}>Nakładka w tym miejscu</Button><Button icon="music" onClick={() => actions.addSounds()}>Dźwięk z dysku</Button><Button icon="captions" onClick={() => actions.addWords()} disabled={!film?.clips.length}>Napisy z pliku SRT lub VTT</Button><Button icon="video" onClick={async () => { const files = await pick('films', false); if (files) engine.call('addCamera', { files }); }} disabled={!film?.clips.length} title="To samo wydarzenie nagrane drugą kamerą, zrównane po dźwięku">Druga kamera</Button><Button icon="pen" onClick={() => engine.call('beginInk')} disabled={!hasFilm}>Pisz na filmie</Button><Button icon="format" onClick={() => engine.call('beginInk', { board: true })} disabled={!hasFilm}>Pisz na tablicy</Button><Button icon="voice" onClick={() => engine.call('record')} disabled={!film?.clips.length}>Nagraj lektora</Button></div></>}</div>
      {tool('graphic', 'Grafika', call('graphics', { pack: null }), !!ui)}{tool('text', 'Tytuł', call('addTitle', { text: 'Nowy tytuł' }), !!ui)}{tool('sound', 'Dźwięk', call('browser', { tab: 'sounds' }), !!ui)}
    </div>
    <div class="group">
      {tool('crop', 'Kadruj', () => engine.openCrop(), hasFilm && (isShot || !ui.selection), 'Kadruj zaznaczone ujęcie')}{tool('split', 'Podziel', call('split'), hasFilm, 'Podziel (S)')}{tool('before', 'Utnij przed', call('trimHere', { isStart: true }), hasFilm, 'Utnij przed linią (Q)')}{tool('after', 'Utnij po', call('trimHere', { isStart: false }), hasFilm, 'Utnij po linii (W)')}
      {tool('trash', 'Usuń', call('delete'), !!ui?.selection || ui?.picked.length > 0, 'Usuń (Delete)')}{tool('copy', 'Kopiuj', call('copy'), !!ui?.selection || hasFilm, 'Kopiuj (Ctrl + C)')}{tool('paste', 'Wklej', call('paste'), ui?.canPaste, 'Wklej (Ctrl + V)')}{tool('marker', 'Znacznik', call('marker'), hasFilm, 'Znacznik (M)')}
      {ui && <button type="button" class="tool" aria-pressed={ui.isPicking} title="Zaznacz kilka elementów" onClick={call('pick', { ids: ui.selection?.id ? [ui.selection.id] : [] })}><Icon name="check" /><span>{ui.isPicking ? `Wybrane: ${ui.picked.length}` : 'Zaznacz'}</span></button>}
    </div>
    <div class="group transport">
      <button type="button" aria-label="Poprzednie cięcie" title="Poprzednie cięcie (↑)" disabled={!hasFilm} onClick={call('jump', { direction: -1 })}><Icon name="first" /></button><button type="button" aria-label="Klatka w lewo" title="Klatka w lewo (←)" disabled={!hasFilm} onClick={call('step', { frames: -1 })}><Icon name="back" /></button>
      <button type="button" class="play" aria-label={player?.isPlaying ? 'Zatrzymaj' : 'Odtwórz'} title="Spacja" disabled={!hasFilm} onClick={call('toggle')}><Icon name={player?.isPlaying ? 'pause' : 'play'} size={28} isFilled={!player?.isPlaying} /></button>
      <button type="button" class="tempo" title="Tempo odtwarzania" disabled={!hasFilm} onClick={call('tempo')}>{player?.tempo ?? '1×'}</button>
      <button type="button" aria-label="Klatka w prawo" title="Klatka w prawo (→)" disabled={!hasFilm} onClick={call('step', { frames: 1 })}><Icon name="forward" /></button><button type="button" aria-label="Następne cięcie" title="Następne cięcie (↓)" disabled={!hasFilm} onClick={call('jump', { direction: 1 })}><Icon name="last" /></button>
      <Clock />
    </div>
    <div class="group end">
      <div class="holder"><button type="button" class="tool" aria-label="Widok" aria-expanded={isLooking} title="Porównywanie, znaczniki i pola aplikacji" disabled={!hasFilm} onClick={() => setLooking(!isLooking)}><Icon name="eye" /><span>Widok</span></button>
        {isLooking && <><div class="away" onPointerDown={() => setLooking(false)} /><div class="menu up right look">
          <button type="button" aria-pressed={desk?.split !== undefined} onClick={() => { engine.call('compare', desk?.split === undefined ? { split: 0.5 } : {}); setLooking(false); }}><Icon name="mirror" size={16} />{desk?.split === undefined ? 'Porównaj przed i po' : 'Zakończ porównanie'}</button>
          <button type="button" aria-pressed={!!desk?.showsOriginal} title="Przytrzymaj, żeby zobaczyć nagranie bez zmian koloru" onPointerDown={before(true)} onPointerUp={before(false)} onPointerLeave={() => desk?.showsOriginal && before(false)()} onPointerCancel={before(false)} onContextMenu={(event) => event.preventDefault()} onKeyDown={(event) => event.key === 'Enter' && !event.repeat && before(!desk?.showsOriginal)()}><Icon name="eye" size={16} />Przytrzymaj: przed</button>
          <button type="button" aria-pressed={ui.showsSafeZones} onClick={call('safeZones')}><Icon name="format" size={16} />Pola zasłaniane przez aplikacje</button>
          {places.length > 0 && <h3>Przejdź do</h3>}{places.map((place) => <button type="button" key={place.id} onClick={() => { engine.call('seek', { time: place.time }); setLooking(false); }}><Icon name="marker" size={16} />{minutes(place.time + 0.02)} {place.name}</button>)}
        </div></>}</div>
      <button type="button" class={'tool' + (isLarge ? ' on' : '')} aria-pressed={isLarge} title="Duży podgląd (F)" onClick={onLarge}><Icon name="large" /><span>Podgląd</span></button>
      <button type="button" aria-label="Pokaż cały film na osi czasu" title="Cały film (0)" onClick={call('showWhole')}><Icon name="fit" /></button><button type="button" aria-label="Oddal oś czasu" title="Oddal (−)" onClick={call('zoomBy', { factor: 0.7 })}><Icon name="zoomOut" /></button><button type="button" aria-label="Przybliż oś czasu" title="Przybliż (+)" onClick={call('zoomBy', { factor: 1.43 })}><Icon name="zoomIn" /></button>
    </div>
  </div>;
}

function Clock() {
  const now = useRef(), all = useRef();
  useEffect(() => {
    let frame, last = '';
    const code = (time, rate) => { const frames = Math.round(time * rate); return [Math.floor(frames / rate / 60), Math.floor(frames / rate) % 60, frames % rate].map((part) => String(part).padStart(2, '0')).join(':'); };
    const loop = () => {
      const rate = engine.state.film?.frameRate ?? 30, text = code(engine.time, rate), whole = code(engine.state.player?.duration ?? 0, rate);
      if (last !== text + whole) { last = text + whole; now.current.textContent = text; all.current.textContent = whole; }
      frame = requestAnimationFrame(loop);
    };
    loop();
    return () => cancelAnimationFrame(frame);
  }, []);
  return <div class="clock" title="minuty : sekundy : klatki"><time ref={now} /><small ref={all} /></div>;
}

/** Work in progress, short messages and finished files */
function Notes({ errors }) {
  // Over an empty film it would cover the button for the first recording.
  const { ui, job, film } = useKadr('ui', 'job', 'film', 'copying'), note = ui?.note, finished = ui?.showsFinished && film?.clips.length ? ui.finished.slice(0, 1) : [];
  useEffect(() => { if (!note) return; const timer = setTimeout(() => engine.call('closeNote'), 6000); return () => clearTimeout(timer); }, [note?.text]);
  // The note belongs to the film that was open; over the next one it would only cover the preview.
  const shown = useRef(film?.id);
  useEffect(() => { if (shown.current && film?.id !== shown.current && engine.state.ui?.showsFinished) engine.call('hideFinished'); shown.current = film?.id; }, [film?.id]);
  const work = (one, cancel) => one && <div class="note" role="status"><div><b>{one.title}</b>{one.detail && <small>{one.detail}</small>}<progress max="1" value={one.progress ?? undefined} aria-label={one.title} /></div><Button onClick={() => engine.call(cancel)}>Przerwij</Button></div>;
  // An open window leaves as much room as the messages take.
  const place = useRef();
  useEffect(() => {
    const observer = new ResizeObserver(() => document.documentElement.style.setProperty('--notes', `${place.current?.offsetHeight ?? 0}px`));
    observer.observe(place.current);
    return () => observer.disconnect();
  }, []);
  return <div class="notes" aria-live="polite" ref={place}>
    {engine.isCopying && <div class="note" role="status"><div><b>Kopiuję pliki</b><progress aria-label="Kopiuję pliki" /></div></div>}
    {work(job?.import, 'cancelImport')}{work(job?.job, 'cancelJob')}
    {finished.length > 0 && <div class="note ready"><header><b>Plik gotowy</b><Button onClick={() => engine.call('hideFinished')}>Schowaj</Button></header><Finished files={finished} isShort /></div>}
    {ui?.message && <div class="note"><p>{ui.message}</p><Button onClick={() => engine.call('closeMessage')}>Dobrze</Button></div>}
    {note && <div class="note"><p>{note.text}</p>{ui.canResumeInk && <Button onClick={() => engine.call('resumeInk')}>Wróć do pisania</Button>}{note.undoes && <Button onClick={() => { engine.call('undo'); engine.call('closeNote'); }}>Cofnij</Button>}</div>}
    {errors.length > 0 && <div class="note problem"><p>{errors.at(-1)}</p><Button onClick={() => engine.forgive()}>Dobrze</Button></div>}
  </div>;
}

function shortcut(event, { sheet, isLarge, setLarge, setSheet }) {
  if (sheet || !engine.state.ui || event.defaultPrevented) return;
  if (engine.state.ink) { inkKey(event); return; }
  if (engine.state.ui.recording !== undefined) { if ([' ', 'Enter', 'Escape'].includes(event.key)) { event.preventDefault(); if (!event.repeat) engine.call('record'); } return; }
  const { target } = event, isText = target.matches?.('textarea, select, input:not([type=range]):not([type=checkbox]):not([type=color])');
  if (isText) { if (event.key === 'Escape') target.blur(); return; }
  const isSlider = target.matches?.('input[type=range]'), key = event.key.length === 1 ? event.key.toLowerCase() : event.key;
  if (isSlider && key.startsWith('Arrow')) return;
  // A focused button is pressed with Enter; the space bar always belongs to the film.
  const work = event.ctrlKey || event.metaKey ? {
    z: () => engine.call(event.shiftKey ? 'redo' : 'undo'), y: () => engine.call('redo'), c: () => engine.call('copy'), v: () => engine.call(event.shiftKey ? 'pasteLook' : 'paste'), a: () => engine.call('pickEverything'),
    ...Object.fromEntries(PAGES.map(([id], index) => [index + 1, () => turnTo(id)])), d: () => engine.call('duplicate'),
    e: () => setSheet('export'), i: () => actions.addMedia(), o: () => setSheet('projects'),
  }[key] : event.altKey ? null : {
    ' ': () => engine.call('toggle'), ArrowLeft: () => engine.call('step', { frames: event.shiftKey ? -engine.state.film.frameRate : -1 }), ArrowRight: () => engine.call('step', { frames: event.shiftKey ? engine.state.film.frameRate : 1 }),
    ArrowUp: () => engine.call('jump', { direction: -1 }), ArrowDown: () => engine.call('jump', { direction: 1 }), Home: () => engine.call('seek', { time: 0 }), End: () => engine.call('seek', { time: engine.state.player.duration }),
    s: () => engine.call('split'), q: () => engine.call('trimHere', { isStart: true }), w: () => engine.call('trimHere', { isStart: false }), m: () => engine.call('marker'),
    j: () => engine.call('back'), k: () => engine.call('pause'), l: () => engine.call('faster'), x: () => engine.call('delete'), b: () => layout.turn('library'), i: () => layout.turn('settings'), t: () => layout.turn('desk'),
    Delete: () => engine.call('delete'), Backspace: () => engine.call('delete'), '+': () => engine.call('zoomBy', { factor: 1.43 }), '=': () => engine.call('zoomBy', { factor: 1.43 }), '-': () => engine.call('zoomBy', { factor: 0.7 }), 0: () => engine.call('showWhole'), f: () => setLarge(!isLarge),
    Escape: () => { if (isLarge) setLarge(false); else if (engine.state.ui.isPicking) engine.call('pick', { ends: true }); else engine.call('select', { selection: null }); },
  }[key];
  if (!work) return;
  event.preventDefault();
  if (event.repeat && !['ArrowLeft', 'ArrowRight', '+', '-', '=', 'z'].includes(key)) return;
  work();
}

window.engine = engine;
render(<App />, document.getElementById('root'));
