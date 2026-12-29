// Parts of the panel for one shot, insert or title: what stands behind a person, following, steadying, speed, keys, the moment of the recording that is seen
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { pick } from './host.js';
import { Icon } from './icons.jsx';
import { Button, Choice, ColorField, Section, Segments, Slider, Toggle, clock, seconds } from './parts.jsx';

const signed = (value) => (value > 0 ? '+' : value < 0 ? '−' : '') + Math.abs(Math.round(value * 100));
export const pace = (rate) => (Math.round(rate * 100) / 100).toString().replace('.', ',') + '×';
const Tool = ({ icon, label, ...rest }) => <button type="button" class="small" aria-label={label} title={label} {...rest}><Icon name={icon} size={18} /></button>;

// MARK: Behind a person

/** What fills the picture where the shot does not reach */
export function BackdropFields({ backdrop, change, film, library, ui, label = 'Pod spodem' }) {
  const put = (name, isSmooth = true) => (value) => change(['backdrop', name], value, isSmooth), pictures = Object.values(film.media).filter((one) => one.kind === 'image' && !one.isMissing).sort((a, b) => a.title.localeCompare(b.title, 'pl'));
  return <>
    <Choice label={label} value={backdrop.style} options={library.names.backdrops} onChange={put('style', false)} />
    {backdrop.style === 'blur' && <Slider label="Rozmycie" rest={0.5} value={backdrop.blur} onChange={put('blur')} />}
    {backdrop.style === 'color' && <ColorField label="Kolor tła" value={backdrop.color} film={ui.filmColors} onChange={put('color')} />}
    {backdrop.style === 'picture' && (pictures.length ? <Choice label="Zdjęcie" value={backdrop.pictureID} options={[{ id: '', name: 'Brak' }, ...pictures.map(({ id, title }) => ({ id, name: title }))]} onChange={(id) => change(['backdrop', 'pictureID'], id || null, false)} /> : <p class="quiet">Najpierw dodaj zdjęcie w zakładce Media.</p>)}
  </>;
}

/** The background behind somebody goes away, or a coloured wall does. */
export function Cutout({ selection, item, change, film, library, ui }) {
  const { cutout } = item, isShot = selection.kind === 'clip', isPicture = film.media[item.mediaID]?.kind === 'image', put = (name) => (value) => change(['cutout', name], value);
  return <Section title={isPicture ? 'Tło zdjęcia' : 'Tło za osobą'} isOpen={cutout.mode !== 'none'}>
    <Segments value={cutout.mode} options={[{ id: 'none', name: 'Zostaw' }, { id: 'person', name: isPicture ? 'Sam obiekt' : 'Sama osoba' }, { id: 'screen', name: 'Zielony ekran' }]} onChange={(mode) => engine.call('cutout', { selection, mode })} />
    {cutout.mode === 'screen' && <><ColorField label="Kolor ekranu" value={cutout.key} onChange={put('key')} />
      <Button onClick={() => engine.call('screenColor', { selection, media: item.mediaID })}>Wykryj kolor z brzegu kadru</Button>
      <Slider label="Zakres koloru" min={0.05} max={0.9} rest={0.42} value={cutout.tolerance} onChange={put('tolerance')} /></>}
    {cutout.mode !== 'none' && <><Slider label="Krawędź" min={-1} max={1} rest={0} show={signed} value={cutout.edge} onChange={put('edge')} /><Slider label="Miękkość" rest={0.25} value={cutout.softness} onChange={put('softness')} /></>}
    {isShot && cutout.mode !== 'none' && <BackdropFields backdrop={item.backdrop} {...{ change, film, library, ui }} />}
  </Section>;
}

// MARK: Following and steadying

/** A title, a drawing or an effect goes along with something in the film. */
export function Follow({ covers }) {
  if (covers) return <Section title="Przyklej do obiektu">
    <p class="quiet">Zatrzymaj film tam, gdzie dobrze widać twarz, tablicę albo ekran, i obrysuj to w podglądzie. Efekt przyjmie wielkość obrysu i pójdzie za nim.</p>
    <Button class="light" onClick={() => engine.call('chooseObject', { goal: 'cover' })}>Zakryj wskazany obiekt</Button>
    <p class="quiet">Komputer może zgubić obiekt, gdy ten szybko się obróci, zniknie za czymś albo wyjdzie z kadru. Jeśli coś ma zostać ukryte, obejrzyj cały fragment klatka po klatce przed publikacją.</p>
    <Button onClick={() => engine.call('chooseObject', { goal: 'position' })}>Idź obok, w tej samej odległości</Button>
  </Section>;
  return <Section title="Przyklej do obiektu" isOpen={false}>
    <p class="quiet">Zatrzymaj film tam, gdzie widać obiekt, wybierz sposób i obrysuj go w podglądzie.</p>
    <Button onClick={() => engine.call('chooseObject', { goal: 'position' })}>Podążaj za położeniem</Button>
    <Button onClick={() => engine.call('chooseObject', { goal: 'size' })}>Podążaj za położeniem i rozmiarem</Button>
  </Section>;
}

export function Steady({ item, change }) {
  const { desk } = useKadr('desk'), { stabilization } = item;
  return <Section title="Stabilizacja" isOpen={stabilization.isOn}>
    <Toggle label="Uspokój obraz" value={stabilization.isOn} onChange={(isOn) => engine.call('stabilize', { id: item.id, isOn })} />
    {stabilization.isOn && <><Slider label="Siła" rest={0.5} value={stabilization.strength} onChange={(value) => change(['stabilization', 'strength'], value)} />
      {desk?.selected.closer && <p class="quiet">{desk.selected.closer}</p>}</>}
  </Section>;
}

/** The frame of a vertical film goes after a person. */
export function Reframe({ film }) {
  const isEmpty = !film.clips.length, moved = Object.values(film.media).filter((one) => one.reframePath?.length);
  return <Section title="Kadrowanie">
    <p class="quiet">Dla poziomych nagrań w pionowym filmie. Obejmuje wszystkie takie nagrania, a własne kadry zostawia.</p>
    <Button disabled={isEmpty} onClick={() => engine.call('reframe')}>Śledź mówcę w kadrze</Button>
    <Button disabled={isEmpty} onClick={() => engine.call('chooseObject', { goal: 'reframe' })}>Śledź wskazany obiekt</Button>
    {moved.map((one) => <Button key={one.id} onClick={() => engine.call('clearReframe', { id: one.id })}>{moved.length > 1 ? `Kadr na środku: ${one.title}` : 'Kadr znów na środku'}</Button>)}
  </Section>;
}

/** Over the picture: a box around the thing that is to be followed */
export function Outline() {
  const area = useRef(), [box, setBox] = useState(null), from = useRef(null);
  const place = (event) => { const { left, top, width, height } = area.current.getBoundingClientRect(); return [Math.min(1, Math.max(0, (event.clientX - left) / width)), Math.min(1, Math.max(0, (event.clientY - top) / height))]; };
  const drawn = (event) => { const [x, y] = place(event), [x0, y0] = from.current; return { x: Math.min(x, x0), y: Math.min(y, y0), width: Math.abs(x - x0), height: Math.abs(y - y0) }; };
  const up = (event) => {
    if (!from.current) return;
    const done = drawn(event), { width, height } = area.current.getBoundingClientRect();
    from.current = null;
    setBox(null);
    if (done.width * width >= 16 && done.height * height >= 16) engine.call('track', done);
  };
  useEffect(() => {
    const keys = (event) => { if (event.key === 'Escape') { event.stopPropagation(); engine.call('cancelObject'); } };
    window.addEventListener('keydown', keys, true);
    return () => window.removeEventListener('keydown', keys, true);
  }, []);
  return <div class="outline" ref={area} role="application" aria-label="Obrysuj obiekt" onPointerDown={(event) => { if (event.button > 0 || event.target.closest('button')) return; event.currentTarget.setPointerCapture(event.pointerId); from.current = place(event); setBox({ ...drawn(event) }); }}
    onPointerMove={(event) => from.current && setBox(drawn(event))} onPointerUp={up} onPointerCancel={() => { from.current = null; setBox(null); }}>
    {box && <i style={{ left: part(box.x), top: part(box.y), width: part(box.width), height: part(box.height) }} />}
    {!box && <div class="advice"><span>Obrysuj obiekt myszą, palcem lub piórem</span><Button onClick={() => engine.call('cancelObject')}>Anuluj</Button></div>}
  </div>;
}
const part = (value) => value * 100 + '%';

// MARK: Keys of the movement

export function Keys({ put }) {
  const { canvas } = useKadr('canvas', 'player'), key = canvas?.key;
  if (!key) return null;
  return <>
    <div class="row-tools"><Button class={key.isHere ? 'on' : ''} aria-pressed={key.isHere} onClick={() => engine.call('toggleKey')}>{key.isHere ? 'Usuń klatkę kluczową' : 'Dodaj klatkę kluczową'}</Button>
      <Tool icon="previous" label="Poprzednia klatka kluczowa" disabled={!key.count} onClick={() => engine.call('seekKey', { forward: false })} /><Tool icon="next" label="Następna klatka kluczowa" disabled={!key.count} onClick={() => engine.call('seekKey', { forward: true })} /></div>
    <Slider label="Krycie" rest={1} value={key.opacity} onChange={(opacity) => put({ opacity }, 'opacity')} />
    {key.count > 1 && <Toggle label="Stałe tempo między klatkami" value={key.isLinear} onChange={(isOn) => engine.call('linearKeys', { isOn })} />}
  </>;
}

// MARK: The moment of the recording

/** One frame back or forward, for an exact cut without a steady hand */
export function FrameSteps({ title, onStep }) {
  return <div class="frames"><span>{title}</span>{[-10, -1, 1, 10].map((frames) => <button type="button" key={frames} aria-label={`${title}, ${Math.abs(frames)} ${Math.abs(frames) === 1 ? 'klatka' : 'klatek'} ${frames < 0 ? 'wcześniej' : 'później'}`} onClick={() => onStep(frames)}>{(frames > 0 ? '+' : '−') + Math.abs(frames)}</button>)}</div>;
}
export const Edges = () => <>{[[true, 'Początek'], [false, 'Koniec']].map(([isStart, title]) => <FrameSteps key={title} title={title} onStep={(frames) => engine.call('stepEdge', { isStart, frames })} />)}</>;

export function ShotSource({ item, film }) {
  const media = film.media[item.mediaID], length = item.sourceEnd - item.sourceStart, whole = media?.duration ?? item.sourceEnd, isVideo = media?.kind === 'video', most = whole - length;
  const drawn = new Set(film.overlays.filter((one) => one.blend).map((one) => one.mediaID)), others = Object.values(film.media).filter((one) => one.kind === 'video' && !one.isMissing && one.id !== item.mediaID && !drawn.has(one.id)).sort((a, b) => a.title.localeCompare(b.title, 'pl'));
  const slip = (start) => engine.call('slipShot', { id: item.id, start: Math.min(Math.max(0, start), most) });
  return <Section title="Nagranie" isOpen={false}>
    {isVideo && most > 0.1 && <><Slider label="Fragment" max={most} step={0.01} show={clock} value={item.sourceStart} onChange={slip} /><FrameSteps title="Fragment" onStep={(frames) => slip(item.sourceStart + frames / film.frameRate)} />
      <p class="quiet">Zmienia to, co widać w ujęciu. Jego długość i miejsce zostają.</p></>}
    <Edges />
    <Button icon="folder" onClick={async () => { const files = await pick('films', false); if (files) engine.call('replaceClip', { id: item.id, files }); }}>Zamień na nagranie z dysku</Button>
    {others.length > 0 && <Choice label="Zamień na inne z filmu" value="" options={[{ id: '', name: 'Wybierz…' }, ...others.map(({ id, title }) => ({ id, name: title }))]} onChange={(media) => media && engine.call('replaceClip', { id: item.id, media })} />}
  </Section>;
}

// MARK: Speed

export function Speed({ item, film, library }) {
  const { desk, canvas } = useKadr('desk', 'canvas', 'player'), [active, setActive] = useState(null), { speed } = item, media = film.media[item.mediaID], source = item.sourceEnd - item.sourceStart, { length = source, slowest = 1 } = desk?.selected ?? {};
  const put = (value) => engine.call('speedOf', { id: item.id, speed: { ...speed, ...value } }), points = speed.curve ?? [], shape = library.names.speeds.find((one) => one.points.length === points.length && one.points.every((point, index) => point.position === points[index].position && point.rate === points[index].rate));
  const playhead = Math.min(1, Math.max(0, ((canvas?.key?.time ?? item.sourceStart) - item.sourceStart) / Math.max(source, 1e-6)));
  function add() {
    const position = Math.min(0.97, Math.max(0.03, playhead));
    if (points.some((point) => Math.abs(point.position - position) <= 0.02)) return;
    const next = Math.max(1, points.findIndex((point) => point.position > position)), [a, b] = [points[next - 1], points[next]], part = (position - a.position) / (b.position - a.position);
    put({ curve: points.toSpliced(next, 0, { position, rate: 10 ** (Math.log10(a.rate) * (1 - part) + Math.log10(b.rate) * part) }) });
    setActive(next);
  }
  const canRemove = active > 0 && active < points.length - 1;
  return <>
    <Slider label="Prędkość" min={-1} max={1} step={0.005} rest={0} show={(value) => pace(10 ** value)} value={Math.log10(speed.rate)} onChange={(value) => { const raw = 10 ** value; put({ rate: Math.abs(raw - 1) < 0.03 ? 1 : Math.round(raw * 100) / 100 }); }} />
    <Segments value={points.length ? 0 : speed.rate} options={[0.5, 1, 1.5, 2].map((id) => ({ id, name: pace(id) }))} onChange={(rate) => put({ rate, curve: [] })} />
    <Choice label="Przebieg" value={shape?.id ?? 'own'} options={[...library.names.speeds, ...shape ? [] : [{ id: 'own', name: 'Własny' }]]} onChange={(id) => { setActive(null); const chosen = library.names.speeds.find((one) => one.id === id); if (chosen) put({ curve: chosen.points }); }} />
    {points.length > 0 && <><SpeedCurve {...{ points, active, setActive, playhead }} onChange={(curve) => put({ curve })} />
      <div class="pair"><Button disabled={points.length >= 12} onClick={add}>Dodaj punkt</Button><Button disabled={!canRemove} onClick={() => { put({ curve: points.toSpliced(active, 1) }); setActive(null); }}>Usuń punkt</Button></div></>}
    {(points.length > 0 || speed.rate !== 1) && <p class="quiet">Długość: {seconds(source)} → {seconds(length)}</p>}
    {media?.kind === 'video' && slowest < 0.95 && media.frameRate * slowest < film.frameRate * 0.9 && <p class="warn">To nagranie ma {Math.round(media.frameRate)} kl./s, więc zwolnienie będzie lekko skakać. Do płynnego zwolnienia nagrywaj w 120 lub 240 kl./s.</p>}
  </>;
}

function SpeedCurve({ points, active, setActive, playhead, onChange }) {
  const area = useRef(), hand = useRef(null), W = 240, H = 120, PAD = 10, x = (position) => PAD + (W - 2 * PAD) * position, y = (rate) => H / 2 - (H / 2 - PAD) * Math.log10(rate);
  const place = (event) => { const { left, top, width, height } = area.current.getBoundingClientRect(); return [(event.clientX - left) / width * W, (event.clientY - top) / height * H]; };
  function change(index, position, height) {
    const level = Math.min(1, Math.max(-1, height)), next = points.map((point) => ({ ...point }));
    next[index].rate = Math.abs(level) < 0.04 ? 1 : 10 ** level;
    if (index > 0 && index < points.length - 1) next[index].position = Math.min(Math.max(position, points[index - 1].position + 0.02), points[index + 1].position - 0.02);
    onChange(next);
  }
  function down(event) {
    event.currentTarget.setPointerCapture(event.pointerId);
    const [px, py] = place(event), far = (point) => Math.hypot(x(point.position) - px, y(point.rate) - py);
    hand.current = { index: points.reduce((best, point, index) => far(point) < far(points[best]) ? index : best, 0), at: [px, py] };
    setActive(hand.current.index);
  }
  function move(event) {
    if (!hand.current) return;
    const [px, py] = place(event);
    if (!hand.current.isMoving && Math.hypot(px - hand.current.at[0], py - hand.current.at[1]) < 3) return;
    hand.current.isMoving = true;
    change(hand.current.index, (px - PAD) / (W - 2 * PAD), (H / 2 - py) / (H / 2 - PAD));
  }
  const keys = (event) => {
    const step = { ArrowLeft: [-0.02, 0], ArrowRight: [0.02, 0], ArrowUp: [0, 0.05], ArrowDown: [0, -0.05] }[event.key], point = points[active];
    if (!step || !point) return;
    event.preventDefault(); event.stopPropagation();
    change(active, point.position + step[0], Math.log10(point.rate) + step[1]);
  };
  return <svg class="curve" ref={area} viewBox={`0 0 ${W} ${H}`} tabindex="0" role="application" aria-label="Przebieg prędkości" onPointerDown={down} onPointerMove={move} onPointerUp={() => { hand.current = null; }} onPointerCancel={() => { hand.current = null; }} onKeyDown={keys}>
    {[10, 1, 0.1].map((rate) => <g key={rate}><line x1={PAD} x2={W - PAD} y1={y(rate)} y2={y(rate)} /><text x={PAD} y={y(rate) + (rate === 0.1 ? -3 : 9)}>{pace(rate)}</text></g>)}
    <line class="head" x1={x(playhead)} x2={x(playhead)} y1={PAD} y2={H - PAD} />
    <polyline points={points.map((point) => `${x(point.position)},${y(point.rate)}`).join(' ')} />
    {points.map((point, index) => <circle key={index} cx={x(point.position)} cy={y(point.rate)} r={index === active ? 6 : 4} class={index === active ? 'on' : ''} />)}
  </svg>;
}

// MARK: Several at once

/** Longer, to everything alike, one more: what an element needs most often */
export function ElementActions({ selection }) {
  const { desk } = useKadr('desk'), alike = desk?.selected.alike;
  if (selection.kind === 'clip') return null;
  return <div class="grid two">
    <Button onClick={() => engine.call('stretch', { reach: 'shot' })}>Do końca ujęcia</Button><Button onClick={() => engine.call('stretch', { reach: 'film' })}>Do końca filmu</Button>
    <Button onClick={() => engine.call('copy')}>Kopiuj</Button><Button onClick={() => engine.call('pick', { ids: [selection.id] })}>Zaznacz więcej</Button>
    {alike > 0 && <Button class="wide" onClick={() => engine.call('giveLookToAlike')}>Ten wygląd dla pozostałych ({alike})</Button>}
  </div>;
}
