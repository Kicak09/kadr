// Settings of the whole film: how it moves, the voices one by one, sounds that come by themselves, the beat, and the room on the disk
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { pick } from './host.js';
import { Button, Choice, Section, Segments, Slider, Sure, TextField, Toggle, percent, seconds, size } from './parts.jsx';

const decibels = (value) => (value > 0 ? '+' : value < 0 ? '−' : '') + Math.abs(value).toFixed(1).replace('.', ',') + ' dB';
const put = (path, value, isSmooth = true) => engine.call('change', { path, value, ...(isSmooth ? { key: `film-${path.join('.')}` } : {}) });

// MARK: Movement

const CINEMATIC = { x1: 0.45, y1: 0.05, x2: 0.25, y2: 1 };
export function Movement({ film, library }) {
  const { motion } = film, spring = library.names.springs.find((one) => one.id === motion.spring), { curve } = motion, isCinematic = Object.keys(CINEMATIC).every((name) => Math.abs(curve[name] - CINEMATIC[name]) < 1e-6);
  return <>
    <Section title="Zbliżenia">
      <Segments value={motion.zoomMode} options={[{ id: 'none', name: 'Bez ruchu' }, { id: 'punchIn', name: 'Skokowe' }, { id: 'breathing', name: 'Oddychanie' }]} onChange={(mode) => put(['motion', 'zoomMode'], mode, false)} />
      {motion.zoomMode !== 'none' && <Slider label="Skala" min={1} max={1.25} step={0.005} rest={1.05} value={motion.zoomAmount} onChange={(value) => put(['motion', 'zoomAmount'], value)} />}
      {motion.zoomMode === 'punchIn' && <Slider label="Co który fragment" min={1} max={6} step={1} show={Math.round} value={motion.punchEvery} onChange={(value) => put(['motion', 'punchEvery'], value)} />}
    </Section>
    <Section title="Sprężyna" isOpen={false}>
      <Choice label="Sprężyna" value={motion.spring} options={library.names.springs} onChange={(value) => put(['motion', 'spring'], value, false)} />
      {spring && <svg class="graph" viewBox="0 0 240 70" aria-hidden="true"><line x1="0" x2="240" y1="15.400" y2="15.400" /><polyline points={spring.path.map((value, index) => `${index / (spring.path.length - 1) * 240},${70 * (1 - value * 0.78)}`).join(' ')} /></svg>}
    </Section>
    <Section title="Krzywa prędkości" isOpen={false}>
      <Bezier curve={curve} onChange={(value) => put(['motion', 'curve'], value)} />
      <Button disabled={isCinematic} onClick={() => put(['motion', 'curve'], CINEMATIC, false)}>Przywróć</Button>
    </Section>
    <Section title="Domyślne przejście">
      <p class="quiet">Pojedyncze przejście zmienisz na osi czasu: kliknij miejsce, w którym stykają się dwa ujęcia.</p>
      <Choice label="Przejście" value={motion.defaultTransition.kind} options={library.names.transitions} onChange={(kind) => put(['motion', 'defaultTransition', 'kind'], kind, false)} />
      {motion.defaultTransition.kind !== 'cut' && <Slider label="Długość przejścia" min={0.15} max={1.5} step={0.05} rest={0.5} show={seconds} value={motion.defaultTransition.duration} onChange={(value) => put(['motion', 'defaultTransition', 'duration'], value)} />}
      <Button disabled={film.clips.length < 2} onClick={() => engine.call('transitionAll')}>Ustaw między wszystkimi ujęciami</Button>
    </Section>
    <Ends film={film} />
  </>;
}

/** From black, to black */
function Ends({ film }) {
  const now = { opening: 0, closing: 0, ...film.ends };
  const change = (name) => (value) => { const next = { ...now, [name]: value < 0.05 ? 0 : value }; put(['ends'], next.opening || next.closing ? next : null); };
  return <Section title="Początek i koniec filmu" isOpen={!!film.ends}>
    <p class="quiet">Obraz wyłania się z czerni i w niej znika, a dźwięk razem z nim.</p>
    <Slider label="Z czerni przez" max={4} step={0.1} rest={0} show={seconds} value={now.opening} onChange={change('opening')} />
    <Slider label="Do czerni przez" max={5} step={0.1} rest={0} show={seconds} value={now.closing} onChange={change('closing')} />
  </Section>;
}

/** Two handles in a square; the dashed line is how fast the movement is. */
function Bezier({ curve, onChange }) {
  const area = useRef(), hand = useRef(null), W = 240, H = 170, PAD = 16, OVER = 0.25, tall = 1 + 2 * OVER, x = (value) => PAD + (W - 2 * PAD) * value, y = (value) => H - PAD - (H - 2 * PAD) * (value + OVER) / tall;
  const handles = [[curve.x1, curve.y1], [curve.x2, curve.y2]], place = (event) => { const box = area.current.getBoundingClientRect(); return [(event.clientX - box.left) / box.width * W, (event.clientY - box.top) / box.height * H]; };
  const set = (index, px, py) => { const a = Math.min(1, Math.max(0, px)), b = Math.min(1 + OVER, Math.max(-OVER, py)); onChange(index ? { ...curve, x2: a, y2: b } : { ...curve, x1: a, y1: b }); };
  const move = (event) => { if (hand.current === null) return; const [px, py] = place(event); set(hand.current, (px - PAD) / (W - 2 * PAD), (H - PAD - py) / (H - 2 * PAD) * tall - OVER); };
  const keys = (index) => (event) => { const step = { ArrowLeft: [-0.05, 0], ArrowRight: [0.05, 0], ArrowUp: [0, 0.05], ArrowDown: [0, -0.05] }[event.key]; if (!step) return; event.preventDefault(); event.stopPropagation(); set(index, handles[index][0] + step[0], handles[index][1] + step[1]); };
  const at = (a, b, t) => 3 * (1 - t) ** 2 * t * a + 3 * (1 - t) * t ** 2 * b + t ** 3, slope = (a, b, t) => 3 * (1 - t) ** 2 * a + 6 * (1 - t) * t * (b - a) + 3 * t ** 2 * (1 - b);
  const speeds = Array.from({ length: 61 }, (_, index) => { const t = index / 60; return [at(curve.x1, curve.x2, t), Math.max(0, slope(curve.y1, curve.y2, t) / Math.max(0.02, slope(curve.x1, curve.x2, t)))]; }), most = Math.max(0.01, ...speeds.map(([, value]) => value));
  return <svg class="graph bezier" ref={area} viewBox={`0 0 ${W} ${H}`} role="group" aria-label="Krzywa prędkości" onPointerMove={move} onPointerUp={() => { hand.current = null; }} onPointerCancel={() => { hand.current = null; }}
    onPointerDown={(event) => { event.currentTarget.setPointerCapture(event.pointerId); const [px, py] = place(event), far = handles.map(([a, b]) => Math.hypot(x(a) - px, y(b) - py)); hand.current = far[0] <= far[1] ? 0 : 1; move(event); }}>
    {[0, 0.5, 1].map((value) => <g key={value}><line x1={x(0)} x2={x(1)} y1={y(value)} y2={y(value)} /><line x1={x(value)} x2={x(value)} y1={y(0)} y2={y(1)} /></g>)}
    <line class="arm" x1={x(0)} y1={y(0)} x2={x(curve.x1)} y2={y(curve.y1)} /><line class="arm" x1={x(1)} y1={y(1)} x2={x(curve.x2)} y2={y(curve.y2)} />
    <polyline class="speed" points={speeds.map(([a, value]) => `${x(a)},${y(value / most * 0.9)}`).join(' ')} />
    <path d={`M${x(0)} ${y(0)}C${x(curve.x1)} ${y(curve.y1)} ${x(curve.x2)} ${y(curve.y2)} ${x(1)} ${y(1)}`} />
    {handles.map(([a, b], index) => <circle key={index} cx={x(a)} cy={y(b)} r="7" tabindex="0" role="slider" aria-label={`Krzywa prędkości ${index + 1}`} aria-valuenow={Math.round(b * 100)} aria-valuetext={`${a.toFixed(2)}, ${b.toFixed(2)}`} onKeyDown={keys(index)} />)}
  </svg>;
}

// MARK: Sound

export function TooLoud() {
  const { desk } = useKadr('desk', 'timeline', 'film'), { film } = engine.state;
  // Listened to by itself a moment after the last change
  useEffect(() => { engine.call('watchMix'); }, [film?.modifiedAt]);
  return desk?.tooLoud ? <p class="warn">{desk.tooLoud}</p> : null;
}

/** A microphone close to the mouth is another sound than that of the camera: the same settings, once for each. */
export function Voices({ library }) {
  const { desk } = useKadr('desk'), [shown, setShown] = useState('camera'), kinds = desk?.voices ?? [], kind = kinds.find((one) => one.id === shown) ?? kinds[0];
  if (!kind) return null;
  const slider = (part, label, min, max, show, rest) => <Slider label={label} min={min} max={max} show={show} rest={rest} value={kind.values[part]} onChange={(value) => engine.call('voiceKindValue', { kind: kind.id, part, value })} />;
  return <>
    {kinds.length > 1 && <Segments value={kind.id} options={kinds} onChange={setShown} />}
    <Choice label="Nagrane czym" value={kind.preset} options={library.names.voices} onChange={(preset) => engine.call('voiceKindPreset', { kind: kind.id, preset })} />
    {kind.preset !== 'vocalGuitar' && slider('isolation', 'Izolacja głosu', 0, 1, percent, 0)}{slider('noiseReduction', 'Redukcja szumu', 0, 1, percent)}{slider('deEss', 'Mniej syczenia', 0, 1, percent)}{slider('compressorRatio', 'Kompresja', 1, 6, (value) => value.toFixed(1).replace('.', ',') + ':1')}
    {slider('presenceDB', 'Wyrazistość', -3, 6, decibels, 0)}{slider('highPassHz', 'Odcięcie dudnienia', 20, 160, (value) => Math.round(value) + ' Hz')}
  </>;
}
export const Measure = ({ film }) => <Button disabled={!film.clips.length} onClick={() => engine.call('loudness')}>Zmierz głośność całego filmu</Button>;

export function External({ film }) {
  const { desk } = useKadr('desk', 'player'), link = desk?.external, middle = useRef(null);
  if (link && (middle.current?.name !== link.name || Math.abs(middle.current.value - link.offset) > 0.2501)) middle.current = { name: link.name, value: link.offset };
  return <Section title="Dźwięk z zewnętrznego mikrofonu" isOpen={!!link}>
    <p class="quiet">Plik z rejestratora albo mikrofonu. Kadr dopasuje go po fali do dźwięku z kamery.</p>
    {link && <><p class="file">{link.name}</p>
      <Slider label="Ręczna korekta" min={middle.current.value - 0.25} max={middle.current.value + 0.25} step={0.001} show={(value) => value.toFixed(3).replace('.', ',') + ' s'} value={link.offset} onChange={(value) => engine.call('externalOffset', { id: link.id, value })} />
      <Button onClick={() => engine.call('removeExternal', { id: link.id })}>Wróć do dźwięku z kamery</Button></>}
    <Button icon="voice" disabled={!film.clips.length} onClick={async () => { const files = await pick('sounds', false); if (files) engine.call('externalAudio', { files }); }}>Wybierz i zsynchronizuj</Button>
  </Section>;
}

export function Beds() {
  const { desk } = useKadr('desk', 'film');
  return <>{desk?.beds.map((bed) => <div key={bed.id}><Slider label={bed.name} value={bed.volume} onChange={(value) => engine.call('change', { selection: { kind: 'audio', id: bed.id }, path: ['volume'], value, key: 'volume-' + bed.id })} />
    {bed.below && <p class={bed.isClose ? 'warn' : 'quiet'}>{bed.below}</p>}</div>)}</>;
}

/** Sounds that come with inserts, titles and strong words */
export function Effects({ film }) {
  const { desk } = useKadr('desk'), { sfx } = film, options = [{ id: '', name: 'Brak' }, ...desk?.effectSounds ?? []];
  return <Section title="Automatyczne odgłosy" isOpen={false}>
    <p class="quiet">Dźwięki przy wejściach nakładek, tytułów i wyróżnionych słów.</p>
    <Toggle label="Automatyczne odgłosy" value={sfx.isEnabled} onChange={(value) => put(['sfx', 'isEnabled'], value, false)} />
    {sfx.isEnabled && <>{[['overlaySound', 'Nakładka'], ['titleSound', 'Tytuł'], ['emphasisSound', 'Wyróżnione słowo'], ['transitionSound', 'Przejście']].map(([name, label]) => <Choice key={name} label={label} value={sfx[name]} options={options} onChange={(id) => put(['sfx', name], id || null, false)} />)}
      <Toggle label="Zmieniaj podobne dźwięki" value={sfx.isVaried !== false} onChange={(isOn) => put(['sfx', 'isVaried'], isOn ? null : false, false)} />
      <Slider label="Głośność" rest={0.25} value={sfx.volume} onChange={(value) => put(['sfx', 'volume'], value)} /></>}
  </Section>;
}

export function Beats() {
  const { desk, film } = { ...useKadr('desk', 'film') }, hasMusic = film?.audioClips.some((one) => one.lane === 'music');
  return <Section title="Rytm muzyki" isOpen={false}>
    {!hasMusic && <p class="quiet">Najpierw dodaj muzykę.</p>}
    <Toggle label="Tylko mocne uderzenia" value={desk?.strongBeats} onChange={(isOn) => engine.call('strongBeats', { isOn })} />
    <Button disabled={!hasMusic} onClick={() => engine.call('beats', { snaps: false })}>Znaczniki na uderzeniach</Button>
    <Button disabled={!hasMusic} onClick={() => engine.call('beats', { snaps: true })}>Dopasuj cięcia do rytmu</Button>
  </Section>;
}

// MARK: Room on the disk

export function Storage() {
  const { desk, projects, ui } = useKadr('desk', 'projects', 'ui'), use = desk?.storage, isOff = desk?.isWorking || desk?.isCleaning, damaged = projects?.damaged ?? [];
  useEffect(() => { if (!desk?.isCleaning) engine.call('storage'); }, [desk?.isCleaning, damaged.length]);
  const clean = (what) => async () => { await engine.call('clean', { what }); engine.call('storage'); };
  const unsaved = ui?.finished.filter((one) => !one.isSaved).length ?? 0;
  return <Section title="Miejsce na dysku">
    {desk?.isCleaning && <p class="quiet">Zwalniam miejsce…</p>}
    {damaged.length > 0 && <><p class="warn">Nie da się odczytać projektów: {damaged.length}. Ich pliki zostają na dysku, nic nie zostało usunięte.</p>
      {damaged.map((id) => <Versions key={id} id={id} label="Otwórz wcześniejszą wersję uszkodzonego projektu" />)}
      <Sure label="Usuń uszkodzone projekty" question="Usunąć uszkodzone projekty razem z ich wcześniejszymi wersjami? Tego nie da się cofnąć." onYes={clean('damaged')} /></>}
    {use?.unused > 0 ? <Sure label={`Usuń nieużywane nagrania (${size(use.unused)})`} question="Usunąć kopie nagrań, których nie używa żaden projekt? Twoje pliki na dysku zostają. Nie będzie można cofnąć usunięcia tych nagrań z filmu." isOff={isOff} onYes={clean('unused')} />
      : <p class="quiet">{!use ? 'Sprawdzam, co zajmuje miejsce…' : use.unused === 0 ? 'Nie ma nagrań do usunięcia. Usunięte dzisiaj mogą jeszcze być potrzebne do „Cofnij” albo we wcześniejszych wersjach.' : damaged.length ? 'Dopóki jest uszkodzony projekt, Kadr nie usuwa żadnych nagrań, bo mogą być w nim potrzebne.' : 'Teraz nie da się sprawdzić, które nagrania są używane. Poczekaj, aż skończy się praca w tle.'}</p>}
    {use?.undo > 0 && <Sure label={`Zwolnij miejsce po usuniętych nagraniach (${size(use.undo)})`} question="Usunąć te nagrania na zawsze? Przycisk „Cofnij” zapomni wcześniejsze zmiany we wszystkich filmach." isOff={isOff} onYes={clean('undo')} />}
    {use?.exports > 0 && <><Sure label={`Usuń kopie gotowych filmów (${size(use.exports)})`} question={unsaved ? `Usunąć kopie gotowych filmów? ${unsaved} z nich nie ma jeszcze w folderze Kadr.` : 'Usunąć kopie gotowych filmów z pamięci Kadru? Wszystkie są już w folderze Kadr na dysku i tam zostaną.'} isOff={isOff} onYes={clean('exports')} /></>}
    {use?.voices > 0 && <><Button disabled={isOff} onClick={clean('voices')}>Usuń przygotowane dźwięki ({size(use.voices)})</Button><p class="quiet">To oczyszczone głosy i dźwięk zmienionego tempa. Kadr zrobi je ponownie, gdy film będzie ich potrzebował.</p></>}
    {use?.versions > 0 && <Sure label={`Usuń wersje z poprzednich dni (${size(use.versions)})`} question="Usunąć wszystkie wersje z poprzednich dni i nagrania, których potrzebują tylko one? Obecne projekty zostają." isOff={isOff} onYes={clean('versions')} />}
  </Section>;
}

/** Older days of a film, each one opened as a film of its own */
export function Versions({ id, label = 'Wersje z poprzednich dni', isSaid, onOpen }) {
  const [list, setList] = useState(null);
  useEffect(() => { engine.call('versions', { id }).then((names) => setList(names ?? [])); }, [id]);
  if (!list?.length) return isSaid && list ? <p class="quiet">Ten film nie ma jeszcze wersji z poprzednich dni. Kadr odkłada jedną każdego dnia, w którym film się zmienia.</p> : null;
  const day = (name) => /^\d{4}-\d\d-\d\d$/.test(name) ? new Date(name + 'T12:00').toLocaleDateString('pl-PL', { weekday: 'long', day: 'numeric', month: 'long' }) : name;
  return <Choice label={label} value="" options={[{ id: '', name: 'Wybierz dzień…' }, ...list.map((name) => ({ id: name, name: day(name) }))]} onChange={async (name) => { if (name) { await engine.call('openVersion', { id, name }); onOpen?.(); } }} />;
}

export function Fillers({ film }) {
  return <Section title="Zbędne słowa" isOpen={false}><p class="quiet">Te słowa Kadr znajduje przyciskiem „Oczyść” na stronie Tekst. Oddziel je przecinkami.</p>
    <TextField label="Zbędne słowa" isLong value={film.fillerWords.join(', ')} onChange={(text) => engine.call('fillers', { text })} /></Section>;
}
