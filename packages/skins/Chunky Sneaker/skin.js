const air = new Array(7).fill(0), bubble = Array.from({ length: 12 }, (_, i) => ({ x: 8 + (i * 37) % 64, y: (i * 23) % 36, r: 0.9 + (i % 4) * 0.45, s: 5 + (i % 5) * 2 }));
const pill = (g, x, y, w, h) => { const r = Math.min(w, h) / 2; g.rect(x, y + r, w, Math.max(0, h - r * 2)).circle(x + w / 2, y + r, r).circle(x + w / 2, y + h - r, r); };
let past = 0;
draw("canvas.air", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - past)), live = player.status === "playing", levels = player.levels;
  past = time;
  for (let i = 0; i < 7; i++) {
    air[i] += ((live ? Math.pow(levels[i * 2] || 0, 0.7) : 0) - air[i]) * 0.35;
    const x = 12 + i * 9.4, edge = i === 0 || i === 6 ? 7 : i === 1 || i === 5 ? 3 : 1, top = edge, bottom = h - edge, mid = (bottom - top) * (0.22 + 0.78 * air[i]);
    g.color("#1C6C70", 1); pill(g, x - 2.6, top, 5.2, bottom - top);
    g.color("#FF8A4C", 1); pill(g, x - 2.6, bottom - mid, 5.2, mid); g.color("#FFE0BE", 0.8).rect(x - 1.5, bottom - mid + 2.4, 1.1, Math.max(0, mid - 5));
  }
  for (const b of bubble) {
    if (live) { b.y -= b.s * step * (1 + player.bass * 3); if (b.y < 3) b.y = h - 4; }
    const inside = b.x > 12 && b.x < 66 ? 1 : b.y > 9 && b.y < h - 9 ? 1 : 0;
    if (inside) g.color("#D9FFF7", 0.75).circle(b.x, b.y, b.r);
  }
});
const knit = new Array(20).fill(0), yarn = ["#8FF5DE", "#8FF5DE", "#C9EFA0", "#FFD27A", "#FF9A55", "#FF7433"];
draw("canvas.knit", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, cw = w / 20, ch = h / 6;
  g.width(1.9);
  for (let i = 0; i < 20; i++) {
    knit[i] += ((live ? Math.pow(levels[i], 0.65) : 0) - knit[i]) * 0.4;
    for (let k = 0; k < 6; k++) {
      const on = k === 0 || knit[i] * 6 > k, x = i * cw + cw / 2, y = h - (k + 0.5) * ch;
      g.color(on ? yarn[k] : "#1D4A5E", on ? 1 : 0.6).path([[x - 3, y - 1.4], [x, y + 1.2], [x + 3, y - 1.4]]);
    }
  }
});
