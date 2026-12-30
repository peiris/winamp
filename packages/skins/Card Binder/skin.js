let phase = 0.4, before = 0, bars = new Array(16).fill(0.1);
const tint = h => { const f = n => { const k = (n + h * 6) % 6; return Math.round(255 * (1 - 0.62 * Math.max(0, Math.min(k, 4 - k, 1)))).toString(16).padStart(2, "0"); }; return "#" + f(5) + f(3) + f(1); };
const stars = Array.from({ length: 16 }, (_, i) => [((i * 61.8) % 100) / 100, ((i * 37.3 + 11) % 100) / 100, 1.6 + (i * 7 % 5) * 0.55]);
draw("canvas.foil", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), live = player.status === "playing";
  before = time;
  if (live) phase += step * (0.1 + player.level * 0.55);
  const n = 16, bw = (w + h * 0.6) / n;
  for (let i = 0; i < n; i++) {
    const want = live ? player.levels[i] || 0 : 0;
    bars[i] += (want - bars[i]) * 0.3;
    const x = i * bw - h * 0.6, a = 0.3 + bars[i] * 0.6 + 0.12 * Math.sin(phase * 9 + i * 0.9);
    const l = Math.max(0, x + h * 0.6), r = Math.min(w, x + h * 0.6 + bw + 0.4);
    const pts = [];
    const add = (px, py) => pts.push(Math.max(0, Math.min(w, px)), py);
    add(x + h * 0.6, 0); add(x + h * 0.6 + bw + 0.4, 0);
    if (x + bw < 0) add(0, (x + h * 0.6 + bw) / 0.6);
    if (x + h * 0.6 + bw > w) add(w, (x + h * 0.6 + bw - w) / 0.6);
    add(x + bw + 0.4, h); add(x, h);
    if (r > l) g.color(tint((i / n * 1.4 + phase) % 1), Math.max(0.05, a)).path(pts, { close: true, fill: true });
  }
  const bw2 = w / 16;
  for (let i = 0; i < 16; i++) { const t = 2 + bars[i] * h * 0.55; g.color("#FFFFFF", 0.62).rect(i * bw2 + 1, h - t, bw2 - 2, t); }
  for (const [sx, sy, r] of stars) {
    const k = Math.max(0, Math.sin(phase * 14 + sx * 40)), z = r * k * (live ? 1.5 : 1);
    if (z < 0.5) continue;
    const x = 5 + sx * (w - 10), y = 5 + sy * (h * 0.7);
    g.color("#FFFFFF", 0.95).path([x, y - z * 2, x + z * 0.35, y - z * 0.35, x + z * 2, y, x + z * 0.35, y + z * 0.35, x, y + z * 2, x - z * 0.35, y + z * 0.35, x - z * 2, y, x - z * 0.35, y - z * 0.35], { close: true, fill: true });
  }
});
