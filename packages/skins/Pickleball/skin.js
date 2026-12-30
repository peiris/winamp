let clock = 0, was = 0, spinning = 0;
const bar = new Array(20).fill(0), shade = ["#DCF23C", "#EBDD42", "#FFC04A", "#FF9148", "#FF6247"], holes = [[0, 0], [0.55, 0.15], [-0.5, 0.25], [0.1, -0.6], [-0.35, -0.42], [0.2, 0.6], [0.5, -0.42]];
draw("canvas.rally", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - was)), live = player.status === "playing", levels = player.levels, cw = w / 20;
  was = time;
  if (live) { clock += step * (0.55 + player.level * 0.5); spinning += step * 5; }
  for (let i = 0; i < 20; i++) {
    bar[i] += ((live ? Math.pow(levels[i], 0.7) : 0) - bar[i]) * 0.38;
    const n = 12, lit = Math.max(1, Math.round(bar[i] * n));
    for (let k = 0; k < n; k++) if (k < lit) g.color(shade[Math.min(4, Math.floor(k * 5 / n))], 1).rect(i * cw + 1.2, h - 4 - k * 5.2 - 3.6, cw - 2.4, 3.6);
      else if (k < 6) g.color("#FFFFFF", 0.07).rect(i * cw + 1.2, h - 4 - k * 5.2 - 3.6, cw - 2.4, 3.6);
  }
  const lap = clock % 2, t = lap < 1 ? lap : 2 - lap, x = 10 + t * (w - 20), y = 40 - Math.sin(t * Math.PI) * 30;
  for (let i = 5; i > 0; i--) {
    const l = (clock - i * 0.022 + 2) % 2, q = l < 1 ? l : 2 - l;
    if (live) g.color("#DCF23C", 0.3 - i * 0.05).circle(10 + q * (w - 20), 40 - Math.sin(q * Math.PI) * 30, 6 - i * 0.6);
  }
  g.color("#6F7C10", 1).circle(x, y, 7.2).color("#DCF23C", 1).circle(x, y, 6.6).color("#F8FFC4", 0.9).circle(x - 1.8, y - 2.2, 2.6);
  const c = Math.cos(spinning), n = Math.sin(spinning);
  for (const [a, b] of holes) g.color("#6F7C10", 1).circle(x + (a * c - b * n) * 6.4, y + (a * n + b * c) * 6.4, 0.95);
});
