let soft;
const PENS = ["#F0318A", "#FF8A1E", "#E5AE00", "#12A6A0", "#2F6FE0", "#7A4FD6"];
draw("canvas.pens", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, n = 20, cw = w / n;
  soft = (soft || Array.from(levels)).map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.45);
  soft.forEach((v, i) => {
    const t = Math.max(1.5, v * (h - 3)), x = i * cw + cw * 0.24, k = (i * 7) % 3 - 1;
    g.color(PENS[Math.floor(i * PENS.length / n)], 0.88).width(4.2);
    g.line(x, h - 1.5, x + k * 0.6, h - 1.5 - t);
    g.color(PENS[Math.floor(i * PENS.length / n)], 0.55).width(4.2);
    g.line(x + 4.2, h - 1.5, x + 4.2 + k * 0.7, h - 1.5 - t * 0.9);
  });
});
