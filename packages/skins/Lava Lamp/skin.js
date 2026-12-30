const COLS = 26, ROWS = 48, CELL = 132 / 26, W2 = 132 / 2, HH = 238;
const wall = [33.2,34,34.9,35.8,36.8,37.8,38.7,39.7,40.7,41.8,42.8,43.8,44.8,45.8,46.8,47.8,48.8,49.7,50.7,51.6,52.5,53.4,54.3,55.1,55.9,56.7,57.5,58.2,58.9,59.5,60.1,60.7,61.3,61.8,62.2,62.7,63,63.4,63.7,63.9,64.1,64.3,64.4,63.8,63,62.2,61.4,60.6,59.8];
const STEP = HH / ROWS, grid = new Array((COLS + 1) * (ROWS + 1)).fill(0);
const wax = [[0, 0.62, 17, 0.1], [-14, 0.36, 14, 1.4], [13, 0.2, 10.5, 2.2], [20, 0.78, 13, 3.3], [-22, 0.72, 10, 4.1], [4, 0.45, 8.5, 5.2], [-5, 0.09, 8, 0.7]].map(([x, y, r, k], i) => ({ x, y: y * HH, r, k, v: i % 2 ? 6 : -6, heat: i % 2 ? 0.2 : 0.8, band: [0, 1, 3, 5, 8, 11, 14][i] }));
let last = 0, clock = 0, pace = 1, bass = 0, soft = new Array(7).fill(0);
const round = p => p.flatMap(([x, y], i) => { const [u, v] = p[(i + 1) % p.length]; return [[x * 0.75 + u * 0.25, y * 0.75 + v * 0.25], [x * 0.25 + u * 0.75, y * 0.25 + v * 0.75]]; });
const trace = level => {
  const next = new Map(), pos = new Map(), N = COLS + 1;
  const cut = (a, b, xa, ya, xb, yb, id) => { if (!pos.has(id)) { const t = (level - grid[a]) / (grid[b] - grid[a]); pos.set(id, [(xa + (xb - xa) * t) * CELL, (ya + (yb - ya) * t) * STEP]); } return id; };
  for (let r = 0; r < ROWS; r++) for (let c = 0; c < COLS; c++) {
    const a = r * N + c, b = a + 1, d = a + N, e = d + 1;
    const m = (grid[a] > level ? 8 : 0) + (grid[b] > level ? 4 : 0) + (grid[e] > level ? 2 : 0) + (grid[d] > level ? 1 : 0);
    if (m === 0 || m === 15) continue;
    const top = () => cut(a, b, c, r, c + 1, r, a * 2), left = () => cut(a, d, c, r, c, r + 1, a * 2 + 1), bottom = () => cut(d, e, c, r + 1, c + 1, r + 1, d * 2), right = () => cut(b, e, c + 1, r, c + 1, r + 1, b * 2 + 1);
    const go = (p, q) => next.set(p, q);
    if (m === 8) go(left(), top()); else if (m === 4) go(top(), right()); else if (m === 2) go(right(), bottom()); else if (m === 1) go(bottom(), left());
    else if (m === 12) go(left(), right()); else if (m === 6) go(top(), bottom()); else if (m === 3) go(right(), left()); else if (m === 9) go(bottom(), top());
    else if (m === 14) go(left(), bottom()); else if (m === 7) go(top(), left()); else if (m === 11) go(right(), top()); else if (m === 13) go(bottom(), right());
    else if (m === 10) { go(left(), top()); go(right(), bottom()); } else { go(top(), right()); go(bottom(), left()); }
  }
  const loops = [];
  while (next.size) {
    const start = next.keys().next().value, loop = [];
    let at = start;
    while (next.has(at)) { loop.push(pos.get(at)); const to = next.get(at); next.delete(at); at = to; }
    if (loop.length > 3) loops.push(round(round(loop)));
  }
  return loops;
};
draw("canvas.wax", (g, w, h, time) => {
  const step = Math.min(0.06, Math.max(0, time - last)), live = player.status === "playing", levels = player.levels;
  last = time;
  pace += ((live ? 1 : 0.14) - pace) * 0.05;
  bass += ((live ? player.bass : 0) - bass) * 0.2;
  clock += step * pace;
  wax.forEach((b, i) => {
    soft[i] += ((live ? levels[b.band] || 0 : 0) - soft[i]) * 0.2;
    const low = b.y / HH;
    b.heat += (low > 0.8 ? 0.5 + bass : low < 0.16 ? -0.55 : (low - 0.5) * 0.1) * step * pace;
    b.heat = Math.max(0, Math.min(1, b.heat));
    b.v += ((0.5 - b.heat) * (44 + bass * 70) - b.v) * step * 0.9;
    b.y += b.v * step * pace;
    if (b.y < b.r * 0.7) { b.y = b.r * 0.7; b.v = Math.max(0, b.v); }
    if (b.y > HH - 10) { b.y = HH - 10; b.v = Math.min(0, b.v); }
    const room = Math.max(0, wall[Math.max(0, Math.min(ROWS, Math.round(b.y / STEP)))] - b.r - 2);
    b.now = Math.max(-room, Math.min(room, b.x + 7 * Math.sin(clock * 0.45 + b.k)));
    b.size = b.r * (1 + 0.28 * soft[i]);
  });
  const mound = 21 + bass * 9, N = COLS + 1;
  for (let r = 0; r <= ROWS; r++) {
    const y = r * STEP, edge = wall[r];
    for (let c = 0; c <= COLS; c++) {
      const x = c * CELL - W2, gap = edge - Math.abs(x);
      if (gap <= 0 || r === 0 || r === ROWS) { grid[r * N + c] = 0; continue; }
      const my = (y - HH - 4) * 1.15, mx = x * 0.52;
      let f = mound * mound / (mx * mx + my * my + 1);
      for (const b of wax) { const dx = x - b.now, dy = (y - b.y) * 0.9; f += b.size * b.size * 0.82 / (dx * dx + dy * dy + 1); }
      grid[r * N + c] = Math.min(6, f) * Math.min(1, gap / 5);
    }
  }
  g.gradient(["#C4175A", "#E8301F", "#FF6A14", "#FFA02A"], 0, 0, 0, h);
  trace(1).forEach(p => g.path(p, { close: true, fill: true }));
  g.push(); g.move(-0.8, -1.4); g.gradient(["#EE3A5C", "#FF5A2A", "#FF8A24", "#FFC24A"], 0, 0, 0, h);
  trace(1.3).forEach(p => g.path(p, { close: true, fill: true }));
  g.pop(); g.push(); g.move(-1.6, -2.6); g.gradient(["#FF6A6A", "#FF8048", "#FFAA40", "#FFE07A"], 0, 0, 0, h);
  trace(1.9).forEach(p => g.path(p, { close: true, fill: true }));
  g.pop();
  for (const b of wax) g.color("#FFF3D0", 0.55).circle(W2 + b.now - b.size * 0.36, b.y - b.size * 0.42, b.size * 0.13);
});
