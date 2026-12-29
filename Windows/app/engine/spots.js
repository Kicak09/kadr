// Tidies up what a model has seen.

/**
 * Takes small spots away that hang together with nobody: a lamp or a sleeve on a chair. Whoever is there with a good part of the biggest one stays,
 * and so does the soft edge around them.
 */
export function withoutSpots(values, side) {
  const CORE = 0.45, EDGE = 6, marks = new Int32Array(values.length), sizes = [0], stack = [];
  const around = (at, work) => { const x = at % side; if (x > 0) work(at - 1); if (x < side - 1) work(at + 1); if (at >= side) work(at - side); if (at < values.length - side) work(at + side); };
  let most = 0;
  for (let start = 0; start < values.length; start++) {
    if (marks[start] || values[start] < CORE) continue;
    const mark = sizes.length;
    let size = 0;
    marks[start] = mark;
    stack.push(start);
    while (stack.length) { size++; around(stack.pop(), (next) => { if (!marks[next] && values[next] >= CORE) { marks[next] = mark; stack.push(next); } }); }
    sizes.push(size);
    most = Math.max(most, size);
  }
  // From those who stay outwards, a few points far; what is not reached goes.
  const stays = new Uint8Array(values.length);
  let edge = [];
  for (let at = 0; at < values.length; at++) if (marks[at] && sizes[marks[at]] >= most * 0.08) { stays[at] = 1; edge.push(at); }
  for (let step = 0; step < EDGE; step++) {
    const further = [];
    for (const at of edge) around(at, (next) => { if (!stays[next] && !marks[next]) { stays[next] = 1; further.push(next); } });
    edge = further;
  }
  for (let at = 0; at < values.length; at++) if (!stays[at]) values[at] = 0;
  return values;
}
