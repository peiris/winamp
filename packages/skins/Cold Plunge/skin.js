let flow = 0, mark = 0, drift = 0;
const tidy = () => { const now = player.status === "playing"; return now; };
draw("canvas.water", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - mark)); mark = time;
  if (tidy()) flow += step * (1 + player.bass * 2.4);
  const amp = tidy() ? 0.8 + player.bass * 2.2 : 0.6, cx = w / 2, ry = h / 2, flat = cx - 76;
  for (let i = 0; i < 8; i++) {
    const y = 6 + i * (h - 12) / 7, e = (y - ry) / ry, half = flat + 72 * Math.sqrt(Math.max(0, 1 - e * e)) - 5, points = [];
    for (let k = 0; k <= 22; k++) { const x = cx - half + k * half * 2 / 22; points.push([x, y + Math.sin(k * 0.9 + flow * 2.2 + i * 1.7) * amp + Math.sin(k * 0.37 - flow * 1.4 + i) * amp]); }
    g.width(i % 2 ? 0.8 : 1.4).color(i % 2 ? "#0A5B7D" : "#E6FCFF", i % 2 ? 0.45 : 0.5).path(points);
  }
});
const puffs = Array.from({ length: 13 }, (_, i) => ({ x: 24 + (i * 83) % 318, p: (i * 0.37) % 1, r: 9 + (i * 5) % 8, v: 0.07 + (i % 4) * 0.018 }));
let seen = 0;
draw("canvas.mist", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)); seen = time;
  if (tidy()) drift += step;
  for (const c of puffs) {
    if (tidy()) c.p = (c.p + step * c.v) % 1;
    const a = Math.sin(c.p * Math.PI) * 0.042, x = c.x + Math.sin(drift * 0.8 + c.r) * 7, y = h - 16 - c.p * (h - 40), r = c.r * (0.7 + c.p * 0.6);
    for (let k = 1; k <= 4; k++) g.color("#FFFFFF", a).circle(x, y, Math.min(r * k / 4 * 1.3, y, h - y));
  }
});
const cold = new Array(20).fill(0), cap = new Array(20).fill(0);
draw("canvas.frost", (g, w, h) => {
  const live = tidy(), levels = player.levels, cw = w / 20, r = 2.6;
  for (let i = 0; i < 20; i++) {
    cold[i] += ((live ? Math.pow(levels[i], 0.65) : 0) - cold[i]) * 0.4;
    cap[i] = Math.max(cold[i], cap[i] - 0.012);
    const x = i * cw + cw / 2, tall = 5 + cold[i] * (h - 9);
    g.color("#17485C", 0.55).rect(x - r, r, r * 2, h - r * 2).circle(x, r, r).circle(x, h - r, r);
    g.gradient(["#E8FBFF", "#3FCDF3"], 0, h - tall, 0, h).rect(x - r, h - tall + r, r * 2, Math.max(0, tall - r * 2)).circle(x, h - tall + r, r).circle(x, h - r, r);
    g.color("#FFFFFF", 1).rect(x - r, Math.max(0, h - 7 - cap[i] * (h - 9)), r * 2, 1.4);
  }
});
