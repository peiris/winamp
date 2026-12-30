let last = 0, t = 0, soft = new Array(20).fill(0), heat = -1, puffs = [], engine = 440, lift = 0, long = 0;
const W = 344, H = 490, cx = 100;
const wob = (n) => { const v = Math.sin(n * 127.1) * 43758.5; return v - Math.floor(v); };
const advance = (time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time;
  if (live) t += step;
  if (heat < 0) heat = live ? 1 : 0;
  heat += ((live ? 1 : 0) - heat) * 0.12;
  const levels = player.levels, p = player.duration > 0 ? Math.min(1, Math.max(0, player.position / player.duration)) : 0;
  const floor = 462;
  lift = p; engine = 440 - p * 206; puffs = [];
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.35);
  const gap = floor - engine, n = Math.max(0, Math.min(16, Math.round(gap / 13)));
  for (let i = 0; i < n; i++) {
    const k = ((i + t * 3) % n) / n, y = engine + 26 + (gap - 26) * k, grow = 9 + 15 * k;
    puffs.push([cx + Math.sin(i * 2.3 + t * 2) * (3 + 7 * k), y, grow * (0.85 + wob(i) * 0.3), k]);
  }
  for (let i = 0; i < 20; i++) {
    const x = 19 + i * (W - 38) / 19, near = Math.max(0, 1 - Math.abs(x - cx) / 170), r = 9 + 5 * wob(i + 3), high = soft[i] * 46 + near * 9 + 2 * Math.sin(t * 2 + i);
    for (let j = 0; j < 3; j++) puffs.push([x + Math.sin(i * 1.7 + j * 2 + t) * 2, H - 19 - high * j / 2, r * (1.1 - j * 0.16), 2]);
  }
  long = (34 + player.bass * 26 + 4 * Math.sin(time * 40)) * heat;
};
const plume = (g, ox, oy, w, h) => {
  const seen = puffs.filter(([x, y, r]) => x + r + 2 > ox && x - r - 2 < ox + w && y + r + 2 > oy && y - r - 2 < oy + h);
  g.push(); g.move(-ox, -oy);
  g.color("#5B4A48", 1);
  for (const [x, y, r] of seen) g.circle(x, y, r + 1.1);
  for (const [x, y, r, k] of seen) {
    const warm = k < 2 ? Math.max(0, 1 - k * 1.5) * heat : Math.max(0, 0.75 - Math.abs(x - cx) / 90) * heat * (1 - lift * 0.7);
    g.gradient(warm > 0.45 ? ["#FFF3D8", "#FFC27A", "#E87A35"] : warm > 0.15 ? ["#FFFFFF", "#F6DEC8", "#C98A66"] : ["#FFFFFF", "#E6E3E4", "#A39CA3"], x - r * 0.3, y - r, x + r * 0.3, y + r).circle(x, y, r);
  }
  if (heat > 0.05) {
    g.glow(true);
    for (const x of [80, 93, 107, 120]) {
      g.color("#FF7A1C", 0.95).path([x - 5, engine, x + 5, engine, x + 2.5, engine + long * 0.7, x, engine + long, x - 2.5, engine + long * 0.7], { close: true, fill: true });
      g.color("#FFE9A8", 1).path([x - 2.8, engine, x + 2.8, engine, x, engine + long * 0.62], { close: true, fill: true });
    }
    g.glow(false);
  }
  g.pop();
};
draw("canvas.ground", (g, w, h, time) => { advance(time); plume(g, 0, 398, w, h); });
draw("canvas.trail", (g, w, h, time) => { if (!puffs.length) advance(time); plume(g, 58, 230, w, h); });
