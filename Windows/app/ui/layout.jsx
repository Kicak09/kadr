// The windows of the studio: their borders are moved by hand, each of them can be put away, and one button brings the usual layout back.
import { useRef, useState } from 'preact/hooks';
import { engine } from './engine.js';
import { Icon } from './icons.jsx';

const PLACE = 'kadr.layout', BAR = 52, STRIP = 24, LEAST = { library: 200, settings: 230, desk: 120 }, NAMES = { library: 'Biblioteka', settings: 'Ustawienia', desk: 'Oś czasu' }, KEYS = { library: 'B', settings: 'I', desk: 'T' };
const usual = () => ({ library: null, settings: null, desk: null, hidden: [], isTall: false });
const between = (value, least, most) => Math.min(Math.max(value, least), Math.max(least, most));
const read = () => {
  try {
    const { library, settings, desk, hidden, isTall } = JSON.parse(localStorage.getItem(PLACE)) ?? {}, size = (value) => Number.isFinite(value) ? value : null;
    return { library: size(library), settings: size(settings), desk: size(desk), hidden: Object.keys(NAMES).filter((part) => hidden?.includes(part)), isTall: isTall === true };
  } catch { return usual(); }
};

/** What somebody has chosen; `null` = the size that suits the window */
export const layout = {
  now: read(),
  set(change, isKept = true) {
    this.now = { ...this.now, ...change };
    if (isKept) try { localStorage.setItem(PLACE, JSON.stringify(this.now)); } catch { /* The layout is for this time only. */ }
    engine.tell(['layout']);
  },
  isHidden(part) { return this.now.hidden.includes(part); },
  hide(part, isKept) { if (!this.isHidden(part)) this.set({ hidden: [...this.now.hidden, part] }, isKept); },
  show(part, isKept) { if (this.isHidden(part)) this.set({ hidden: this.now.hidden.filter((one) => one !== part) }, isKept); },
  turn(part) { if (this.isHidden(part)) this.show(part); else this.hide(part); },
  reset() { this.set(usual()); },
  get isUsual() { const { library, settings, desk, hidden, isTall } = this.now; return library === null && settings === null && desk === null && !hidden.length && !isTall; },
};

// Who asks for something in a window that was put away wants to see it.
engine.onCall = (name, { isQuiet }) => { const part = { browser: 'library', graphics: 'library', inspector: 'settings' }[name]; if (part && !isQuiet) layout.show(part); };

/** Places of all windows in points. The picture always keeps some room, however small the window of Kadr gets. */
export function arrange({ library, settings, desk, hidden, isTall }, [width, height]) {
  const off = (part) => hidden.includes(part), stage = 260;
  let left = off('library') ? STRIP : between(library ?? between(width * 0.24, 270, 380), LEAST.library, width - stage - LEAST.settings), right = off('settings') ? STRIP : between(settings ?? between(width * 0.24, 290, 390), LEAST.settings, width - stage - LEAST.library);
  const over = left + right + stage - width;
  if (over > 0) {
    // Both give in proportion to what they have to spare.
    const spare = [off('library') ? 0 : left - LEAST.library, off('settings') ? 0 : right - LEAST.settings], part = Math.min(1, over / Math.max(1, spare[0] + spare[1]));
    [left, right] = [left - spare[0] * part, right - spare[1] * part];
  }
  [left, right] = [Math.round(left), Math.round(right)];
  const tall = isTall && !off('library'), row = tall ? width - left : width, tools = row < 985 ? 104 : 62;
  const bottom = off('desk') ? STRIP : Math.round(between(desk ?? between(height * 0.37, 190, 480), LEAST.desk, height - BAR - tools - 130));
  return { left, right, bottom, tools, tall, row };
}

const start = { library: 'left', settings: 'right', desk: 'bottom' };
/** A border that follows the hand. Far enough to the edge the window goes away, and comes back when the hand does. */
export function Border({ part, places, style }) {
  const hand = useRef(null), [isHeld, setHeld] = useState(false), isDesk = part === 'desk', sign = part === 'library' ? 1 : -1, size = places[start[part]];
  // A window that goes away keeps the size it had before the hand came.
  const put = (value, before) => { if (value < LEAST[part] * 0.6) { layout.set({ [part]: before }, false); layout.hide(part, false); } else { layout.show(part, false); layout.set({ [part]: Math.round(Math.max(value, LEAST[part])) }, false); } };
  const down = (event) => {
    if (event.button) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    hand.current = { from: isDesk ? event.clientY : event.clientX, size, before: layout.now[part], id: event.pointerId };
    setHeld(true);
  };
  const move = (event) => {
    const one = hand.current;
    if (one?.id !== event.pointerId) return;
    one.value = one.size + sign * ((isDesk ? event.clientY : event.clientX) - one.from);
    // Not oftener than the window is drawn
    one.frame ??= requestAnimationFrame(() => { one.frame = null; if (hand.current === one) put(one.value, one.before); });
  };
  const up = (event) => {
    const one = hand.current;
    if (one?.id !== event.pointerId) return;
    hand.current = null;
    setHeld(false);
    if (one.value !== undefined && Math.abs(one.value - one.size) > 2) put(one.value, one.before);
    layout.set({});
    // The arrows belong to the film again.
    event.currentTarget.blur();
  };
  const keys = (event) => {
    const step = (isDesk ? { ArrowUp: 1, ArrowDown: -1 } : { ArrowRight: sign, ArrowLeft: -sign })[event.key];
    if (!step) return;
    event.preventDefault();
    layout.set({ [part]: Math.max(LEAST[part], size + step * 20) });
  };
  return <div class={`border of-${part}` + (isHeld ? ' held' : '')} style={style} role="separator" tabIndex={0} aria-orientation={isDesk ? 'horizontal' : 'vertical'} aria-label={`Rozmiar: ${NAMES[part]}`} aria-valuenow={size} title="Przeciągnij, żeby zmienić rozmiar. Dwa kliknięcia przywracają zwykły."
    onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={up} onDblClick={() => layout.set({ [part]: null })} onKeyDown={keys} />;
}

/** What is left of a window that was put away */
export function Strip({ part }) {
  return <button type="button" class={`strip of-${part}`} title={`Pokaż (${KEYS[part]})`} aria-label={`Pokaż: ${NAMES[part]}`} onClick={() => layout.show(part)}><Icon name={{ library: 'next', settings: 'previous', desk: 'up' }[part]} size={16} /><span>{NAMES[part]}</span></button>;
}

export function LayoutMenu() {
  const [isOpen, setOpen] = useState(false), { isTall } = layout.now;
  const row = (name, isOn, work, key) => <button type="button" role="menuitemcheckbox" aria-checked={isOn} onClick={work}><span class="tick">{isOn && <Icon name="check" size={16} />}</span>{name}{key && <kbd>{key}</kbd>}</button>;
  return <div class="holder windows"><button type="button" class="plain" aria-label="Okna" title="Okna: pokaż, schowaj, przywróć układ" aria-expanded={isOpen} onClick={() => setOpen(!isOpen)}><Icon name="windows" /></button>
    {!layout.isUsual && <button type="button" class="plain" aria-label="Przywróć układ podstawowy" title="Przywróć układ podstawowy" onClick={() => layout.reset()}><Icon name="restore" /></button>}
    {isOpen && <><div class="away" onPointerDown={() => setOpen(false)} /><div class="menu down" role="menu">
      {Object.keys(NAMES).map((part) => row(NAMES[part], !layout.isHidden(part), () => layout.turn(part), KEYS[part]))}
      <hr />{row('Biblioteka na całą wysokość', isTall, () => { layout.show('library'); layout.set({ isTall: !isTall }); })}
      <hr /><button type="button" role="menuitem" disabled={layout.isUsual} onClick={() => { layout.reset(); setOpen(false); }}><span class="tick"><Icon name="restore" size={16} /></span>Przywróć układ podstawowy</button>
      <p class="quiet">Krawędzie okien możesz też przeciągać. Pociągnięte do brzegu okno się chowa.</p>
    </div></>}</div>;
}
