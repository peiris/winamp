let trail = new Array(54).fill(0), last = -1;
draw("canvas.meter", (g, width, height, time) => {
  if (player.status === "playing" && (time < last || time - last > 0.07)) {
    last = time;
    trail = trail.slice(1).concat(Math.min(1, player.level * 1.3));
  }
  g.color("#4c4177").width(0.5);
  for (let i = 1; i < 4; i++) g.line(0, i * 9, width, i * 9);
  g.color("#e58ab4", 0.95).path([0, 36, ...trail.flatMap((v, i) => [i * width / 53, 36 - v * 33]), width, 36], { close: true, fill: true });
  g.color("#8d7be0").rect(0, 38, width, 0.8);
  const step = width / 20;
  player.levels.forEach((v, i) => {
    const rows = Math.round(v * 11);
    for (let n = 0; n < Math.max(1, rows); n++) g.color(n > 8 ? "#f0a6c8" : "#a694ee").rect(i * step + 0.6, height - 3 - n * 3.3, step - 1.2, 2.4);
  });
});
