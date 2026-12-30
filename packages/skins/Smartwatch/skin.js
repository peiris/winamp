const RINGS = [["#ff4d6a", 53, 0, 6], ["#b6f24a", 46, 7, 13], ["#4fd8ff", 39, 14, 19]], soft = [0, 0, 0];
let lean = 0, before = 0;
draw("canvas.rings", (g, w, h, time) => {
  const live = player.status === "playing", step = Math.min(0.1, Math.max(0, time - before)), m = w / 2, levels = player.levels;
  before = time;
  if (live) lean += step * 0.35;
  RINGS.forEach(([color, r, from, to], k) => {
    let sum = 0;
    for (let i = from; i <= to; i++) sum += levels[i] || 0;
    const goal = live ? Math.min(0.97, 0.12 + 1.15 * sum / (to - from + 1)) : 0.04;
    soft[k] += (goal - soft[k]) * 0.22;
    g.color(color, 0.2).width(5.4).ring(m, m, r);
    const start = lean * (k + 1) * 0.6, n = Math.max(2, Math.round(soft[k] * 64)), points = [];
    for (let i = 0; i <= n; i++) { const a = start + i / n * soft[k] * Math.PI * 2; points.push(m + Math.sin(a) * r, m - Math.cos(a) * r); }
    g.color(color, 1).width(5.4).path(points).circle(points[0], points[1], 2.7);
    const x = points[points.length - 2], y = points[points.length - 1];
    g.color("#000000", 0.35).circle(x + 0.7, y + 0.7, 3.1).color(color, 1).circle(x, y, 2.7).color("#ffffff", 0.55).circle(x, y, 1.2);
  });
});
