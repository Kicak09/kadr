// The line a pen draws, the same as in the film: see InkCurve.swift
const BREADTH = { pen: 1, fineliner: 0.62, highlighter: 4.6 }, WIDTHS = [0.0042, 0.0075, 0.0135];

/** How thick the ink runs now. Pressure counts with a pen, speed with a finger or a mouse. */
export function widthOf({ pen, thickness }, force, step, seconds, isFirst) {
  if (pen !== 'pen') return 1;
  const wanted = force !== null ? 0.55 + 1.05 * Math.sqrt(force) : isFirst ? 1 : 1.2 - 0.5 * Math.min(1, step / Math.max(seconds, 0.004) / 2.2);
  return thickness + (wanted - thickness) * (isFirst ? 1 : 0.35);
}

export const calmed = (points) => points.length < 3 ? points : points.map((point, index) => {
  const before = points[index - 1], after = points[index + 1];
  return before && after ? [(before[0] + point[0] * 2 + after[0]) / 4, (before[1] + point[1] * 2 + after[1]) / 4, point[2]] : point;
});

function samples(points, radius, isPen) {
  const [first] = points, result = [[first[0], first[1], radius * first[2]]], step = Math.min(Math.max(radius * 0.6, 1.2), 8);
  for (let index = 0; index + 1 < points.length; index++) {
    const b = points[index], c = points[index + 1], a = points[Math.max(0, index - 1)], d = points[Math.min(points.length - 1, index + 2)];
    const knot = (p, q) => Math.sqrt(Math.hypot(q[0] - p[0], q[1] - p[1])), ab = knot(a, b), bc = Math.max(knot(b, c), 1e-6), cd = knot(c, d), count = Math.max(1, Math.ceil(Math.hypot(c[0] - b[0], c[1] - b[1]) / step));
    const tangent = (side) => [ab < 1e-6 ? c[side] - b[side] : (b[side] - a[side]) / ab * bc - (c[side] - a[side]) / (ab + bc) * bc + (c[side] - b[side]),
      cd < 1e-6 ? c[side] - b[side] : (c[side] - b[side]) - (d[side] - b[side]) / (bc + cd) * bc + (d[side] - c[side]) / cd * bc];
    const tx = tangent(0), ty = tangent(1);
    for (let number = 1; number <= count; number++) {
      const t = number / count, t2 = t * t, t3 = t2 * t, h0 = 2 * t3 - 3 * t2 + 1, h1 = t3 - 2 * t2 + t, h2 = 3 * t2 - 2 * t3, h3 = t3 - t2;
      result.push([b[0] * h0 + tx[0] * h1 + c[0] * h2 + tx[1] * h3, b[1] * h0 + ty[0] * h1 + c[1] * h2 + ty[1] * h3, radius * (b[2] + (c[2] - b[2]) * t)]);
    }
  }
  if (!isPen) return result;
  // Ink runs thin where the pen comes and goes.
  const ways = [0];
  for (let index = 1; index < result.length; index++) ways.push(ways[index - 1] + Math.hypot(result[index][0] - result[index - 1][0], result[index][1] - result[index - 1][1]));
  const whole = ways.at(-1), reach = Math.min(radius * 5, whole * 0.35), thinnest = 1 - 0.6 * Math.min(1, whole / (radius * 10));
  if (reach > 0.01) result.forEach((sample, index) => { const share = Math.min(1, Math.min(ways[index], whole - ways[index]) / reach); sample[2] *= thinnest + (1 - thinnest) * share * (2 - share); });
  return result;
}

/** One stroke on a canvas; points in shares of the picture, color as #rrggbb */
export function stroke(context, { pen, color, width, points }, wide, high) {
  if (!points.length) return;
  const share = Number.isInteger(width) ? WIDTHS[width] : width, line = samples(points.map(([x, y, thickness]) => [x * wide, y * high, thickness]), share * BREADTH[pen] * Math.min(wide, high) / 2, pen === 'pen');
  context.beginPath();
  line.forEach(([x, y, radius], index) => {
    context.moveTo(x + radius, y);
    context.arc(x, y, radius, 0, Math.PI * 2);
    if (!index) return;
    const [fx, fy, from] = line[index - 1], length = Math.hypot(x - fx, y - fy);
    if (length < 0.001) return;
    const nx = -(y - fy) / length, ny = (x - fx) / length;
    context.moveTo(fx - nx * from, fy - ny * from);
    context.lineTo(x - nx * radius, y - ny * radius); context.lineTo(x + nx * radius, y + ny * radius); context.lineTo(fx + nx * from, fy + ny * from);
    context.closePath();
  });
  context.globalAlpha = pen === 'highlighter' ? 0.38 : 1;
  context.fillStyle = color;
  context.fill('nonzero');
  context.globalAlpha = 1;
}
