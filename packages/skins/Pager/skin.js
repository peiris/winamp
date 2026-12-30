let glow = 0, bars = new Array(28).fill(0);
draw("canvas.lamp", (g, w, h) => {
  const live = player.status === "playing";
  glow += ((live ? Math.min(1, player.bass * 1.6) : 0) - glow) * 0.5;
  if (glow < 0.04) return;
  g.color("#FF3B3B", glow).rect(3, 1.5, 8, 7).circle(3.4, 5, 3.4).circle(10.6, 5, 3.4);
  g.color("#FFD9D0", glow * 0.9).circle(7, 4, 2.2);
});
draw("canvas.bars", (g, w, h) => {
  const live = player.status === "playing", cw = w / 28;
  for (let i = 0; i < 28; i++) {
    const want = live ? player.levels[Math.floor(i * 0.7)] || 0 : 0;
    bars[i] += (want - bars[i]) * 0.45;
    const n = Math.max(1, Math.round(bars[i] * 5));
    for (let r = 0; r < 5; r++) g.color("#10240F", r < n ? 0.95 : 0.1).rect(i * cw, h - (r + 1) * 3, cw - 1.4, 2.2);
  }
});
