// Runs in the page of a test: a small film with four coloured fields, a moving square and a tone.
import { AudioSample, AudioSampleSource, BufferTarget, Mp4OutputFormat, Output, VideoSample, VideoSampleSource } from 'mediabunny';

globalThis.makeFilm = async ({ width = 1280, height = 720, seconds = 3, rate = 30, colors = ['#c03030', '#30a040', '#3050c0', '#c0b040'], voice } = {}) => {
  // A voice instead of the tone: a sound file as base64
  const spoken = voice && await new OfflineAudioContext(1, 1, 48_000).decodeAudioData(Uint8Array.from(atob(voice), (letter) => letter.charCodeAt(0)).buffer);
  if (spoken) seconds = Math.ceil(spoken.duration);
  const output = new Output({ format: new Mp4OutputFormat(), target: new BufferTarget() }), canvas = new OffscreenCanvas(width, height), context = canvas.getContext('2d');
  const video = new VideoSampleSource({ codec: 'avc', bitrate: 4e6 }), audio = new AudioSampleSource({ codec: 'opus', bitrate: 96e3 });
  output.addVideoTrack(video, { frameRate: rate });
  output.addAudioTrack(audio);
  await output.start();
  for (let index = 0; index < seconds * rate; index++) {
    colors.forEach((color, place) => { context.fillStyle = color; context.fillRect(place % 2 * width / 2, Math.floor(place / 2) * height / 2, width / 2, height / 2); });
    context.fillStyle = '#fff';
    context.fillRect(width / 2 - 20, index / (seconds * rate) * (height - 40), 40, 40);
    const sample = new VideoSample(canvas, { timestamp: index / rate, duration: 1 / rate });
    await video.add(sample);
    sample.close();
  }
  const data = Float32Array.from({ length: 48_000 * seconds }, (_, index) => spoken ? spoken.getChannelData(0)[index] ?? 0 : Math.sin(index * 440 * 2 * Math.PI / 48_000) * 0.3), sound = new AudioSample({ data, format: 'f32', numberOfChannels: 1, sampleRate: 48_000, timestamp: 0 });
  await audio.add(sound);
  sound.close();
  await output.finalize();
  let text = '';
  const bytes = new Uint8Array(output.target.buffer);
  for (let at = 0; at < bytes.length; at += 0x8000) text += String.fromCharCode(...bytes.subarray(at, at + 0x8000));
  return btoa(text);
};
