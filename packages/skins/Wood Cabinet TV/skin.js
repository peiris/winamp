const COLORS = ["#f2ead8","#f0c93a","#4fc4c0","#5fae4e","#c05aa8","#d8432e","#3f63c8"];
let soft = new Array(14).fill(0.1), seen = 0, roll = 0, sweep = 0;
draw("canvas.show", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", levels = player.levels, n = 14, x0 = 24, cw = (w - 48) / n, floor = 134;
  seen = time;
  if (live) { roll = (roll + step * 26) % (h + 40); sweep += step; }
  soft = soft.map((v, i) => v + ((live ? levels[Math.min(19, Math.round(i * 1.35))] || 0 : 0.12) - v) * (live ? 0.45 : 0.06));
  g.gradient(["#1D3C44", "#0E1C22"], 0, 0, 0, floor);
  g.rect(0, 0, w, h);
  for (let i = 0; i < n; i++) {
    const c = COLORS[Math.floor(i / 2)], t = 6 + soft[i] * (floor - 30);
    g.color(c, 0.16).rect(x0 + i * cw, 16, cw + 0.3, floor - 16);
    g.color(c, 1).rect(x0 + i * cw + 0.8, floor - t, cw - 1.6, t);
    g.color("#FFFFFF", 0.55).rect(x0 + i * cw + 0.8, floor - t, cw - 1.6, 1.6);
  }
  g.color("#0C1A20", 1).rect(0, floor, w, h - floor);
  g.color("#E8742A", 1).rect(0, floor, w, 2);
  g.color("#F0C93A", 1).rect(0, floor + 2, w, 1.2);
  g.color("#000000", 0.17);
  for (let y = 0; y < h; y += 2.5) g.rect(0, y, w, 1);
  g.color("#FFFFFF", live ? 0.05 : 0).rect(0, roll - 34, w, 30);
  g.color("#FFFFFF", live ? 0.07 : 0).rect(0, roll - 14, w, 6);
});
