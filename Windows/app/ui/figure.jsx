// The numbers of a chart, the colours of a drawing, and how both of them move
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { Icon } from './icons.jsx';
import { Button, Choice, ColorField, Section, Segments, Slider, TextField, Toggle, percent, seconds } from './parts.jsx';

const UNITS = ['%', 'zł', 'tys.', 'mln', 'km', 'm', 'kg', 'godz.', 'min', '°C'];

/** A number as it is typed; what could not be used gives way to what stands in the film. */
function NumberField({ id, field, index = 0, value, label, ...rest }) {
  const [text, setText] = useState(value), isActive = useRef(false), latest = useRef();
  latest.current = value;
  useEffect(() => { if (!isActive.current) setText(value); }, [value]);
  const send = (text, isDone) => engine.call('chartNumber', { id, field, index, text, isDone });
  return <input type="text" inputmode="decimal" class="number" data-number aria-label={label} value={text} {...rest}
    onFocus={(event) => { isActive.current = true; event.currentTarget.select(); }} onInput={(event) => { setText(event.currentTarget.value); send(event.currentTarget.value, false); }}
    onBlur={async () => { isActive.current = false; if (text !== value) await send(text, true); setText(latest.current); }}
    onKeyDown={(event) => { if (event.key !== 'Enter') return; const all = [...event.currentTarget.closest('.fields').querySelectorAll('[data-number]')]; (all[all.indexOf(event.currentTarget) + 1] ?? event.currentTarget).focus(); }} />;
}

export function Chart({ item, library, fonts: Fonts }) {
  const { figure } = useKadr('figure'), { id, chart } = item, facts = figure?.id === id ? figure.chart : null, [pasted, setPasted] = useState(null);
  if (!facts) return null;
  const put = (path, value, isSmooth = true, plays = false) => engine.call('chart', { id, path, value, plays, ...(isSmooth ? { key: path.join('.') } : {}) }), { kind } = chart, name = (index) => chart.names?.[index] ?? '';
  return <>
    <Section title={facts.isScheme ? 'Podpisy' : 'Wartości'}>
      <TextField label="Tytuł nad wykresem" placeholder="Tytuł nad wykresem" value={chart.title ?? ''} onChange={(text) => put(['title'], text || null)} />
      {facts.seconds && <div class="values">{[0, 1].map((index) => <TextField key={index} label={`Linia ${index + 1}`} placeholder={`Linia ${index + 1}`} value={name(index)} onChange={(text) => put(['names'], index ? [name(0), text] : [text, name(1)])} />)}</div>}
      {chart.values.map((value, index) => <div class="values" key={index}>
        {!facts.isScheme && <NumberField id={id} field="value" index={index} value={facts.texts[index]} label={`Wartość ${index + 1}`} />}
        {facts.seconds && <NumberField id={id} field="second" index={index} value={facts.seconds[index]} label={`Druga linia, wartość ${index + 1}`} />}
        <TextField label={facts.places?.[index] ?? `Podpis ${index + 1}`} placeholder={facts.places?.[index] ?? 'Podpis'} value={value.label ?? ''} onChange={(text) => put(['values', index, 'label'], text || null)} />
        {!facts.isSingle && <button type="button" class="small" aria-label={facts.isScheme ? `Usuń: ${facts.places[index]}` : `Usuń wartość ${index + 1}`} title="Usuń" disabled={chart.values.length <= facts.least} onClick={() => engine.call('chartRow', { id, remove: index })}><Icon name="close" size={16} /></button>}</div>)}
      {!facts.isSingle && <><div class="pair"><Button icon="add" disabled={chart.values.length >= facts.most} onClick={() => engine.call('chartRow', { id })}>Dodaj</Button><Button icon="paste" aria-expanded={pasted !== null} onClick={() => setPasted(pasted === null ? '' : null)}>Wklej kilka</Button></div>
        {pasted !== null && <><textarea rows="4" autofocus aria-label="Kilka wartości naraz" placeholder={facts.isScheme ? 'Każdy podpis w osobnym wierszu' : '12, 18, 30\nalbo wiersze: Maj 12'} value={pasted} onInput={(event) => setPasted(event.currentTarget.value)} /><Button class="light" disabled={!pasted.trim()} onClick={() => { engine.call('pasteChart', { id, text: pasted }); setPasted(null); }}>Wstaw do wykresu</Button></>}</>}
      {!facts.isScheme && <div class="values"><TextField label="Jednostka" placeholder="Jednostka" value={chart.unit} onChange={(text) => put(['unit'], text.slice(0, 12))} /><select aria-label="Gotowe jednostki" value={UNITS.includes(chart.unit) ? chart.unit : ''} onChange={(event) => put(['unit'], event.currentTarget.value, false)}><option value="">bez jednostki</option>{UNITS.map((unit) => <option key={unit}>{unit}</option>)}</select></div>}
    </Section>
    <Section title="Wygląd wykresu">
      {facts.kinds.length > 1 && <Choice label="Rodzaj" value={kind} options={facts.kinds} onChange={(value) => engine.call('turnChart', { id, kind: value })} />}
      {kind === 'number' && <Toggle label="Okrąg wokół liczby" value={chart.circle} onChange={(value) => put(['circle'], value, false)} />}
      {kind !== 'number' && !facts.isScheme && <Toggle label="Pokaż liczby" value={chart.showsValues} onChange={(value) => put(['showsValues'], value, false)} />}
      {facts.isSingle || kind === 'venn' ? <Toggle label="Wyróżnienie" value={facts.accent >= 0} onChange={(value) => put(['highlight'], value ? null : -1, false)} />
        : <Choice label={kind === 'line' ? 'Wyróżniony punkt' : 'Wyróżnienie'} value={String(facts.accent)} options={[{ id: '-1', name: 'Brak' }, ...facts.names.map((name, index) => ({ id: String(index), name }))]} onChange={(value) => put(['highlight'], Number(value), false)} />}
      {facts.hasMaximum && <label class="choice"><span>Maksimum</span><NumberField id={id} field="maximum" value={facts.maximum ?? ''} placeholder={facts.automatic} label="Maksimum" /></label>}
      {(kind === 'bars' || kind === 'line') && <Toggle label="Linie pomocnicze" value={chart.grid} onChange={(value) => put(['grid'], value, false)} />}
      {kind === 'line' && <><Toggle label="Wypełnienie pod linią" value={chart.area} onChange={(value) => put(['area'], value, false)} /><Toggle label="Druga linia" value={!!facts.seconds} onChange={(isOn) => engine.call('secondLine', { id, isOn })} /></>}
      <Choice label="Tło" value={chart.ground} options={library.names.grounds} onChange={(value) => put(['ground'], value, false)} />
      {facts.shape && <Segments value={facts.shape} options={library.names.shapes} onChange={(shape) => engine.call('shapeChart', { id, shape })} />}
      <Fonts label="Czcionka" value={facts.font} library={library} onChange={(value) => put(['font'], value, false)} />
    </Section>
    <Section title={facts.isScheme ? 'Pojawianie się' : 'Pojawianie się wartości'}>
      <Toggle label={facts.isScheme ? 'Rysuje się po kolei' : 'Liczby rosną od zera'} value={chart.isAnimated} onChange={(value) => put(['isAnimated'], value, false, value)} />
      {chart.isAnimated && <><Slider label="Czas wzrostu" min={0.3} max={5} step={0.1} rest={1.4} show={seconds} value={chart.length} onChange={(value) => put(['length'], value)} />
        {!facts.isSingle && <><Slider label="Przerwa między wartościami" min={0} max={5} step={0.1} rest={0} show={seconds} value={chart.pause} onChange={(value) => put(['pause'], value)} /><p class="quiet">Następna wartość pojawi się dopiero po tym czasie. Zdążysz opowiedzieć o każdej.</p></>}
        <Button icon="play" onClick={() => engine.call('playChart', { id })}>Odtwórz</Button></>}
    </Section>
  </>;
}

/** A thing that moves by itself: a battery, a gauge, a door */
export function ObjectMotion({ item, library, change }) {
  const { id, object: motion } = item, show = () => engine.call('playObject', { id });
  const put = (name, value, plays = true) => { change(['object', name], value, !plays); if (plays) show(); };
  return <Section title="Animacja przedmiotu">
    <Toggle label="Animacja" value={motion.isOn} onChange={(value) => { change(['object', 'isOn'], value, false); if (value) show(); }} />
    {motion.isOn ? <><Choice label="Odtwarzanie" value={motion.play} options={library.names.plays} onChange={(value) => put('play', value)} />
      <Segments value={String(motion.isReversed)} options={[{ id: 'false', name: motion.ways?.[0] ?? 'Do przodu' }, { id: 'true', name: motion.ways?.[1] ?? 'Od końca' }]} onChange={(value) => put('isReversed', value === 'true')} />
      {motion.play !== 'whole' && <Slider label="Tempo" min={0.25} max={2} step={0.05} rest={1} value={motion.speed} onChange={(value) => put('speed', value, false)} />}<Button icon="play" onClick={show}>Odtwórz</Button></>
      : <Slider label="Zatrzymaj na" rest={motion.rest ?? 1} show={percent} value={motion.held ?? motion.rest ?? 1} onChange={(value) => put('held', value, false)} />}
  </Section>;
}

export function DrawingColors({ item, ui, change }) {
  const { figure } = useKadr('figure'), { id } = item, parts = figure?.id === id ? figure.colors ?? [] : [];
  return <Section title="Kolor grafiki">
    {!item.tint && parts.length > 1 && parts.map((value, index) => <ColorField key={index} label={`Kolor ${index + 1}`} value={value} film={ui.filmColors.slice(0, 4)} onChange={(color) => engine.call('colorPart', { id, index, color })} />)}
    <ColorField label="Jeden kolor dla całości" value={item.tint} film={ui.filmColors.slice(0, 4)} onChange={(value) => change(['tint'], value)} onRemove={() => change(['tint'], null, false)} />
    {(item.tint || item.colors) && <Button icon="undo" onClick={() => engine.call('originalColors', { id })}>Przywróć kolory oryginału</Button>}
    <Button onClick={() => engine.call('matchToFilm')}>{ui.matchesFilm ? 'Wróć do własnych kolorów' : 'Dopasuj kolory do filmu'}</Button>
    <Button onClick={() => engine.call('matchEverything')}>Dopasuj wszystkie grafiki</Button>
    <Toggle label="Rozmyte tło pod spodem" value={item.isFrosted} onChange={(value) => change(['isFrosted'], value, false)} />
  </Section>;
}

export function Writing({ item, library }) {
  const { id, writing } = item, { board } = writing;
  return <Section title={board ? 'Tablica' : 'Pismo'}>
    <Button icon="pen" onClick={() => engine.call('editInk', { id })}>Dopisz lub wymaż</Button>
    {writing.strokes.length > 0 && <><Choice label="Jak się pojawia" value={writing.pace} options={library.names.paces.filter((one) => one.id !== 'live' || writing.pace === 'live')} onChange={(pace) => engine.call('inkPace', { id, pace })} />
      {writing.pace === 'timed' && <Slider label="Czas pisania" min={0.5} max={20} step={0.1} rest={3} show={seconds} value={writing.seconds} onChange={(value) => engine.call('inkSeconds', { id, seconds: value })} />}
      {writing.pace !== 'still' && <Button icon="play" onClick={() => engine.call('playInk', { id })}>Pokaż pisanie</Button>}</>}
    {board && <><Choice label="Papier" value={board.paper} options={library.names.papers} onChange={(paper) => engine.call('changeBoard', { id, paper })} /><Choice label="Wzór" value={board.pattern} options={library.names.patterns} onChange={(pattern) => engine.call('changeBoard', { id, pattern })} /></>}
  </Section>;
}
