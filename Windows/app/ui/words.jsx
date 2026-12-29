// The text of the film: words are corrected, taken out of the captions, or cut out together with picture and voice.
import { Component } from 'preact';
import { useEffect, useMemo, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { actions } from './host.js';
import { Icon } from './icons.jsx';
import { Button, Segments, Sheet, Slider, Toggle, clock, minutes } from './parts.jsx';

const TOOLS = [{ id: 'fix', name: 'Popraw' }, { id: 'cut', name: 'Wytnij' }, { id: 'seek', name: 'Przewiń' }];
const length = (seconds) => seconds.toFixed(2).replace('.', ',') + ' s';
const plain = (text) => text.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replaceAll('ł', 'l');
const bare = (text) => text.toLowerCase().replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu, '');
const isShown = (word) => !word.cut && !word.hidden;
const HOLD = 350;

/** The button that makes captions, with what to expect and what went wrong */
export function SpeechButton({ isQuiet }) {
  const { speech, film, job } = useKadr('speech', 'film', 'job');
  if (!speech) return null;
  const running = job?.job;
  return <div class="speech">
    <Button icon="voice" class={isQuiet && speech.words ? '' : 'light'} disabled={!film?.clips.length || !!running || speech.isWaiting} onClick={() => engine.call('transcribe')}>{speech.isReady ? 'Napisy z mowy' : `Napisy z mowy (${speech.megabytes} MB)`}</Button>
    {speech.isWaiting ? <p class="quiet">Napisy powstaną, gdy wczytają się nagrania.</p>
      : running ? <p class="quiet">{running.detail || running.title}</p>
        : speech.problem ? <p class="wrong" role="alert">{speech.problem}</p>
          : !speech.isReady ? <p class="quiet">Pierwszy raz potrzebny jest internet: Kadr pobierze model mowy ({speech.megabytes} MB, na dysku 670 MB). Potem wszystko dzieje się na tym komputerze, bez internetu.</p>
            : speech.words > 0 && <p class="quiet">Słów w napisach: {speech.words}</p>}
  </div>;
}

/** Asked before a text that somebody may have corrected is made again */
export function AgainQuestion() {
  const { speech, text } = useKadr('speech', 'text');
  if (!speech?.asksAgain) return null;
  const close = () => engine.call('closeQuestion'), again = (all) => { close(); engine.call('transcribe', { again: true, all }); }, one = text?.sources.find((source) => source.id === text.source);
  return <Sheet title="Ten film ma już napisy" onClose={close}>
    <p>Utworzyć je od nowa? Twoje poprawki w słowach znikną, a wycięte fragmenty zostaną wycięte. Możesz to cofnąć.</p>
    <div class="fields again"><Button class="light" onClick={() => again(true)}>{speech.sources > 1 ? 'Od nowa w całym filmie' : 'Utwórz od nowa'}</Button>
      {speech.sources > 1 && one && !text.isNarration && <Button onClick={() => again(false)}>Tylko nagranie „{one.name}”</Button>}<Button onClick={close}>Zostaw te napisy</Button></div>
  </Sheet>;
}

export function Words() {
  const { text, speech, film } = useKadr('text', 'speech', 'film');
  const [tool, setTool] = useState('fix'), [chosen, setChosen] = useState(new Set()), [pause, setPause] = useState(null), [edit, setEdit] = useState(null), [query, setQuery] = useState(null), [match, setMatch] = useState(0), [swap, setSwap] = useState(null);
  const box = useRef(), hand = useRef({}), sentences = text?.sentences ?? [];
  const { words, owners } = useMemo(() => ({ words: sentences.flatMap((sentence) => sentence.words), owners: sentences.flatMap((sentence, index) => sentence.words.map(() => index)) }), [text]);
  const places = useMemo(() => new Map(words.map((word, index) => [word.id, index])), [words]);
  const picked = words.filter((word) => chosen.has(word.id)), drop = () => { setChosen(new Set()); setPause(null); };
  const hits = useMemo(() => find(words, query), [words, query]), found = hits.length ? hits[match % hits.length] : null;
  const act = (name, values, keeps) => { engine.call(name, { ids: picked.map((word) => word.id), ...values }); if (!keeps) drop(); };

  useEffect(() => { drop(); setEdit(null); setSwap(null); }, [text?.source]);
  useEffect(() => { engine.call('followText'); }, []);
  useEffect(() => { if (found) sight(box.current, found); }, [found]);
  useFollower(box, text, film);

  // Hands: a click uses the tool; dragging, or holding with a finger, chooses words.
  latest.current = { tool, words, places, owners, sentences, chosen, open };
  function open(id) {
    const index = owners[places.get(id)], shown = sentences[index]?.words.filter(isShown) ?? [];
    if (!shown.length) return;
    drop();
    setSwap(null);
    setEdit({ ids: shown.map((word) => word.id), text: shown.map((word) => word.t).join(' '), old: shown.map((word) => word.t), word: Math.max(0, shown.findIndex((word) => word.id === id)), index });
    sight(box.current, shown[0].id);
  }
  useEffect(() => hands(box.current, hand.current, setChosen, () => { setPause(null); setEdit(null); }), [!!words.length]);
  useEffect(() => {
    if (!picked.length && !pause) return;
    const keys = (event) => {
      if (event.target.matches?.('input, textarea, select') || event.ctrlKey || event.altKey) return;
      if (event.key === 'Escape') { event.preventDefault(); drop(); }
      if ((event.key === 'Delete' || event.key === 'Backspace') && picked.length) { event.preventDefault(); if (text.isNarration) act('hideWords', { isHidden: true }); else act('cutWords', { isCut: true }); }
    };
    window.addEventListener('keydown', keys, true);
    return () => window.removeEventListener('keydown', keys, true);
  });

  if (!text) return null;
  const save = (value, goesOn) => {
    if (value.trim() !== edit.text.trim()) {
      engine.call('rewriteWords', { ids: edit.ids, text: value });
      const fresh = value.trim().split(/\s+/), changed = fresh.length === edit.old.length ? fresh.map((word, index) => [edit.old[index], word]).filter(([a, b]) => bare(a) !== bare(b)) : [];
      const [old, now] = changed.length === 1 ? changed[0].map(bare) : [], count = old && now ? words.filter((word) => bare(word.t) === old && !edit.ids.includes(word.id)).length : 0;
      setSwap(count ? { old, now, count } : null);
    }
    const next = goesOn && sentences.slice(edit.index + 1).find((sentence) => sentence.words.some(isShown));
    if (next) open(next.words.find(isShown).id); else setEdit(null);
  };
  const doubt = () => { const from = edit ? places.get(edit.ids.at(-1)) + 1 : 0, next = words.slice(from).find((word) => word.doubt) ?? words.find((word) => word.doubt); if (next) open(next.id); };

  if (!words.length) return <section class="words" aria-label="Tekst filmu"><div class="nothing"><b>Tu pojawi się wszystko, co słychać w filmie</b><p class="quiet">Słowa poprawisz, ukryjesz w napisach albo wytniesz razem z obrazem i dźwiękiem.</p><SpeechButton /></div></section>;
  return <section class="words" aria-label="Tekst filmu">
    <div class="row-tools">
      {edit ? <SentenceEditor key={edit.ids[0]} edit={edit} onSave={save} onListen={() => engine.call('listenToWords', { ids: edit.ids })} onDoubt={text.doubts > 0 ? doubt : null} />
        : pause ? <><span>{pause.isCut ? 'Wycięta pauza' : 'Przywrócona pauza'}, {length(pause.end - pause.start)}</span><Button icon="sound" onClick={() => engine.call('spokenPause', { ...pause, act: 'listen' })}>Posłuchaj</Button>
          <Button onClick={() => { engine.call('spokenPause', { ...pause, act: pause.isCut ? 'restore' : 'cut' }); drop(); }}>{pause.isCut ? 'Przywróć' : 'Wytnij'}</Button><Close onClick={drop} /></>
          : picked.length ? <Chosen {...{ picked, act, drop, open, isNarration: text.isNarration }} />
            : query !== null ? <><label class="search"><Icon name="search" size={16} /><input autofocus value={query} placeholder="Szukaj w tekście" aria-label="Szukaj w tekście" onInput={(event) => { setQuery(event.currentTarget.value); setMatch(0); }} onKeyDown={(event) => { if (event.key === 'Enter') setMatch(match + (event.shiftKey ? hits.length - 1 : 1)); if (event.key === 'Escape') { event.stopPropagation(); setQuery(null); } }} /></label>
              {query && <small>{hits.length ? match % hits.length + 1 : 0} z {hits.length}</small>}<Button disabled={!hits.length} onClick={() => setMatch(match + hits.length - 1)}>Poprzedni</Button><Button disabled={!hits.length} onClick={() => setMatch(match + 1)}>Następny</Button><Close onClick={() => setQuery(null)} /></>
              : <>
                {!text.isNarration && <Segments value={tool} options={TOOLS} onChange={setTool} />}
                {text.sources.length > 1 && <select aria-label="Czyj tekst" value={text.source} onChange={(event) => engine.call('textSource', { id: event.currentTarget.value })}>{text.sources.map(({ id, name }) => <option value={id} key={id}>{name}</option>)}</select>}
                <button type="button" class="small" aria-label="Szukaj w tekście" title="Szukaj w tekście" onClick={() => setQuery('')}><Icon name="search" size={18} /></button>
                {swap && <Button class="swap" onClick={() => { engine.call('replaceEverywhere', { old: swap.old, new: swap.now }); setSwap(null); }}>Popraw też „{swap.old}” w innych miejscach ({swap.count})</Button>}
                <span class="gap" />
                {text.doubts > 0 && <Button title="Słowa, których Kadr nie był pewny" onClick={doubt}>Niepewne: {text.doubts}</Button>}
                {!text.isNarration && <><Holder name="Pauzy" onOpen={() => engine.call('findPauses')}>{(close) => <Pauses speech={speech} close={close} />}</Holder><Holder name="Oczyść">{(close) => <Fillers speech={speech} close={close} />}</Holder></>}
                <Holder name="Napisy">{(close) => <><Button onClick={() => { close(); engine.call('transcribe'); }}>Napisy z mowy</Button><Button onClick={() => { close(); actions.addWords(); }}>Plik SRT lub VTT</Button></>}</Holder>
              </>}
    </div>
    <div class="text" ref={box}>
      {sentences.map((sentence, index) => <Sentence key={sentence.words[0].id} mark={mark(sentence)} {...{ sentence, isNarration: text.isNarration, setPause }} found={sentence.words.some((word) => word.id === found) ? found : null} isEdited={edit?.index === index}
        chosen={chosen.size && sentence.words.some((word) => chosen.has(word.id)) ? chosen : null} pause={sentence.pauses ? pause?.start : null}
        choose={() => { setPause(null); setEdit(null); setChosen(new Set(sentence.words.map((word) => word.id))); }} before={() => words.slice(0, places.get(sentence.words[0].id)).map((word) => word.id)} />)}
    </div>
  </section>;
}

/** What the hands need to know now; they are only attached once. */
const latest = { current: null };

const marks = new WeakMap();
const mark = (sentence) => { if (!marks.has(sentence)) marks.set(sentence, JSON.stringify(sentence)); return marks.get(sentence); };

/** The first words of every place where the text is said */
function find(words, query) {
  const wanted = plain(query ?? '').split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  if (!wanted.length) return [];
  const all = words.map((word) => plain(word.t).replace(/[^\p{L}\p{N}]/gu, ''));
  return words.filter((word, index) => wanted.every((part, step) => step === wanted.length - 1 ? all[index + step]?.startsWith(part) : all[index + step] === part)).map((word) => word.id);
}
const wordAt = (box, id) => box?.querySelector(`[data-word="${id}"]`);
const sight = (box, id) => wordAt(box, id)?.scrollIntoView({ block: 'nearest', behavior: 'smooth' });

function hands(box, hand, choose, begin) {
  if (!box) return;
  const at = (event) => document.elementFromPoint(event.clientX, event.clientY)?.closest('[data-word]')?.dataset.word;
  const reach = (id) => { const { places, words } = latest.current, [a, b] = [places.get(hand.from), places.get(id)].sort((x, y) => x - y); if (a !== undefined && b !== undefined) choose(new Set(words.slice(a, b + 1).map((word) => word.id))); };
  const start = () => { hand.isChoosing = true; begin(); };
  const down = (event) => {
    const id = event.target.closest?.('[data-word]')?.dataset.word;
    if (event.button || !id) return;
    if (event.shiftKey && latest.current.chosen.size) { hand.from = [...latest.current.chosen][0]; reach(id); hand.from = null; return; }
    Object.assign(hand, { from: id, isChoosing: false, x: event.clientX, y: event.clientY });
    if (event.pointerType === 'touch') hand.timer = setTimeout(() => { start(); reach(id); }, HOLD);
  };
  const move = (event) => {
    if (!hand.from) return;
    if (!hand.isChoosing) {
      if (event.pointerType === 'touch') { if (Math.hypot(event.clientX - hand.x, event.clientY - hand.y) > 10) { clearTimeout(hand.timer); hand.from = null; } return; }
      const id = at(event);
      if (!id || id === hand.from) return;
      start();
    }
    const id = at(event);
    if (id) reach(id);
  };
  const up = () => {
    clearTimeout(hand.timer);
    const { from: id, isChoosing } = hand;
    hand.from = null;
    if (!id || isChoosing) return;
    const { tool, words, places, open } = latest.current, word = words[places.get(id)];
    if (!word) return;
    if (latest.current.chosen.size) { choose(new Set()); return; }
    if (tool === 'seek' || tool === 'fix' && !isShown(word)) engine.call('seekWord', { id });
    else if (tool === 'cut') engine.call('cutWords', { ids: [id], isCut: !word.cut });
    else { engine.call('seekWord', { id }); open(id); }
  };
  const cancel = () => { clearTimeout(hand.timer); hand.from = null; };
  // A finger that chooses must not scroll.
  const touch = (event) => { if (hand.isChoosing && hand.from) event.preventDefault(); };
  const menu = (event) => { if (hand.from) event.preventDefault(); };
  box.addEventListener('pointerdown', down);
  box.addEventListener('contextmenu', menu);
  box.addEventListener('touchmove', touch, { passive: false });
  window.addEventListener('pointermove', move);
  window.addEventListener('pointerup', up);
  window.addEventListener('pointercancel', cancel);
  return () => {
    box.removeEventListener('pointerdown', down);
    box.removeEventListener('contextmenu', menu);
    box.removeEventListener('touchmove', touch);
    window.removeEventListener('pointermove', move);
    window.removeEventListener('pointerup', up);
    window.removeEventListener('pointercancel', cancel);
  };
}

/** The word that is heard now is marked, without drawing the text again. */
function useFollower(box, text, film) {
  const facts = useRef();
  facts.current = { text, film, all: useMemo(() => text?.sentences.flatMap((sentence) => sentence.words) ?? [], [text]) };
  useEffect(() => {
    let frame, last = null, seen = null;
    const loop = () => {
      frame = requestAnimationFrame(loop);
      const { text, film, all } = facts.current, { time } = engine;
      let moment = null;
      if (text?.isNarration) { const clip = film.audioClips.find((one) => one.id === text.source); if (clip && time >= clip.start) moment = time - clip.start + clip.sourceStart; } else {
        const shot = engine.state.timeline?.segments.find((one) => time >= one.start && time < one.end);
        if (shot && shot.media === text?.source) moment = shot.sourceStart + (time - shot.start) * (shot.sourceEnd - shot.sourceStart) / Math.max(1e-6, shot.end - shot.start);
      }
      const word = moment === null ? null : all[upTo(all, moment + 0.02)], id = word && moment < word.e ? word.id : null;
      if (id === last && (!id || seen?.isConnected)) return;
      seen?.classList.remove('now');
      last = id;
      seen = id ? wordAt(box.current, id) : null;
      seen?.classList.add('now');
      if (seen && engine.state.player.isPlaying) seen.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    };
    loop();
    return () => cancelAnimationFrame(frame);
  }, []);
}
/** Place of the last word that has begun by then */
function upTo(words, time) { let low = 0, high = words.length; while (low < high) { const middle = low + high >> 1; if (words[middle].s <= time) low = middle + 1; else high = middle; } return low - 1; }

const reelFrom = async (ids) => { await engine.call('reelFrom', { ids }); engine.call('page', { page: 'reel' }); };

const Close = ({ onClick }) => <button type="button" class="small" aria-label="Zamknij" onClick={onClick}><Icon name="close" size={18} /></button>;

function Chosen({ picked, act, drop, open, isNarration }) {
  const isCut = picked.every((word) => word.cut), isHidden = picked.every((word) => word.hidden), isStrong = picked.every((word) => word.strong), [only] = picked;
  const nudge = (start, end) => engine.call('nudgeWord', { id: only.id, start, end });
  return <>
    <span class={picked.length === 1 ? 'one' : undefined}>Wybrane słowa: {picked.length}</span>
    {!isNarration && <Button class="light" onClick={() => act('cutWords', { isCut: !isCut })}>{isCut ? 'Przywróć' : 'Wytnij z filmu'}</Button>}
    {!isCut && <><Button onClick={() => act('hideWords', { isHidden: !isHidden })}>{isHidden ? 'Pokaż w napisach' : 'Ukryj w napisach'}</Button><Button aria-pressed={isStrong} onClick={() => act('emphasize', { isOn: !isStrong })}>{isStrong ? 'Nie wyróżniaj' : 'Wyróżnij'}</Button></>}
    <Button icon="sound" onClick={() => act('listenToWords', {}, true)}>Posłuchaj</Button>
    {picked.length === 1 && isShown(only) && <Button onClick={() => open(only.id)}>Popraw</Button>}
    {picked.length > 1 && !isNarration && !isCut && <Button title="Rolka z wybranych słów" onClick={() => { reelFrom(picked.map((word) => word.id)); drop(); }}>Rolka</Button>}
    {picked.length === 1 && !isNarration && <Holder name="Granice słowa">{() => <><Button onClick={() => nudge(-0.05, 0)}>Zacznij 0,05 s wcześniej</Button><Button onClick={() => nudge(0.05, 0)}>Zacznij 0,05 s później</Button><Button onClick={() => nudge(0, -0.05)}>Skończ 0,05 s wcześniej</Button><Button onClick={() => nudge(0, 0.05)}>Skończ 0,05 s później</Button></>}</Holder>}
    <Close onClick={drop} />
  </>;
}

function SentenceEditor({ edit, onSave, onListen, onDoubt }) {
  const field = useRef(), [text, setText] = useState(edit.text);
  useEffect(() => {
    const from = edit.old.slice(0, edit.word).join(' ').length + (edit.word ? 1 : 0);
    field.current.focus();
    field.current.setSelectionRange(from, from + edit.old[edit.word].length);
  }, []);
  return <>
    <input type="text" class="sentence" ref={field} value={text} aria-label="Popraw zdanie" onInput={(event) => setText(event.currentTarget.value)} onKeyDown={(event) => { if (event.key === 'Enter') onSave(text, true); if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); onSave(edit.text); } }} />
    <Button icon="sound" onClick={onListen}>Posłuchaj</Button>{onDoubt && <Button onClick={() => { onSave(text); onDoubt(); }}>Następne niepewne</Button>}<Button class="light" onClick={() => onSave(text)}>Gotowe</Button>
  </>;
}

/** A button with a small panel above it */
function Holder({ name, children, onOpen }) {
  const [isOpen, setOpen] = useState(false), close = () => setOpen(false);
  return <div class="holder"><Button aria-expanded={isOpen} onClick={() => { if (!isOpen) onOpen?.(); setOpen(!isOpen); }}>{name}</Button>{isOpen && <><div class="away" onPointerDown={close} /><div class="menu above">{children(close)}</div></>}</div>;
}

function Pauses({ speech, close }) {
  const { found } = speech;
  return <div class="fields panel">
    <Slider label="Pauzy od" min={0.2} max={1.5} step={0.05} rest={0.35} show={length} value={speech.threshold} onChange={(value) => engine.call('pauseLimit', { threshold: value })} />
    <Segments value={speech.tempo} options={[{ id: 'dynamic', name: 'Dynamicznie' }, { id: 'natural', name: 'Naturalnie' }]} onChange={(tempo) => engine.call('pauseLimit', { tempo })} />
    <p class="quiet" aria-live="polite">{!found ? 'Szukam pauz…' : found.count ? `Pauzy do wycięcia: ${found.count}, razem ${found.seconds.toFixed(1).replace('.', ',')} s` : 'Nie ma tak długich pauz.'}</p>
    <div class="pair"><Button class="light" disabled={!found?.count} onClick={() => { engine.call('applyPauses'); close(); }}>Wytnij pauzy</Button><Button disabled={!speech.hasPauses} onClick={() => { engine.call('restorePauses'); close(); }}>Przywróć wszystkie</Button></div>
  </div>;
}

function Fillers({ speech, close }) {
  return <div class="fields panel">
    <Button class="light" disabled={!speech.fillers} onClick={() => { engine.call('cutFillers'); close(); }}>Wytnij wypełniacze ({speech.fillers})</Button>
    <p class="quiet">Zawsze: yyy, eee, mmm, yhm, jeśli są w tekście. Wycinaj też słowa:</p>
    {speech.phrases.map(({ text, isOn }) => <Toggle key={text} label={text} value={isOn} onChange={(isOn) => engine.call('fillerWord', { text, isOn })} />)}
    <Button onClick={() => { close(); engine.open('takes'); }}>Zdania powiedziane dwa razy…</Button>
  </div>;
}

/** One line of the text. A film of an hour has many hundreds of them, so only a changed one is drawn again. */
class Sentence extends Component {
  shouldComponentUpdate(next, { isOpen }) { return isOpen !== this.state.isOpen || ['mark', 'found', 'chosen', 'pause', 'isEdited', 'isNarration'].some((name) => next[name] !== this.props[name]); }

  render({ sentence: { words, pauses }, isNarration, found, chosen, pause, setPause, isEdited, choose, before }, { isOpen }) {
    const ids = words.map((word) => word.id), isCut = words.every((word) => word.cut), isHidden = words.every((word) => word.hidden), close = () => this.setState({ isOpen: false });
    const item = (name, work) => <Button onClick={() => { close(); work(); }}>{name}</Button>;
    return <div class={'sentence-row' + (isEdited ? ' edited' : '')}>
      <div class="holder"><button type="button" class="moment" aria-expanded={!!isOpen} aria-label={`Zdanie od ${minutes(words[0].s)}: co z nim zrobić`} title="Co zrobić z tym zdaniem" onClick={() => this.setState({ isOpen: !isOpen })}>{minutes(words[0].s)}<Icon name="down" size={12} /></button>
        {isOpen && <><div class="away" onPointerDown={close} /><div class="menu beside">
          {item('Wybierz całe zdanie', choose)}{item('Posłuchaj', () => engine.call('listenToWords', { ids }))}
          {!isNarration && item(isCut ? 'Przywróć zdanie' : 'Wytnij zdanie z filmu', () => engine.call('cutWords', { ids, isCut: !isCut }))}{!isNarration && item('Wytnij wszystko przed nim', () => engine.call('cutWords', { ids: before(), isCut: true }))}
          {item(isHidden ? 'Pokaż zdanie w napisach' : 'Ukryj zdanie w napisach', () => engine.call('hideWords', { ids, isHidden: !isHidden }))}
          {!isNarration && item('Rozdział od tego zdania', () => engine.call('chapterFrom', { ids }))}{!isNarration && item('Daj też na początek filmu', () => engine.call('putFirst', { ids }))}
          {!isNarration && !isCut && item('Rolka z tego zdania', () => reelFrom(ids))}{!isNarration && !isCut && item('Pokaż nakładkę na tym zdaniu', () => engine.open('cover', { ids }))}
        </div></>}</div>
      <p>{words.map((word, index) => <>{pauses?.[index]?.map((one) => <button type="button" class={'gone' + (one.isCut ? '' : ' back') + (one.start === pause ? ' chosen' : '')} title={`${one.isCut ? 'Wycięta' : 'Przywrócona'} pauza, ${clock(one.start)}`} onClick={() => setPause(one)}>{length(one.end - one.start)}</button>)}
        <span data-word={word.id} class={['cut', 'hidden', 'strong', 'doubt', 'out'].filter((name) => word[name]).concat(chosen?.has(word.id) ? 'chosen' : [], word.id === found ? 'found' : []).join(' ')}>{word.t}</span>{' '}</>)}</p>
    </div>;
  }
}
