let soft, turn = 0, seen = 0;
draw("canvas.vfd", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, n = 20, rows = 5, cw = w / n, rh = h / rows;
  soft = (soft || Array.from(levels)).map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.5);
  for (let i = 0; i < n; i++) for (let r = 0; r < rows; r++) g.color(r > 3 ? "#FF5A4A" : "#53F5DF", r < Math.max(1, Math.round(soft[i] * rows)) ? 1 : 0.13).rect(i * cw + 0.5, h - (r + 1) * rh + 0.5, cw - 1, rh - 1);
});
draw("canvas.reels", (g, w, h, time) => {
  const live = player.status === "playing", step = Math.min(0.1, Math.max(0, time - seen)), done = player.duration > 0 ? Math.min(1, player.position / player.duration) : 0;
  seen = time;
  if (live) turn += step * 2.6;
  g.color("#53F5DF", 1).width(1.4).path([1, 1, w - 1, 1, w - 1, h - 1, 1, h - 1], { close: true });
  [[w * 0.28, 1 - done], [w * 0.72, done]].forEach(([x, full]) => {
    const y = h / 2, r = 6 + full * 5;
    g.color("#53F5DF", 0.25).circle(x, y, r);
    for (let i = 0; i < 6; i++) { const a = turn + i * Math.PI / 3; g.color("#53F5DF", live && i % 3 === 0 ? 1 : 0.75).width(2).line(x + Math.cos(a) * 2.4, y + Math.sin(a) * 2.4, x + Math.cos(a) * 5.6, y + Math.sin(a) * 5.6); }
  });
});
