let last = 0, t = 0, carry = 0, rows = [], bank = 0, soft = new Array(20).fill(0);
const DEEP = 15, COLS = 21;
const hill = (c, n) => 0.16 + 0.12 * Math.sin(c * 0.9 + n * 0.5) + 0.1 * Math.sin(c * 0.37 - n * 0.31);
let made = 0;
const fresh = (levels, live) => { const row = [], n = made++; for (let c = 0; c < COLS; c++) { const b = Math.min(19, Math.floor(Math.abs(c - 10) * 1.9)); row.push(hill(c, n) + (live ? soft[b] * 1.5 : 0)); } return row; };
draw("canvas.flight", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", levels = player.levels;
  last = time;
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.5);
  while (rows.length < DEEP + 1) rows.push(fresh(levels, live));
  if (live) { t += step; carry += step * 6; }
  while (carry >= 1) { carry -= 1; rows.pop(); rows.unshift(fresh(levels, live)); }
  bank += ((live ? Math.sin(t * 0.5) * 5 : 0) - bank) * 0.06;
  const horizon = 30, tilt = Math.tan(bank * Math.PI / 180), lean = (x) => (x - w / 2) * tilt;
  g.gradient(["#2F8FE6", "#7CC6F7", "#E9F6FF"], 0, 0, 0, horizon + 12).rect(0, 0, w, h);
  g.color("#FFF6CF", 0.5).circle(178, 14, 11).color("#FFFFFF", 1).circle(178, 14, 6.5);
  for (let i = 0; i < 4; i++) {
    const x = ((i * 78 + 20 - t * 5) % 300 + 300) % 300 - 30, y = 9 + (i % 2) * 9;
    if (x < 12 || x > w - 14) continue;
    g.color("#FFFFFF", 0.85).circle(x, y, 4).circle(x + 5, y - 2, 5).circle(x - 5, y + 1, 3).circle(x + 10, y + 1, 3);
  }
  for (let r = 0; r <= DEEP; r++) {
    const z = (r + carry) / DEEP, k = z * z * 0.96 + 0.04 * z, y0 = horizon + (h - horizon + 26) * k, spread = 0.56 + 1.4 * k, pts = [];
    for (let c = 0; c < COLS; c++) {
      const x = w / 2 + (c - 10) / 10 * w * 0.62 * spread * 1.6, y = y0 - rows[r][c] * (5 + 44 * k) + lean(x);
      pts.push(Math.max(0, Math.min(w, x)), Math.max(0, Math.min(h, y)));
    }
    const edge = pts.slice();
    pts.push(w, h, 0, h);
    const tone = Math.min(1, z), mixc = (a, b) => Math.round(a + (b - a) * tone).toString(16).padStart(2, "0");
    g.color("#" + mixc(126, 22) + mixc(182, 92) + mixc(170, 44), 1).path(pts, { close: true, fill: true });
    g.color(z > 0.12 ? "#D8FF7A" : "#CFE9D8", 0.2 + 0.7 * tone).width(0.5 + tone * 0.9).path(edge, { close: false });
  }
  g.width(1).color("#FFFFFF", 0.95);
  const cx = w / 2, cy = 40;
  g.ring(cx, cy, 6); g.line(cx - 22, cy, cx - 10, cy).line(cx + 10, cy, cx + 22, cy).line(cx, cy - 13, cx, cy - 8);
  for (const [x, y, a, b] of [[7, 7, 1, 1], [w - 7, 7, -1, 1], [7, h - 6, 1, -1], [w - 7, h - 6, -1, -1]]) g.line(x, y, x + a * 12, y).line(x, y, x, y + b * 9);
  if (live && time % 1.2 < 0.75) g.color("#FF3B30", 1).circle(w - 16, 15, 3.2);
});
