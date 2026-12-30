let run = 0, last = 0, calm = 0;
draw("canvas.core", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), playing = player.status === "playing", levels = player.levels, CX = w / 2, CY = 49;
  last = time;
  calm += ((playing ? Math.min(1, player.bass * 0.7 + player.level * 0.6) : 0) - calm) * Math.min(1, step * 9);
  if (playing) run += step * (0.45 + player.level);
  g.glow(true);
  for (let i = 9; i > 0; i--) g.color("#2e9df0", 0.035 + 0.07 * calm).circle(CX, CY, i * (4.2 + calm * 0.95));
  for (let i = 0; i < 3; i++) {
    const t = (run * 0.6 + i / 3) % 1;
    if (playing) g.color("#bdeeff", (1 - t) * 0.6).width(1.4).ring(CX, CY, 24 + t * 21);
  }
  for (let r = 0; r < 5; r++) for (let c = 0; c < 5; c++) {
    const v = Math.min(1, levels[(r * 5 + c) % 20] || 0), x = CX + (c - 2) * 8.6, y = CY + (r - 2) * 8.6;
    g.color("#2f8fd6", 0.55).rect(x - 3.4, y - 0.7, 6.8, 1.4).rect(x - 0.7, y - 3.4, 1.4, 6.8);
    g.color("#5fd0ff", playing ? 0.15 + v * 0.5 : 0.12).circle(x, y, 4);
    g.color("#ffffff", playing ? 0.35 + v * 0.65 : 0.35).circle(x, y, 1.1 + v * 1.5);
  }
  g.glow(false);
});
for (let i = 0; i < 8; i++) draw("canvas.pulse" + i, (g, w, h) => {
  const playing = player.status === "playing";
  g.glow(true);
  for (let k = 0; k < 2; k++) {
    const t = (run * 0.8 + i * 0.37 + k * 0.5) % 1, y = 5 + (h - 10) * t, fade = Math.min(1, Math.sin(t * Math.PI) * 2.5);
    for (let j = 4; j > 0; j--) g.color("#49c2ff", (playing ? 0.17 : 0.08) * fade).circle(w / 2, y, j * 1.6);
    g.color("#ffffff", (playing ? 0.95 : 0.4) * fade).circle(w / 2, y, 1.5);
  }
  g.glow(false);
});
