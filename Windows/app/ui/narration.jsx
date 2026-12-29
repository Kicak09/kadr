// While the voice is being recorded: the time, the text to read, and one button
import { useEffect, useRef, useState } from 'preact/hooks';
import { engine, useKadr } from './engine.js';
import { Button, minutes } from './parts.jsx';

/** Lines that can be read in one breath, see Prompter.swift */
export function linesOf(script, most = 11) {
  const lines = [];
  for (const paragraph of script.split(/\r?\n/)) {
    let line = [];
    for (const word of paragraph.split(' ').filter(Boolean)) {
      line.push(word);
      if (/[.?!…]$/.test(word) || (line.length >= 6 && /[,;:–—]$/.test(word)) || line.length >= most) { lines.push(line.join(' ')); line = []; }
    }
    if (line.length) lines.push(line.join(' '));
  }
  return lines;
}
export function lineAt(time, lines, pace) {
  let passed = 0;
  for (const [index, line] of lines.entries()) { passed += line.split(' ').length / pace * 60 + (/[.?!…]$/.test(line) ? 0.35 : 0); if (time < passed) return index; }
  return Math.max(0, lines.length - 1);
}

export function Recording() {
  const { ui, film, player } = useKadr('ui', 'film', 'player'), [time, setTime] = useState(0), [pace, setPace] = useState(Number(localStorage.getItem('pace')) || 130), button = useRef();
  useEffect(() => { const timer = setInterval(() => setTime(Math.max(0, engine.time - (engine.state.ui.recording ?? 0))), 100); button.current?.querySelector(".light")?.focus(); return () => clearInterval(timer); }, []);
  const lines = linesOf(film.script ?? ''), now = lineAt(time, lines, pace), change = (step) => { const next = Math.min(220, Math.max(70, pace + step)); setPace(next); localStorage.setItem('pace', next); };
  return <section class="recording" aria-label="Nagrywanie lektora" ref={button}>
    <div class="read" aria-live="off">{lines.length ? lines.slice(Math.max(0, now - 1), Math.max(0, now - 1) + 4).map((line, index) => <p key={line + index} class={index + Math.max(0, now - 1) === now ? 'now' : ''}>{line}</p>) : <p class="quiet">Mów, film gra bez dźwięku. Tekst do czytania wpiszesz obok przycisku nagrywania, na stronie Dźwięk.</p>}</div>
    <div class="command"><b class={'live' + (player.isRecording ? ' on' : '')}><i />{player.isRecording ? `Nagrywam ${minutes(time)}` : 'Otwieram mikrofon…'}</b><Button class="light" onClick={() => engine.call('record')}>Zakończ nagranie</Button>
      {lines.length > 0 && <><Button aria-label="Tekst wolniej" title="Wolniej" onClick={() => change(-10)}>−</Button><span>{pace} słów/min</span><Button aria-label="Tekst szybciej" title="Szybciej" onClick={() => change(10)}>+</Button></>}</div>
  </section>;
}
