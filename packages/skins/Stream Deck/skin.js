const HUES = ["#3d8bff","#1cc8c0","#1fc46a","#ffab2e","#ff5fa8","#9a6bff"];
const SHADES = Array.from({ length: 42 }, (_, i) => { const p = i / 42 * HUES.length, a = HUES[Math.floor(p)], b = HUES[(Math.floor(p) + 1) % HUES.length], k = p % 1; return "#" + [1, 3, 5].map(n => Math.round(parseInt(a.slice(n, n + 2), 16) * (1 - k) + parseInt(b.slice(n, n + 2), 16) * k).toString(16).padStart(2, "0")).join(""); });
let soft = new Array(20).fill(0), seen = 0, angle = 0;
draw("canvas.ring", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", levels = player.levels;
  seen = time;
  if (live) angle += step * 0.5;
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.4);
  const x = w / 2, y = h / 2, n = 42;
  g.color("#FFFFFF", 0.95).circle(x, y, 3 + player.bass * (live ? 4 : 0));
  g.width(1.7);
  for (let i = 0; i < n; i++) {
    const t = i < n / 2 ? i : n - 1 - i, v = Math.min(1, soft[Math.min(19, Math.floor(t * 20 / (n / 2)))]), a = i / n * Math.PI * 2 + angle, r0 = 9.5, r1 = r0 + 1.5 + v * 11;
    g.color(SHADES[i], 1).line(x + Math.sin(a) * r0, y - Math.cos(a) * r0, x + Math.sin(a) * r1, y - Math.cos(a) * r1);
  }
});
draw("canvas.spill", (g, w, h) => {
  const n = 42, cw = w / n;
  for (let i = 0; i < n; i++) for (let r = 0; r < 4; r++) {
    const v = Math.min(1, soft[Math.min(19, Math.floor(Math.abs(i - 20.5) / 21 * 19))]);
    g.color(SHADES[i], (0.16 + v * 0.55) * (1 - r / 4)).rect(i * cw + 0.25, r * h / 4, cw - 0.25, h / 4);
  }
});
