let glow = 0;
draw("canvas.lamp", (g, w, h) => {
  const live = player.status === "playing";
  glow += ((live ? Math.min(1, player.bass * 1.6) : 0) - glow) * 0.5;
  if (glow < 0.04) return;
  g.color("#FF3B3B", glow).rect(3, 1.5, 8, 7).circle(3.4, 5, 3.4).circle(10.6, 5, 3.4);
  g.color("#FFD9D0", glow * 0.9).circle(7, 4, 2.2);
});
