const stars = Array.from({ length: 22 }, (_, i) => [(i * 37) % 80, (i * 23) % 26, i % 3]);
draw("canvas.throb", (g, w, h, time) => {
  const t = player.status === "playing" ? time : 0;
  g.gradient(["#000014", "#0a1550", "#2a6fb0"], 0, 0, 0, h).rect(0, 0, w, h);
  stars.forEach(([x, y, k]) => g.color("#FFFFFF", 0.45 + 0.5 * Math.abs(Math.sin(t * 1.3 + x))).rect(x, y, k ? 0.8 : 1.4, k ? 0.8 : 1.4));
  for (let i = 0; i < 3; i++) {
    const k = (t * 0.45 + i * 0.37 + 0.3) % 1, x = w * (1.1 - k * 1.3) + i * 9, y = k * h * 0.8 - 4 + i * 5;
    g.width(1.3).color("#FFE9A0", 0.9 * (1 - k)).line(x, y, x + 13, y - 7);
    g.color("#FFFFFF", 1 - k * 0.6).circle(x, y, 1.3);
  }
  const lift = player.level * 5;
  for (let i = 5; i > 0; i--) g.color("#7FE0FF", 0.16).circle(w / 2, h + 66 - lift, 75 + i * 1.1);
  g.gradient(["#1d7f8f", "#052c3f"], 0, h - 14, 0, h).circle(w / 2, h + 67 - lift, 76);
});
