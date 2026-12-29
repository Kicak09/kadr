// What goes beside the film: the description, the sources, the cover, and a short look before the export
import { useEffect, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { Icon } from './icons.jsx';
import { Button, Section, TextField, Toggle } from './parts.jsx';

/** Copies without asking for the clipboard of Windows: the page may write there after a click, but never read. */
export function copyText(text) {
  const field = Object.assign(document.createElement('textarea'), { value: text });
  field.style.cssText = 'position:fixed;opacity:0';
  (document.activeElement?.closest('.sheet') ?? document.body).append(field);
  const before = document.activeElement;
  field.select();
  const isDone = document.execCommand('copy');
  field.remove();
  before?.focus?.();
  return isDone;
}
function Copy({ name, text, ...rest }) {
  const [copied, setCopied] = useState(null);
  return <Button icon={copied === text ? 'check' : 'copy'} {...rest} onClick={() => { if (copyText(text)) setCopied(text); else engine.fail('Nie udało się skopiować.'); }}>{copied === text ? 'Skopiowano' : name}</Button>;
}

/** Everything about publishing that follows from the film as it is now */
export function useKit() {
  const { film } = useKadr('film', 'sounds'), [kit, setKit] = useState(null), [turn, setTurn] = useState(0);
  useEffect(() => { let isCurrent = true; engine.call('publishing').then((value) => isCurrent && setKit(value)); return () => { isCurrent = false; }; }, [film, turn]);
  return [kit, () => setTurn((count) => count + 1)];
}

export function Checks({ kit, onClose }) {
  const [showsAll, setAll] = useState(false), checks = kit?.checks ?? [];
  if (!checks.length) return null;
  return <Section title="Warto sprawdzić">
    {(showsAll ? checks : checks.slice(0, 5)).map((check) => <button type="button" class="check" key={check.id} onClick={() => { engine.call('showCheck', { check: check.id }); onClose(); }}><Icon name={{ sound: 'sound', noFilm: 'video', missingFile: 'file' }[check.kind] ?? 'text'} size={18} /><span>{check.text}</span></button>)}
    {checks.length > 5 && !showsAll && <Button onClick={() => setAll(true)}>i jeszcze {checks.length - 5}</Button>}
    <p class="quiet">Kliknij, żeby przejść do miejsca w filmie. Eksport działa także bez tych poprawek.</p>
  </Section>;
}

export function Kit({ kit, again }) {
  if (!kit) return null;
  return <>
    <Section title="Do publikacji">
      <TextField label="Wstęp do opisu tego filmu" placeholder="Wstęp do opisu tego filmu" isLong value={kit.intro} onChange={(text) => engine.call('intro', { text })} />
      <TextField label="Stałe linki pod każdym filmem" placeholder="Stałe linki pod każdym filmem" isLong value={kit.links} onChange={async (text) => { await engine.call('links', { text }); again(); }} />
      <p class="quiet">Stałe linki są wspólne dla wszystkich filmów. Rozdziały, źródła i muzykę Kadr dopisze sam.</p>
      {kit.text && <><h3>Podgląd opisu</h3><pre class="description" tabindex="0" aria-label="Podgląd opisu">{kit.text}</pre>
        {kit.count > 5000 && <p class="wrong">Opis ma {kit.count} znaków, a YouTube przyjmuje 5000.</p>}<Copy name="Kopiuj opis" text={kit.text} /></>}
      {kit.chapters && <Copy name="Kopiuj same rozdziały" text={kit.chapters} />}
      {kit.chapters && kit.chapterProblem && <p class="quiet">{kit.chapterProblem}</p>}
    </Section>
    <Section title="Użyte materiały">
      {!kit.sources.length ? <p class="quiet">W tym filmie nie ma cudzych materiałów. Źródło ujęcia, wstawki i dźwięku wpiszesz w panelu po prawej.</p> : <>
        <ul class="sources">{kit.sources.map((source) => <li key={source.id}><b>{source.name}</b><small class={source.hasCredit ? '' : 'missing'}>{source.clock}{source.hasCredit ? '' : ' · bez źródła'}</small>{source.link && <a href={source.link} target="_blank" rel="noreferrer">{source.link}</a>}</li>)}</ul>
        <div class="pair"><Copy name="Kopiuj listę" text={kit.list} /><Button icon="file" onClick={() => engine.call('sourceList')}>Lista jako PDF</Button></div>
        <p class="quiet">Plik PDF z klikalnymi linkami trafi do folderu Kadr.</p></>}
    </Section>
    <Section title="Okładka">
      <p class="quiet">Zapisze obraz z miejsca, w którym stoi czerwona linia, w pełnej wielkości filmu.</p>
      <div class="pair"><Button icon="graphic" onClick={() => engine.call('saveFrame', { withWords: true })}>Zapisz klatkę</Button><Button onClick={() => engine.call('saveFrame', { withWords: false })}>Bez napisów</Button></div>
    </Section>
  </>;
}

// MARK: Whose picture or sound it is

const EMPTY = { title: '', author: '', link: '', licence: '', note: '' };

/** @param id the file, or the clip of a sound */
export function SourceFields({ id, source, insert }) {
  const [now, setNow] = useState({ ...EMPTY, ...source });
  useEffect(() => { setNow({ ...EMPTY, ...source }); }, [id]);
  const put = (values) => { const next = { ...now, ...values }; setNow(next); engine.call('source', { id, source: next }); };
  const field = (name, key) => <TextField label={name} placeholder={name} value={now[key]} onChange={(text) => put({ [key]: text })} />;
  const isBad = now.link.trim() && !/^(https?:\/\/)?[\p{L}\d-]+(\.[\p{L}\d-]+)+([/?#]\S*)?$/iu.test(now.link.trim());
  return <Section title="Źródło" isOpen={false}>
    <Toggle label="To mój materiał" value={now.isOwn} onChange={(isOwn) => put({ isOwn: isOwn || null })} />
    {!now.isOwn && <>
      {field('Tytuł', 'title')}{field('Autor lub kanał', 'author')}{field('Link', 'link')}
      {isBad && <p class="wrong">To nie wygląda na adres strony, więc nie da się go otworzyć kliknięciem.</p>}
      {field('Licencja lub zgoda', 'licence')}{field('Notatka', 'note')}
      {insert && <Button icon="text" disabled={!Object.entries(now).some(([key, value]) => key !== 'isOwn' && value?.trim?.())} onClick={() => engine.call('signSource', { id: insert })}>Podpis źródła</Button>}
      <p class="quiet">Kadr zapamięta to przy tym pliku, także w następnych filmach. Wpis trafia do opisu i listy źródeł w Eksporcie.</p>
    </>}
  </Section>;
}

/** What the library knows about a sound is only shown. */
export function SoundSource({ item }) {
  const [source, setSource] = useState(undefined);
  useEffect(() => { engine.call('sourceOf', { id: item.id }).then(setSource); }, [item.id]);
  if (source === undefined) return null;
  if (item.asset.origin === 'user') return <SourceFields id={item.id} source={source} />;
  return source && <Section title="Źródło" isOpen={false}><p class="quiet">{[source.short, source.licence].filter(Boolean).join(' · ')}</p>{source.address && <a href={source.address} target="_blank" rel="noreferrer">{source.address}</a>}</Section>;
}
