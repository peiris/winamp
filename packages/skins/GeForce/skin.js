const ring = flip => (g, w, h, time) => {
  const m = w / 2, r = m - 3, n = 60, levels = player.levels;
  for (let i = 0; i < n; i++) {
    const side = i < n / 2 ? i : n - 1 - i, level = Math.min(1, levels[Math.min(19, Math.floor(side * 20 / (n / 2)))] || 0), a = (i + 0.5) / n * 2 * Math.PI + (flip ? Math.PI : 0);
    const a0 = a - 0.04, a1 = a + 0.04, x = Math.sin, y = v => -Math.cos(v);
    g.color("#76E000", 0.22).width(5).line(m + r * x(a0), m + r * y(a0), m + r * x(a1), m + r * y(a1));
    if (level > 0.04) g.color(level > 0.8 ? "#E8FFC8" : "#8BF51A", Math.min(1, 0.3 + level)).width(2.6).line(m + r * x(a0), m + r * y(a0), m + r * x(a1), m + r * y(a1));
  }
};
draw("canvas.ring1", ring(false));
draw("canvas.ring2", ring(true));
