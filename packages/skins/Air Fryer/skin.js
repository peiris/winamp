let heat = 0.4, phase = 0, last = 0;
draw("canvas.oven", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time;
  phase += live ? step : 0;
  heat += ((live ? 0.45 + player.bass * 0.55 : 0.08) - heat) * 0.18;
  g.alpha(heat * 0.62).image("picture.heat", 0, 0, w, h).alpha(1);
  const coil = live ? (heat > 0.75 ? "#FFE2A0" : heat > 0.55 ? "#FFB450" : "#FF8A30") : "#8A3A18", points = [];
  for (let i = 0; i <= 44; i++) points.push(12 + i * (w - 24) / 44, 9 + (i % 4 === 1 ? 4 : i % 4 === 3 ? -4 : 0));
  g.color("#FF7A1C", heat * 0.45).width(7).path(points);
  g.color("#FF9A3C", heat * 0.6).width(4.2).path(points);
  g.color(coil, 1).width(1.9).path(points);
  if (live) for (let i = 0; i < 16; i++) {
    const t = (phase * 0.45 + i * 0.381) % 1, x = (i * 53.7) % (w - 24) + 12 + Math.sin(phase * 2 + i) * 6;
    g.color("#FFD890", Math.sin(t * Math.PI) * 0.75).circle(x, h - 8 - t * (h - 24), 0.9);
  }
});
