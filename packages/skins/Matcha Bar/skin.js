let swirl = 0, before = 0, whip = 0, power = 0, soft = new Array(20).fill(0);
const FOAM = Array.from({ length: 84 }, (_, i) => { const r = Math.sqrt((i + 0.5) / 84); return [r, i * 2.39996, 0.8 + ((i * 7) % 5) * 0.42, 0.35 + ((i * 3) % 4) * 0.14]; });
draw("canvas.tea", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), live = player.status === "playing", levels = player.levels, cx = w / 2, cy = h / 2, squash = 29.5 / 113;
  before = time;
  power += ((live ? 1 : 0) - power) * 0.08;
  swirl += step * 0.5 * power;
  whip += step * (5 + player.bass * 5) * power;
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.3);
  const blob = (base, gain, spin) => { const p = []; for (let i = 0; i < 80; i++) { const a = i / 80 * Math.PI * 2, side = Math.abs(((i / 80 * 2) % 2) - 1), x = side * 19, k = Math.floor(x), v = soft[k] + ((soft[k + 1] || 0) - soft[k]) * (x - k), r = Math.min(110, base + gain * v + 2 * Math.sin(a * 5 + spin)); p.push(cx + r * Math.cos(a), cy + r * squash * Math.sin(a)); } return p; };
  g.color("#7fa52f", 0.75).path(blob(72, 58, swirl * 2), { close: true, fill: true });
  g.color("#aacb55", 0.9).path(blob(56, 52, -swirl * 2), { close: true, fill: true });
  g.color("#c9e07f", 0.95).path(blob(34, 44, swirl * 3), { close: true, fill: true });
  for (let i = 0; i < 6; i++) {
    const f = (i / 6 + swirl * 0.7) % 1, r = 8 + f * 103;
    g.push().move(cx, cy).zoom(1, squash).color("#f4fbd2", (1 - f) * (0.2 + 0.6 * soft[2])).width(2.2 + 2 * (1 - f)).ring(0, 0, r).color("#3f5c12", (1 - f) * 0.22 * power).ring(0, 0, r + 3.4).pop();
  }
  FOAM.forEach(([r, a, size, alpha], i) => {
    const b = a + swirl * (1.3 - r), lift = 1 + 0.6 * soft[i % 20], x = cx + r * 106 * Math.cos(b), y = cy + r * 106 * squash * Math.sin(b);
    g.color("#5d7f1e", alpha * 0.5).circle(x + 0.3, y + 0.6, size * lift).color("#f3f9d6", alpha).circle(x, y, size * lift);
  });
});
draw("canvas.whisk", (g, w, h) => {
  const x = 96 + Math.cos(whip) * 13 * power, y = 114 + Math.sin(whip * 2) * 2.6 * power, lean = 17 + Math.cos(whip + 0.6) * 5 * power;
  g.push().move(x, y).zoom(1, 0.3).color("#39520f", 0.45).circle(3, 8, 25).pop();
  g.push().move(x, y).turn(lean).image("picture.whisk", -23, -113, 46, 113.2).pop();
  for (let i = 0; i < 30; i++) { const a = Math.PI * (-0.06 + (i * 0.618 % 1) * 1.12), far = 0.86 + (i * 7 % 5) * 0.075, k = 0.9 + (i * 3 % 4) * 0.42 + 0.3 * Math.sin(whip * 2 + i * 2) * power, bx = x + 22 * far * Math.cos(a), by = y - 0.5 + 6 * far * Math.sin(a); g.color("#6f9130", 0.45).circle(bx + 0.4, by + 0.7, k).color(i % 3 ? "#dcebA2" : "#f4fad8", 0.92).circle(bx, by, k); }
});
