let turn = 0, last = 0, beat = 0, flight = 0;
draw("canvas.ring", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", c = w / 2, n = 40;
  last = time;
  if (live) turn += step * 0.55;
  beat += ((live ? player.bass : 0) - beat) * 0.3;
  const halo = live ? 0.12 + beat * 0.3 : 0.08;
  for (let i = 0; i < 5; i++) g.color("#58d3ff", halo * 0.4).width(3 + i * 1.7).ring(c, c, 31);
  g.width(5.4);
  for (let i = 0; i < n; i++) {
    const a = i / n * Math.PI * 2 - Math.PI / 2, b = a + Math.PI * 2 / n + 0.03, d = ((i / n - turn) % 1 + 1) % 1, head = Math.pow(d, 2.4);
    const lit = live ? 0.28 + 0.72 * head : 0.5;
    g.color(head > 0.86 && live ? "#e9faff" : "#58d3ff", lit).line(c + Math.cos(a) * 31, c + Math.sin(a) * 31, c + Math.cos(b) * 31, c + Math.sin(b) * 31);
  }
  g.color("#ffffff", 0.5).width(0.8).ring(c, c, 32.6);
});
draw("canvas.moth", (g, w, h, time) => {
  const live = player.status === "playing";
  flight += live ? 0.05 + player.level * 0.05 : 0.004;
  const x = w / 2 + Math.cos(flight) * 32 + Math.sin(flight * 2.7) * 4, y = h * 0.5 + Math.sin(flight * 1.3) * 22, flap = live ? 0.55 + 0.45 * Math.abs(Math.sin(flight * 9)) : 0.9;
  g.push().move(x, y).turn(Math.sin(flight * 1.7) * 30).image("picture.moth", -6 * flap, -4.5, 12 * flap, 9).pop();
});
draw("canvas.glass", (g, w, h) => {
  const live = player.status === "playing";
  for (let i = 0; i < 10; i++) {
    const v = live ? (player.levels[i * 2] + player.levels[i * 2 + 1]) / 2 : 0.05, tall = 8 + v * (h - 14), x = i * w / 10;
    g.color("#8a3208", 0.3).rect(x + 0.6, h - tall, w / 10 - 1.2, tall).color("#6b2204", 0.32).rect(x + 1.6, h - tall + 2, w / 10 - 3.2, tall);
  }
});
