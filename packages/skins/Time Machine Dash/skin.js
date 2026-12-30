let soft = new Array(16).fill(0), seen = 0, flow = 0.4, power = 0.95;
const arms = [0, 1, 2].map(k => Array.from({ length: 17 }, (_, i) => { const t = i / 16, a = (k * 120 - 100 + t * 74) * Math.PI / 180, r = 7 + 38 * t; return [57 + Math.cos(a) * r, 57 + Math.sin(a) * r]; }));
draw("canvas.energy", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing";
  seen = time;
  if (live) flow = (flow + step * (0.8 + player.bass * 1.6)) % 1;
  power += ((live ? 0.55 + player.level * 0.45 : 0.22) - power) * 0.15;
  const beat = live ? player.bass : 0;
  for (let i = 5; i > 0; i--) g.color("#6FA8FF", 0.09 * power).circle(w / 2, h / 2, 10 + i * (7 + beat * 2));
  for (const p of arms) { g.width(21).color("#7A6BFF", 0.2 * power).path(p.flat()); g.width(14).color("#6FA8FF", 0.36 * power).path(p.flat()); }
  for (const [width, low, high, base] of [[7.6, [38, 58, 120], [112, 196, 255], 0.3], [3.4, [120, 165, 240], [250, 254, 255], 0.3]]) for (const p of arms) for (let i = 0; i < 16; i++) {
    const t = i / 16, wave = Math.pow(0.5 + 0.5 * Math.cos((t * 1.5 - flow) * Math.PI * 2), 2), lit = Math.min(1, base + power * (0.3 + 0.75 * wave)), [x1, y1] = p[i], [x2, y2] = p[i + 1];
    g.width(width).color("#" + low.map((v, k) => Math.round(v + (high[k] - v) * lit).toString(16).padStart(2, "0")).join(""), 1).line(x1, y1, x2, y2);
  }
  g.color("#69B8FF", 0.5 + 0.5 * power).circle(w / 2, h / 2, 10.5 + beat * 1.5);
  g.color("#FFFFFF", 0.5 + 0.5 * power).circle(w / 2, h / 2, 6.5 + beat * 2);
});
draw("canvas.leds", (g, w, h) => {
  const live = player.status === "playing", cols = 16, rows = 10, cw = w / cols, rh = h / rows;
  soft = soft.map((v, i) => v + ((live ? player.levels[Math.min(19, Math.round(i * 1.25))] || 0 : 0) - v) * 0.4);
  for (let c = 0; c < cols; c++) { const n = Math.max(1, Math.round(soft[c] * rows)); for (let r = 0; r < rows; r++) g.color(r > 7 ? "#FF3A24" : r > 4 ? "#FFB31F" : "#3DFF6A", r < n ? 1 : 0.15).rect(c * cw + 0.7, h - (r + 1) * rh + 0.8, cw - 1.4, rh - 1.6); }
});
