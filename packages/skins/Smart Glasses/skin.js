let sweep = 0, before = 0, soft = new Array(20).fill(0), trail = [];
const TINT = ["#7DF5CF", "#5FD8E8", "#9FE8A0", "#FFD070", "#FFB84D"];
draw("canvas.scope", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), live = player.status === "playing", levels = player.levels;
  before = time;
  sweep += step * (live ? 60 + player.bass * 70 : 4);
  soft = soft.map((v, i) => v + ((live ? levels[i] : 0) - v) * 0.35);
  const cx = w / 2, cy = h / 2 + 1;
  g.color("#7DF5CF", 0.22).width(0.7);
  for (const r of [12, 34]) g.ring(cx, cy, r);
  g.line(cx - 66, cy, cx - 38, cy).line(cx + 38, cy, cx + 66, cy);
  for (let k = 0; k < 3; k++) { const a = (sweep + k * 120) * Math.PI / 180; g.color("#7DF5CF", 0.9).circle(cx + Math.cos(a) * 34, cy + Math.sin(a) * 34, 1.3); }
  g.glow(true);
  for (let i = 0; i < 48; i++) {
    const side = Math.abs(i - 23.5) / 23.5, v = soft[Math.min(19, Math.floor(side * 19.9))], a = (i / 48 * 360 + 90 + 3.75 + sweep * 0.12) * Math.PI / 180, r = 15, e = r + 2.5 + v * 17;
    const c = Math.cos(a), n = Math.sin(a), tint = TINT[Math.min(4, Math.floor(v * 5.5))];
    g.color(tint, 0.2).width(3.6).line(cx + c * r, cy + n * r, cx + c * e, cy + n * e);
    g.color(tint, 0.95).width(1.5).line(cx + c * r, cy + n * r, cx + c * e, cy + n * e);
  }
  for (let i = 0; i < 4; i++) g.color("#7DF5CF", 0.12 + player.bass * 0.1).circle(cx, cy, 3 + i * 2.2);
  for (let i = 0; i < 9; i++) {
    const v = soft[i * 2], tall = 3 + v * 26;
    for (const d of [-1, 1]) g.color(TINT[Math.min(4, Math.floor(i / 2))], 0.75).rect(cx + d * (43 + i * 4.2) - 1.1, cy - tall / 2 * (1 - i * 0.03), 2.2, tall * (1 - i * 0.03));
  }
  g.glow(false);
});
