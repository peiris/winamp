let soft = new Array(20).fill(0), seen = 0, trail = new Array(54).fill(0.06), clock = 0, needle = 0;
const wave = i => 0.18 + 0.32 * Math.abs(Math.sin(i * 1.7) * Math.sin(i * 0.61 + 1)) + 0.2 * Math.abs(Math.sin(i * 2.9));
trail = trail.map((v, i) => wave(i));
draw("canvas.wave", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", levels = player.levels, mid = h / 2;
  seen = time;
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.4);
  if (live) {
    clock += step;
    while (clock > 0.06) { clock -= 0.06; trail.shift(); trail.push(Math.max(0.05, Math.min(1, player.level * 0.75 + player.bass * 0.35 + 0.05))); }
  }
  g.color("#0A1317", 1).rect(0, 0, w, h);
  g.width(0.5).color("#2F5A63", 0.7);
  for (let i = 1; i < 9; i++) g.line(i * w / 9, 0, i * w / 9, h);
  g.line(0, mid, w, mid);
  const cw = w / trail.length;
  trail.forEach((v, i) => { const t = v * h * 0.47; g.color(i > trail.length - 3 ? "#FFFFFF" : "#59E0B4", 0.45 + 0.55 * i / trail.length).rect(i * cw + 0.6, mid - t, cw - 1.2, t * 2); });
});
draw("canvas.meter", (g, w, h) => {
  const rows = 14, rh = h / rows, live = player.status === "playing";
  for (let c = 0; c < 2; c++) {
    const v = live ? Math.min(1, (c ? player.mid : player.bass) * 0.6 + player.level * 0.7) : 0;
    for (let r = 0; r < rows; r++) g.color(r > 11 ? "#FF3F34" : r > 8 ? "#FFB545" : "#59E0B4", r < v * rows ? 1 : 0.17).rect(c * (w / 2 + 0.75), h - (r + 1) * rh + 0.7, w / 2 - 0.75, rh - 1.4);
  }
});
