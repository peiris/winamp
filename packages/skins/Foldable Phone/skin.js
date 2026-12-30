let flow = 0, before = 0, beat = 0, soft = new Array(20).fill(0);
const LAYERS = [["#FFE08A", 0.5], ["#FF9A5E", 0.62], ["#FF6A6A", 0.7], ["#C24A8E", 0.8], ["#6A3A94", 0.92]];
draw("canvas.dune", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), live = player.status === "playing", levels = player.levels;
  before = time;
  beat += ((live ? player.bass : 0) - beat) * 0.2;
  flow += step * (live ? 0.6 + beat : 0.04);
  soft = soft.map((v, i) => v + ((live ? levels[i] : 0) - v) * 0.3);
  const sun = 19 + beat * 7, sx = w * 0.7, sy = 48;
  for (let i = 0; i < 6; i++) g.color("#FFC46B", 0.08).circle(sx, sy, sun + 20 - i * 3.6);
  g.color("#FFE3A8", 1).circle(sx, sy, sun);
  LAYERS.forEach(([tint, tone], k) => {
    const points = [0, h], top = 52 + k * 13;
    for (let i = 0; i <= 32; i++) {
      const u = i / 32, v = soft[Math.min(19, Math.floor(Math.abs(u - 0.5) * 2 * 14) + k)];
      const y = Math.min(h, top - v * (30 - k * 4) * (0.55 + 0.45 * Math.sin(u * 22 + k * 2 + flow * 2)) - Math.sin(u * (5 + k) + flow * (0.7 + k * 0.16) + k * 1.8) * 6), edge = (h - y) / h * 3;
      points.push(edge + u * (w - edge * 2), y);
    }
    points.push(w, h);
    g.color(tint, tone).path(points, { close: true, fill: true });
    g.color("#FFFFFF", 0.3).width(0.8).path(points.slice(2, -2));
  });
});
