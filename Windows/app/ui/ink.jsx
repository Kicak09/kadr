// Writing on the film by hand: a sheet of glass over the picture, and the pens below it
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { Icon } from './icons.jsx';
import { Button, Choice, color as colorOf, hex } from './parts.jsx';
import { calmed, stroke as draw, widthOf } from './curve.js';

const PENS = { pen: ['pen', 'Pióro'], fineliner: ['pencil', 'Pisak'], highlighter: ['highlighter', 'Marker'] };
/** The choice of a pen counts at once: the next line may begin before the answer comes. */
const doInk = (name, values) => {
  const now = { inkPen: { ...values, erases: false }, inkEraser: { erases: true }, inkWidth: values, inkColor: values }[name];
  if (now && engine.state.ink) { engine.state = { ...engine.state, ink: { ...engine.state.ink, ...now } }; engine.tell(['ink']); }
  return engine.call(name, values);
};
const same = (a, b) => hex(a) === hex(b);

export function Glass({ size }) {
  const { ink } = useKadr('ink'), canvas = useRef(), latest = useRef(), hand = useRef(null), [, update] = useState(0);
  latest.current = ink;
  const pixels = size.map((side) => Math.max(2, Math.round(side * devicePixelRatio)));

  function paint() {
    const ink = latest.current, context = canvas.current?.getContext('2d');
    if (!context || !ink) return;
    const [width, height] = [context.canvas.width, context.canvas.height];
    context.clearRect(0, 0, width, height);
    if (ink.board) page(context, ink.board, width, height);
    for (const line of ink.strokes) { const points = []; for (let at = 0; at < line.points.length; at += 3) points.push(line.points.slice(at, at + 3)); draw(context, { ...line, color: hex(line.color), points }, width, height); }
    const now = hand.current;
    if (now?.waiting) for (const line of now.waiting) draw(context, line, width, height);
    if (now?.points?.length && !now.erases) draw(context, { pen: now.pen, color: now.color, width: now.width, points: calmed(now.points) }, width, height);
    if (now?.erases && now.last) { context.beginPath(); context.arc(now.last[0] * width, now.last[1] * height, Math.min(width, height) * 0.02, 0, 7); context.lineWidth = 2; context.strokeStyle = '#fff'; context.stroke(); context.lineWidth = 1; context.strokeStyle = '#000'; context.stroke(); }
  }
  useEffect(paint);

  useEffect(() => {
    const surface = canvas.current;
    let hasPen = false, frame = 0;
    const soon = () => { if (!frame) frame = requestAnimationFrame(() => { frame = 0; paint(); }); };
    // The clock of the shared code: seconds since the beginning of 2001
    const moment = (event) => (Date.now() - (performance.now() - event.timeStamp)) / 1000 - 978_307_200;
    const place = (event, box) => [Math.min(1, Math.max(0, (event.clientX - box.left) / box.width)), Math.min(1, Math.max(0, (event.clientY - box.top) / box.height))];
    const erase = (points, begins) => engine.call('inkErase', { points, begins });

    function add(event) {
      const now = hand.current, pieces = event.getCoalescedEvents?.() ?? [], fresh = [];
      for (const piece of pieces.length ? pieces : [event]) {
        const [x, y] = place(piece, now.box), time = Math.max(now.time, moment(piece)), force = piece.pointerType === 'pen' && piece.pressure > 0 ? piece.pressure : null, before = now.points.at(-1);
        const shorter = Math.min(now.box.width, now.box.height), step = before ? Math.hypot((x - before[0]) * now.box.width, (y - before[1]) * now.box.height) / shorter : 0;
        if (before && step < 0.0002 && time - now.time < 0.05) continue;
        now.thickness = widthOf(now, force, step, time - now.time, !before);
        now.time = time;
        now.last = [x, y];
        now.points.push([x, y, now.thickness]);
        fresh.push([x, y, time, force]);
      }
      return fresh;
    }
    function down(event) {
      const ink = latest.current;
      if (hand.current?.points || !ink || ink.isSaving || event.button === 1) return;
      // The palm that rests on the screen writes nothing once a pen was there.
      if (event.pointerType === 'pen') hasPen = true; else if (event.pointerType === 'touch' && hasPen) return;
      event.preventDefault();
      document.activeElement?.blur?.();
      try { surface.setPointerCapture(event.pointerId); } catch { /* the pen has already gone */ }
      const waiting = hand.current?.waiting ?? [];
      hand.current = { id: event.pointerId, box: surface.getBoundingClientRect(), pen: ink.pen, width: ink.width, color: hex(ink.color), erases: ink.erases || !!(event.buttons & 34), points: [], time: 0, thickness: 1, waiting, sent: [] };
      if (!hand.current.erases) engine.call('inkDown', { time: moment(event) });
      const fresh = add(event);
      if (hand.current.erases) erase(fresh, true); else hand.current.sent = fresh;
      soon();
    }
    function move(event) {
      const now = hand.current;
      if (now?.id !== event.pointerId || !now.points) return;
      const fresh = add(event);
      if (now.erases) { if (fresh.length) erase(fresh, false); } else now.sent.push(...fresh);
      soon();
    }
    async function up(event) {
      const now = hand.current;
      if (now?.id !== event.pointerId || !now.points) return;
      const line = { pen: now.pen, color: now.color, width: now.width, points: calmed(now.points) };
      hand.current = { waiting: now.waiting };
      if (now.erases) { soon(); return; }
      // Stays on the glass until the shared code has it
      now.waiting.push(line);
      await engine.call('inkStroke', { points: now.sent });
      now.waiting.splice(now.waiting.indexOf(line), 1);
      update((count) => count + 1);
    }
    const events = { pointerdown: down, pointermove: move, pointerup: up, pointercancel: up, contextmenu: (event) => event.preventDefault() };
    for (const [name, work] of Object.entries(events)) surface.addEventListener(name, work);
    return () => { cancelAnimationFrame(frame); for (const [name, work] of Object.entries(events)) surface.removeEventListener(name, work); };
  }, []);
  return <canvas ref={canvas} class={'glass' + (ink?.erases ? ' erases' : '')} width={pixels[0]} height={pixels[1]} aria-label="Obraz do pisania" />;
}

function page(context, { pattern, color, ruling }, width, height) {
  context.fillStyle = hex(color);
  context.fillRect(0, 0, width, height);
  if (pattern === 'plain') return;
  const shorter = Math.min(width, height), gap = shorter / 20, rows = (whole) => { const half = Math.ceil(whole / gap / 2); return Array.from({ length: half * 2 }, (_, index) => whole / 2 + (index - half + 0.5) * gap); };
  context.fillStyle = `rgba(${[ruling.red, ruling.green, ruling.blue].map((part) => Math.round(part * 255))},${ruling.alpha ?? 1})`;
  const half = Math.max(0.6, shorter * 0.0007) + 0.25, radius = shorter * 0.0022;
  if (pattern === 'dots') { for (const y of rows(height)) for (const x of rows(width)) { context.beginPath(); context.arc(x, y, radius, 0, 7); context.fill(); } return; }
  for (const x of rows(width)) context.fillRect(x - half, 0, half * 2, height);
  for (const y of rows(height)) context.fillRect(0, y - half, width, half * 2);
}

export function InkBar() {
  const { ink, library } = useKadr('ink', 'library'), [isOpen, setOpen] = useState(false), { board } = ink, colors = ink.usual, isOwn = !colors.some((color) => same(color, ink.color));
  const tool = (icon, name, work, isOn, rest = {}) => <button type="button" class={'tool' + (isOn ? ' on' : '')} aria-pressed={isOn} title={name} onClick={work} {...rest}><Icon name={icon} /><span>{name}</span></button>;
  const put = (values) => doInk('inkBoard', { board: { paper: board?.paper ?? 'cream', pattern: board?.pattern ?? 'plain', ...values } });
  return <div class={'tools inkbar' + (ink.isSaving ? ' busy' : '')} role="toolbar" aria-label="Pisanie">
    <Button title="Esc" onClick={() => doInk('endInk', { saves: false })}>Anuluj</Button><span class="gap" />
    <div class="group">{library.names.pens.map(({ id, name }) => tool(PENS[id]?.[0] ?? 'pen', PENS[id]?.[1] ?? name, () => doInk('inkPen', { pen: id }), ink.pen === id && !ink.erases))}{tool('eraser', 'Gumka', () => doInk('inkEraser', { isOn: true }), ink.erases)}</div>
    <div class="group">{['Cienka kreska', 'Średnia kreska', 'Gruba kreska'].map((name, index) => <button type="button" key={name} class={'width' + (ink.width === index ? ' on' : '')} aria-label={name} title={name} aria-pressed={ink.width === index} onClick={() => doInk('inkWidth', { width: index })}><i style={{ height: [2, 4, 8][index] }} /></button>)}</div>
    <div class="group color">{colors.map((color) => <button type="button" key={hex(color)} class={'dot' + (same(color, ink.color) ? ' on' : '')} style={{ background: hex(color) }} aria-label={`Kolor ${hex(color)}`} aria-pressed={same(color, ink.color)} onClick={() => doInk('inkColor', { color })} />)}<input type="color" class={isOwn ? 'on' : ''} title="Własny kolor" aria-label="Własny kolor pisma" value={hex(ink.color)} onInput={(event) => doInk('inkColor', { color: colorOf(event.currentTarget.value) })} /></div>
    <div class="group"><button type="button" aria-label="Cofnij" title="Cofnij (Ctrl + Z)" disabled={!ink.canUndo} onClick={() => doInk('inkUndo')}><Icon name="undo" /></button><button type="button" aria-label="Ponów" title="Ponów (Ctrl + Y)" disabled={!ink.canRedo} onClick={() => doInk('inkRedo')}><Icon name="redo" /></button>
      <div class="holder">{tool('format', 'Tablica', () => setOpen(!isOpen), !!board, { 'aria-expanded': isOpen })}{isOpen && <><div class="away" onPointerDown={() => setOpen(false)} /><div class="menu up fields panel">
        <Choice label="Papier" value={board?.paper ?? ''} options={[{ id: '', name: 'Bez tablicy' }, ...library.names.papers]} onChange={(paper) => paper ? put({ paper }) : doInk('inkBoard', { board: null })} />{board && <Choice label="Wzór" value={board.pattern} options={library.names.patterns} onChange={(pattern) => put({ pattern })} />}</div></>}</div></div>
    <Button icon={ink.isLive ? 'stop' : 'play'} title="Spacja" onClick={() => doInk('inkLive')}>{ink.isLive ? 'Zatrzymaj' : 'Pisz przy odtwarzaniu'}</Button><span class="gap" />
    <Button class="light" disabled={ink.isSaving} title="Enter" onClick={() => doInk('endInk', { saves: true })}>{ink.isSaving ? 'Zapisuję…' : 'Gotowe'}</Button>
  </div>;
}

/** Keys while somebody writes. -> whether the key was meant for the pen */
export function inkKey(event) {
  if (event.target.matches?.('select, input')) return true;
  const key = event.key.length === 1 ? event.key.toLowerCase() : event.key, isCommand = event.ctrlKey || event.metaKey;
  const work = isCommand ? { z: () => doInk(event.shiftKey ? 'inkRedo' : 'inkUndo'), y: () => doInk('inkRedo') }[key] : { ' ': () => !event.repeat && doInk('inkLive'), Enter: () => event.target.matches?.('button') ? null : doInk('endInk', { saves: true }), Escape: () => doInk('endInk', { saves: false }) }[key];
  if (!work || (key === 'Enter' && event.target.matches?.('button'))) return true;
  event.preventDefault();
  work();
  return true;
}
