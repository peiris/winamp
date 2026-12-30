let soft = new Array(20).fill(0);
draw("canvas.lights", (g, w, h) => {
  const live = player.status === "playing", cols = 20, rows = 4, cw = w / cols, rh = h / rows;
  soft = soft.map((v, i) => v + ((live ? player.levels[i] || 0 : 0) - v) * 0.4);
  for (let c = 0; c < cols; c++) { const n = Math.max(1, Math.round(soft[c] * rows * 1.15)); for (let r = 0; r < rows; r++) g.color(r > 2 ? "#FF4A2A" : r > 1 ? "#FFB52E" : "#5CF09A", r < n ? 1 : 0.17).rect(c * cw + 0.8, h - (r + 1) * rh + 0.7, cw - 1.6, rh - 1.4); }
});
