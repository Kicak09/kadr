// What one element can do beyond its place and colour: the moment of an insert, what lies in front, sound that changes, words in two sizes
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { pick } from './host.js';
import { Icon } from './icons.jsx';
import { Button, Choice, ColorField, Naming, Section, Segments, Slider, Toggle, clock, seconds } from './parts.jsx';
import { Edges, FrameSteps } from './shot.jsx';

// MARK: Brightness of the picture

/** Every column of the chart is a column of the picture: how bright its points are, from black at the bottom to white at the top. */
export function Brightness() {
  const canvas = useRef(), isBusy = useRef(false), wants = useRef(true), last = useRef(''), [isSplit, setSplit] = useState(false), latest = useRef(isSplit);
  latest.current = isSplit;
  useEffect(() => {
    let isOver = false;
    // A chart that nobody sees costs nothing.
    const watcher = new IntersectionObserver(([{ isIntersecting }]) => { wants.current = isIntersecting; });
    watcher.observe(canvas.current);
    const look = async () => {
      const { film, player } = engine.state, mark = `${engine.time}|${film?.modifiedAt}|${player?.plans}|${player?.looks}|${latest.current}`;
      if (isOver || isBusy.current || !wants.current || mark === last.current || !player?.hasFilm) return;
      isBusy.current = true;
      last.current = mark;
      try { const picture = await engine.wish('pixels', { width: 160, height: 90 }); if (!isOver && picture) draw(canvas.current, picture, latest.current); } catch { last.current = ''; }
      isBusy.current = false;
    };
    const timer = setInterval(look, 250);
    look();
    return () => { isOver = true; clearInterval(timer); watcher.disconnect(); };
  }, []);
  return <><canvas class="brightness" ref={canvas} width="320" height="120" role="img" aria-label="Wykres jasności" />
    <Toggle label="Osobno czerwony, zielony i niebieski" value={isSplit} onChange={setSplit} /></>;
}
function draw(canvas, { width, height, data }, isSplit) {
  const context = canvas.getContext('2d'), W = canvas.width, H = canvas.height, image = context.createImageData(W, H), parts = isSplit ? 3 : 1, tints = isSplit ? [[255, 90, 80], [90, 220, 120], [90, 150, 255]] : [[214, 224, 218]], counts = new Uint16Array(W * H);
  for (let part = 0; part < parts; part++) for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const at = (y * width + x) * 4, value = isSplit ? data[at + part] : 0.2126 * data[at] + 0.7152 * data[at + 1] + 0.0722 * data[at + 2];
    const column = Math.min(W - 1, Math.floor((part + x / width) / parts * W));
    counts[(H - 1 - Math.round(value / 255 * (H - 1))) * W + column]++;
  }
  const most = height * width * parts / W * 0.12;
  for (let at = 0; at < counts.length; at++) {
    const tint = tints[Math.min(parts - 1, Math.floor(at % W / W * parts))], light = Math.min(1, Math.sqrt(counts[at] / most));
    image.data.set([tint[0] * light + 20 * (1 - light), tint[1] * light + 20 * (1 - light), tint[2] * light + 20 * (1 - light), 255], at * 4);
  }
  context.putImageData(image, 0, 0);
  context.fillStyle = 'rgba(255,255,255,.18)';
  for (const part of [0.25, 0.5, 0.75]) context.fillRect(0, Math.round(H * part), W, 1);
}

// MARK: Inserts and drawings

/** Another file in the same place, and which moment of it is seen */
export function InsertSource({ item, media, film }) {
  const rate = item.speed.rate, spare = media?.kind === 'video' ? media.duration - item.duration * rate : 0, slip = (start) => engine.call('slipShot', { id: item.id, start: Math.min(Math.max(0, start), spare) });
  return <Section title="Plik i czas">
    <Button icon="folder" onClick={async () => { const files = await pick('media', false); if (files) engine.call('replaceInsert', { id: item.id, files }); }}>Zamień na inny plik</Button>
    {spare > 0.1 && <><Slider label="Fragment" max={spare} step={0.01} show={clock} value={item.sourceStart} onChange={slip} /><FrameSteps title="Fragment" onStep={(frames) => slip(item.sourceStart + frames * rate / film.frameRate)} /></>}
    <Edges />
  </Section>;
}

/** What lies over what, and how it mixes with the picture below */
export function Front({ item, film, change, isImage }) {
  return <Section title="Warstwy" isOpen={!!item.blend || !!item.fillsFilm}>
    {film.overlays.length > 1 && <div class="pair"><Button onClick={() => engine.call('reorder', { id: item.id, toFront: true })}>Na wierzch</Button><Button onClick={() => engine.call('reorder', { id: item.id, toFront: false })}>Pod spód</Button></div>}
    {isImage && <Toggle label="Przez cały film" value={item.fillsFilm} onChange={(isOn) => engine.call('fillFilm', { id: item.id, isOn })} />}
    <Toggle label="Tylko światło (czarne znika)" value={item.blend === 'screen'} onChange={(isOn) => change(['blend'], isOn ? 'screen' : null, false)} />
    <Toggle label="Tylko ciemne (białe znika)" value={item.blend === 'multiply'} onChange={(isOn) => change(['blend'], isOn ? 'multiply' : null, false)} />
    {isImage && <Naming label="Zapisz do paczki „Moje”" suggestion={engine.state.ui.element?.name} onName={(text) => engine.call('saveElement', { text })} />}
  </Section>;
}

// MARK: Sound

const signed = (value) => (value > 0 ? '+' : value < 0 ? '−' : '') + Math.abs(Math.round(value)) + ' dB';
/** Quieter or louder in one place of a sound */
export function Changes({ item, change }) {
  const list = item.changes ?? [], put = (id, name) => (value) => change(['changes'], list.map((one) => one.id === id ? { ...one, [name]: value } : one));
  return <Section title="Głośność w wybranym miejscu" isOpen={list.length > 0}>
    <p class="quiet">Zmiana zaczyna się w miejscu czerwonej linii i łagodnie przechodzi w zwykłą głośność.</p>
    <div class="pair"><Button onClick={() => engine.call('volumeChange', { id: item.id, gain: -12 })}>Ciszej tutaj</Button><Button onClick={() => engine.call('volumeChange', { id: item.id, gain: 6 })}>Głośniej tutaj</Button></div>
    {list.map((one) => <div class="part" key={one.id}><header><Button onClick={() => engine.call('seek', { time: item.start + one.start })}>Od {clock(item.start + one.start)}</Button><span class="gap" /><button type="button" class="small" aria-label={`Usuń zmianę od ${clock(item.start + one.start)}`} title="Usuń" onClick={() => change(['changes'], list.filter(({ id }) => id !== one.id), false)}><Icon name="trash" size={16} /></button></header>
      <Slider label="Głośność" min={-40} max={12} step={1} rest={0} show={signed} value={one.gain} onChange={put(one.id, 'gain')} /><Slider label="Czas trwania" min={0.5} max={Math.max(20, one.duration)} step={0.1} show={seconds} value={one.duration} onChange={put(one.id, 'duration')} /></div>)}
  </Section>;
}

/** Kadr listens for itself whether somebody speaks; this corrects it. */
export function SoundKind({ item, film }) {
  const media = film.media[item.mediaID];
  if (!media || !(media.hasAudio || media.externalAudio)) return null;
  return <Choice label="Co słychać w nagraniu" value={media.isAmbience ? 'place' : 'voice'} options={[{ id: 'voice', name: 'Mowa' }, { id: 'place', name: 'Odgłosy miejsca' }]} onChange={(value) => engine.call('soundKind', { id: media.id, isVoice: value === 'voice' })} />;
}

// MARK: Titles

export function TitleTools({ item, desk, change }) {
  const { selected = {} } = desk ?? {}, call = (name, values) => () => engine.call(name, { id: item.id, ...values });
  return <>
    {selected.canCount && <Toggle label="Liczba rośnie od zera" value={item.countsUp} onChange={async (isOn) => { await change(['countsUp'], isOn || null, false); if (isOn) engine.call('playElement', { seconds: Math.min(item.duration, 2.4) }); }} />}
    {selected.repeated && <Button onClick={call('hideUnderTitle')}>Usuń napisy pod tym tytułem</Button>}
    <Button onClick={call('blurBelow')}>{selected.hasBlur ? 'Usuń rozmycie pod tytułem' : 'Rozmyj film pod tym tytułem'}</Button>
    <Naming label="Zapisz do paczki „Moje”" suggestion={item.text.split('\n')[0]} onName={(text) => engine.call('saveElement', { text })} />
    <Edges />
  </>;
}

/** Lines one after another, the later ones smaller, points of a list, a line to a place in the picture */
export function SplitTitle({ item, change, library, Fonts, ui }) {
  const { style } = item, second = style.secondLine, hasLines = item.text.includes('\n'), put = (name) => (value) => change(['style', 'secondLine', name], value);
  return <Section title="Układ tekstu" isOpen={hasLines || !!style.leader}>
    <Segments value={style.side ?? 'middle'} options={[{ id: 'leading', name: 'Do lewej' }, { id: 'middle', name: 'Środek' }, { id: 'trailing', name: 'Do prawej' }]} onChange={(side) => change(['style', 'side'], side === 'middle' ? null : side, false)} />
    {!hasLines ? <p class="quiet">Enter w tekście zaczyna nowy wiersz. Wiersze mogą pojawiać się po kolei.</p> : <>
      <Toggle label="Dalsze wiersze mniejsze" value={second} onChange={(isOn) => engine.call('smallerSecond', { id: item.id, isOn })} />
      {second && <><Fonts label="Czcionka dalszych wierszy" value={second.fontID} library={library} onChange={put('fontID')} /><Slider label="Wielkość dalszych wierszy" min={0.2} max={1} value={second.scale} onChange={put('scale')} /><ColorField label="Kolor dalszych wierszy" value={second.textColor} film={ui.filmColors} onChange={put('textColor')} /></>}
      {style.side === 'leading' && !second && <Choice label="Znak przed punktem" value={style.listMark ?? ''} options={[{ id: '', name: 'Brak' }, { id: 'dot', name: 'Kropka' }, { id: 'number', name: 'Numer' }]} onChange={(mark) => change(['style', 'listMark'], mark || null, false)} />}
      <Slider label="Kolejny wiersz po" max={3} step={0.05} rest={0} show={seconds} value={style.lineDelay ?? 0} onChange={(delay) => change(['style', 'lineDelay'], delay > 0.04 ? delay : null)} /></>}
    {!item.plate && <Toggle label="Linia do punktu w obrazie" value={style.leader} onChange={async (isOn) => { await engine.call('leader', { id: item.id, isOn }); engine.call('playElement'); }} />}
    {style.leader && <p class="quiet">Przeciągnij kółko w podglądzie na rzecz, którą opisujesz.</p>}
    <Slider label="Czas wejścia i wyjścia" min={0.1} max={2} step={0.05} rest={0.6} show={seconds} value={item.motionLength ?? 0.6} onChange={(value) => change(['motionLength'], value)} />
    <Button icon="play" onClick={() => engine.call('playElement')}>Podgląd</Button>
  </Section>;
}
