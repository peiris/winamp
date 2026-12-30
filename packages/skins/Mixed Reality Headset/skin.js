let drift = 0, before = 0, soft = new Array(20).fill(0);
const STARS = Array.from({ length: 34 }, (_, i) => ({ x: (i * 73 % 100) / 50 - 1, y: (i * 41 % 100) / 50 - 1, z: (i * 29 % 100) / 100 }));
const TINT = ["#74E6FF", "#7FB6FF", "#9A7BFF", "#D67BE8", "#FF8F6B"];
draw("canvas.space", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), live = player.status === "playing", levels = player.levels;
  before = time;
  drift += step * (live ? 0.35 + player.bass * 0.7 : 0.03);
  soft = soft.map((v, i) => v + ((live ? levels[i] : 0) - v) * 0.35);
  const cx = w / 2, base = h * 0.61;
  g.glow(true);
  for (const s of STARS) {
    const z = 1 - (s.z + drift * 0.25) % 1, k = 0.35 / (z + 0.3), x = cx + s.x * w * 0.5 * k, y = h * 0.4 + s.y * h * 0.42 * k;
    if (x > 24 && x < w - 24 && y > 4 && y < h - 4) g.color("#CFE4FF", 0.7 * (1 - z)).circle(x, y, 0.4 + (1 - z) * 0.7);
  }
  for (let i = 0; i < 6; i++) {
    const k = ((i + drift * 2) % 6) / 6, y = base + (h - base) * k * k, half = 90 + 66 * k;
    g.color("#8D7BFF", 0.1 + 0.4 * k).width(0.8).line(cx - half, y, cx + half, y);
  }
  for (let i = -7; i <= 7; i++) g.color("#8D7BFF", 0.3).width(0.7).line(cx + i * 12, base, cx + i * 22, h);
  for (let i = 0; i < 48; i++) {
    const u = (i - 23.5) / 23.5, v = soft[Math.min(19, Math.floor(Math.abs(u) * 19.9))], near = 0.72 + 0.6 * u * u, x = cx + Math.sin(u * 1.12) * 168, y = base + 9 * u * u, tall = (2.5 + v * 26) * near, wide = 4.2 * (0.8 + 0.35 * Math.cos(u * 1.2));
    const tint = TINT[Math.min(4, Math.floor(Math.abs(u) * 5))];
    g.color(tint, 0.16).rect(x - wide / 2 - 1.4, y - tall - 1.4, wide + 2.8, tall + 2.8);
    g.color(tint, 0.92).rect(x - wide / 2, y - tall, wide, tall);
    g.color(tint, 0.2).rect(x - wide / 2, y + 1.5, wide, tall * 0.4);
  }
  g.glow(false);
});
