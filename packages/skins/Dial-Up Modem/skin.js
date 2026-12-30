let glow = new Array(8).fill(0), bars = new Array(12).fill(0);
const bands = [15, 11, 8, 5, 2, 0, 18, 0];
const pill = (g, x, y, w, h, r) => { const p = []; for (const [cx, cy, a] of [[x + w - r, y + r, -90], [x + w - r, y + h - r, 0], [x + r, y + h - r, 90], [x + r, y + r, 180]]) for (let k = 0; k < 4; k++) { const b = (a + k * 30) * Math.PI / 180; p.push(cx + Math.cos(b) * r, cy + Math.sin(b) * r); } g.path(p, { close: true, fill: true }); };
draw("canvas.lights", (g, w, h, time) => {
  const live = player.status === "playing", levels = player.levels;
  for (let i = 0; i < 8; i++) {
    const v = levels[bands[i]] || 0, gate = Math.sin(time * (17 + i * 5.3) + i * 2) > 0.55 - v * 1.7;
    let want = live ? (gate && v > 0.06 ? 1 : 0) : 0;
    if (i === 7) want = 1;
    if (i === 6) want = live ? 1 : 0.35;
    if (i === 2) want = live ? Math.max(want, 0.75) : 0;
    glow[i] += (want - glow[i]) * (want > glow[i] ? 0.75 : 0.35);
    const x = 9 + i * 36, a = glow[i];
    if (a < 0.03) continue;
    g.color("#FF2A1C", a * 0.16); pill(g, x - 6, 1.5, 30, 17, 8);
    g.color("#FF2A1C", a * 0.3); pill(g, x - 2.5, 4.5, 23, 11, 5);
    g.color("#FF3A28", a); pill(g, x, 7.5, 18, 5, 1.2);
    g.color("#FFE0D6", a * 0.9); pill(g, x + 3, 8.7, 12, 2, 1);
  }
});
draw("canvas.bars", (g, w, h) => {
  const live = player.status === "playing";
  for (let i = 0; i < 12; i++) {
    const want = live ? player.levels[Math.floor(i * 1.6)] || 0 : 0;
    bars[i] += (want - bars[i]) * 0.45;
    const n = Math.max(1, Math.round(bars[i] * 6));
    for (let r = 0; r < 6; r++) g.color("#13210A", r < n ? 0.95 : 0.1).rect(i * 6, h - (r + 1) * 3, 5, 2.2);
  }
});
