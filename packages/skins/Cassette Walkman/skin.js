let soft;
draw("canvas.bars", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, n = 20, rows = 6, cw = w / n, rh = h / rows;
  soft = (soft || Array.from(levels)).map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.45);
  for (let i = 0; i < n; i++) for (let r = 0; r < rows; r++) g.color("#18200F", r < Math.max(1, Math.round(soft[i] * rows)) ? 0.95 : 0.09).rect(i * cw + 0.7, h - (r + 1) * rh + 0.5, cw - 1.4, rh - 0.9);
});
