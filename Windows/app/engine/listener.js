// Runs beside the sound of the page and passes on what the microphone hears, in pieces of a fiftieth of a second
registerProcessor('listener', class extends AudioWorkletProcessor {
  constructor() {
    super();
    Object.assign(this, { samples: new Float32Array(1024), count: 0, time: 0, isOn: true });
    this.port.onmessage = () => { this.pass(); this.port.postMessage('end'); this.isOn = false; };
  }
  pass() { if (this.count) this.port.postMessage({ time: this.time, samples: this.samples.slice(0, this.count) }); this.count = 0; }
  process([[samples]]) {
    if (!this.isOn) return false;
    const piece = samples ?? new Float32Array(128);
    if (!this.count) this.time = currentTime;
    this.samples.set(piece, this.count);
    this.count += piece.length;
    if (this.count >= this.samples.length) this.pass();
    return true;
  }
});
