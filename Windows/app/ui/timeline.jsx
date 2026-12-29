// The timeline: the playhead stands still in the middle and the film moves under it, as on the iPad.
import { useEffect, useLayoutEffect, useRef, useState } from 'preact/hooks';
import { engine, mediaPath, soundPath, thumbnail, useKadr, wave } from './engine.js';
import { Icon } from './icons.jsx';
import { Button, Slider, seconds } from './parts.jsx';

const RULER = 24, HEADER = 118, GAP = 2, HANDLE = 14;
const COLORS = { titles: ['#66558A', '#CBBDEB'], captions: ['#5E5029', '#E6D49C'], effects: ['#3F6266', '#B5DADD'], overlays: ['#3B3B3B', '#D0D0D0'], video: ['#3B3B3B', '#D0D0D0'], voice: ['#2B4A39', '#8FD0A6'], music: ['#3E3B57', '#A9A2DA'], ambient: ['#2A4452', '#80B5CB'], narration: ['#4A4A2B', '#D6D08F'], sfx: ['#4D3A2F', '#DDAE8B'] };
const ACCENT = '#E9B949', PLAYHEAD = '#FF4F34';
const same = (a, b) => !!a && !!b && a.kind === b.kind && a.id === b.id;

/** Heights and places of the rows; many tracks get lower, never lower than a finger can find. */
export function rows(lanes, height) {
  const wanted = lanes.map((lane) => Math.max(lane.height, lane.lines * 24)), least = lanes.map((lane) => Math.max(lane.name === 'video' ? 46 : 24, lane.lines * 20));
  const room = height - RULER - lanes.length * GAP, sum = wanted.reduce((a, b) => a + b, 0), low = least.reduce((a, b) => a + b, 0);
  const part = sum <= room ? 1 : Math.max(0, (room - low) / Math.max(1, sum - low)), extra = sum < room ? Math.min(1.35, room / sum) : 1;
  let y = 0;
  return lanes.map((lane, index) => { const h = Math.floor(part === 1 ? wanted[index] * extra : least[index] + (wanted[index] - least[index]) * part), row = { lane, y, h }; y += h + GAP; return row; });
}

export function Timeline() {
  const { timeline, ui, film } = useKadr('timeline', 'ui', 'film', 'player');
  const canvas = useRef(), box = useRef(), view = useRef({ scroll: 0 }).current;
  const [joint, setJoint] = useState(null), [menu, setMenu] = useState(null), [size, setSize] = useState([800, 260]);
  const list = rows(timeline?.lanes ?? [], size[1]);
  const total = list.length ? list.at(-1).y + list.at(-1).h : 0;
  view.scroll = Math.min(view.scroll, Math.max(0, total - (size[1] - RULER)));
  Object.assign(view, { list, size, total });

  useEffect(() => {
    const watcher = new ResizeObserver(([{ contentRect }]) => setSize([contentRect.width, contentRect.height]));
    watcher.observe(box.current);
    let frame, last = '';
    const loop = () => {
      const now = `${engine.time}|${view.version}|${view.scroll}`;
      if (now !== last) { last = now; paint(canvas.current, view); }
      frame = requestAnimationFrame(loop);
    };
    frame = requestAnimationFrame(loop);
    return () => { watcher.disconnect(); cancelAnimationFrame(frame); };
  }, []);
  view.version = (view.version ?? 0) + 1;
  const redraw = () => { view.version++; };

  useEffect(() => surface(canvas.current, view, { redraw, openJoint: setJoint, openMenu: setMenu }), []);

  if (!timeline) return <><div class="timeline" ref={box}><canvas ref={canvas} /></div></>;
  return <><div class="timeline" ref={box}>
    <canvas ref={canvas} role="application" aria-label={`Oś czasu, film trwa ${seconds(timeline.duration)}`} tabindex="0" />
    <div class="lanes" style={{ width: HEADER, top: RULER }}>
      <div style={{ transform: `translateY(${-view.scroll}px)` }}>
        {list.map(({ lane, h }) => <LaneName key={lane.code} lane={lane} height={h} />)}
      </div>
    </div>
    {joint && film?.clips.some((clip) => clip.id === joint.clip) && <Joint {...joint} film={film} onClose={() => setJoint(null)} />}
    {joint?.found && <Seam {...joint} onClose={() => setJoint(null)} />}
    {menu && !ui?.isPicking && <PlaceMenu {...menu} ui={ui} onClose={() => setMenu(null)} />}
    {!ui?.isPicking && <Cameras />}
  </div>{ui?.isPicking && <PickBar count={ui.picked.length} canPasteLook={ui.canPasteLook} />}</>;
}

/** What several chosen elements can do together */
function PickBar({ count, canPasteLook }) {
  const call = (name) => () => engine.call(name);
  return <div class="pickbar" role="toolbar" aria-label="Zaznaczone elementy"><b>{count ? `Wybrane: ${count}` : 'Dotknij elementów, które chcesz zaznaczyć razem.'}</b><span class="gap" />
    <Button onClick={call('pickEverything')}>Wszystko</Button><Button onClick={call('pickFromHere')}>Od tego miejsca</Button>
    {count > 0 && <><Button onClick={call('movePickedHere')}>Przenieś tu</Button><Button onClick={call('copy')}>Kopiuj</Button>{canPasteLook && <Button onClick={call('givePickedLook')}>Wklej wygląd</Button>}<Button class="danger" onClick={call('delete')}>Usuń</Button></>}
    <Button class="light" onClick={() => engine.call("pick", { ends: true })}>Gotowe</Button></div>;
}

/** The right button of the mouse or of the pen, or a finger held on an empty place */
function PlaceMenu({ x, y, isElement, ui, onClose }) {
  const menu = useRef();
  // Beside the place, and always whole inside the window
  useLayoutEffect(() => { const { style, offsetWidth, offsetHeight, offsetParent } = menu.current, { left, top } = offsetParent?.getBoundingClientRect() ?? { left: 0, top: 0 }; style.left = Math.max(8, Math.min(x + left, innerWidth - offsetWidth - 8)) + 'px'; style.top = Math.max(8, Math.min(y + top, innerHeight - offsetHeight - 8)) + 'px'; }, [x, y]);
  const { desk } = useKadr('desk'), markers = desk?.markers ?? 0, item = (name, order, values) => <button type="button" onClick={() => { onClose(); engine.call(order, values); }}>{name}</button>;
  return <><div class="away" onPointerDown={onClose} onContextMenu={(event) => { event.preventDefault(); onClose(); }} /><div class="menu place" ref={menu} role="menu">
    {isElement ? <>{item('Kopiuj', 'copy')}{item('Powiel', 'duplicate')}{item('Przenieś tu', 'moveHere')}{item('Do końca ujęcia', 'stretch', { reach: 'shot' })}{item('Do końca filmu', 'stretch', { reach: 'film' })}{ui.canPasteLook && item('Wklej wygląd', 'pasteLook')}{item('Zaznacz więcej', 'pick', { ids: [ui.selection?.id].filter(Boolean) })}{item('Usuń', 'delete')}</>
      : <>{ui.canPaste && item('Wklej tu', 'paste')}{ui.canPaste && markers > 0 && item(`Wklej na znacznikach (${markers})`, 'pasteAtMarkers')}{item('Kopiuj wszystko w tym miejscu', 'copy')}{item('Zaznacz kilka elementów', 'pick', { ids: [] })}{item('Zaznacz wszystko od tego miejsca', 'pickFromHere')}{item('Znacznik', 'marker')}</>}
  </div></>;
}

/** Another camera from this place on */
function Cameras() {
  const { cameras } = useKadr('cameras');
  if (!cameras?.list.length) return null;
  return <div class="cameras" role="group" aria-label="Kamera od tego miejsca">{[{ name: 'Główna' }, ...cameras.list].map(({ id, name }) => <button type="button" key={id ?? 'main'} aria-pressed={(id ?? null) === (cameras.shown ?? null)} title="Pokaż tę kamerę od czerwonej linii" onClick={() => engine.call('showCamera', { id })}>{name}</button>)}</div>;
}

function LaneName({ lane, height }) {
  const [isOpen, setOpen] = useState(false);
  const act = (name) => { setOpen(false); engine.call(name, { lane: lane.code }); };
  const canTurnOff = lane.name !== 'video' || lane.isOff;
  return <div class="lane" style={{ height }}>
    <button type="button" aria-expanded={isOpen} title={`Ścieżka: ${lane.title}`} onClick={() => setOpen(!isOpen)} class={lane.isOff ? 'off' : ''}>
      <Icon name={lane.isLocked ? 'lock' : lane.isOff ? (lane.isSound ? 'mute' : 'close') : lane.name === 'titles' ? 'text' : lane.name} size={15} /><span>{lane.title}</span>
    </button>
    {isOpen && <><div class="away" onPointerDown={() => setOpen(false)} /><div class="menu">
      {canTurnOff && <button type="button" onClick={() => act('toggleLane')}><Icon name={lane.isOff ? 'eye' : lane.isSound ? 'mute' : 'close'} size={16} />{lane.isOff ? 'Włącz' : lane.isSound ? 'Wycisz' : 'Ukryj'}</button>}
      {lane.isSound && <button type="button" onClick={() => act('solo')}><Icon name="sound" size={16} />Słuchaj tylko tej</button>}
      <button type="button" onClick={() => act('toggleLock')}><Icon name={lane.isLocked ? 'open' : 'lock'} size={16} />{lane.isLocked ? 'Odblokuj' : 'Zablokuj'}</button>
      {lane.isSound && <button type="button" onClick={() => act('solo')}><Icon name="sfx" size={16} />Tylko ta ścieżka</button>}
    </div></>}
  </div>;
}

/** A red line inside of a shot: something was cut out there. Listening leaves the choice open, so that it can be made with the sound still in the ear. */
function Seam({ found, x, onClose }) {
  const act = (name) => engine.call(found.kind === 'pause' ? 'spokenPause' : 'cutWordsHere', { ...found, act: name });
  return <><div class="away" onPointerDown={onClose} /><div class="menu joint seam" style={{ left: Math.min(Math.max(x - 130, HEADER + 6), innerWidth - 280) }}>
    <h3>{found.title}</h3>
    <button type="button" onClick={() => act('listen')}><Icon name="sound" size={16} />Posłuchaj</button>
    <button type="button" onClick={() => { act('restore'); onClose(); }}><Icon name="undo" size={16} />Przywróć</button>
  </div></>;
}

function Joint({ clip: id, x, film, onClose }) {
  const { library } = engine.state, clip = film.clips.find((one) => one.id === id), selection = { kind: 'clip', id };
  const change = (path, value, key) => engine.call('change', { selection, path: ['transition', path], value, key });
  return <><div class="away" onPointerDown={onClose} /><div class="menu joint" style={{ left: Math.min(Math.max(x - 130, HEADER + 6), innerWidth - 280) }}>
    <h3>Przejście</h3>
    <div class="options">{library.names.transitions.map((one) => <button type="button" key={one.id} aria-pressed={clip.transition.kind === one.id} onClick={() => change('kind', one.id)}>{one.name}</button>)}</div>
    {clip.transition.kind !== 'cut' && <Slider label="Długość" min={0.1} max={2} step={0.05} rest={0.5} value={clip.transition.duration} show={seconds} onChange={(value) => change('duration', value, 'transition-' + id)} />}
  </div></>;
}

// MARK: Drawing

function paint(canvas, view) {
  const { timeline, ui, film } = engine.state, [width, height] = view.size, ratio = devicePixelRatio;
  if (!canvas || !timeline || !film) return;
  if (canvas.width !== Math.round(width * ratio) || canvas.height !== Math.round(height * ratio)) { canvas.width = Math.round(width * ratio); canvas.height = Math.round(height * ratio); }
  const c = canvas.getContext('2d'), scale = ui.zoom, now = view.hand ? view.time ?? engine.time : engine.time;
  view.time = now;
  view.middle = HEADER + (width - HEADER) / 2;
  const x = (time) => view.middle + (time - now) * scale;
  Object.assign(view, { x, scale, now });
  c.setTransform(ratio, 0, 0, ratio, 0, 0);
  c.fillStyle = '#1A1A1A';
  c.fillRect(0, 0, width, height);
  c.font = '12px "Inter.ttf", "Segoe UI", system-ui, sans-serif';
  c.textBaseline = 'middle';
  c.save();
  c.beginPath(); c.rect(HEADER, RULER, width - HEADER, height - RULER); c.clip();
  for (const { lane, y, h } of view.list) {
    const top = RULER + y - view.scroll;
    c.fillStyle = '#1F1F1F';
    c.fillRect(HEADER, top, width - HEADER, h);
    if (top > height || top + h < RULER) continue;
    c.globalAlpha = lane.isOff ? 0.35 : 1;
    if (lane.name === 'captions') cues(c, timeline, x, top, h, width);
    if (lane.name === 'voice') voices(c, timeline, film, x, top, h, width);
    for (const bar of timeline.bars) {
      if (bar.lane !== lane.code || !timeline.duration && !film.overlays.length && !film.titles.length) continue;
      const row = h / bar.lines, a = x(bar.start), b = x(bar.end);
      if (b < HEADER || a > width) continue;
      drawBar(c, bar, lane, film, timeline, x, a, b, top + bar.line * row, row - (bar.lines > 1 ? 1 : 0), width, view);
    }
    c.globalAlpha = 1;
  }
  joints(c, timeline, x, view);
  for (const bar of timeline.bars) {
    const isPicked = ui.isPicking && ui.picked.includes(bar.id);
    if (!isPicked && !same(bar.selection, ui.selection)) continue;
    const place = barBox(bar, view);
    if (place) frame(c, place, !isPicked && !place.isLocked);
  }
  if (view.hand?.target !== undefined && view.hand.target !== null) { c.fillStyle = ACCENT; c.fillRect(Math.round(x(view.hand.target)), RULER, 1, height); }
  if (view.hand?.drop !== undefined) { const row = view.list.find((one) => one.lane.name === 'video'); c.fillStyle = ACCENT; c.fillRect(x(view.hand.dropTime) - 2, RULER + row.y - view.scroll - 3, 4, row.h + 6); }
  c.restore();
  ruler(c, x, scale, width, film, timeline);
  const line = Math.round(view.middle);
  c.fillStyle = PLAYHEAD;
  c.fillRect(line - 1, 0, 2, height);
  c.beginPath(); c.moveTo(line - 8, 0); c.lineTo(line + 8, 0); c.lineTo(line, 11); c.fill();
}

function ruler(c, x, scale, width, film, timeline) {
  c.fillStyle = '#272727';
  c.fillRect(0, 0, width, RULER);
  const step = [0.1, 0.2, 0.5, 1, 2, 5, 10, 30, 60, 120, 300].find((one) => one * scale > 68) ?? 600, part = step / 5;
  const first = Math.max(0, Math.floor((HEADER - x(0)) / scale / step) * step);
  c.fillStyle = '#9C9C9C';
  c.font = '11px "JetBrainsMono.ttf", Consolas, monospace';
  for (let time = first; x(time) < width; time += step) {
    const place = x(time);
    if (place > HEADER - 40) { c.fillRect(Math.round(place), 0, 1, RULER); c.fillText(step < 1 ? `${Math.floor(time / 60)}:${(time % 60).toFixed(1).padStart(4, '0').replace('.', ',')}` : `${String(Math.floor(time / 60)).padStart(2, '0')}:${String(Math.round(time % 60)).padStart(2, '0')}`, place + 5, RULER / 2); }
    for (let index = 1; index < 5; index++) { const small = x(time + part * index); if (small > HEADER) c.fillRect(Math.round(small), RULER - 5, 1, 5); }
  }
  for (const marker of film.markers) {
    const place = x(marker.time);
    c.fillStyle = marker.isBeat ? '#80B5CB' : ACCENT;
    c.beginPath(); c.moveTo(place - 4, RULER - 11); c.lineTo(place + 4, RULER - 11); c.lineTo(place + 4, RULER - 3); c.lineTo(place, RULER); c.lineTo(place - 4, RULER - 3); c.fill();
  }
  c.fillStyle = '#272727';
  c.fillRect(0, 0, HEADER, RULER);
}

function round(c, x, y, w, h, r = 3) { c.beginPath(); c.roundRect(x, y, Math.max(0, w), h, Math.min(r, w / 2)); }

function label(c, text, x, y, width, color) {
  if (width < 18) return;
  c.save();
  c.beginPath(); c.rect(x, y - 12, width, 24); c.clip();
  c.fillStyle = color;
  c.font = '12px "Inter.ttf", "Segoe UI", system-ui, sans-serif';
  c.fillText(text, x, y + 0.5);
  c.restore();
}

function strip(c, item, x0, x1, start, end, y, h, view) {
  // Small pictures side by side; each one shows the moment at its left edge.
  const width = Math.max(18, Math.min(h * 2, h * (item.width || 16) / (item.height || 9))), from = Math.max(0, Math.floor((HEADER - x0) / width)), side = Math.min(120, Math.ceil(h * devicePixelRatio / 40) * 40), length = Math.max(0.001, x1 - x0);
  for (let index = from; x0 + index * width < Math.min(x1, view.size[0]); index++) {
    const place = x0 + index * width, step = Math.max(0.25, 2 ** Math.round(Math.log2((end - start) * width / length))), time = item.kind === 'image' ? 0 : Math.min(item.duration - 0.05, Math.floor((start + (end - start) * index * width / length) / step) * step);
    const picture = thumbnail(item, Math.max(0, time), side, view.refresh ??= () => { view.version++; });
    if (picture) c.drawImage(picture, place, y, width, h);
  }
}

function drawBar(c, bar, lane, film, timeline, x, a, b, y, h, width, view) {
  const [fill, detail] = COLORS[lane.name];
  if (lane.name === 'video') {
    for (const segment of timeline.segments) {
      if (segment.clip !== bar.id) continue;
      const [left, right] = [x(segment.start), x(segment.end)], item = film.media[segment.media];
      if (right < HEADER || left > width) continue;
      c.save();
      round(c, left, y, right - left, h); c.clip();
      c.fillStyle = fill; c.fillRect(left, y, right - left, h);
      if (item && !item.isMissing) strip(c, item, left, right, segment.sourceStart, segment.sourceEnd, y, h, view);
      if (item?.isMissing) { c.fillStyle = '#5A2A25'; c.fillRect(left, y, right - left, h); }
      c.fillStyle = 'rgba(0,0,0,.45)'; c.fillRect(left, y, right - left, 18);
      c.restore();
      if (segment.isClipStart) label(c, item?.isMissing ? `Brak pliku: ${bar.title}` : bar.title, Math.max(left, HEADER) + 7, y + 9, right - Math.max(left, HEADER) - 12, '#fff');
      c.fillStyle = '#141414'; c.fillRect(right - 0.5, y, 1, h);
    }
    // Something was cut out here: a tap says what.
    c.fillStyle = '#ff4f34';
    for (const segment of timeline.segments) {
      const place = x(segment.start);
      if (segment.clip !== bar.id || segment.isClipStart || place < HEADER || place > width) continue;
      c.fillRect(place - 0.75, y, 1.5, h);
      c.beginPath(); c.moveTo(place - 5, y); c.lineTo(place + 5, y); c.lineTo(place, y + 7); c.fill();
    }
    return;
  }
  c.save();
  round(c, a, y, b - a, h); c.clip();
  c.fillStyle = fill; c.fillRect(a, y, b - a, h);
  const overlay = lane.name === 'overlays' && film.overlays.find((one) => one.id === bar.id), item = overlay && film.media[overlay.mediaID];
  if (item && !item.isMissing && !overlay.writing && !overlay.chart) {
    const rate = overlay.speed?.rate ?? 1;
    strip(c, item, a, b, overlay.sourceStart, overlay.sourceStart + overlay.duration * rate, y, h, view);
    c.fillStyle = 'rgba(0,0,0,.45)'; c.fillRect(a, y, b - a, Math.min(18, h));
  }
  const sound = film.audioClips.find((one) => one.id === bar.id);
  if (sound) {
    const values = wave(soundPath(sound.asset), view.refresh), text = Math.min(90, c.measureText(bar.title).width + 14);
    if (values) waves(c, values, a, b, sound.sourceStart, bar.end - bar.start, y, h, detail, width, b - a > 160 ? a + text : a, sound.loops, Math.min(1.6, 0.5 + sound.volume));
    fades(c, sound, a, b, y, h);
  }
  c.restore();
  const left = Math.max(a, HEADER);
  label(c, bar.title, left + 7, y + (item ? Math.min(9, h / 2) : h / 2), b - left - 12, '#F2F2F2');
  if (bar.keys) for (const key of bar.keys) { const place = x(key); c.fillStyle = ACCENT; c.beginPath(); c.moveTo(place, y + h - 10); c.lineTo(place + 4, y + h - 6); c.lineTo(place, y + h - 2); c.lineTo(place - 4, y + h - 6); c.fill(); }
}

function waves(c, values, a, b, start, length, y, h, color, width, from, loops, strength = 1.4) {
  c.fillStyle = color;
  c.globalAlpha *= 0.85;
  const total = values.length / 50, first = Math.max(from, HEADER, a);
  for (let place = Math.ceil(first / 3) * 3; place < Math.min(b, width); place += 3) {
    let time = start + (place - a) / (b - a) * length;
    if (loops && total > 0) time %= total;
    const at = Math.floor(time * 50), reach = Math.max(1, Math.ceil(length / (b - a) * 3 * 50));
    let value = 0;
    for (let index = at; index < at + reach && index < values.length; index++) value = Math.max(value, values[index] ?? 0);
    const tall = Math.max(1, Math.min(1, value * strength) * (h - 6));
    c.fillRect(place, y + (h - tall) / 2, 2, tall);
  }
  c.globalAlpha /= 0.85;
}

function fades(c, sound, a, b, y, h) {
  const scale = (b - a) / Math.max(0.01, sound.duration ?? (b - a) / engine.state.ui.zoom);
  c.fillStyle = 'rgba(0,0,0,.4)';
  if (sound.fadeIn > 0) { c.beginPath(); c.moveTo(a, y); c.lineTo(a + sound.fadeIn * scale, y); c.lineTo(a, y + h); c.fill(); }
  if (sound.fadeOut > 0) { c.beginPath(); c.moveTo(b, y); c.lineTo(b - sound.fadeOut * scale, y); c.lineTo(b, y + h); c.fill(); }
}

function voices(c, timeline, film, x, y, h, width) {
  const [fill, detail] = COLORS.voice;
  for (const span of timeline.voice) {
    const [a, b] = [x(span.start), x(span.end)], item = film.media[span.media];
    if (b < HEADER || a > width || !item) continue;
    c.save();
    round(c, a, y, b - a, h); c.clip();
    c.fillStyle = fill; c.fillRect(a, y, b - a, h);
    const values = !item.isMissing && wave(mediaPath(item), () => {});
    if (values) waves(c, values, a, b, span.sourceStart, span.sourceEnd - span.sourceStart, y, h, detail, width, a, false);
    c.restore();
  }
}

/** Phrases of the captions. They belong to the words and move with them. */
function cues(c, timeline, x, y, h, width) {
  const [fill] = COLORS.captions;
  for (const cue of timeline.cues) {
    const a = x(cue.start), b = Math.max(a + 3, x(cue.end) - 1);
    if (b < HEADER || a > width) continue;
    c.fillStyle = fill; round(c, a, y + 1, b - a, h - 2); c.fill();
    const left = Math.max(a, HEADER);
    label(c, cue.text, left + 6, y + h / 2, b - left - 10, '#F2F2F2');
  }
}

function joints(c, timeline, x, view) {
  const row = view.list.find((one) => one.lane.name === 'video');
  if (!row) return;
  const top = RULER + row.y - view.scroll;
  for (const segment of timeline.segments) {
    if (!segment.head) continue;
    const middle = x(segment.start + segment.transition / 2), half = Math.max(7, segment.transition * view.scale / 2);
    c.fillStyle = 'rgba(20,20,20,.55)'; c.fillRect(middle - half, top, half * 2, row.h);
    c.strokeStyle = '#F0E6D2'; c.lineWidth = 1.2;
c.lineJoin = 'round';
    const [left, right, high, low] = [middle - half + 1, middle + half - 1, top + 2, top + row.h - 2];
    c.beginPath(); c.moveTo(left, high); c.lineTo(right, low); c.lineTo(right, high); c.lineTo(left, low); c.closePath(); c.stroke();
  }
}

function frame(c, { a, b, y, h }, hasHandles) {
  c.strokeStyle = ACCENT; c.lineWidth = 2;
  round(c, a - 1, y - 1, b - a + 2, h + 2, 4); c.stroke();
  if (!hasHandles) return;
  c.fillStyle = ACCENT;
  round(c, a - HANDLE, y - 1, HANDLE, h + 2, 4); c.fill();
  round(c, b, y - 1, HANDLE, h + 2, 4); c.fill();
  c.fillStyle = '#141414';
  c.fillRect(a - HANDLE / 2 - 1, y + h / 2 - 7, 2, 14); c.fillRect(b + HANDLE / 2 - 1, y + h / 2 - 7, 2, 14);
}

function barBox(bar, view) {
  const row = view.list.find((one) => one.lane.code === bar.lane);
  if (!row) return null;
  const h = row.h / bar.lines;
  return { a: view.x(bar.start), b: view.x(bar.end), y: RULER + row.y - view.scroll + bar.line * h, h, isLocked: row.lane.isLocked, lane: row.lane };
}

// MARK: Hand

function surface(canvas, view, { redraw, openJoint, openMenu }) {
  const fingers = new Map();
  let hand = null, hold = null;
  const place = (event) => { const box = canvas.getBoundingClientRect(); return [event.clientX - box.left, event.clientY - box.top]; };
  const timeAt = (x) => (x - view.middle) / view.scale + view.now;

  /** What lies under a point: the handles of the selected bar first, then bars */
  function hit(px, py, type) {
    const { timeline, ui } = engine.state, reach = type === 'touch' ? 30 : HANDLE + 3;
    if (py < RULER || px < HEADER) return null;
    const chosen = !ui.isPicking && timeline.bars.find((bar) => same(bar.selection, ui.selection)), box = chosen && barBox(chosen, view);
    if (box && !box.isLocked && py >= box.y - 4 && py <= box.y + box.h + 4) {
      // Handles stand outside, so that short bars can still be taken in the middle.
      if (px >= box.a - reach && px <= box.a + Math.min(5, (box.b - box.a) / 4)) return { bar: chosen, kind: 'trimStart' };
      if (px <= box.b + reach && px >= box.b - Math.min(5, (box.b - box.a) / 4)) return { bar: chosen, kind: 'trimEnd' };
    }
    let best = null, least = type === 'touch' ? 14 : 4;
    for (const bar of timeline.bars) {
      const one = barBox(bar, view);
      if (!one || py < one.y || py > one.y + one.h) continue;
      const away = px < one.a ? one.a - px : px > one.b ? px - one.b : 0;
      if (away < least || (away === 0 && least > 0)) { best = { bar, kind: 'move', isLocked: one.isLocked, lane: one.lane }; least = away; if (away === 0) break; }
    }
    return best;
  }
  function jointAt(px, py) {
    const row = view.list.find((one) => one.lane.name === 'video'), { timeline } = engine.state;
    if (!row || row.lane.isLocked || py < RULER + row.y - view.scroll || py > RULER + row.y - view.scroll + row.h) return null;
    return timeline.segments.slice(1).find((segment) => segment.isClipStart && Math.abs(view.x(segment.start + segment.transition / 2) - px) < Math.max(11, segment.transition * view.scale / 2 - 4)) ?? null;
  }

  /** The red line under the finger. Where lines stand close together a tap means the shot. */
  function seamAt(px, py) {
    const row = view.list.find((one) => one.lane.name === 'video'), { timeline } = engine.state;
    if (!row || row.lane.isLocked || py < RULER + row.y - view.scroll || py > RULER + row.y - view.scroll + row.h) return null;
    const near = timeline.segments.map((segment, index) => ({ index, x: view.x(segment.start), isSeam: index > 0 && !segment.isClipStart })).filter((one) => one.isSeam && Math.abs(one.x - px) <= 22).sort((a, b) => Math.abs(a.x - px) - Math.abs(b.x - px));
    return near.length === 1 && Math.abs(near[0].x - px) < 11 ? near[0] : null;
  }

  async function take(target, x) {
    const id = target.bar.id;
    if (target.bar.selection.kind === 'captions' || target.isLocked) return;
    if (!engine.state.ui.isPicking && !same(target.bar.selection, engine.state.ui.selection)) await engine.call('select', { selection: target.bar.selection });
    if (target.kind === 'move' && target.lane?.name === 'video') { hand.kind = 'shot'; hand.id = id; view.hand = hand; navigator.vibrate?.(8); shot(x); return; }
    // The film stands still while something moves on it.
    view.time = engine.time;
    Object.assign(hand, { kind: 'hold', id, from: x, isReady: false });
    view.hand = hand;
    if (engine.state.player.isPlaying) await engine.call('pause');
    await engine.call('hold', { id, kind: target.kind });
    hand && (hand.isReady = true);
  }

  function shot(x) {
    const { timeline } = engine.state, time = timeAt(x), starts = [];
    for (const segment of timeline.segments) if (segment.isClipStart) starts.push(segment.start);
    starts.push(timeline.duration);
    let best = 0;
    starts.forEach((start, index) => { if (Math.abs(start - time) < Math.abs(starts[best] - time)) best = index; });
    Object.assign(hand, { drop: best, dropTime: starts[best] });
    redraw();
  }

  let isMoving = false, wanted = null;
  async function carry(x) {
    wanted = x;
    if (isMoving || !hand?.isReady) return;
    isMoving = true;
    while (wanted !== null && hand?.kind === 'hold') {
      const at = wanted;
      wanted = null;
      const answer = await engine.call('holdMove', { seconds: (at - hand.from) / view.scale });
      if (hand) hand.target = answer?.target ?? null;
      redraw();
    }
    isMoving = false;
  }

  function seek(time) { return engine.call('seek', { time: Math.max(0, time) }); }
  let seeking = null, isSeeking = false;
  async function scrub(time) {
    seeking = Math.min(Math.max(0, time), engine.state.timeline.duration);
    view.time = seeking;
    redraw();
    if (isSeeking) return;
    isSeeking = true;
    while (seeking !== null) { const at = seeking; seeking = null; await engine.call('seek', { time: at }); }
    isSeeking = false;
  }

  function down(event) {
    if (event.button > 0 || !engine.state.timeline) return;
    canvas.focus({ preventScroll: true });
    canvas.setPointerCapture(event.pointerId);
    const [x, y] = place(event);
    fingers.set(event.pointerId, [x, y]);
    if (fingers.size === 2) {
      clearTimeout(hold);
      if (hand?.kind === 'hold' || hand?.kind === 'shot') return;
      const [a, b] = [...fingers.values()];
      hand = { kind: 'pinch', width: Math.max(20, Math.abs(a[0] - b[0])), zoom: engine.state.ui.zoom };
      return;
    }
    const target = hit(x, y, event.pointerType);
    hand = { kind: 'wait', x, y, target, type: event.pointerType, time: engine.time, scroll: view.scroll };
    // Fingers scroll first and carry after a short rest; mouse and pen take at once.
    if (event.pointerType === 'touch' && target?.kind === 'move') hold = setTimeout(() => { if (hand?.kind === 'wait') take(target, hand.x); }, 330);
  }

  function move(event) {
    const [x, y] = place(event);
    if (!hand) { canvas.style.cursor = cursor(x, y, event.pointerType); return; }
    if (!fingers.has(event.pointerId)) return;
    fingers.set(event.pointerId, [x, y]);
    if (hand.kind === 'pinch' && fingers.size === 2) { const [a, b] = [...fingers.values()]; engine.call('zoom', { value: hand.zoom * Math.max(20, Math.abs(a[0] - b[0])) / hand.width }); return; }
    if (hand.kind === 'wait') {
      if (Math.hypot(x - hand.x, y - hand.y) < (event.pointerType === 'touch' ? 9 : 4)) return;
      clearTimeout(hold);
      const { target } = hand;
      if (target && !target.isLocked && target.bar.selection.kind !== 'captions' && (target.kind !== 'move' || event.pointerType !== 'touch')) { hand.kind = 'taking'; take(target, hand.x).then(() => { if (hand?.kind === 'hold') carry(x); }); return; }
      Object.assign(hand, { kind: 'pan', isDown: Math.abs(y - hand.y) > Math.abs(x - hand.x) * 1.5 && view.total > view.size[1] - RULER });
      view.hand = hand;
      if (engine.state.player.isPlaying) engine.call('pause');
      hand.time = engine.time;
    }
    if (hand.kind === 'pan') {
      if (hand.isDown) { view.scroll = Math.min(Math.max(0, hand.scroll - (y - hand.y)), Math.max(0, view.total - view.size[1] + RULER)); lanesFollow(view); redraw(); return; }
      // The pen moves the film four times finer.
      scrub(hand.time - (x - hand.x) / view.scale / (event.pointerType === 'pen' ? 4 : 1));
    }
    if (hand.kind === 'hold') carry(x);
    if (hand.kind === 'shot') shot(x);
  }

  async function up(event) {
    clearTimeout(hold);
    fingers.delete(event.pointerId);
    const done = hand;
    if (!done) return;
    if (done.kind === 'pinch') { if (!fingers.size) hand = null; return; }
    hand = null;
    if (done.kind === 'wait' && event.type === 'pointerup') tap(done);
    if (done.kind === 'hold') { while (isMoving) await new Promise((next) => setTimeout(next, 8)); if (wanted !== null) await engine.call('holdMove', { seconds: (wanted - done.from) / view.scale }); wanted = null; await engine.call('holdEnd'); }
    if (done.kind === 'shot') {
      // The shared code counts without the shot that is in the hand.
      const from = engine.state.film.clips.findIndex((clip) => clip.id === done.id), to = done.drop > from ? done.drop - 1 : done.drop;
      if (to !== from) await engine.call('moveClip', { id: done.id, index: to });
    }
    while (isSeeking) await new Promise((next) => setTimeout(next, 8));
    if (!hand) view.hand = null;
    redraw();
  }

  function tap({ x, y, target, type }) {
    const { ui, timeline } = engine.state;
    if (x < HEADER) return;
    const time = timeAt(x);
    if (y >= RULER && !ui.isPicking && target?.kind !== 'trimStart' && target?.kind !== 'trimEnd') {
      const joint = jointAt(x, y);
      if (joint) { openJoint({ clip: joint.clip, x }); return; }
      const seam = seamAt(x, y);
      if (seam) { engine.call('seam', { index: seam.index }).then((found) => found ? openJoint({ found, x: seam.x }) : target && engine.call('tapBar', { selection: target.bar.selection, time })); return; }
    }
    const row = view.list.find((one) => one.lane.name === 'captions'), top = row && RULER + row.y - view.scroll;
    if (row && !ui.isPicking && y >= Math.max(top, RULER) && y < top + row.h) {
      const cue = timeline.cues.find((one) => time >= one.start && time < one.end);
      if (cue) { seek(cue.start); engine.call('select', { selection: { kind: 'captions' } }); }
      return;
    }
    if (!target || y < RULER) {
      if (y >= RULER && ui.selection) engine.call('select', { selection: null });
      if (y < RULER || !ui.selection) seek(Math.min(time, timeline.duration));
      return;
    }
    if (ui.isPicking) { engine.call('togglePick', { id: target.bar.id }); return; }
    engine.call('tapBar', { selection: target.bar.selection, time });
  }

  async function context(event) {
    event.preventDefault();
    const { ui, timeline } = engine.state, [x, y] = place(event);
    if (!timeline || ui.isPicking || x < HEADER || y < RULER) return;
    const target = hit(x, y, 'mouse'), isTouch = hand?.type === 'touch';
    // A finger held on an element carries it.
    if (hand && (!isTouch || hand.kind !== 'wait' || target)) return;
    clearTimeout(hold);
    [hand, view.hand] = [null, null];
    fingers.clear();
    if (target?.bar.selection.kind === 'captions') return;
    if (target) await engine.call('select', { selection: target.bar.selection });
    else { if (ui.selection) await engine.call('select', { selection: null }); await seek(Math.min(timeAt(x), timeline.duration)); }
    openMenu({ x, y, isElement: !!target && target.bar.selection.kind !== 'clip' });
  }

  function cursor(x, y, type) {
    if (!engine.state.timeline || !view.x) return 'default';
    const target = hit(x, y, type);
    if (target?.kind === 'trimStart' || target?.kind === 'trimEnd') return 'ew-resize';
    if (target) return target.isLocked ? 'default' : 'pointer';
    return y < RULER ? 'pointer' : 'grab';
  }

  let wheelTime = null, wheelTimer;
  function wheel(event) {
    event.preventDefault();
    if (!engine.state.timeline) return;
    if (event.ctrlKey) { engine.call('zoomBy', { factor: Math.exp(-event.deltaY * 0.0035) }); return; }
    if (event.shiftKey || (view.total > view.size[1] - RULER && event.altKey)) { view.scroll = Math.min(Math.max(0, view.scroll + event.deltaY + event.deltaX), Math.max(0, view.total - view.size[1] + RULER)); lanesFollow(view); redraw(); return; }
    if (engine.state.player.isPlaying) engine.call('pause');
    wheelTime = Math.min(Math.max(0, (wheelTime ?? engine.time) + (event.deltaX + event.deltaY) / view.scale), engine.state.timeline.duration);
    scrub(wheelTime);
    clearTimeout(wheelTimer);
    wheelTimer = setTimeout(() => { wheelTime = null; }, 250);
  }
  const lanesFollow = () => { const inner = canvas.parentElement.querySelector('.lanes > div'); if (inner) inner.style.transform = `translateY(${-view.scroll}px)`; };

  const events = { pointerdown: down, pointermove: move, pointerup: up, pointercancel: up, contextmenu: context };
  for (const [name, work] of Object.entries(events)) canvas.addEventListener(name, work);
  canvas.addEventListener('wheel', wheel, { passive: false });
  return () => { for (const [name, work] of Object.entries(events)) canvas.removeEventListener(name, work); canvas.removeEventListener('wheel', wheel); };
}
