// Short vertical films out of a long recording, repeated sentences, and a picture over a sentence
import { useEffect, useState } from 'preact/hooks';
import { engine, picture, thumbnail, useKadr } from './engine.js';
import { kindOf, pick, take } from './host.js';
import { Icon } from './icons.jsx';
import { Bitmap, Button, Choice, Segments, Sheet, TextField, Toggle, minutes } from './parts.jsx';
import { SpeechButton } from './words.jsx';

const LENGTHS = [{ id: 'short', name: '12–30 s' }, { id: 'medium', name: '28–60 s' }, { id: 'long', name: '55–90 s' }];
const Tool = ({ icon, label, ...rest }) => <button type="button" class="small" aria-label={label} title={label} {...rest}><Icon name={icon} size={18} /></button>;

const WAYS = [{ id: 'best', name: 'Z długiego nagrania' }, { id: 'steps', name: 'Rolka krok po kroku' }];
/** Which of the two ways was used last; it stays when the page is left. */
let lastWay = 'best';
export function Reels() {
  const [way, setWay] = useState(lastWay), ways = <Segments value={way} options={WAYS} onChange={(id) => { lastWay = id; setWay(id); }} />;
  return way === 'steps' ? <Builder ways={ways} /> : <Best ways={ways} />;
}

// MARK: Step by step

/** Four places: with a recording in one of the spoken ones the rest comes from the style. */
function Builder({ ways }) {
  const { film, library, desk, listening } = { ...useKadr('film', 'library', 'desk', 'listening') }, { styleSound } = desk ?? {}, isHeard = styleSound && listening?.playing === styleSound.id;
  if (!film || !library) return null;
  const toTimeline = async () => { if (!film.clips.length) await engine.call('buildReel'); if (engine.state.film.clips.length) engine.call('page', { page: 'edit' }); };
  return <section class="words" aria-label="Rolka krok po kroku">
    <div class="row-tools">{ways}<Choice label="Styl" value={desk?.style} options={library.styles} onChange={(style) => engine.call('applyStyle', { style })} />
      {styleSound && <Button icon={isHeard ? 'pause' : 'play'} title={`Pasujący dźwięk: ${styleSound.title}`} onClick={() => engine.call(isHeard ? 'stopListening' : 'listen', { sound: styleSound.id })}>{styleSound.title}</Button>}<span class="gap" />
      <Button onClick={() => engine.call('buildReel')}>Zbuduj podgląd</Button><Button class="light" onClick={toTimeline}>Na oś czasu</Button></div>
    <div class="cards slots">{film.slots.map((slot) => <Slot key={slot.id} slot={slot} media={film.media[slot.mediaID]} />)}</div>
  </section>;
}

function Slot({ slot, media }) {
  const [, update] = useState(0), kind = slot.role === 'insert' ? 'media' : 'films', image = media && !media.isMissing && thumbnail(media, 0, 200, () => update((count) => count + 1));
  const drop = async (event) => {
    event.preventDefault(); event.stopPropagation();
    const file = event.dataTransfer.files[0];
    if (!file) return;
    const found = kindOf(file.name);
    if (found !== 'media') { engine.fail(`W to miejsce pasuje ${kind === 'media' ? 'film albo zdjęcie' : 'film'}.`); return; }
    const files = await take([file]);
    if (files) engine.call('slotFiles', { id: slot.id, files });
  };
  return <article class={'card slot' + (media ? ' on' : '')} aria-label={slot.title} onDragOver={(event) => { event.preventDefault(); event.stopPropagation(); }} onDrop={drop}>
    <header><b>{slot.title}</b><small>ok. {Math.trunc(slot.suggestedDuration)} s</small></header>
    {media ? <div class="ground dark full" title={media.title}>{image && <Bitmap bitmap={image} />}</div> : <><p>{slot.hint}</p><p class="quiet">Zrobi się samo: {slot.automation}</p></>}
    <Button icon="folder" onClick={async () => { const files = await pick(kind, false); if (files) engine.call('slotFiles', { id: slot.id, files }); }}>{media ? 'Zmień' : 'Dodaj'}</Button>
  </article>;
}

// MARK: Out of a long recording

function Best({ ways }) {
  const { reels, text } = useKadr('reels', 'text');
  if (!reels) return null;
  const { cards = [] } = reels, chosen = cards.filter((card) => card.isChosen).length, find = () => engine.call('findReels');
  const setLength = async (length) => { await engine.call('reelLength', { length }); if (cards.some((card) => !card.isOwn)) find(); };
  if (reels.needsText) return <section class="words" aria-label="Rolki"><div class="row-tools">{ways}</div><div class="nothing"><b>Rolki z długiego nagrania</b><p class="quiet">Fragmenty wybieram po tym, co mówisz. Najpierw zamień mowę na tekst, wszystko dzieje się na tym komputerze.</p><SpeechButton /></div></section>;
  return <section class="words" aria-label="Rolki">
    <div class="row-tools">{reels.isOrigin && reels.ready.length > 0 ? <>
      <b>Gotowe rolki: {reels.ready.length}</b><Button class="light" onClick={() => engine.call('showReel', { id: reels.ready[0].id })}>Obejrzyj</Button>
      <Button disabled={!reels.count} onClick={() => engine.open('export', { isSeries: true })}>Eksportuj ({reels.count})</Button><Button onClick={() => engine.call('hideReels')}>Wybieraj dalej</Button></>
      : <>{ways}<Segments value={reels.length} options={LENGTHS} onChange={setLength} /><Button class={cards.length ? '' : 'light'} onClick={find}>{cards.length ? 'Szukaj' : 'Znajdź najlepsze fragmenty'}</Button>
        {text?.sources.length > 1 && <select aria-label="Z którego nagrania" value={text.source} onChange={(event) => engine.call('textSource', { id: event.currentTarget.value })}>{text.sources.map(({ id, name }) => <option value={id} key={id}>{name}</option>)}</select>}<span class="gap" />
        {cards.length > 0 && <><Toggle label="Tytuł" value={reels.withTitle} onChange={(isOn) => engine.call('reelsWithTitle', { isOn })} /><Button class="light" disabled={!chosen} onClick={() => engine.call('createReels')}>Utwórz rolki ({chosen})</Button></>}</>}
    </div>
    {!cards.length ? <div class="nothing"><p class="quiet">Kadr wskaże fragmenty z mocnym początkiem, jednym tematem i domkniętą myślą. Z każdego powstanie osobny pionowy film w Twoim stylu, a ten zostaje bez zmian. Własny fragment wybierzesz na stronie Tekst: zaznacz słowa i kliknij Rolka.</p></div>
      : <div class="cards">{cards.map((card) => <Card key={card.id} card={card} withTitle={reels.withTitle} />)}</div>}
  </section>;
}

function Card({ card, withTitle }) {
  const reel = card.id, move = (atStart, step) => engine.call('moveReel', { reel, atStart, step });
  return <article class={'card' + (card.isChosen ? ' on' : '')} aria-label={card.title}>
    <header><button type="button" class={'small' + (card.isChosen ? ' on' : '')} aria-pressed={card.isChosen} aria-label={`Wybierz: ${card.title}`} title="Wybierz" onClick={() => engine.call('chooseReel', { reel, isOn: !card.isChosen })}><i class="box">{card.isChosen && <Icon name="check" size={16} />}</i></button>
      <div><small title={card.reasons.join(', ')}>{card.isOwn ? 'Własny wybór' : `${card.score} · ${card.reasons.join(', ')}`}</small><time>{minutes(card.start)} · {Math.round(card.duration)} s</time></div>
      <Tool icon="play" label="Odtwórz" onClick={() => engine.call('playReel', { reel })} /></header>
    <div class="edge"><Tool icon="previous" label="Zacznij zdanie wcześniej" disabled={!card.canStart[0]} onClick={() => move(true, -1)} /><Tool icon="next" label="Zacznij zdanie później" disabled={!card.canStart[1]} onClick={() => move(true, 1)} />
      {withTitle && card.isChosen ? <TextField label="Tekst na początku rolki" value={card.opening} onChange={(text) => engine.call('reelTitle', { reel, text })} /> : <p>{card.title}</p>}</div>
    <div class="edge"><Tool icon="previous" label="Skończ zdanie wcześniej" disabled={!card.canEnd[0]} onClick={() => move(false, -1)} /><Tool icon="next" label="Skończ zdanie później" disabled={!card.canEnd[1]} onClick={() => move(false, 1)} />
      <p class="ending">… {card.ending}</p><Tool icon="last" label="Odtwórz końcówkę" onClick={() => engine.call('playReelEnd', { reel })} /></div>
  </article>;
}

/** From one new reel to the next without the list of projects, and back to the film */
export function StepBar({ place, ready, count }) {
  const go = (step) => engine.call('showReel', { id: ready[place + step].id });
  return <div class="steps" role="toolbar" aria-label="Gotowe rolki">
    <Button onClick={() => engine.call('leaveReels')}>‹ Wróć do filmu</Button><span class="gap" />
    <Tool icon="first" label="Poprzednia rolka" disabled={!place} onClick={() => go(-1)} /><b>Rolka {place + 1} z {ready.length}</b><Tool icon="last" label="Następna rolka" disabled={place === ready.length - 1} onClick={() => go(1)} /><span class="gap" />
    <Toggle label="Do eksportu" value={ready[place].isExported} onChange={(isOn) => engine.call('chooseExport', { id: ready[place].id, isOn })} /><Button class="light" disabled={!count} onClick={() => engine.open('export', { isSeries: true })}>Eksportuj ({count})</Button>
  </div>;
}

/** Several films one after another */
export function Series({ settings, onClose }) {
  const { reels } = useKadr('reels');
  if (!reels || reels.films.length < 2) return null;
  return <><div class="series">{reels.films.map((film) => <Toggle key={film.id} label={film.name} value={film.isExported} onChange={(isOn) => engine.call('chooseExport', { id: film.id, isOn })} />)}</div>
    <Button class="light" disabled={!reels.count} onClick={() => { engine.call('exportFilms', settings); onClose(); }}>Eksportuj wybrane ({reels.count})</Button></>;
}

// MARK: Said twice

export function Takes({ onClose }) {
  const [groups, setGroups] = useState(null), [chosen, setChosen] = useState({}), [skipped, setSkipped] = useState([]);
  useEffect(() => { engine.call('takes').then((list) => setGroups(list ?? [])); }, []);
  const close = () => { engine.call('pause'); onClose(); };
  return <Sheet title="Powtórki" isWide onClose={close}>
    <p class="quiet">{!groups ? 'Szukam…' : groups.length ? 'Te zdania padły więcej niż raz. Najlepsze ujęcie jest zaznaczone, kliknij inne, jeśli je wolisz.' : 'Brak zdań powiedzianych dwa razy.'}</p>
    {groups?.map((group) => { const isSkipped = skipped.includes(group.id), kept = chosen[group.id] ?? group.best; return <fieldset class="takes" key={group.id}>
      {group.takes.map((take, index) => <div key={take.id} class={kept === index || isSkipped ? 'kept' : ''}><Tool icon="play" label="Odtwórz" onClick={() => engine.call('playTake', { media: take.media, start: take.start })} />
        <label><input type="radio" name={group.id} checked={kept === index} onChange={() => setChosen({ ...chosen, [group.id]: index })} /><span>{take.text}</span><time>{minutes(take.start)}</time></label></div>)}
      <Toggle label="To nie powtórka, zostaw wszystko" value={isSkipped} onChange={(isOn) => setSkipped(isOn ? [...skipped, group.id] : skipped.filter((id) => id !== group.id))} /></fieldset>; })}
    {groups?.length > 0 && <div class="ends"><Button onClick={close}>Anuluj</Button><Button class="light" disabled={skipped.length === groups.length} onClick={() => { engine.call('keepTakes', { chosen, skipped }); onClose(); }}>Wytnij powtórki</Button></div>}
  </Sheet>;
}

// MARK: A picture over a sentence

export function Cover({ ids, onClose }) {
  const [choices, setChoices] = useState(null), [, update] = useState(0);
  useEffect(() => { engine.call('coverChoices').then((list) => setChoices(list ?? [])); }, []);
  const use = async (values) => { onClose(); await engine.call('cover', { ids, ...values }); };
  const show = (one) => picture(`media|${one.file}|cover`, () => engine.wish('thumbnail', { file: one.file, isImage: one.isImage, time: 0.5, side: 240, isHeight: false }), () => update((count) => count + 1));
  return <Sheet title="Nakładka na tym zdaniu" onClose={onClose}>
    <p class="quiet">Zdjęcie albo film zasłoni obraz na czas tych słów. Głos zostaje.</p>
    <Button class="light" icon="folder" data-first onClick={async () => { const files = await pick('media', false); if (files) use({ files }); }}>Wybierz z dysku</Button>
    {choices?.length > 0 && <><h3>Z tego filmu</h3><div class="tiles">{choices.map((one) => { const bitmap = show(one); return <button type="button" class="tile" key={one.id} title={one.name} onClick={() => use({ media: one.id })}><span class="ground dark full">{bitmap && <Bitmap bitmap={bitmap} />}</span><small>{one.name}</small></button>; })}</div></>}
  </Sheet>;
}
