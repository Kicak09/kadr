// Small controls that every panel is made of
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine } from './engine.js';
import { Icon } from './icons.jsx';

export const seconds = (value) => value.toFixed(1).replace('.', ',') + ' s';
export const clock = (value) => { const tenths = Math.round(value * 10); return `${Math.floor(tenths / 600)}:${String(Math.floor(tenths / 10) % 60).padStart(2, '0')},${tenths % 10}`; };
export const minutes = (value) => `${Math.floor(value / 60)}:${String(Math.floor(value % 60)).padStart(2, '0')}`;
export const percent = (value) => Math.round(value * 100) + '%';
export const size = (bytes) => bytes < 1e6 ? Math.max(1, Math.round(bytes / 1000)) + ' KB' : bytes < 1e9 ? (bytes / 1e6).toFixed(bytes < 1e7 ? 1 : 0).replace('.', ',') + ' MB' : (bytes / 1e9).toFixed(1).replace('.', ',') + ' GB';

export function Slider({ label, value, min = 0, max = 1, step, rest, show = percent, onChange }) {
  const number = Number.isFinite(value) ? value : min;
  return <label class="slider" onDblClick={() => rest !== undefined && onChange(rest)} title={rest !== undefined ? 'Dwa kliknięcia przywracają zwykłą wartość' : undefined}>
    <span>{label}</span><output>{show(number)}</output>
    <input type="range" min={min} max={max} step={step ?? (max - min) / 200} value={number} aria-label={label} style={{ '--part': `${(number - min) / (max - min) * 100}%` }} onInput={(event) => onChange(Number(event.currentTarget.value))} />
  </label>;
}
export function Toggle({ label, value, onChange }) {
  return <label class="toggle"><span>{label}</span><input type="checkbox" role="switch" checked={!!value} onChange={(event) => onChange(event.currentTarget.checked)} /><i /></label>;
}
export function Choice({ label, value, options, onChange }) {
  return <label class="choice"><span>{label}</span><select value={value ?? ''} onChange={(event) => onChange(event.currentTarget.value)}>{options.map(({ id, name }) => <option value={id} key={id}>{name}</option>)}</select></label>;
}
export function Segments({ value, options, onChange }) {
  return <div class="segments" role="tablist">{options.map(({ id, name }) => <button type="button" role="tab" key={id} aria-selected={id === value} onClick={() => onChange(id)}>{name}</button>)}</div>;
}
const two = (value) => Math.round(Math.min(1, Math.max(0, value)) * 255).toString(16).padStart(2, '0');
export const hex = (color) => color ? '#' + two(color.red) + two(color.green) + two(color.blue) : '#ffffff';
export const color = (text, alpha = 1) => ({ red: parseInt(text.slice(1, 3), 16) / 255, green: parseInt(text.slice(3, 5), 16) / 255, blue: parseInt(text.slice(5, 7), 16) / 255, alpha });
export function ColorField({ label, value, onChange, onRemove, film = [] }) {
  const own = engine.state.ui?.ownColors ?? [], isKept = own.some((one) => hex(one) === hex(value));
  return <div class="color">
    <span>{label}</span>
    {film.slice(0, 5).map((one) => <button type="button" class="dot" key={hex(one)} style={{ background: hex(one) }} aria-label={`${label}: ${hex(one)}`} onClick={() => onChange({ ...one, alpha: value?.alpha ?? 1 })} />)}
    {onRemove && value && <button type="button" class="small" aria-label={`${label}: bez koloru`} onClick={onRemove}><Icon name="close" size={14} /></button>}
    <input type="color" value={hex(value)} aria-label={label} class={value ? '' : 'none'} onInput={(event) => onChange(color(event.currentTarget.value, value?.alpha || 1))} />
    {value && <button type="button" class={'small' + (isKept ? ' on' : '')} aria-pressed={isKept} aria-label={`${label}: ${isKept ? 'usuń z moich kolorów' : 'zapamiętaj ten kolor'}`} title={isKept ? 'Usuń z moich kolorów' : 'Zapamiętaj ten kolor'} onClick={() => engine.call('ownColor', { color: isKept ? own.find((one) => hex(one) === hex(value)) : { ...value, alpha: 1 } })}><Icon name="star" size={14} isFilled={isKept} /></button>}
    {own.length > 0 && <div class="own-colors"><small>Moje</small>{own.slice(0, 8).map((one) => <button type="button" class="dot" key={hex(one)} style={{ background: hex(one) }} aria-label={`${label}: mój kolor ${hex(one)}`} onClick={() => onChange({ ...one, alpha: value?.alpha ?? 1 })} />)}</div>}
  </div>;
}
export function Section({ title, isOpen = true, children }) {
  return <details class="section" open={isOpen}><summary>{title}<Icon name="down" size={16} /></summary><div class="fields">{children}</div></details>;
}
export function Button({ icon, children, ...rest }) { return <button type="button" {...rest}>{icon && <Icon name={icon} size={18} />}{children}</button>; }

/** Keeps what is being typed and hands it on after a short rest. */
export function TextField({ label, value, isLong, onChange, ...rest }) {
  const [text, setText] = useState(value), timer = useRef(), isActive = useRef(false);
  useEffect(() => { if (!isActive.current) setText(value); }, [value]);
  const send = (next) => { setText(next); clearTimeout(timer.current); timer.current = setTimeout(() => onChange(next), 180); };
  const values = { value: text, 'aria-label': label, onFocus: () => { isActive.current = true; }, onBlur: () => { isActive.current = false; clearTimeout(timer.current); if (text !== value) onChange(text); }, onInput: (event) => send(event.currentTarget.value), ...rest };
  return isLong ? <textarea rows="3" {...values} /> : <input type="text" {...values} />;
}

/** A bitmap from the engine */
export function Bitmap({ bitmap, ...rest }) {
  const canvas = useRef();
  useEffect(() => {
    if (!bitmap || !canvas.current) return;
    [canvas.current.width, canvas.current.height] = [bitmap.width, bitmap.height];
    canvas.current.getContext('2d').drawImage(bitmap, 0, 0);
  }, [bitmap]);
  return <canvas ref={canvas} {...rest} />;
}

export function Sheet({ title, onClose, isWide, children }) {
  const panel = useRef();
  useEffect(() => {
    const before = document.activeElement;
    panel.current?.querySelector('[data-first], button:not(.close), input, select, textarea')?.focus();
    const keys = (event) => { if (event.key === 'Escape') { event.stopPropagation(); onClose(); } };
    window.addEventListener('keydown', keys, true);
    return () => { window.removeEventListener('keydown', keys, true); before?.focus?.(); };
  }, []);
  return <div class="veil" onPointerDown={(event) => event.target === event.currentTarget && onClose()}>
    <section class={'sheet' + (isWide ? ' wide' : '')} role="dialog" aria-modal="true" aria-label={title} ref={panel}>
      <header><h2>{title}</h2><button type="button" class="close" aria-label="Zamknij" onClick={onClose}><Icon name="close" /></button></header>
      <div class="body">{children}</div>
    </section>
  </div>;
}

/** A picture from the disk. At the very first start the packs are still being unpacked, so it is asked for again. */
export function Picture({ address }) {
  const [turn, setTurn] = useState(0), timer = useRef();
  useEffect(() => () => clearTimeout(timer.current), []);
  return <img src={turn ? `${address}&turn=${turn}` : address} alt="" loading="lazy" decoding="async" draggable={false} onError={() => { if (turn < 12) timer.current = setTimeout(() => setTurn(turn + 1), 900); }} />;
}

/** A step that cannot be taken back is asked about where its button stands. */
export function Sure({ label, question, confirm = 'Usuń', isOff, onYes }) {
  const [isAsking, setAsking] = useState(false);
  if (!isAsking) return <Button class="danger" disabled={isOff} onClick={() => setAsking(true)}>{label}</Button>;
  return <div class="question" role="alertdialog" aria-label={label}><p>{question}</p><div class="ends"><Button onClick={() => setAsking(false)}>Zostaw</Button><Button class="danger" onClick={() => { setAsking(false); onYes(); }}>{confirm}</Button></div></div>;
}

/** A button that asks for a name first */
export function Naming({ label, icon = 'star', suggestion = '', onName }) {
  const [name, setName] = useState(null), save = () => { const text = name.trim(); setName(null); if (text) onName(text); };
  if (name === null) return <Button icon={icon} onClick={() => setName(suggestion.slice(0, 28))}>{label}</Button>;
  return <form class="naming" onSubmit={(event) => { event.preventDefault(); save(); }}><input type="text" aria-label="Nazwa" value={name} ref={(field) => field && document.activeElement !== field && !field.dataset.seen && (field.dataset.seen = '1', field.focus(), field.select())} onInput={(event) => setName(event.currentTarget.value)} /><Button onClick={() => setName(null)}>Anuluj</Button><button type="submit" class="light">Zapisz</button></form>;
}
