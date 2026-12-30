let last = 0, sway = 0, move = 0, warm = 0.5, lava = 0, trail = [];
draw("canvas.beads", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time; sway += ((live ? 1 + player.bass * 1.6 : 0) - sway) * 0.06; move += step * (live ? 1.7 : 0.6);
  lava += step * (live ? 0.5 : 0.12); warm += ((live ? 1 : 0.45) - warm) * 0.08;
  for (let i = 0; i < 9; i++) {
    const t = (i + 0.5) / 9, x = 3 + t * (w - 6), top = 14 - t * 14 + 1, size = 7.2 - t * 1.6, count = Math.floor((h - top) / (size + 0.6)) - (i % 3);
    const swing = Math.sin(move + i * 0.55) * sway;
    g.color("#F2E9FF", 0.55).width(0.7).line(x, top, x + swing * 2.4, top + count * (size + 0.6));
    for (let j = 0; j < count; j++) {
      const k = j / count, dx = swing * 3.4 * k * k;
      g.image("picture.bead" + ((j + i * 2) % 8 < 2 ? 0 : (j + i) % 4), Math.max(0, Math.min(w - size, x - size / 2 + dx)), top + j * (size + 0.6), size, size);
    }
  }
  for (let c = 0; c < 4; c++) {
    const level = live ? player.levels[c * 4] || 0 : 0, blink = 0.5 + 0.5 * Math.sin(move * 1.5 + c * Math.PI / 2);
    part("picture.glow" + c).opacity(live ? Math.min(1, 0.35 + blink * 0.4 + level * 0.5) : 0.4);
  }
  part("picture.lavaGlow").opacity(warm * 0.7);
});
draw("canvas.lava", (g, w, h) => {
  for (let i = 0; i < 5; i++) {
    const p = lava * (0.5 + i * 0.13) + i * 1.7, y = h / 2 + Math.sin(p) * (h / 2 - 5), z = 4.6 + Math.sin(p * 1.7 + i) * 1.4;
    g.image("picture.blob", w / 2 - z / 2 + Math.sin(p * 0.8 + i * 2) * 1.8, y - z * 0.6, z, z * 1.2);
  }
});
draw("canvas.crt", (g, w, h, time) => {
  const live = player.status === "playing";
  g.gradient(["#07123A", "#1C0F4A"], 0, 0, 0, h).rect(0, 0, w, h);
  const cx = w / 2, cy = h / 2;
  for (let i = 0; i < 28; i++) {
    const v = live ? player.levels[(i < 14 ? i : 27 - i)] || 0 : 0.05, a = i / 28 * Math.PI * 2 + move * 0.3, r = 8 + player.bass * (live ? 3 : 0);
    g.color(["#FF5FAE", "#FFCF3F", "#56E0F0", "#B7EC3A"][i % 4], 0.95).width(1.7).line(cx + Math.cos(a) * r, cy + Math.sin(a) * r * 0.8, cx + Math.cos(a) * (r + 2 + v * 14), cy + Math.sin(a) * (r + 2 + v * 14) * 0.8);
  }
  g.color("#FFFFFF", 0.85).circle(cx, cy, 2.4 + (live ? player.bass * 3 : 0));
});
