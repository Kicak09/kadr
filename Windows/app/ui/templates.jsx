// Whole films from a template, and templates from whole films
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, picture, useKadr } from './engine.js';
import { pick } from './host.js';
import { Icon } from './icons.jsx';
import { Bitmap, Button, Section, Sheet, Slider, TextField, Toggle, minutes, seconds } from './parts.jsx';

export function Templates() {
  const { library, film, places } = useKadr('library', 'film', 'places'), [name, setName] = useState(null), [renaming, setRenaming] = useState(null), [deleting, setDeleting] = useState(null);
  if (!library || !film) return null;
  const isEmpty = !film.clips.length, change = (template, values) => engine.call('changeTemplate', { template: template.id, ...values });
  const make = async (pack, template) => { const files = await pick('films'); if (files) engine.call('newFromTemplate', { pack: pack.id, template: template.id, files }); };
  const own = library.packs.filter((pack) => pack.templates.length).sort((a, b) => b.isOwn - a.isOwn);
  return <>
    <h2>Szablony filmów</h2><p class="quiet">Szablon układa Twoje nagrania w gotowy film: z tytułami, grafiką i dźwiękiem. Kolejność nagrań zmienisz od razu po ich wczytaniu.</p>
    {places?.canReopen && <Button icon="text" onClick={() => engine.call('openTemplate')}>Miejsca i teksty szablonu</Button>}
    {name === null ? <Button icon="add" disabled={isEmpty} onClick={() => setName(film.name)}>Zapisz ten film jako szablon</Button>
      : <form class="naming" onSubmit={(event) => { event.preventDefault(); if (name.trim()) engine.call('saveTemplate', { text: name.trim() }); setName(null); }}><input type="text" autofocus aria-label="Nazwa szablonu" value={name} onInput={(event) => setName(event.currentTarget.value)} /><Button onClick={() => setName(null)}>Anuluj</Button><button type="submit" class="light" disabled={!name.trim()}>Zapisz</button></form>}
    {own.map((pack) => <><h3>{pack.name}</h3>{pack.templates.map((template) => <article class="template" key={template.id} aria-label={template.name}>
      {renaming === template.id ? <TextField label="Nazwa szablonu" autofocus value={template.name} onChange={(text) => text.trim() && change(template, { text: text.trim() })} /> : <b>{template.name}</b>}<small>{template.about}</small>
      <div class="strip" aria-hidden="true">{template.scenes.map((scene, index) => <i key={index}>{scene.hasTitle && <u />}<span>{index + 1}</span></i>)}</div>
      {template.scenes.some((scene) => scene.hint) && <small class="hints">{template.scenes.map((scene, index) => scene.hint && `${index + 1} ${scene.hint}`).filter(Boolean).join(' · ')}</small>}
      <div class="pair"><Button class="light" onClick={() => make(pack, template)}>Nowy film</Button><Button disabled={isEmpty} title="Nałóż na otwarty film" onClick={() => engine.call('applyTemplate', { pack: pack.id, template: template.id })}>Nałóż na ten</Button>
        {pack.isOwn && <><button type="button" class="small" aria-label={`Zmień nazwę: ${template.name}`} title="Zmień nazwę" onClick={() => setRenaming(renaming === template.id ? null : template.id)}><Icon name="text" size={16} /></button><button type="button" class="small" aria-label={`Usuń: ${template.name}`} title="Usuń" onClick={() => setDeleting(template)}><Icon name="trash" size={16} /></button></>}</div>
    </article>)}</>)}
    {deleting && <Sheet title="Usuwanie szablonu" onClose={() => setDeleting(null)}><p>Usunąć szablon „{deleting.name}”? Tego nie można cofnąć. Filmy zrobione z niego zostają.</p><div class="ends"><Button onClick={() => setDeleting(null)}>Zostaw</Button><Button class="danger" onClick={() => { change(deleting, { text: null }); setDeleting(null); }}>Usuń</Button></div></Sheet>}
  </>;
}

const length = (value) => value.toFixed(1).replace('.', ',');

/** Name of the film, its places and all its texts, right after a template was used */
export function TemplateSheet() {
  const { places, film } = useKadr('places', 'film'), [texts, setTexts] = useState({}), [wants, setWants] = useState(places.wants), latest = useRef();
  latest.current = texts;
  // Whatever way the sheet is left, what was typed is in the film.
  const save = async () => { const now = latest.current; if (Object.keys(now).length) { setTexts({}); latest.current = {}; await engine.call('templateTexts', { texts: now }); } };
  useEffect(() => () => { save(); }, []);
  const close = async () => { await save(); engine.call('closeTemplate'); }, finish = async () => { await save(); engine.call('finishTemplate', Object.fromEntries(Object.keys(wants).map((name) => [name, wants[name] && places.can[name]]))); };
  const replace = async (id) => { const files = await pick('media', false); if (files) engine.call('replaceInsert', { id, files }); };
  const { shots = [], photos = [], titles = [], can = {} } = places, wish = (name, label) => can[name] && <Toggle label={label} value={wants[name]} onChange={(isOn) => setWants({ ...wants, [name]: isOn })} />;
  return <Sheet title="Film z szablonu" isWide onClose={close}>
    <label class="named">Nazwa filmu<TextField label="Nazwa filmu" value={film.name} onChange={(text) => engine.call('renameProject', { text })} /></label>
    {shots.length > 0 && <Section title="Ujęcia"><ul class="places">{shots.map((shot, index) => <li key={shot.id}>
      <div><Shown media={shot.media} time={shot.start} /><div><b>{index + 1}. {shot.hint || `Ujęcie ${index + 1}`}</b><small>{minutes(shot.seen)}</small>
        {shot.isRepeated && <small>Dodatkowe ujęcie w tym samym miejscu</small>}{shot.isCut && <small class="missing">Mowa trwa dłużej niż to miejsce. Włącz „Całe ujęcie”, żeby jej nie uciąć.</small>}
        {shot.wanted && <small class="missing">Nagranie ma {length(shot.seen)} s, a miejsce {length(shot.wanted)} s. Film będzie krótszy.</small>}</div>
        {shot.canBeWhole && <Toggle label="Całe ujęcie" value={shot.isWhole} onChange={(isOn) => engine.call('wholeShot', { id: shot.id, isOn })} />}
        {(shot.canMoveUp || shot.canMoveDown) && <><button type="button" class="small" aria-label={`Ujęcie ${index + 1}: wcześniej`} title="Wcześniej" disabled={!shot.canMoveUp} onClick={async () => { await save(); engine.call('moveShot', { index, step: -1 }); }}><Icon name="up" size={18} /></button><button type="button" class="small" aria-label={`Ujęcie ${index + 1}: później`} title="Później" disabled={!shot.canMoveDown} onClick={async () => { await save(); engine.call('moveShot', { index, step: 1 }); }}><Icon name="down" size={18} /></button></>}</div>
      {shot.room > 0 && <Slider label="Fragment nagrania od" min={0} max={shot.room} show={seconds} value={shot.start} onChange={(start) => engine.call('slipShot', { id: shot.id, start })} />}</li>)}</ul></Section>}
    {photos.length > 0 && <Section title="Zdjęcia z szablonu"><ul class="places">{photos.map((photo) => <li key={photo.id}><div><Shown media={photo.media} time={photo.from} /><div><b>{photo.needsFilm ? 'Wybierz film' : 'Zdjęcie lub film'}</b><small>od {minutes(photo.start)}</small></div><Button icon="folder" onClick={() => replace(photo.id)}>Zamień</Button></div>
      {photo.room > 0 && <Slider label="Fragment nagrania od" min={0} max={photo.room} show={seconds} value={photo.from} onChange={(start) => engine.call('slipShot', { id: photo.id, start })} />}</li>)}</ul></Section>}
    {titles.length > 0 && <Section title="Tytuły w filmie"><ul class="places">{titles.map((title) => <li key={title.id} class="line"><time>{minutes(title.start)}</time><textarea rows="1" aria-label={`Tytuł od ${minutes(title.start)}`} value={texts[title.id] ?? title.text} onInput={(event) => setTexts({ ...latest.current, [title.id]: event.currentTarget.value })} /></li>)}</ul><p class="quiet">Wpisz własne słowa. Puste pole usuwa tytuł.</p></Section>}
    <div class="fields">{wish('captions', 'Dodaj też napisy z tego, co mówisz')}{wish('pauses', 'Skróć pauzy w mówieniu')}{wish('beat', 'Dopasuj cięcia do rytmu muzyki')}</div>
    <div class="ends"><Button onClick={close}>Później</Button><Button class="light" data-first onClick={finish}>Gotowe</Button></div>
  </Sheet>;
}

function Shown({ media, time }) {
  const [, update] = useState(0), at = Math.round(time * 2) / 2;
  const bitmap = media.file && picture(`media|${media.file}|${at}|place`, () => engine.wish('thumbnail', { file: media.file, isImage: media.isImage, time: at, side: 120, isHeight: false }), () => update((count) => count + 1));
  return <span class="ground dark full">{bitmap && <Bitmap bitmap={bitmap} />}</span>;
}
