let lull = 0, prev = 0, wet = 0, seedling = 5, bob = 0;
const chance = () => (seedling = seedling * 16807 % 2147483647) / 2147483647;
const FALL = Array.from({ length: 46 }, () => [chance(), chance(), 0.7 + chance() * 0.7]), RUNS = Array.from({ length: 9 }, () => [chance(), chance() * 9, 5 + chance() * 6, 4 + chance() * 3]);
const PANES = {"a":[139,28,156,100],"b":[306,28,156,100],"c":[139,137,62,47],"d":[139,184,44,50],"e":[396,137,53,47],"f":[419,184,30,50]};
const pass = time => {
  const step = Math.min(0.1, Math.max(0, time - prev)), live = player.status === "playing";
  if (!step) return;
  prev = time; wet += step * (live ? 1 + player.bass * 0.5 : 0.25); lull += step * (live ? 1.15 : 0.7);
  bob += ((live ? player.bass : 0) - bob) * 0.2;
};
for (const [name, [px, py, pw, ph]] of Object.entries(PANES)) draw("canvas.rain-" + name, (g, width, height, time) => {
  pass(time);
  const w = 336, h = 206, ox = px - 132, oy = py - 28;
  g.push().move(-ox, -oy);
  for (const [x, y, k] of FALL) {
    const yy = ((y + wet * k * 1.7) % 1.1) * h, xx = x * (w + 20) - 10;
    if (xx < ox || xx > ox + pw || yy < oy || yy - 14 * k > oy + ph) continue;
    g.color("#cfdcff", 0.16 + 0.14 * k).width(0.5 + k * 0.4).line(xx, yy - 14 * k, xx - 1.2, yy);
  }
  for (const [x, from, span, r] of RUNS) {
    const t = ((wet + from) % span) / span, y = Math.pow(t, 1.8) * (h - 14), xx = x * (w - 10) + Math.sin(y * 0.08 + from) * 2.4;
    if (xx + r < ox || xx > ox + pw || y + r * 1.4 < oy || y - 34 * t > oy + ph) continue;
    g.color("#dbe6ff", 0.17).width(r * 0.5).line(xx + r * 0.5, y - 34 * t, xx + r * 0.5, y + 1);
    g.image("picture.bead", xx, y, r, r * 1.35);
  }
  g.pop();
});
draw("canvas.cat", (g, w, h, time) => {
  pass(time);
  g.push().move(0, -6);
  const breath = Math.sin(lull * 1.5) * 0.5 + 0.5, twitch = Math.max(0, Math.sin(lull * 0.9) - 0.94) * 260;
  const rise = 1 + breath * 0.055;
  g.push().move(108, 86).zoom(1 + breath * 0.012, rise).image("picture.catBody", -108, -86, 192, 98).pop();
  g.push().move(0, -breath * 1.1);
  g.push().move(24, 48).turn(-twitch * 0.8 - bob * 4).image("picture.catEar", -24, -48, 192, 98).pop();
  g.image("picture.catHead", 0, 0, 192, 98).pop();
  g.push().move(160, 84).turn(Math.sin(lull * 1.1) * 0.8).image("picture.catTail", -160, -84, 192, 98).pop();
  g.pop();
});
draw("canvas.steam", (g, w, h) => {
  for (let i = 0; i < 9; i++) {
    const t = (lull * 0.24 + i / 9) % 1, size = 9 + t * 17;
    g.alpha(Math.sin(t * Math.PI) * 0.6).image("picture.puff", w / 2 - 1 + Math.sin(t * 6 + i * 2 + lull) * 5 * t - size / 2, h - 6 - t * (h - 16) - size / 2, size, size);
  }
  g.alpha(1);
});
