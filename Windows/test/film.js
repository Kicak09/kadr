// Runs in the page of a test: a small film with four coloured fields, a moving square and a tone.
import { ALL_FORMATS, AudioBufferSink, AudioSample, AudioSampleSource, BlobSource, BufferTarget, EncodedPacketSink, Input, Mp4OutputFormat, Output, VideoSample, VideoSampleSource } from 'mediabunny';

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

/**
 * A film to look at with the models: a person on a photo that drifts to the side, a striped tin that wanders over a wall of shapes, a hand that shakes.
 * @param picture the photo as base64
 */
globalThis.makeScene = async ({ picture, width = 1280, height = 720, seconds = 4, rate = 30, shakes = 0, hasPerson = true, hasTin = true, leaves = Infinity } = {}) => {
  const photo = picture && await createImageBitmap(new Blob([Uint8Array.from(atob(picture), (letter) => letter.charCodeAt(0))]));
  const output = new Output({ format: new Mp4OutputFormat(), target: new BufferTarget() }), canvas = new OffscreenCanvas(width, height), context = canvas.getContext('2d'), video = new VideoSampleSource({ codec: 'avc', bitrate: 6e6 });
  output.addVideoTrack(video, { frameRate: rate });
  await output.start();
  let seed = 7;
  const chance = () => (seed = seed * 16807 % 2147483647) / 2147483647, shapes = Array.from({ length: 160 }, () => [chance() * 1.3 - 0.15, chance() * 1.3 - 0.15, 0.02 + chance() * 0.09, 0.02 + chance() * 0.09, 25 + chance() * 60, chance() * 0.3]);
  const places = [];
  for (let index = 0; index < seconds * rate; index++) {
    const time = index / rate, shift = [shakes * height * (Math.sin(time * 19) + 0.6 * Math.sin(time * 31 + 1)), shakes * height * (Math.cos(time * 23) + 0.5 * Math.sin(time * 37))];
    context.setTransform(1, 0, 0, 1, ...shift);
    context.fillStyle = '#5d6d72';
    context.fillRect(-width, -height, 3 * width, 3 * height);
    for (const [x, y, w, h, light, warm] of shapes) { context.fillStyle = `hsl(${30 + warm * 500} 22% ${light}%)`; context.fillRect(x * width, y * height, w * width, h * width); }
    if (hasPerson) context.drawImage(photo, width * (0.05 + 0.1 * time / seconds), height * 0.04, height * 0.96, height * 0.96);
    // The tin goes to the right, up and down, and becomes a little bigger.
    const x = (0.66 + 0.12 * Math.sin(time * 1.6)) * width + (time > leaves ? (time - leaves) * width : 0), y = (0.45 + 0.2 * Math.sin(time * 1.1)) * height, size = height * 0.16 * (1 + 0.12 * time / seconds);
    if (hasTin) {
      ['#b5452f', '#e8dfc8', '#2f4f6b', '#d9a441'].forEach((color, band) => { context.fillStyle = color; context.fillRect(x - size / 2, y - size / 2 + band * size / 4, size, size / 4 + 1); });
      context.fillStyle = '#1d1d1d';
      context.beginPath(); context.arc(x, y, size * 0.2, 0, 7); context.fill();
    }
    places.push([(x + shift[0]) / width, (y + shift[1]) / height, size / width, size / height]);
    const sample = new VideoSample(canvas, { timestamp: time, duration: 1 / rate });
    await video.add(sample);
    sample.close();
  }
  await output.finalize();
  let text = '';
  const bytes = new Uint8Array(output.target.buffer);
  for (let at = 0; at < bytes.length; at += 0x8000) text += String.fromCharCode(...bytes.subarray(at, at + 0x8000));
  return { film: btoa(text), places };
};

/** What lies in a film: every packet of its picture with its time and a sum over its bytes, and how loud it is */
globalThis.packetsOf = async (data) => {
  const input = new Input({ formats: ALL_FORMATS, source: new BlobSource(new Blob([Uint8Array.from(atob(data), (letter) => letter.charCodeAt(0))])) }), track = await input.getPrimaryVideoTrack(), audio = await input.getPrimaryAudioTrack(), video = [];
  for await (const packet of new EncodedPacketSink(track).packets()) video.push([packet.type, Math.round(packet.timestamp * 1000), packet.data.length, packet.data.reduce((sum, byte) => (sum * 31 + byte) | 0, 7)].join(' '));
  let level = 0;
  for await (const { buffer } of new AudioBufferSink(audio).buffers()) for (const value of buffer.getChannelData(0)) level = Math.max(level, Math.abs(value));
  return { video, codec: await track.getCodec(), soundEnd: await audio.computeDuration(), level };
};
