// A process of its own for heavy work: the window stays quick, and the memory comes back when the process ends.
const REST = 60_000;

export class Helper {
  /** @param fork () → { post(message), onMessage(work), onExit(work), kill() }   @param sorry what people read when the process has ended */
  constructor({ fork, sorry }) { Object.assign(this, { fork, sorry, child: null }); }

  ask(message) {
    clearTimeout(this.clock);
    const child = this.child ??= this.wake();
    return new Promise((resolve, reject) => {
      const number = ++child.number;
      child.waiting.set(number, { resolve, reject });
      child.post({ ...message, number });
    }).finally(() => { if (!child.waiting.size && this.child === child) { clearTimeout(this.clock); this.clock = setTimeout(() => this.rest(), REST); this.clock.unref?.(); } });
  }
  wake() {
    const child = Object.assign(this.fork(), { waiting: new Map(), number: 0 });
    child.onExit(() => {
      if (this.child === child) this.child = null;
      for (const { reject } of child.waiting.values()) reject(new Error(this.sorry));
      child.waiting.clear();
    });
    child.onMessage(({ number, result, error }) => {
      const { resolve, reject } = child.waiting.get(number) ?? {};
      child.waiting.delete(number);
      if (error) reject?.(new Error(error)); else resolve?.(result);
    });
    return child;
  }
  rest() { clearTimeout(this.clock); const { child } = this; this.child = null; child?.kill(); }
}

/** Takes the traffic, the fan and the room away from a voice, see cleaner.js. */
export class Voices {
  constructor(fork) { this.helper = new Helper({ fork, sorry: 'Izolacja głosu przestała działać. Zamknij inne programy i spróbuj ponownie.' }); this.turn = 0; }
  async answer(url, request) {
    if (request.method !== 'POST') return null;
    const { helper } = this, turn = Number(url.searchParams.get('turn'));
    switch (url.pathname.slice('/voice/'.length)) {
      case 'begin': { const mine = ++this.turn; await helper.ask({ kind: 'begin', turn: mine }); return { turn: mine }; }
      case 'clean': return helper.ask({ kind: 'clean', turn, samples: new Uint8Array(await request.arrayBuffer()), isLast: url.searchParams.has('last') });
      case 'end': if (helper.child) await helper.ask({ kind: 'end', turn }); return {};
      default: return null;
    }
  }
  rest() { this.helper.rest(); }
}

/** Subtitles in another language, see interpreter.js. */
export class Languages {
  constructor(fork) { this.helper = new Helper({ fork, sorry: 'Tłumaczenie przestało działać. Zamknij inne programy i spróbuj ponownie.' }); }
  async answer(url, request) {
    if (request.method !== 'POST' || url.pathname !== '/languages/translate') return null;
    const { texts, to } = await request.json();
    if (!Array.isArray(texts) || !/^[a-z]{2}$/.test(to)) return null;
    return { texts: await this.helper.ask({ kind: 'translate', texts, to }) };
  }
  rest() { this.helper.rest(); }
}
