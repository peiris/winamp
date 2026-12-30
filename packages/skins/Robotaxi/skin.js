let last = 0, drift = 0, tall = new Array(20).fill(0);
const shape = [0.5, 0.9, 0.35, 0.7, 1, 0.45, 0.6, 0.8, 0.4, 0.95, 0.55, 0.75, 0.38, 0.85, 0.6, 1, 0.5, 0.7, 0.42, 0.8];
draw("canvas.city", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", levels = player.levels;
  last = time;
  if (live) drift += step * 26;
  for (let i = 0; i < 15; i++) {
    const x = ((i * 21 - drift * 0.35) % (w + 30) + w + 30) % (w + 30) - 25, t = 8 + shape[i] * 15;
    if (x > 0 && x + 17 < w) g.color("#24464C", 0.8).rect(x, h - t, 17, t);
  }
  const cw = w / 20;
  for (let i = 0; i < 20; i++) {
    tall[i] += ((live ? levels[i] || 0 : 0) - tall[i]) * 0.4;
    const t = 4 + tall[i] * (h - 6), x = i * cw + 1;
    g.gradient(["#FFE9B8", "#FFB648", "#B4501A"], 0, h - t, 0, h).rect(x, h - t, cw - 2.4, t);
    for (let y = h - t + 3; y < h - 2; y += 5) g.color("#4A1D06", 0.55).rect(x + 2, y, 2.4, 2.2).rect(x + cw - 6.8, y, 2.4, 2.2);
  }
});
