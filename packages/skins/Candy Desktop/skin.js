let soft = new Array(20).fill(0), seen = 0, spin = 0, caps = new Array(20).fill(0);
const HUES = ["#FF5F8F", "#FF9A4D", "#FFD23F", "#8BE05A", "#3FD6C4", "#4FB4FF", "#A58BFF"];
draw("canvas.lava", (g, w, h, time) => {
  const dt = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing";
  seen = time;
  soft = soft.map((v, i) => v + ((live ? player.levels[i] || 0 : 0) - v) * 0.35);
  if (live) spin += dt * (0.7 + player.bass * 1.6);
  const floor = h - 12, cw = (w - 78) / 20;
  for (let i = 0; i < 20; i++) {
    const v = Math.max(0.05, soft[i]), t = v * (floor - 6), x = i * cw, hue = HUES[Math.floor(i / 3) % 7];
    caps[i] = Math.max(t, caps[i] - dt * 26);
    g.gradient([hue, "#FFFFFF"], 0, floor, 0, floor - t * 2.4).rect(x, floor - t, cw - 2, t);
    g.color("#FFFFFF", 0.95).rect(x, floor - caps[i] - 3, cw - 2, 1.5);
    g.color(hue, 0.22).rect(x, floor + 2, cw - 2, Math.min(10, t * 0.35));
  }
  const cx = w - 33, cy = h / 2 - 1, r = 21 + (live ? player.bass * 7 : 0);
  for (let i = 0; i < 7; i++) {
    const a = spin + i * Math.PI * 2 / 7, x = cx + Math.cos(a) * r * 0.62, y = cy + Math.sin(a) * r * 0.62;
    g.color(HUES[i], 0.88).circle(x, y, r * 0.38);
    g.color("#FFFFFF", 0.4).circle(x - 2, y - 2.5, r * 0.13);
  }
  g.color("#FFFFFF", 1).circle(cx, cy, r * 0.36);
  g.color("#FFD23F", 1).circle(cx, cy, r * 0.27);
});
