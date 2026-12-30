let road = 0, last = 0, needle = 0;
const soft = new Array(20).fill(0), tint = ["#D8F25A", "#E9DE50", "#FFC04A", "#FF9434", "#FF6A1F"];
draw("canvas.speed", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", levels = player.levels;
  last = time;
  if (live) road = (road + step * (1.1 + player.level * 1.6)) % 1;
  needle += ((live ? Math.min(1, player.level * 1.25) : 0) - needle) * 0.2;
  const cx = w / 2, cy = h - 3;
  for (let i = 0; i < 20; i++) {
    soft[i] += ((live ? Math.pow(levels[i], 0.6) : 0) - soft[i]) * 0.4;
    const a = Math.PI * (1 + (i + 0.5) / 20), c = Math.cos(a), s = Math.sin(a), n = 6;
    for (let k = 0; k < n; k++) {
      const r = 27 + k * 3.200, on = soft[i] * n > k + 0.2 || k === 0;
      g.width(2.200).color(tint[Math.floor(i / 4)], on ? 1 : 0.14).line(cx + c * r, cy + s * r, cx + c * (r + 2.100), cy + s * (r + 2.100));
    }
  }
  g.color("#3B474C", 1).path([[cx - 3, cy - 18], [cx + 3, cy - 18], [cx + 19, cy], [cx - 19, cy]], { close: true, fill: true });
  for (let i = 0; i < 3; i++) {
    const k = ((i + road) / 3) ** 2, m = Math.min(1, ((i + road + 0.45) / 3) ** 2);
    g.color("#FFFFFF", 0.95).path([[cx - 0.4 - k * 1.500, cy - 18 + k * 18], [cx + 0.4 + k * 1.500, cy - 18 + k * 18], [cx + 0.4 + m * 1.500, cy - 18 + m * 18], [cx - 0.4 - m * 1.500, cy - 18 + m * 18]], { close: true, fill: true });
  }
  const a = Math.PI * (1.04 + 0.92 * needle);
  g.width(1.800).color("#FFFFFF", 1).line(cx + Math.cos(a) * 20, cy + Math.sin(a) * 20, cx + Math.cos(a) * 26, cy + Math.sin(a) * 26);
});
