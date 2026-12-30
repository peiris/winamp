let open = 0.35, turn = 0, lastTime = 0, fire = 0, hold = 0, average = 0, bars = new Array(24).fill(0);
draw("canvas.iris", (g, w, h, time) => {
  const live = player.status === "playing", step = Math.min(0.1, Math.max(0, time - lastTime));
  lastTime = time;
  open += ((live ? 0.42 + player.bass * 0.5 : 0.25) - open) * 0.25;
  turn = (1 - open) * 1.3;
  const cx = w / 2, cy = h / 2, R = w / 2 - 0.5, r = R * open, n = 7;
  for (let i = 0; i < n; i++) {
    const a = turn + i * Math.PI * 2 / n, b = a + Math.PI * 2 / n, pts = [cx + Math.cos(a) * r, cy + Math.sin(a) * r, cx + Math.cos(b) * r, cy + Math.sin(b) * r];
    for (let k = 0; k <= 5; k++) { const c = b + 0.55 - k * (b - a + 0.12) / 5; pts.push(cx + Math.cos(c) * R, cy + Math.sin(c) * R); }
    const s = 0.5 + 0.5 * Math.sin(a - 0.9);
    g.color(s > 0.66 ? "#59616D" : s > 0.33 ? "#3A414C" : "#242931", 0.96).path(pts, { close: true, fill: true });
    g.width(0.5).color("#0A0C10", 0.9).line(pts[0], pts[1], pts[4 + 0], pts[5 + 0]);
  }
  g.color("#3E7BE0", 0.18 + (live ? player.level * 0.35 : 0)).circle(cx, cy, r * 0.8);
});
draw("canvas.flash", (g, w, h, time) => {
  const live = player.status === "playing", b = live ? player.bass : 0;
  average += (b - average) * 0.06;
  if (live && b > average * 1.25 + 0.04 && time - hold > 0.35) { fire = 1; hold = time; }
  fire *= 0.84;
  if (fire < 0.03) return;
  g.color("#FFFFFF", fire * 0.75).rect(0, 0, w, h);
  g.color("#FFF6D0", fire).rect(3, 5, w - 6, 8);
});
draw("canvas.wave", (g, w, h) => {
  const live = player.status === "playing", cw = w / 24;
  for (let i = 0; i < 24; i++) {
    const want = live ? player.levels[Math.floor(i * 0.83)] || 0 : 0;
    bars[i] += (want - bars[i]) * 0.45;
    const t = Math.max(1.2, bars[i] * h);
    g.color("#FFFFFF", 0.95).rect(i * cw, h - t, cw - 1.8, t);
  }
});
