let flow = 7, last = 0, heat = 1;
draw("canvas.steam", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time;
  flow += step * (live ? 1 + player.level * 0.8 : 0.35);
  heat += ((live ? 1 : 0.35) - heat) * 0.05;
  const mid = w / 2;
  if (live) for (const k of [-13, 13]) {
    const sway = Math.sin(flow * 9 + k) * 0.35;
    g.alpha(1).color("#3a1a08", 1).width(2.6).line(mid + k, 54, mid + k * 0.9 + sway, 79);
    g.color("#b0642c", 0.9).width(0.9).line(mid + k - 0.5, 54, mid + k * 0.9 + sway - 0.5, 78);
  }
  for (let i = 0; i < 22; i++) {
    const t = (flow * 0.2 + i / 22) % 1, side = i % 2 ? 1 : -1, size = 14 + t * 32;
    const x = mid + side * (14 + t * 26) + Math.sin(flow * 0.9 + i * 1.7 + t * 5) * (3 + t * 5), y = h - 9 - t * (h - 26);
    g.alpha(Math.sin(t * Math.PI) * 0.8 * heat).image("picture.puff", x - size / 2, y - size / 2, size, size);
  }
  g.alpha(1);
});
