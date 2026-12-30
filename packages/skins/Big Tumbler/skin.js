let sway = 0, before = 0, rise = 0, level = 0;
const CUBES = [[9, 13, 0.4, 9.5], [23, 25, 1.9, 10.5], [11, 41, 3.1, 9], [22, 57, 4.4, 10]], FIZZ = Array.from({ length: 14 }, (_, i) => [4 + (i * 7.7) % 26, (i * 37) % 100 / 100, 0.7 + (i % 3) * 0.45]);
const live = () => player.status === "playing";
draw("canvas.drink", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), r = w / 2;
  before = time;
  if (live()) { sway += step * (2.2 + player.bass * 4); rise += step * 0.22; }
  level += ((live() ? 1 + player.bass * 3.2 : 0.5) - level) * 0.12;
  const top = 15 + (1 - Math.min(100, player.volume) / 100) * (h - 30) + 3;
  const half = y => y < r ? Math.sqrt(Math.max(0, r * r - (r - y) * (r - y))) : y > h - r ? Math.sqrt(Math.max(0, r * r - (y - h + r) * (y - h + r))) : r;
  const wave = (x, k) => top + Math.sin(x * 0.2 + sway + k) * level;
  const pour = k => { const a = half(top), p = []; for (let i = 0; i <= 12; i++) { const x = r - a + a * 2 * i / 12; p.push(x, wave(x, k)); } for (let i = 1; i <= 16; i++) { const y = top + (h - top) * i / 16; p.push(r + half(y), y); } for (let i = 15; i > 0; i--) { const y = top + (h - top) * i / 16; p.push(r - half(y), y); } return p; };
  g.color("#f7c27a", 0.55).path(pour(2.2), { close: true, fill: true });
  g.gradient(["#f6a645", "#d9731f", "#8f3a12"], 0, top, 0, h).path(pour(0), { close: true, fill: true });
  CUBES.forEach(([x, dy, turn, size], i) => {
    const y = top + dy + Math.sin(sway * 0.7 + i * 2) * level * 0.7, a = turn + Math.sin(sway * 0.4 + i) * 0.12, s = size / 2 + 1.5;
    if (y + s > h - 9) return;
    const q = [0, 1, 2, 3].flatMap(k => [x + s * 1.3 * Math.cos(a + k * Math.PI / 2), y + s * 1.3 * Math.sin(a + k * Math.PI / 2)]);
    g.color("#fff1d8", 0.34).path(q, { close: true, fill: true }).color("#ffffff", 0.75).width(0.9).path(q, { close: true }).color("#ffffff", 0.55).width(1.4).line(q[0] * 0.7 + x * 0.3, q[1] * 0.7 + y * 0.3, q[2] * 0.7 + x * 0.3, q[3] * 0.7 + y * 0.3);
  });
  FIZZ.forEach(([x, at, size]) => { const f = 1 - (at + rise * (0.6 + size * 0.4)) % 1, y = top + 4 + f * (h - top - 12); if (y > top + 3 && Math.abs(x - r) < half(y) - 2) g.color("#ffe9c2", 0.7).circle(x, y, size); });
  const a = half(top), line = [];
  for (let i = 0; i <= 12; i++) { const x = r - a + a * 2 * i / 12; line.push(x, wave(x, 0)); }
  g.color("#ffe6b8", 0.95).width(1.3).path(line);
});
draw("canvas.straw", (g, w, h) => {
  const high = live() ? 0.35 + 0.6 * Math.min(1, player.level * 1.5) : 0.22, top = h * (1 - high);
  g.gradient(["#f3a044", "#c4611c"], 0, top, 0, h).rect(1, top, w - 2, h - top);
  g.color("#ffe6b8", 0.9).rect(1, top, w - 2, 1.4);
  for (let i = 0; i < 6; i++) { const y = h - ((i / 6 + rise * 2.4) % 1) * h; if (y > top + 3) g.color("#fff1d8", 0.75).circle(4 + (i * 5) % 7, y, 1 + (i % 2) * 0.6); }
});
