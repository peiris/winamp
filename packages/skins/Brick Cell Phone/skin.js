let soft = new Array(12).fill(0);
draw("canvas.led", (g, w, h) => {
  const live = player.status === "playing", rows = 6, cols = 12, cw = w / cols, rh = h / rows;
  soft = soft.map((v, i) => v + ((live ? player.levels[Math.min(19, Math.round(i * 1.6))] || 0 : 0) - v) * 0.4);
  for (let c = 0; c < cols; c++) for (let r = 0; r < rows; r++) {
    const lit = r < Math.max(1, Math.round(soft[c] * rows));
    if (lit) g.color("#FF3B2B", 0.25).rect(c * cw, h - (r + 1) * rh, cw, rh);
    g.color(lit ? "#FF5A45" : "#7A1D14", lit ? 1 : 0.55).rect(c * cw + 0.8, h - (r + 1) * rh + 0.8, cw - 1.6, rh - 1.6);
  }
});
