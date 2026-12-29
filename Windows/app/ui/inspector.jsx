// The panel on the right: the selected element, or the settings of the whole film
import { useMemo, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { actions } from './host.js';
import { SpeechButton } from './words.jsx';
import { Chart, DrawingColors, ObjectMotion, Writing } from './figure.jsx';
import { SoundSource, SourceFields } from './publishing.jsx';
import { BackdropFields, Cutout, Edges, ElementActions, Follow, Keys, Reframe, ShotSource, Speed, Steady } from './shot.jsx';
import { Brightness, Changes, Front, InsertSource, SoundKind, SplitTitle, TitleTools } from './element.jsx';
import { Beats, Beds, Effects, External, Fillers, Measure, Movement, TooLoud, Voices } from './whole.jsx';
import { Button, Choice, ColorField, Naming, Section, Slider, TextField, Toggle, clock, seconds } from './parts.jsx';

const signed = (value) => (value > 0 ? '+' : value < 0 ? '−' : '') + Math.abs(Math.round(value * 100));
const around = (value) => signed(value - 1);
const stops = (value) => (value > 0 ? '+' : value < 0 ? '−' : '') + Math.abs(value).toFixed(2).replace('.', ',') + ' EV';
const times = (value) => value.toFixed(2).replace(/0$/, '').replace('.', ',') + '×';
const degrees = (value) => Math.round(value) + '°';
const decibels = (value) => Math.round(value).toString().replace('-', '−') + ' dB';
const PLAIN_COLOR = { exposure: 0, temperature: 0, tint: 0, contrast: 1, saturation: 1 };
const MOTION = { entrance: 'fade', loop: 'none', exit: 'fade', length: 0.5, strength: 1 };

/** Changes values of one thing; every slider is one step back, however long it was moved. */
function editor(selection) {
  return (path, value, isSmooth = true) => engine.call('change', { ...(selection ? { selection } : {}), path, value, ...(isSmooth ? { key: `${selection?.id ?? 'film'}-${path.join('.')}` } : {}) });
}

export function Inspector() {
  const { ui, film, library, timeline } = useKadr('ui', 'film', 'library', 'timeline', 'canvas');
  if (!ui || !film || !library) return <aside class="inspector" />;
  const { selection } = ui, list = { clip: film.clips, overlay: film.overlays, title: film.titles, audio: film.audioClips }[selection?.kind], item = list?.find((one) => one.id === selection.id);
  if (item) return <Element key={item.id} selection={selection} item={item} film={film} library={library} timeline={timeline} ui={ui} />;
  const tab = selection?.kind === 'captions' ? 'captions' : ui.page === 'text' ? 'captions' : ui.page === 'color' ? 'color' : ui.page === 'sound' ? 'audio' : ui.inspectorTab;
  return <aside class="inspector" aria-label="Ustawienia filmu">
    <nav class="tabs" role="tablist">{[['color', 'Kolor'], ['captions', 'Napisy'], ['motion', 'Ruch'], ['audio', 'Dźwięk']].map(([id, name]) => <button type="button" role="tab" key={id} aria-selected={id === tab} onClick={() => { if (ui.page !== 'edit') engine.call('page', { page: 'edit' }); engine.call('inspector', { tab: id }); }}>{name}</button>)}</nav>
    <div class="scroll">{tab === 'color' ? <Colors film={film} /> : tab === 'captions' ? <Captions film={film} library={library} timeline={timeline} /> : tab === 'motion' ? <Motion film={film} library={library} /> : <Voice film={film} library={library} />}</div>
  </aside>;
}

// MARK: One element

function Element({ selection, item, film, library, timeline, ui }) {
  const change = editor(selection), bar = timeline.bars.find((one) => one.selection.kind === selection.kind && one.selection.id === selection.id);
  const isShot = selection.kind === 'clip', Fields = { clip: Clip, overlay: Overlay, title: Title, audio: Sound }[selection.kind];
  return <aside class="inspector" aria-label="Zaznaczony element">
    <header class="element">
      <div><small>{ui.element?.kind}</small><h2>{ui.element?.name}</h2>{bar && <time>{clock(bar.start)} – {clock(bar.end)}, trwa {seconds(bar.end - bar.start)}</time>}</div>
      <Button onClick={() => engine.call('select', { selection: null })}>Gotowe</Button>
    </header>
    <div class="scroll">
      <div class="grid four">
        {selection.kind !== 'clip' && <Button onClick={() => engine.call('moveHere')}>Przenieś tutaj</Button>}
        <Button onClick={() => engine.call('trimToPlayhead', { isStart: true })}>{isShot ? 'Utnij przed' : 'Zacznij tu'}</Button><Button onClick={() => engine.call('trimToPlayhead', { isStart: false })}>{isShot ? 'Utnij po' : 'Skończ tu'}</Button>
        <Button onClick={() => engine.call('lengthen', { seconds: -1 })}>−1 s</Button><Button onClick={() => engine.call('lengthen', { seconds: 1 })}>+1 s</Button>
        <Button onClick={() => engine.call('duplicate')}>Powiel</Button>
        {ui.canPasteLook && <Button onClick={() => engine.call('pasteLook')}>Wklej wygląd</Button>}
      </div>
      <ElementActions selection={selection} />
      <Fields {...{ item, film, library, change, ui, selection }} />
    </div>
  </aside>;
}

function ShotColor({ value, change, path = ['color'], children }) {
  const now = { ...PLAIN_COLOR, ...value }, put = (name) => (next) => change(path, { ...now, [name]: next });
  return <Section title="Kolor tego elementu" isOpen={engine.state.ui.page === 'color'}>
    <Brightness />{children}
    <Slider label="Ekspozycja" min={-2} max={2} rest={0} show={stops} value={now.exposure} onChange={put('exposure')} />
    <Slider label="Kontrast" min={0.6} max={1.6} rest={1} show={around} value={now.contrast} onChange={put('contrast')} />
    <Slider label="Światła" min={-1} max={1} rest={0} show={signed} value={now.top ?? 0} onChange={put('top')} />
    <Slider label="Cienie" min={-1} max={1} rest={0} show={signed} value={now.lift ?? 0} onChange={put('lift')} />
    <Slider label="Temperatura" min={-1} max={1} rest={0} show={signed} value={now.temperature} onChange={put('temperature')} />
    <Slider label="Odcień" min={-1} max={1} rest={0} show={signed} value={now.tint} onChange={put('tint')} />
    <Slider label="Nasycenie" min={0} max={2} rest={1} show={around} value={now.saturation} onChange={put('saturation')} />
    {value && <Button onClick={() => change(path, null, false)}>Cofnij zmiany koloru</Button>}
  </Section>;
}

function Place({ item }) {
  const [key] = useState(() => crypto.randomUUID()), { canvas, ui } = engine.state, element = canvas?.elements.find((one) => one.selection.id === item.id && one.selection.kind === ui.selection?.kind);
  const [start, setStart] = useState(null);
  const now = element?.transform ?? item.transform.base;
  async function put(value, name) {
    const from = start ?? await engine.call('startTransform');
    if (!from) return;
    if (!start) setStart(from);
    engine.call('transform', { start: { ...from, x: now.x, y: now.y, scale: now.scale, rotation: now.rotation, opacity: from.opacity }, key: key + name, value });
  }
  return <Section title="Położenie" isOpen={false}>
    <Keys put={put} />
    <Slider label="Wielkość" min={0.1} max={4} rest={1} show={times} value={now.scale} onChange={(scale) => put({ scale }, 'scale')} />
    <Slider label="Obrót" min={-180} max={180} step={1} rest={0} show={degrees} value={now.rotation} onChange={(rotation) => put({ rotation }, 'rotation')} />
    <Slider label="W poziomie" min={-1} max={1} rest={0} show={signed} value={now.x} onChange={(x) => put({ x }, 'x')} />
    <Slider label="W pionie" min={-1} max={1} rest={0} show={signed} value={now.y} onChange={(y) => put({ y }, 'y')} />
    <div class="pair"><Button icon="turn" onClick={() => engine.call('turn')}>Obróć o 90°</Button><Button icon="mirror" onClick={() => engine.call('mirror')}>Odbij</Button></div>
    <Button onClick={() => engine.call('resetTransform')}>Wróć na swoje miejsce</Button>
  </Section>;
}

function Clip({ item, film, library, change, ui, selection }) {
  const media = film.media[item.mediaID], isVideo = media?.kind !== 'image', { desk } = useKadr('desk'), others = desk?.selected.others ?? [], index = film.clips.findIndex((one) => one.id === item.id), last = film.clips.length - 1;
  const isShared = film.clips.some((one) => one.id !== item.id && one.mediaID === item.mediaID), move = (to) => engine.call('moveClip', { id: item.id, index: to });
  return <>
    {isVideo && <Section title="Dźwięk i tempo">
      {media?.hasAudio !== false && <Slider label="Głośność nagrania" max={2} rest={1} value={item.volume} onChange={(value) => change(['volume'], value)} />}
      {index > 0 && media?.hasAudio !== false && <><Slider label="Dźwięk wcześniej lub później niż obraz" min={-1.5} max={1.5} step={0.05} rest={0} show={(value) => (value > 0 ? '+' : '') + seconds(value).replace('-', '−')} value={item.audioOffset} onChange={(value) => change(['audioOffset'], value)} /></>}
      <SoundKind item={item} film={film} />
      <Speed item={item} film={film} library={library} />
    </Section>}
    <ShotSource item={item} film={film} />
    {last > 0 && <Section title="Miejsce w filmie" isOpen={false}>
      <div class="pair"><Button icon="previous" disabled={index === 0} onClick={() => move(index - 1)}>Wcześniej</Button><Button icon="next" disabled={index === last} onClick={() => move(index + 1)}>Później</Button></div>
      <Choice label="Miejsce" value={String(index)} options={film.clips.map((_, place) => ({ id: String(place), name: `${place + 1} z ${last + 1}` }))} onChange={(place) => move(Number(place))} />
    </Section>}
    <Section title="Kadr">
      <Button icon="crop" onClick={() => engine.openCrop()}>Kadruj</Button>
      <Toggle label="Pokaż cały obraz" value={item.fitsWholeFrame} onChange={(value) => change(['fitsWholeFrame'], value, false)} />
      {item.fitsWholeFrame && item.cutout.mode === 'none' && <BackdropFields label="Tło" backdrop={item.backdrop} {...{ change, film, library, ui }} />}
      <Toggle label="Przesuwaj ujęcie palcem lub myszą" value={ui.dragsShots} onChange={() => engine.call('dragsShots')} />
    </Section>
    <Cutout {...{ selection, item, change, film, library, ui }} />
    {isVideo && <Steady item={item} change={change} />}
    <Section title="Ruch kamery"><div class="options">{library.names.cameraMoves.map((one) => <button type="button" key={one.id} onClick={() => engine.call('cameraMove', { move: one.id })}>{one.name}</button>)}</div></Section>
    <Section title="Filtr" isOpen={!!item.look}>
      <Button onClick={() => engine.call('browser', { tab: 'looks' })}>Wybierz filtr dla tego ujęcia</Button>
      {item.look && <><Slider label="Siła filtra" value={item.lookIntensity ?? 1} rest={1} onChange={(value) => change(['lookIntensity'], value)} /><Button onClick={() => engine.call('removeShotLook', { id: item.id })}>Wróć do filtra całego filmu</Button></>}
    </Section>
    <ShotColor value={item.color} change={change}>
      {last > 0 && <Button onClick={() => engine.call('matchColor', { id: item.id })}>Dopasuj do sąsiedniego ujęcia</Button>}
      {others.length > 1 && <Choice label="Dopasuj do wybranego ujęcia" value="" options={[{ id: '', name: 'Wybierz…' }, ...others]} onChange={(other) => other && engine.call('matchShot', { id: item.id, other })} />}
      {isShared && item.color && <Button onClick={() => engine.call('sameRecording', { id: item.id })}>Ta sama korekta dla całego nagrania</Button>}
    </ShotColor>
    <Place item={item} />
    {!item.needsFilm && media && <SourceFields id={item.mediaID} source={media.source} />}
  </>;
}

function Overlay({ item, film, library, change, ui, selection }) {
  const media = film.media[item.mediaID], isVideo = media?.kind === 'video', motion = item.animation ?? MOTION, isPicture = !!item.isGraphic, isImage = media?.kind === 'image', { desk } = useKadr('desk'), rate = item.speed.rate;
  if (item.effect) return <Effect item={item} library={library} change={change} />;
  return <>
    {item.chart && <Chart item={item} library={library} fonts={Fonts} />}
    {item.writing && <Writing item={item} library={library} />}
    {item.object && <ObjectMotion item={item} library={library} change={change} />}
    {desk?.selected.canWrite && <Button icon="text" onClick={() => engine.call('writeOn', { id: item.id })}>Napisz na tym</Button>}
    {!isPicture && !item.needsFilm && <InsertSource item={item} media={media} film={film} />}
    {!isPicture && !item.blend && <Section title="Układ">
      <Choice label="Miejsce w kadrze" value={item.layout} options={library.names.layouts} onChange={(value) => change(['layout'], value, false)} />
      {film.overlays.filter((one) => !one.isGraphic && !one.effect).length > 1 && <Button onClick={() => engine.call('layoutForAll', { id: item.id })}>Ten układ dla wszystkich nakładek</Button>}
      {item.layout !== 'fullscreen' && !item.layout.startsWith('split') && <><Slider label="Wielkość" min={0.05} max={1} rest={0.82} value={item.frame.scale} onChange={(value) => change(['frame', 'scale'], value)} /><Slider label="Zaokrąglenie" max={0.5} rest={0.05} value={item.frame.cornerRadius} onChange={(value) => change(['frame', 'cornerRadius'], value)} />
        <Slider label="Cień" rest={0.45} value={item.frame.shadow} onChange={(value) => change(['frame', 'shadow'], value)} /><Toggle label="Ramka" value={item.frame.hasBorder} onChange={(value) => change(['frame', 'hasBorder'], value, false)} /></>}
      <Toggle label="Filtr filmu także tutaj" value={item.frame.appliesLook} onChange={(value) => change(['frame', 'appliesLook'], value, false)} />
      <Button icon="crop" onClick={() => engine.openCrop()}>Kadruj</Button>
    </Section>}
    {isVideo && <Section title="Dźwięk i tempo">
      {media.hasAudio !== false && <><Slider label="Głośność" max={1} rest={0} value={item.volume} onChange={(value) => change(['volume'], value)} />{item.volume > 0 && <SoundKind item={item} film={film} />}</>}
      <Slider label="Tempo" min={0.25} max={4} step={0.05} rest={1} show={times} value={item.speed.rate} onChange={(rate) => engine.call('overlaySpeed', { id: item.id, rate })} />
    </Section>}
    <Section title="Animacja">
      <Choice label="Pojawia się" value={motion.entrance} options={library.names.moves} onChange={(value) => change(['animation'], { ...motion, entrance: value }, false)} />
      <Choice label="W trakcie" value={motion.loop} options={library.names.loops} onChange={(value) => change(['animation'], { ...motion, loop: value }, false)} />
      <Choice label="Znika" value={motion.exit} options={library.names.moves} onChange={(value) => change(['animation'], { ...motion, exit: value }, false)} />
      <Slider label="Czas wejścia i wyjścia" min={0.1} max={2} step={0.05} rest={0.5} show={seconds} value={motion.length} onChange={(value) => change(['animation'], { ...motion, length: value })} />
      <Slider label="Siła ruchu" max={2} value={motion.strength} rest={1} onChange={(value) => change(['animation'], { ...motion, strength: value })} />
      <div class="pair"><Button icon="play" onClick={() => engine.call('playElement')}>Podgląd</Button><Button disabled={!item.animation} onClick={() => change(['animation'], null, false)}>Bez animacji</Button></div>
    </Section>
    <Front {...{ item, film, change, isImage }} />
    {isPicture && !item.writing?.board && <DrawingColors item={item} ui={ui} change={change} />}
    {!isPicture && <ShotColor value={item.color} change={change}><Button onClick={() => engine.call('matchInsert', { id: item.id })}>Dopasuj do ujęcia pod spodem</Button></ShotColor>}
    {!isPicture && <Cutout {...{ selection, item, change, film, library, ui }} />}
    <Follow />
    <Place item={item} />
    {!isPicture && !item.needsFilm && media && <SourceFields id={item.mediaID} source={media.source} insert={item.id} />}
  </>;
}

function Effect({ item, library, change }) {
  const { effect } = item, put = (name, isSmooth = true) => (value) => change(['effect', name], value, isSmooth);
  return <><Section title={library.names.effects.find((one) => one.id === effect.kind)?.name ?? 'Efekt'}>
    <Choice label="Efekt" value={effect.kind} options={library.names.effects} onChange={put('kind', false)} />
    <Choice label="Gdzie" value={effect.area} options={library.names.areas} onChange={(area) => engine.call('effectArea', { id: item.id, area })} />
    {effect.kind === 'magnify' ? <Slider label="Powiększenie" min={0.02} max={1} show={(value) => times(1.1 + 1.9 * value)} value={effect.amount} onChange={put('amount')} /> : <Slider label="Siła" min={0.02} value={effect.amount} onChange={put('amount')} />}
    {!['darken', 'brighten'].includes(effect.kind) && <Slider label="Przyciemnienie" max={0.8} value={effect.dim} rest={0} onChange={put('dim')} />}
    {effect.area !== 'whole' && <><Slider label="Miękkość krawędzi" value={effect.softness} onChange={put('softness')} /><Slider label="Proporcje" min={0.3} max={3} show={times} value={effect.proportion} onChange={put('proportion')} /><Toggle label="Wszystko poza tym miejscem" value={effect.isOutside} onChange={put('isOutside', false)} /></>}
    <Slider label="Pojawia się przez" max={3} step={0.1} show={seconds} value={effect.rise} onChange={put('rise')} />
    <Slider label="Znika przez" max={3} step={0.1} show={seconds} value={effect.fall} onChange={put('fall')} />
    {effect.area !== 'whole' && <Slider label="Wielkość pola" min={0.05} max={1.5} value={item.frame.scale} onChange={(value) => change(['frame', 'scale'], value)} />}
    <Button icon="play" onClick={() => engine.call('playElement')}>Podgląd</Button>
    {effect.kind !== 'magnify' && <Toggle label="Osoba zostaje bez efektu" value={effect.sparesPerson} onChange={put('sparesPerson', false)} />}
  </Section>{effect.area !== 'whole' && <><Follow covers={effect.kind !== 'magnify' && !effect.isOutside} /><Place item={item} /></>}</>;
}

function Fonts({ label, value, library, onChange }) {
  const groups = useMemo(() => library.names.fontKinds.map((kind) => [kind.name, library.fonts.filter((font) => font.category === kind.id)]).filter(([, list]) => list.length), [library]);
  return <label class="choice"><span>{label}</span><select value={value} onChange={(event) => onChange(event.currentTarget.value)}>{groups.map(([name, list]) => <optgroup label={name} key={name}>{list.map((font) => <option key={font.id} value={font.id}>{font.id}</option>)}</optgroup>)}</select></label>;
}

/** Appearance of written words, the same for titles and captions */
function TextStyle({ style, base, change, library, ui, isCaption }) {
  const put = (name, isSmooth = true) => (value) => change([...base, name], value, isSmooth);
  return <>
    <Section title="Pismo">
      <Fonts label="Czcionka" value={style.fontID} library={library} onChange={put('fontID', false)} />
      <Slider label="Wielkość" min={0.02} max={0.2} rest={0.058} show={(value) => String(Math.round(value * 1000))} value={style.size} onChange={put('size')} />
      <Slider label="Grubość" min={100} max={900} step={50} show={Math.round} value={style.weight} onChange={put('weight')} />
      <div class="toggles"><Toggle label="Kursywa" value={style.italic} onChange={put('italic', false)} /><Toggle label="Wielkie litery" value={style.isUppercase} onChange={put('isUppercase', false)} /></div>
      <Slider label="Odstępy liter" min={-0.05} max={0.3} rest={0} show={(value) => String(Math.round(value * 1000))} value={style.tracking} onChange={put('tracking')} />
      <Slider label="Odstępy wierszy" min={0.8} max={2} rest={1.12} show={times} value={style.lineSpacing} onChange={put('lineSpacing')} />
      <Slider label="Szerokość tekstu" min={0.3} max={1} rest={0.92} value={style.wrapWidth} onChange={put('wrapWidth')} />
      <Button onClick={actions.addFonts}>Dodaj własną czcionkę</Button>
    </Section>
    <Section title="Kolory i tło">
      <ColorField label="Tekst" value={style.textColor} film={ui.filmColors} onChange={put('textColor')} />
      <ColorField label="Wyróżnienie" value={style.accentColor} film={ui.filmColors} onChange={put('accentColor')} />
      <ColorField label="Ramka pod tekstem" value={style.boxColor} film={ui.filmColors} onChange={put('boxColor')} onRemove={() => change([...base, 'boxColor'], null, false)} />
      <Slider label="Cień" rest={0.35} value={style.shadowOpacity} onChange={put('shadowOpacity')} />
      <Slider label="Obrys" rest={0} value={style.outline ?? 0} onChange={put('outline')} />
      <Slider label="Przyciemnione tło" rest={0} value={style.backing ?? 0} onChange={put('backing')} />
    </Section>
    <Section title="Animacja">
      <Choice label="Styl" value={style.animation} options={library.names.animations.filter((one) => !isCaption || one.id !== 'behindSpeakerChapter')} onChange={put('animation', false)} />
      {isCaption && <><Choice label="Co wyróżniać" value={style.emphasis} options={[{ id: 'activeWord', name: 'Aktywne słowo' }, { id: 'keywords', name: 'Kluczowe słowa' }]} onChange={put('emphasis', false)} /><Slider label="Słów naraz" min={1} max={12} step={1} show={Math.round} value={style.maxWordsPerCue} onChange={put('maxWordsPerCue')} /><Fonts label="Czcionka wyróżnień" value={style.accentFontID} library={library} onChange={put('accentFontID', false)} /></>}
      <Slider label="Wysokość na ekranie" min={0.05} max={0.95} rest={0.7} value={style.verticalPosition} onChange={put('verticalPosition')} />
    </Section>
  </>;
}

function Title({ item, library, change, ui }) {
  const { desk } = useKadr('desk');
  return <>
    <Section title="Tekst"><TextField label="Tekst tytułu" isLong value={item.text} onChange={(value) => change(['text'], value)} />
      {!item.plate && <Toggle label="Za osobą" value={item.style.animation === 'behindSpeakerChapter'} onChange={(isBehind) => change(['style', 'animation'], isBehind ? 'behindSpeakerChapter' : 'fadeLift', false)} />}
      <Choice label="W trakcie" value={item.loop ?? 'none'} options={library.names.loops} onChange={(value) => change(['loop'], value === 'none' ? null : value, false)} />
      <Toggle label="Początek rozdziału na YouTube" value={item.isChapter} onChange={(value) => change(['isChapter'], value || null, false)} />
      <Button onClick={() => engine.call('matchToFilm')}>Dopasuj kolory do filmu</Button>
      <TitleTools item={item} desk={desk} change={change} /></Section>
    <SplitTitle item={item} change={change} library={library} Fonts={Fonts} ui={ui} />
    <TextStyle style={item.style} base={['style']} {...{ change, library, ui }} />
    <Follow />
    <Place item={item} />
  </>;
}

function Sound({ item, change }) {
  const { timeline } = engine.state, bar = timeline.bars.find((one) => one.id === item.id), length = bar ? bar.end - bar.start : 10;
  return <><Section title="Dźwięk">
    <Slider label="Głośność" max={2} rest={0.5} value={item.volume} onChange={(value) => change(['volume'], value)} />
    <Slider label="Wejście" max={Math.min(10, length)} step={0.1} rest={0} show={seconds} value={item.fadeIn} onChange={(value) => change(['fadeIn'], value)} />
    <Slider label="Wyciszenie na końcu" max={Math.min(10, length)} step={0.1} rest={0} show={seconds} value={item.fadeOut} onChange={(value) => change(['fadeOut'], value)} />
    {['music', 'ambient'].includes(item.lane) && <Toggle label="W kółko do końca" value={item.loops} onChange={(value) => change(['loops'], value, false)} />}
    <Edges />
    {item.lane === 'narration' && <Button icon="captions" onClick={() => engine.call('captionNarration', { id: item.id })}>Generuj napisy z tego nagrania</Button>}
  </Section><Changes item={item} change={change} /><SoundSource item={item} /></>;
}

// MARK: Whole film

function Wheel({ label, value, onChange }) {
  const hand = useRef(), now = value ?? { x: 0, y: 0, level: 0 }, reach = 43;
  const put = (x, y) => { const length = Math.max(1, Math.hypot(x, y)); onChange({ ...now, x: x / length, y: y / length }); };
  // Upwards is plus, and the ring moves half as fast as the hand.
  const move = (event) => { const { from, x, y } = hand.current ?? {}; if (!from) return; const size = event.currentTarget.clientWidth * reach / 100; put(from.x + (event.clientX - x) / size / 2, from.y - (event.clientY - y) / size / 2); };
  const keys = (event) => { const step = { ArrowLeft: [-0.05, 0], ArrowRight: [0.05, 0], ArrowUp: [0, 0.05], ArrowDown: [0, -0.05] }[event.key]; if (step) { event.preventDefault(); event.stopPropagation(); put(now.x + step[0], now.y + step[1]); } };
  return <div class="wheel"><div role="slider" aria-label={`${label}, kolor`} aria-valuenow={Math.round(Math.hypot(now.x, now.y) * 100)} aria-valuetext={`${signed(now.x)}, ${signed(now.y)}`} tabindex="0" onPointerDown={(event) => { event.currentTarget.setPointerCapture(event.pointerId); hand.current = { from: now, x: event.clientX, y: event.clientY }; }}
    onPointerMove={move} onPointerUp={() => { hand.current = null; }} onPointerCancel={() => { hand.current = null; }} onDblClick={() => onChange({ ...now, x: 0, y: 0 })} onKeyDown={keys}><i style={{ left: `${50 + now.x * reach}%`, top: `${50 - now.y * reach}%` }} /></div>
    <input type="range" min={-1} max={1} step={0.01} value={now.level} aria-label={`${label}, jasność`} style={{ '--part': `${(now.level + 1) * 50}%` }} onInput={(event) => onChange({ ...now, level: Number(event.currentTarget.value) })} onDblClick={() => onChange({ ...now, level: 0 })} /><span>{label}</span></div>;
}

const HUES = ['Czerwony', 'Pomarańczowy: skóra i drewno', 'Żółty', 'Zielony', 'Turkusowy', 'Niebieski', 'Fioletowy', 'Różowy'];

function Colors({ film }) {
  const { look } = film, change = editor(null), put = (name) => (value) => change(['look', name], value), [hue, setHue] = useState(1), hues = look.hues ?? HUES.map(() => ({ hue: 0, saturation: 0, brightness: 0 }));
  const shift = (name) => (value) => change(['look', 'hues'], hues.map((one, index) => index === hue ? { ...one, [name]: value } : one));
  return <>
    <Section title="Wykres jasności" isOpen={false}><Brightness /></Section>
    <div class="fields top"><Slider label="Siła filtra" rest={1} value={film.lookIntensity} onChange={(value) => change(['lookIntensity'], value)} />
      <div class="pair"><Button onClick={() => engine.call('browser', { tab: 'looks' })}>Filtry</Button><Button onClick={() => engine.call('autoLook')} disabled={!film.clips.length}>Dobierz kolor sam</Button></div>
      <Naming label="Zapisz jako mój filtr" onName={(text) => engine.call('saveLook', { text })} /></div>
    <Section title="Koła koloru"><div class="wheels"><Wheel label="Cienie" value={look.shadowWheel} onChange={put('shadowWheel')} /><Wheel label="Środek" value={look.midtoneWheel} onChange={put('midtoneWheel')} /><Wheel label="Światła" value={look.highlightWheel} onChange={put('highlightWheel')} /></div></Section>
    <Section title="Korekcja">
      <Slider label="Ekspozycja" min={-2} max={2} rest={0} show={stops} value={look.exposureEV} onChange={put('exposureEV')} />
      <Slider label="Kontrast" min={0.6} max={1.6} rest={1} show={around} value={look.contrast} onChange={put('contrast')} />
      <Slider label="Światła" min={-1} max={1} rest={0} show={signed} value={look.highlights} onChange={put('highlights')} />
      <Slider label="Cienie" min={-1} max={1} rest={0} show={signed} value={look.shadows} onChange={put('shadows')} />
      <Slider label="Temperatura" min={-1} max={1} rest={0} show={signed} value={look.temperature} onChange={put('temperature')} />
      <Slider label="Odcień" min={-1} max={1} rest={0} show={signed} value={look.tint} onChange={put('tint')} />
      <Slider label="Nasycenie" min={0} max={2} rest={1} show={around} value={look.saturation} onChange={put('saturation')} />
    </Section>
    <Section title="Jeden kolor" isOpen={false}>
      <Choice label="Który" value={String(hue)} options={HUES.map((name, index) => ({ id: String(index), name }))} onChange={(value) => setHue(Number(value))} />
      <Slider label="Odcień" min={-1} max={1} rest={0} show={signed} value={hues[hue].hue} onChange={shift('hue')} /><Slider label="Nasycenie" min={-1} max={1} rest={0} show={signed} value={hues[hue].saturation} onChange={shift('saturation')} /><Slider label="Jasność" min={-1} max={1} rest={0} show={signed} value={hues[hue].brightness} onChange={shift('brightness')} />
      {look.hues && <Button onClick={() => change(['look', 'hues'], null, false)}>Przywróć wszystkie kolory</Button>}
    </Section>
    <Section title="Film" isOpen={false}>
      <Slider label="Miękki blask" rest={0} value={look.bloom} onChange={put('bloom')} /><Slider label="Halacja" rest={0} value={look.halation} onChange={put('halation')} /><Slider label="Ziarno" rest={0} value={look.grain} onChange={put('grain')} />
      {look.grain > 0 && <Slider label="Kolor ziarna" rest={0.15} value={look.grainChroma} onChange={put('grainChroma')} />}<Slider label="Krzywa filmowa (ACES)" rest={0} value={look.acesMix} onChange={put('acesMix')} />
      <Slider label="Winieta" rest={0} value={look.vignette} onChange={put('vignette')} /><Slider label="Ciepło cieni" min={-1} max={1} rest={0} show={signed} value={look.shadowWarmth} onChange={put('shadowWarmth')} /><Slider label="Ciepło świateł" min={-1} max={1} rest={0} show={signed} value={look.highlightWarmth} onChange={put('highlightWarmth')} />
    </Section>
    <Section title="Własna tabela kolorów (.cube)" isOpen={!!look.lutFileName}>
      {look.lutFileName && <><p class="quiet">{look.lutFileName}</p><Slider label="Siła tabeli" rest={1} value={look.lutMix} onChange={put('lutMix')} /><Button onClick={() => change(['look', 'lutFileName'], null, false)}>Usuń tabelę</Button></>}
      <Button icon="file" onClick={actions.addLUT}>Wczytaj plik .cube</Button>
    </Section>
  </>;
}

function Captions({ film, library, timeline }) {
  const change = editor(null), { player, ui, desk } = useKadr('ui', 'desk'), [text, setText] = useState(''), [isWriting, setWriting] = useState(false), hasWords = timeline?.cues.length > 0;
  const now = player?.time ?? 0, current = timeline?.cues.findIndex((cue) => now >= cue.start && now < cue.end);
  return <>
    <Section title="Tekst napisów">
      <SpeechButton isQuiet />
      {!hasWords && <p class="quiet">Masz już gotowy tekst? Wczytaj plik z napisami albo wklej słowa, a Kadr rozłoży je na film.</p>}
      <div class="pair"><Button icon="file" disabled={!film.clips.length} onClick={actions.addWords}>Plik SRT lub VTT</Button><Button icon="text" disabled={!film.clips.length} aria-expanded={isWriting} onClick={() => setWriting(!isWriting)}>Wklej tekst</Button></div>
      {isWriting && <><textarea rows="5" aria-label="Tekst do rozłożenia na film" value={text} onInput={(event) => setText(event.currentTarget.value)} /><Button class="light" disabled={!text.trim()} onClick={() => { engine.call('pasteText', { text }); setWriting(false); setText(''); }}>Rozłóż na film</Button></>}
      {desk?.hiddenWords && <Button onClick={() => engine.call('showHidden')}>Przywróć ukryte napisy</Button>}
      {hasWords && <Toggle label="Pokaż napisy w filmie" value={film.captionsVisible} onChange={(value) => change(['captionsVisible'], value, false)} />}
      {hasWords && <ol class="cues">{timeline.cues.map((cue, index) => <li key={cue.words[0] ?? index} class={index === current ? 'now' : ''}><button type="button" title="Przejdź do tego miejsca" onClick={() => engine.call('seek', { time: cue.start + 0.05 })}>{clock(cue.start)}</button><TextField label={`Napis ${index + 1}`} value={cue.text} onChange={(value) => engine.call('rewriteCue', { words: cue.words, text: value })} /></li>)}</ol>}
    </Section>
    <TextStyle style={film.captionStyle} base={['captionStyle']} isCaption {...{ change, library, ui }} />
    <Fillers film={film} />
  </>;
}

function Motion({ film, library }) {
  const change = editor(null);
  return <>
    <Reframe film={film} />
    <Movement film={film} library={library} />
    <Section title="Film"><Choice label="Klatki na sekundę" value={String(film.frameRate)} options={['24', '25', '30', '50', '60'].map((id) => ({ id, name: id }))} onChange={(value) => change(['frameRate'], Number(value), false)} />
      <Toggle label="Pokaż pola zasłaniane przez aplikacje" value={engine.state.ui.showsSafeZones} onChange={() => engine.call('safeZones')} /></Section>
  </>;
}

function Voice({ film, library }) {
  const change = editor(null), { voice, ducking } = film;
  return <>
    <TooLoud />
    <Section title="Lektor">
      <p class="quiet">Nagranie zaczyna się tam, gdzie stoi czerwona linia. Film gra wtedy bez dźwięku, żeby mikrofon go nie słyszał.</p>
      <TextField label="Tekst do czytania podczas nagrywania" placeholder="Tekst do czytania podczas nagrywania" isLong value={film.script ?? ''} onChange={(text) => engine.call('script', { text })} />
      <Button class="light" icon="voice" disabled={!film.clips.length} onClick={() => engine.call('record')}>Nagraj lektora</Button>
      <Button icon="file" disabled={!film.clips.length} onClick={actions.addNarration}>Dodaj nagrany plik</Button>
    </Section>
    <Section title="Głos">
      <Slider label="Głośność nagrań" max={2} rest={1} value={voice.volume} onChange={(value) => change(['voice', 'volume'], value)} />
      <Toggle label="Popraw głos" value={voice.masteringEnabled} onChange={(value) => change(['voice', 'masteringEnabled'], value, false)} />
      {voice.masteringEnabled && <Voices library={library} />}
      <Measure film={film} />
    </Section>
    <External film={film} />
    <Section title="Muzyka pod głosem">
      <Toggle label="Ściszaj muzykę, gdy ktoś mówi" value={ducking.isEnabled} onChange={(value) => change(['ducking', 'isEnabled'], value, false)} />
      {ducking.isEnabled && <><Slider label="Muzyka" min={-24} max={0} step={1} rest={-9} show={decibels} value={ducking.musicReductionDB} onChange={(value) => change(['ducking', 'musicReductionDB'], value)} />
        <Slider label="Tło" min={-24} max={0} step={1} rest={-8} show={decibels} value={ducking.ambientReductionDB} onChange={(value) => change(['ducking', 'ambientReductionDB'], value)} />
        {film.audioClips.some((one) => one.lane === 'narration') && <Slider label="Rozmówca pod lektorem" min={-30} max={0} step={1} show={decibels} value={ducking.voiceReductionDB ?? ducking.musicReductionDB} onChange={(value) => change(['ducking', 'voiceReductionDB'], value)} />}
        <Slider label="Jak szybko cichnie" min={20} max={600} step={10} rest={120} show={(value) => Math.round(value) + ' ms'} value={ducking.attackMs} onChange={(value) => change(['ducking', 'attackMs'], value)} />
        <Slider label="Jak szybko wraca" min={100} max={2000} step={50} rest={650} show={(value) => Math.round(value) + ' ms'} value={ducking.releaseMs} onChange={(value) => change(['ducking', 'releaseMs'], value)} /></>}
    </Section>
    <Beats />
    <Effects film={film} />
    <Section title="Dźwięki"><Beds /><Button onClick={() => engine.call('browser', { tab: 'sounds' })}>Biblioteka dźwięków</Button><Button icon="file" onClick={() => actions.addSounds()}>Dodaj dźwięk z dysku</Button></Section>
  </>;
}
