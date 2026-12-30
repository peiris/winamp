let bars = new Array(18).fill(0);
draw("canvas.bars", (g, w, h) => {
  const live = player.status === "playing", cw = w / 18;
  for (let i = 0; i < 18; i++) {
    const want = live ? player.levels[i] || 0 : 0;
    bars[i] += (want - bars[i]) * 0.45;
    const n = Math.max(1, Math.round(bars[i] * 5));
    for (let r = 0; r < 5; r++) g.color(r > 3 ? "#FF6FAC" : "#7FE3EA", r < n ? 1 : 0.16).rect(i * cw, h - (r + 1) * 2.2, cw - 1.2, 1.6);
  }
});
