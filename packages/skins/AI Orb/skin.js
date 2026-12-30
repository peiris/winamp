let phase = 0, before = 0, beat = 0, soft = new Array(20).fill(0);
const TINT = ["#6FE9FF", "#4F8DFF", "#9A7BFF", "#FF7DB8", "#FFB38A", "#7FF5D8"];
const DUST = Array.from({ length: 36 }, (_, i) => ({ a: i * 2.4, r: 20 + (i * 37 % 60), s: 0.3 + (i % 5) * 0.14, z: 0.5 + (i % 4) * 0.35 }));
draw("canvas.swirl", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), live = player.status === "playing";
  before = time;
  beat += ((live ? player.bass : 0) - beat) * 0.25;
  phase += step * (live ? 0.7 + beat * 1.6 : 0.08);
  const levels = player.levels;
  soft = soft.map((v, i) => v + ((live ? levels[i] : 0) - v) * 0.3);
  const cx = w / 2, cy = h * 0.4;
  g.glow(true);
  for (let i = 0; i < 11; i++) g.color(i < 4 ? "#FFFFFF" : i < 7 ? "#8FE9FF" : "#5B6BFF", i < 4 ? 0.07 : 0.035).circle(cx, cy, (4 + i * 5.2) * (0.82 + beat * 0.45));
  for (let k = 0; k < 6; k++) {
    const points = [], spin = phase * (0.5 + k * 0.09) + k * 1.05, tilt = 0.5 + 0.5 * Math.sin(phase * 0.4 + k * 1.7), power = soft[k * 3 + 1];
    for (let i = 0; i < 46; i++) {
      const a = i / 46 * Math.PI * 2, r = 45 + power * 14 + (9 + power * 7) * Math.sin(a * 3 + phase * 1.6 + k) ;
      const x = r * Math.cos(a), y = r * Math.sin(a) * (0.22 + tilt * 0.55);
      points.push(cx + x * Math.cos(spin) - y * Math.sin(spin), cy + x * Math.sin(spin) + y * Math.cos(spin));
    }
    g.color(TINT[k], 0.07).path(points, { close: true, fill: true });
    g.color(TINT[k], 0.12).width(7).path(points, { close: true });
    g.color(TINT[k], 0.24).width(3).path(points, { close: true });
    g.color(TINT[k], 0.85).width(1).path(points, { close: true });
  }
  for (const d of DUST) {
    const a = d.a + phase * d.s, x = cx + Math.cos(a) * d.r, y = cy + Math.sin(a * 1.3) * d.r * 0.8;
    g.color("#FFFFFF", 0.35 + 0.4 * Math.sin(phase * 2 + d.a) ** 2).circle(x, y, d.z);
  }
  for (let i = 0; i < 40; i++) {
    const v = soft[Math.floor(Math.abs(i - 19.5))], a = (-90 + (i - 19.5) * 4.6) * Math.PI / 180, r = 86, e = r + 2 + v * 13, c = h / 2;
    g.color(v > 0.6 ? "#FFB3D2" : "#9FEFFF", 0.35 + v * 0.6).width(1.8).line(cx + Math.cos(a) * r, c + Math.sin(a) * r, cx + Math.cos(a) * e, c + Math.sin(a) * e);
  }
  g.glow(false);
});
