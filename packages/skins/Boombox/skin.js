let soft;
draw("canvas.leds", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, n = 20, rows = 9, cw = w / n, rh = h / rows;
  soft = (soft || Array.from(levels)).map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.5);
  for (let i = 0; i < n; i++) for (let r = 0; r < rows; r++) g.color(r > 7 ? "#FF3B2A" : r > 5 ? "#FFB62E" : "#4FE07A", r < Math.round(soft[i] * rows) ? 1 : 0.15).rect(i * cw + 0.8, h - (r + 1) * rh + 0.8, cw - 1.6, rh - 1.6);
});
