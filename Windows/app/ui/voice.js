// The microphone: open only while somebody records, and heard by nobody but this film
let work = Promise.resolve(), open = null;

/** @param order open | close */
export const microphone = (engine, order) => { const result = work.then(() => order === 'open' ? begin(engine) : end()); work = result.catch(() => {}); return result; };

async function begin(engine) {
  await end();
  const now = { from: null };
  await window.kadr.record?.(true);
  try {
    const { sound } = engine;
    now.stream = await navigator.mediaDevices.getUserMedia({ video: false, audio: { channelCount: 1, echoCancellation: false, noiseSuppression: false, autoGainControl: false } });
    if (!sound.hasListener) { await sound.audioWorklet.addModule('/listener.js'); sound.hasListener = true; }
    await sound.resume();
    const [track] = now.stream.getAudioTracks();
    now.late = track.getSettings().latency ?? 0;
    track.onended = () => engine.call('microphoneLost');
    now.source = sound.createMediaStreamSource(now.stream);
    now.ear = new AudioWorkletNode(sound, 'listener', { numberOfOutputs: 0, channelCount: 1, channelCountMode: 'explicit' });
    now.ear.port.onmessage = ({ data }) => { if (data === 'end') now.isDone?.(); else hear(engine, now, data); };
    now.source.connect(now.ear);
    open = now;
  } catch (error) {
    now.stream?.getTracks().forEach((track) => track.stop());
    await window.kadr.record?.(false);
    throw error;
  }
}

/** The recording begins where the first picture was seen: what was said before it belongs to nothing. */
function hear(engine, now, { time, samples }) {
  const { sound } = engine;
  if (now.from === null) { if (!engine.isRecording || engine.turn === null || engine.base === null) return; now.from = engine.base + (sound.outputLatency || sound.baseLatency || 0) + now.late; }
  const skipped = Math.max(0, Math.round((now.from - time) * sound.sampleRate));
  if (skipped >= samples.length) return;
  const piece = Int16Array.from(samples.subarray(skipped), (value) => Math.round(Math.min(1, Math.max(-1, value)) * 32_767));
  engine.wish('voice', { samples: piece.buffer }, [piece.buffer]);
}

async function end() {
  if (!open) return;
  const now = open;
  open = null;
  // The last words are still on their way.
  await new Promise((resolve) => { now.isDone = resolve; now.ear.port.postMessage('end'); setTimeout(resolve, 300); });
  now.source.disconnect();
  now.stream.getTracks().forEach((track) => { track.onended = null; track.stop(); });
  await window.kadr.record?.(false);
}
