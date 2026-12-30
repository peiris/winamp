let last = 0, t = 0, turned = 1.6, nextTurn = 0, soft = new Array(20).fill(0), glow = -1, xs = [], low = [], high = [];
const roofline = (x) => 120 - 112 * Math.sqrt(Math.max(0, 1 - ((x - 220) / 199) * ((x - 220) / 199)));
const wob = (n) => { const v = Math.sin(n * 91.7) * 43758.5; return v - Math.floor(v); };
const tint = ["#9A78FF", "#7E8BFF", "#5AA6F0", "#4CC8DC", "#4FE0C0", "#5FF0B4", "#8CFFCB", "#D4FFE9"], COUNT = 52;
const advance = (time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", levels = player.levels;
  last = time;
  if (live) t += step;
  if (glow < 0) glow = live ? 1 : 0.35;
  glow += ((live ? 1 : 0.35) - glow) * 0.08;
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0.15) - v) * 0.3);
  xs = []; low = []; high = [];
  for (let i = 0; i < COUNT; i++) {
    const f = i / (COUNT - 1) * 19, a = Math.floor(f), b = Math.min(19, a + 1), k = f - a, e = k * k * (3 - 2 * k), v = soft[a] + (soft[b] - soft[a]) * e;
    const x = 30 + i * 294 / (COUNT - 1), base = 152 + 11 * Math.sin(i * 0.17 + t * 0.7) + 4 * Math.sin(i * 0.41 - t), room = Math.max(0, base - Math.max(46, roofline(x) + 5));
    xs.push(x); low.push(base); high.push(Math.min(room, 26 + v * 105 + 8 * Math.sin(i * 0.6 + t * 1.3)) * Math.min(1, i / 7) ** 0.8);
  }
  part("picture.craft").turn(-7.2 * t);
  part("picture.blinker").turn(-7.2 * t);
  part("picture.blinker").opacity(Math.sin(time * 4) > 0.2 ? 1 : 0);
  part("picture.train").turn(6.4 * t);
  if (time > nextTurn) {
    nextTurn = time + 0.1;
    for (let i = 0; i < 4; i++) part("picture.twinkle" + i).opacity(0.35 + 0.65 * Math.abs(Math.sin(time * (0.7 + wob(i + 9)) + i)));
    const angle = (30 - 7.2 * t) * Math.PI / 180, across = Math.cos(angle) > 0 ? Math.sin(angle) : -Math.sin(angle);
    turned += (across * 3.2 - turned) * 0.06;
    part("picture.dish").turn(turned);
  }
};
const veil = (g, ox, oy, w) => {
  if (!xs.length) return;
  let from = 0, to = COUNT - 1;
  while (from < COUNT - 1 && xs[from + 1] <= ox) from++;
  while (to > 0 && xs[to - 1] >= ox + w) to--;
  g.push(); g.move(-ox, -oy);
  for (let m = 0; m < tint.length; m++) {
    const share = 1 - m / tint.length, pts = [];
    for (let i = from; i <= to; i++) pts.push(xs[i], low[i] - high[i] * share);
    for (let i = to; i >= from; i--) pts.push(xs[i], low[i]);
    g.color(tint[m], (0.13 + m * 0.012) * glow).path(pts, { close: true, fill: true });
  }
  g.width(1.2);
  for (let i = Math.max(1, from); i <= Math.min(to, COUNT - 2); i++) g.color(i % 3 ? "#8CFFCB" : "#C9B8FF", (0.1 + 0.14 * Math.abs(Math.sin(i * 1.9 + t))) * glow).line(xs[i], low[i], xs[i], low[i] - high[i] * 0.93);
  g.pop();
};
draw("canvas.left", (g, w, h, time) => { advance(time); veil(g, 26, 44, w); });
draw("canvas.under", (g, w) => veil(g, 104, 120, w));
draw("canvas.right", (g, w) => veil(g, 240, 44, w));
draw("canvas.smoke", (g) => {
  for (let i = 0; i < 9; i++) {
    const k = (i / 9 + t * 0.09) % 1, x = 366 + Math.sin(k * 5 + i) * 5 + k * 10, y = 107 - k * 48, fade = 0.55 * Math.min(1, k * 6) * (1 - k);
    if (y > roofline(x) + 4) g.color("#DCE6F8", fade).circle(x - 348, y - 42, 6 + k * 9);
  }
});
