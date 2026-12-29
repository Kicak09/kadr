// The picture in the middle, with everything on it that can be moved by hand
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { actions } from './host.js';
import { Glass } from './ink.jsx';
import { Icon } from './icons.jsx';
import { Button } from './parts.jsx';
import { Outline } from './shot.jsx';

const same = (a, b) => !!a && !!b && a.kind === b.kind && a.id === b.id;
const inside = (element, x, y) => {
  // On the same side of all four edges
  let sign = 0;
  for (let index = 0; index < element.corners.length; index++) {
    const [ax, ay] = element.corners[index], [bx, by] = element.corners[(index + 1) % element.corners.length], side = Math.sign((bx - ax) * (y - ay) - (by - ay) * (x - ax));
    if (side && sign && side !== sign) return false;
    sign ||= side;
  }
  return true;
};
const straight = (angle) => { const near = Math.round(angle / 90) * 90; return Math.abs(angle - near) < 3 ? near : angle; };

export function Stage({ canvasRef }) {
  const { film, canvas, ui, player, ink, desk } = useKadr('film', 'canvas', 'ui', 'player', 'ink', 'desk');
  const area = useRef(), [room, setRoom] = useState([600, 400]), [guides, setGuides] = useState([false, false]);
  useEffect(() => {
    const watcher = new ResizeObserver(([{ contentRect }]) => setRoom([contentRect.width, contentRect.height]));
    watcher.observe(area.current);
    return () => watcher.disconnect();
  }, []);
  const { width = 1080, height = 1920 } = film?.canvas ?? {}, scale = Math.min((room[0] - 24) / width, (room[1] - 24) / height), size = [Math.max(10, Math.round(width * scale)), Math.max(10, Math.round(height * scale))];
  useEffect(() => { if (engine.isReady) engine.wish('view', { width: Math.round(size[0] * devicePixelRatio), height: Math.round(size[1] * devicePixelRatio) }); }, [size[0], size[1], engine.isReady]);

  const isEmpty = film && !film.clips.length && !player?.hasFilm, elements = canvas?.elements ?? [], selected = elements.find((one) => same(one.selection, ui?.selection));
  return <div class="stage" ref={area}>
    <div class="picture" style={{ width: size[0], height: size[1] }}>
      <canvas ref={canvasRef} class="film" aria-label="Podgląd filmu" />
      {desk?.tracking ? <Outline /> : ink ? <Glass size={size} /> : !player?.isPlaying && !isEmpty && <Hands elements={elements} selected={selected} size={size} onGuides={setGuides} />}
      {desk?.split !== undefined && !ink && <Split at={desk.split} />}
      {!desk?.tracking && !ink && !player?.isPlaying && <Leader film={film} ui={ui} />}
      {ui?.showsSafeZones && film && <div class="safe" style={{ inset: `${film.safe.top * 100}% ${film.safe.trailing * 100}% ${film.safe.bottom * 100}% ${film.safe.leading * 100}%` }} />}
      {guides[0] && <i class="guide x" />}{guides[1] && <i class="guide y" />}
    </div>
    {isEmpty && <div class="empty"><h2>Zacznij od nagrań</h2><p>Przeciągnij je tutaj albo wybierz z dysku. Zdjęcia, dźwięki i grafiki dodasz, gdy film już będzie.</p><Button class="light" icon="add" onClick={() => actions.addMedia()}>Dodaj nagrania</Button></div>}
    {player?.error && <p class="problem">{player.error}</p>}
  </div>;
}

/** Before on the left, after on the right; the border moves with the hand. */
function Split({ at }) {
  const move = (event) => { if (!event.currentTarget.hasPointerCapture(event.pointerId)) return; const { left, width } = event.currentTarget.parentElement.getBoundingClientRect(); put((event.clientX - left) / width); }, put = (split) => engine.call('compare', { split: Math.min(0.98, Math.max(0.02, split)) });
  const keys = (event) => { const step = { ArrowLeft: -0.05, ArrowRight: 0.05 }[event.key]; if (step) { event.preventDefault(); event.stopPropagation(); put(at + step); } };
  return <><span class="side-name" style={{ left: 8 }}>Przed</span><span class="side-name" style={{ right: 8 }}>Po</span>
    <div class="split" role="slider" tabindex="0" aria-label="Porównaj przed i po" aria-valuenow={Math.round(at * 100)} style={{ left: at * 100 + '%' }} onPointerDown={(event) => { event.stopPropagation(); event.currentTarget.setPointerCapture(event.pointerId); }} onPointerMove={move} onKeyDown={keys}><i><Icon name="previous" size={14} /><Icon name="next" size={14} /></i></div></>;
}

/** The end of the line that leads from a title to a thing in the picture */
function Leader({ film, ui }) {
  const title = ui?.selection?.kind === 'title' && film?.titles.find((one) => one.id === ui.selection.id), leader = title && title.style.leader;
  if (!leader) return null;
  const put = (x, y) => engine.call('change', { selection: { kind: 'title', id: title.id }, path: ['style', 'leader'], value: { x: Math.min(1, Math.max(0, x)), y: Math.min(1, Math.max(0, y)) }, key: 'leader-' + title.id });
  const move = (event) => { if (!event.currentTarget.hasPointerCapture(event.pointerId)) return; const { left, top, width, height } = event.currentTarget.parentElement.getBoundingClientRect(); put((event.clientX - left) / width, (event.clientY - top) / height); };
  const keys = (event) => { const step = { ArrowLeft: [-0.01, 0], ArrowRight: [0.01, 0], ArrowUp: [0, -0.01], ArrowDown: [0, 0.01] }[event.key]; if (step) { event.preventDefault(); event.stopPropagation(); put(leader.x + step[0], leader.y + step[1]); } };
  return <button type="button" class="leader" aria-label="Punkt, do którego prowadzi linia" title="Przeciągnij na rzecz, którą opisujesz" style={{ left: leader.x * 100 + '%', top: leader.y * 100 + '%' }} onPointerDown={(event) => { event.stopPropagation(); event.currentTarget.setPointerCapture(event.pointerId); }} onPointerMove={move} onKeyDown={keys} />;
}

function Hands({ elements, selected, size, onGuides }) {
  const box = useRef(), latest = useRef();
  latest.current = { elements, selected, size };
  useEffect(() => {
    const surface = box.current, fingers = new Map();
    let hand = null, isBusy = false, next = null;
    const place = (event) => { const { left, top, width, height } = surface.getBoundingClientRect(); return [(event.clientX - left) / width, (event.clientY - top) / height]; };

    async function put(value) {
      next = value;
      if (isBusy) return;
      isBusy = true;
      while (next) { const now = next; next = null; await engine.call('transform', { start: hand?.start ?? last.start, key: hand?.key ?? last.key, value: now }); }
      isBusy = false;
    }
    let last = {};
    async function begin(kind) {
      const now = hand;
      Object.assign(now, { kind: 'starting' });
      const start = await engine.call('startTransform');
      if (hand !== now || !start) return;
      Object.assign(now, { kind, start, key: 'canvas-' + crypto.randomUUID() });
      last = now;
    }
    const spread = () => { const [a, b] = [...fingers.values()], { size: [w, h] } = latest.current, x = (b[0] - a[0]) * w, y = (b[1] - a[1]) * h; return { distance: Math.max(20, Math.hypot(x, y)), angle: Math.atan2(y, x) * 180 / Math.PI, middle: [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2] }; };
    const snapped = (shift, rest) => Math.abs(rest + shift - 0.5) < 0.012 ? [0.5 - rest, true] : [shift, false];

    async function down(event) {
      if (event.button > 0) return;
      surface.setPointerCapture(event.pointerId);
      const point = place(event);
      fingers.set(event.pointerId, point);
      if (fingers.size === 2 && latest.current.selected) { hand = { first: spread() }; await begin('pinch'); return; }
      hand = { kind: 'wait', from: point, isGrip: event.target.classList.contains('grip'), at: [event.clientX, event.clientY] };
    }
    async function move(event) {
      if (!hand || !fingers.has(event.pointerId)) return;
      const point = place(event), { elements, size: [w, h] } = latest.current;
      fingers.set(event.pointerId, point);
      if (hand.kind === 'wait') {
        if (Math.hypot(event.clientX - hand.at[0], event.clientY - hand.at[1]) < 5) return;
        const { selected } = latest.current;
        if (hand.isGrip) { hand.element = selected; await begin('grip'); return; }
        let target = selected && inside(selected, ...hand.from) ? selected : null;
        if (!target || target.selection.kind === 'clip') {
          const other = elements.find((one) => one.selection.kind !== 'clip' && inside(one, ...hand.from));
          if (other) { target = other; const now = hand; now.kind = 'choosing'; await engine.call('select', { selection: other.selection }); if (hand !== now) return; }
        }
        // The film itself is not moved by accident.
        if (!target || (target.selection.kind === 'clip' && !engine.state.ui.dragsShots)) { hand.kind = 'nothing'; return; }
        hand.element = target;
        await begin('move');
        return;
      }
      if (!hand.start) return;
      const { start, element } = hand;
      if (hand.kind === 'move') {
        const rest = [element.center[0] - element.transform.x, element.center[1] - element.transform.y];
        const [x, isX] = snapped(start.x + point[0] - hand.from[0], rest[0]), [y, isY] = snapped(start.y + point[1] - hand.from[1], rest[1]);
        onGuides([isX, isY]);
        put({ x, y });
      } else if (hand.kind === 'grip') {
        const look = ([x, y]) => [(x - element.center[0]) * w, (y - element.center[1]) * h], [fx, fy] = look(hand.from), [x, y] = look(point);
        put({ scale: Math.min(4, Math.max(0.1, start.scale * Math.max(1, Math.hypot(x, y)) / Math.max(1, Math.hypot(fx, fy)))), rotation: straight(start.rotation + (Math.atan2(y, x) - Math.atan2(fy, fx)) * 180 / Math.PI) });
      } else if (hand.kind === 'pinch' && fingers.size === 2) {
        const now = spread(), { first } = hand;
        put({ x: start.x + now.middle[0] - first.middle[0], y: start.y + now.middle[1] - first.middle[1], scale: Math.min(4, Math.max(0.1, start.scale * now.distance / first.distance)), rotation: straight(start.rotation + now.angle - first.angle) });
      }
    }
    function up(event) {
      const done = hand;
      fingers.delete(event.pointerId);
      onGuides([false, false]);
      if (done?.kind === 'pinch' && fingers.size) return;
      hand = null;
      if (done?.kind === 'wait' && event.type === 'pointerup' && !done.isGrip) engine.call('tapCanvas', { x: done.from[0], y: done.from[1] });
    }
    let wheelStart = null, wheelTimer, factor = 1;
    async function wheel(event) {
      event.preventDefault();
      if (!latest.current.selected) return;
      factor *= Math.exp(-event.deltaY * 0.0012);
      clearTimeout(wheelTimer);
      wheelTimer = setTimeout(() => { wheelStart = null; factor = 1; }, 400);
      if (!wheelStart) { wheelStart = { start: null, key: 'wheel-' + crypto.randomUUID() }; const mine = wheelStart; mine.start = await engine.call('startTransform'); }
      if (!wheelStart?.start) return;
      last = wheelStart;
      put({ scale: Math.min(4, Math.max(0.1, wheelStart.start.scale * factor)) });
    }
    const events = { pointerdown: down, pointermove: move, pointerup: up, pointercancel: up };
    for (const [name, work] of Object.entries(events)) surface.addEventListener(name, work);
    surface.addEventListener('wheel', wheel, { passive: false });
    return () => { for (const [name, work] of Object.entries(events)) surface.removeEventListener(name, work); surface.removeEventListener('wheel', wheel); };
  }, []);
  const [w, h] = size, corner = selected?.corners[2];
  return <div class="hands" ref={box}>
    {selected && <svg width={w} height={h}><polygon points={selected.corners.map(([x, y]) => `${x * w},${y * h}`).join(' ')} /></svg>}
    {selected && <b class="grip" title="Przeciągnij, żeby zmienić rozmiar i obrócić" style={{ left: Math.min(Math.max(corner[0] * w, 10), w - 10), top: Math.min(Math.max(corner[1] * h, 10), h - 10) }} />}
  </div>;
}
